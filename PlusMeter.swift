import Cocoa
import CryptoKit
import ServiceManagement
import UserNotifications

typealias Obj = [String: Any]
let defaults = UserDefaults.standard
var chinese: Bool {
  switch defaults.integer(forKey: "language") {
  case 1: return true
  case 2: return false
  default: return Locale.preferredLanguages.first?.hasPrefix("zh") ?? false
  }
}
func tr(_ zh: String, _ en: String) -> String { chinese ? zh : en }
var displayZone: TimeZone {
  switch defaults.integer(forKey: "zone") {
  case 1: return TimeZone(identifier: "Asia/Shanghai")!
  case 2: return TimeZone(secondsFromGMT: 0)!
  default: return .autoupdatingCurrent
  }
}
let windows = [300, 10080]
func now() -> Double { Date().timeIntervalSince1970 }
func stamp(_ t: Double) -> String {
  let f = DateFormatter()
  f.locale = Locale(identifier: "en_US_POSIX")
  f.timeZone = displayZone
  f.dateFormat = "MM/dd HH:mm"
  return f.string(from: Date(timeIntervalSince1970: t))
}
func duration(_ seconds: Double) -> String {
  let m = Int(ceil(max(0, min(seconds, 1e9)) / 60))
  return (m >= 1440 ? tr("\(m/1440) 天 ", "\(m/1440)d ") : "")
    + (m % 1440 >= 60 ? tr("\(m%1440/60) 小时 ", "\(m%1440/60)h ") : "")
    + tr("\(m%60) 分", "\(m%60)m")
}
func number(_ value: Any?) -> Double? {
  guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(), n.doubleValue.isFinite
  else { return nil }
  return n.doubleValue
}
struct Sample: Codable {
  let time, used, reset: Double
  let minutes: Int
}
struct Window {
  let minutes: Int
  var used: Double?
  var reset: Double?
  var name: String { minutes == 300 ? "5h" : tr("周", "Week") }
  func remaining(_ t: Double) -> Double? {
    guard let used, reset.map({ $0 > t }) ?? true else { return nil }
    return 100 - used
  }
  func forecast(_ history: [Sample], _ t: Double) -> String {
    guard let end = reset, let left = remaining(t) else {
      return tr("暂无预测", "Forecast unavailable")
    }
    if left == 0 { return tr("额度已用尽", "Quota exhausted") }
    let recent = history.filter {
      $0.minutes == minutes && $0.reset == end && $0.time <= t
        && t - $0.time <= Double(minutes == 300 ? 3600 : 86400)
    }
    guard let first = recent.first, let last = recent.last,
      last.time - first.time >= (minutes == 300 ? 300 : 1800)
    else { return tr("正在积累样本", "Collecting samples") }
    let rate = (last.used - first.used) * 3600 / (last.time - first.time)
    let span = duration(last.time - first.time)
    guard rate > 0 else { return tr("近 ", "Last ") + span + tr(" · 未观察到消耗", " · No change") }
    let estimate = last.time + left / rate * 3600
    if estimate <= t { return tr("预测时间已过，请刷新", "Forecast expired. Refresh to update.") }

    let trend =
      tr("近 ", "Last ") + span + String(format: tr(" · %.2f%% / 小时", " · %.2f%% / hour"), rate)
    return trend
      + (estimate < end
        ? tr(" · 可能提前用尽 ", " · May run out by ") + stamp(estimate) : tr(" · 预计够用", " · On track"))
  }
}
struct Snapshot {
  let time: Double
  let restricted: Bool
  let values: [Window]
  let scope: String?
  init(_ r: Obj, _ t: Double) {
    time = t
    restricted = r["ordinaryUsageAllowed"] as? Bool == false
    scope = (r["accountId"] as? String).flatMap {
      $0.isEmpty
        ? nil : Data(SHA256.hash(data: Data(("PlusMeter:" + $0).utf8))).base64EncodedString()
    }
    let legacy = r["rateLimits"] as? Obj ?? [:]
    let bucket =
      (r["rateLimitsByLimitId"] as? Obj)?["codex"] as? Obj
      ?? ((legacy["limitId"] as? String ?? "codex") == "codex" ? legacy : [:])
    values = windows.map { m in
      let w =
        ["primary", "secondary"].compactMap { bucket[$0] as? Obj }.first {
          number($0["windowDurationMins"]) == Double(m)
        } ?? [:]
      var result = Window(minutes: m)
      if let reset = number(w["resetsAt"]), reset > 0, reset <= t + Double(m * 60) + 120 {
        result.reset = reset
      } else if w["resetsAt"] != nil && !(w["resetsAt"] is NSNull) {
        return result
      }
      if let u = number(w["usedPercent"]), (0...100).contains(u) { result.used = u }
      return result
    }
  }
  func title(_ t: Double) -> String {
    if restricted { return tr("⚠ Codex 受限", "⚠ Codex restricted") }
    return values.map { w in
      w.name + " " + (w.remaining(t).map { String(format: "%.0f%%", $0) } ?? "—")
    }.joined(separator: " · ")
  }
}
struct History: Codable {
  var scope: String?
  var samples = [Sample]()
  var sent = [String]()
  mutating func record(_ s: Snapshot) {
    if scope != s.scope { self = History(scope: s.scope) }
    samples.removeAll { $0.reset <= s.time || $0.time > s.time || s.time - $0.time > 86400 }
    for w in s.values {
      guard let r = w.reset, r > s.time, let u = w.used else { continue }
      if let last = samples.last(where: { $0.minutes == w.minutes }) {
        if last.reset != r || last.used > u {
          samples.removeAll { $0.minutes == w.minutes }
        } else if s.time - last.time < 60 {
          continue
        }
      }
      samples.append(Sample(time: s.time, used: u, reset: r, minutes: w.minutes))
    }
  }
}
enum Failure: String, Error {
  var message: String {
    if chinese { return rawValue }
    switch self {
    case .cli: return "Cannot launch the bundled Codex CLI"
    case .timeout: return "Request timed out"
    case .login: return "Sign in to Codex again"
    case .network: return "Network unavailable"
    case .format: return "Unexpected quota response"
    case .service: return "Quota service unavailable"
    }
  }
  case cli = "找不到或无法启动 ChatGPT 内置 Codex"
  case timeout = "查询超时"
  case login = "登录失效，请重新登录 Codex"
  case network = "网络连接失败"
  case format = "额度接口响应异常"
  case service = "额度服务暂不可用"
}
func classify(_ o: Obj) -> Failure {
  let msg = String(describing: o["error"] ?? "").lowercased()
  if ["401", "unauthorized", "not logged", "authentication", "sign in", "login required"].contains(
    where: msg.contains)
  {
    return .login
  }
  if ["network", "connect", "dns", "sending request"].contains(where: msg.contains) {
    return .network
  }
  if msg.contains("timeout") { return .timeout }
  return .service
}
func query(
  path: String = "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex",
  limit: Double = 20
) throws -> Snapshot {
  let p = Process()
  let input = Pipe()
  let output = Pipe()
  p.executableURL = URL(fileURLWithPath: path)
  p.arguments = ["app-server"]
  p.standardInput = input
  p.standardOutput = output
  p.standardError = FileHandle.nullDevice
  do { try p.run() } catch { throw Failure.cli }
  defer {
    try? input.fileHandleForWriting.close()
    if p.isRunning {
      p.terminate()
      for _ in 0..<20 where p.isRunning { Thread.sleep(forTimeInterval: 0.01) }
      if p.isRunning { kill(p.processIdentifier, SIGKILL) }
    }
  }
  func send(_ s: String) throws {
    try input.fileHandleForWriting.write(contentsOf: Data((s + "\n").utf8))
  }
  try send(
    #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"plus_meter","version":"1.5.0"}}}"#
  )
  let deadline = ProcessInfo.processInfo.systemUptime + limit
  var fd = pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
  var bytes = [UInt8](repeating: 0, count: 8192)
  var buffer = Data()
  while true {
    let ms = Int32((deadline - ProcessInfo.processInfo.systemUptime) * 1000)
    guard ms > 0 else { throw Failure.timeout }
    let ready = poll(&fd, 1, ms)
    if ready < 0 && errno == EINTR { continue }
    guard ready > 0 else { throw ready == 0 ? Failure.timeout : Failure.service }
    let n = read(fd.fd, &bytes, bytes.count)
    guard n > 0 else { throw Failure.service }
    buffer.append(contentsOf: bytes.prefix(n))
    guard buffer.count < 4_194_304 else { throw Failure.format }
    while let i = buffer.firstIndex(of: 10) {
      let line = buffer.prefix(upTo: i)
      buffer.removeSubrange(...i)
      guard let o = (try? JSONSerialization.jsonObject(with: line)) as? Obj,
        let id = o["id"] as? Int
      else { continue }
      guard let r = o["result"] as? Obj else { throw classify(o) }
      if id == 2 {
        let s = Snapshot(r, now())
        guard s.restricted || s.values.contains(where: { $0.used != nil }) else {
          throw Failure.format
        }
        return s
      }
      if id == 1 {
        try send(#"{"method":"initialized"}"#)
        try send(
          #"{"id":2,"method":"account/rateLimits/read","params":{"excludeResetCreditDetails":true}}"#
        )
      }
    }
  }
}
func line(_ menu: NSMenu, _ title: String) {
  let item = menu.addItem(withTitle: title, action: nil, keyEquivalent: "")
  item.attributedTitle = NSAttributedString(
    string: title, attributes: [.foregroundColor: NSColor.labelColor])
}
func bar(_ menu: NSMenu, _ value: Double, _ threshold: Int) {
  let item = NSMenuItem()
  let view = NSView(frame: NSRect(x: 0, y: 0, width: 310, height: 12))
  let track = NSView(frame: NSRect(x: 16, y: 4, width: 278, height: 5))
  track.wantsLayer = true
  track.layer?.cornerRadius = 2.5
  track.layer?.backgroundColor = NSColor.secondaryLabelColor.withAlphaComponent(0.2).cgColor
  let fill = NSView(frame: NSRect(x: 0, y: 0, width: 278 * value / 100, height: 5))
  fill.wantsLayer = true
  fill.layer?.cornerRadius = 2.5
  fill.layer?.backgroundColor =
    (value <= Double(threshold) ? NSColor.systemRed : value <= 30 ? .systemOrange : .systemGreen)
    .cgColor
  track.addSubview(fill)
  view.addSubview(track)
  item.view = view
  menu.addItem(item)
}
class Meter: NSObject, NSMenuDelegate, UNUserNotificationCenterDelegate {
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let menu = NSMenu()
  var latest: Snapshot?
  var history = History()
  var failure: Failure?
  var busy = false, pending = false, testing = false
  var timer: Timer?
  var due = 0.0
  var failures = 0
  var status = ""
  var threshold: Int { defaults.integer(forKey: "threshold") }
  var interval: Double {
    let fixed = defaults.integer(forKey: "interval")
    if fixed > 0 { return Double(fixed * 60) }
    return [CGEventType.keyDown, .mouseMoved, .leftMouseDown, .scrollWheel].map {
      CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
    }.min()! > 600 ? 900 : 300
  }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) { completionHandler([.banner, .sound]) }
  var ticker: Timer?
  func menuWillOpen(_ menu: NSMenu) {
    ticker?.invalidate()
    let clock = Timer(fire: Date().addingTimeInterval(60), interval: 60, repeats: true) {
      [weak self] _ in self?.draw()
    }
    ticker = clock
    RunLoop.main.add(clock, forMode: .common)
  }
  func menuDidClose(_ menu: NSMenu) {
    ticker?.invalidate()
    ticker = nil
  }
  func start() {
    if !testing && Bundle.main.bundleIdentifier != nil {
      UNUserNotificationCenter.current().delegate = self
    }
    if !testing, let d = defaults.data(forKey: "history"),
      let h = try? JSONDecoder().decode(History.self, from: d)
    {
      history = h
    }
    menu.delegate = self
    item.menu = menu
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(wake), name: NSWorkspace.didWakeNotification, object: nil)
    refresh()
  }
  @objc func wake() { if busy { pending = true } else { refresh() } }
  func menuNeedsUpdate(_ menu: NSMenu) { draw() }
  func action(
    _ m: NSMenu, _ title: String, _ sel: Selector, _ key: String = "", _ tag: Int = 0,
    _ checked: Bool = false
  ) -> NSMenuItem {
    let a = m.addItem(withTitle: title, action: sel, keyEquivalent: key)
    a.target = self
    a.tag = tag
    a.state = checked ? .on : .off
    return a
  }
  func settings() {
    let sub = NSMenu()
    menu.addItem(withTitle: tr("设置", "Settings"), action: nil, keyEquivalent: "").submenu = sub
    for (key, title, choices) in [
      ("language", "语言 / Language", [tr("跟随系统", "System"), "简体中文", "English"]),
      ("zone", tr("时区", "Time zone"), [tr("跟随系统", "System"), tr("北京时间", "Beijing"), "UTC"]),
    ] {
      let options = NSMenu()
      sub.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = options
      for (i, label) in choices.enumerated() {
        let a = action(
          options, label, #selector(selectDisplay(_:)), "", i, defaults.integer(forKey: key) == i)
        a.representedObject = key
      }
    }
    sub.addItem(.separator())
    line(sub, tr("刷新频率", "Refresh interval"))
    for i in [0, 1, 5, 10, 15] {
      _ = action(
        sub,
        i == 0
          ? tr("自动 · 活跃 5 分钟 / 空闲 15 分钟", "Auto · 5 min active / 15 min idle")
          : tr("每 \(i) 分钟", "\(i) min"), #selector(changeInterval(_:)), "", i,
        i == defaults.integer(forKey: "interval"))
    }
    sub.addItem(.separator())
    line(sub, tr("低额度提醒阈值", "Low quota threshold"))
    for v in [5, 10, 15, 20, 30] {
      _ = action(
        sub, tr("剩余 ≤ \(v)%", "Remaining ≤ \(v)%"), #selector(changeThreshold(_:)), "", v,
        v == threshold)
    }
    _ = action(
      sub, tr("系统通知", "Notifications"), #selector(toggleAlerts), "", 0,
      defaults.bool(forKey: "alerts"))
    _ = action(
      sub, tr("登录时启动", "Launch at login"), #selector(toggleLogin), "", 0,
      SMAppService.mainApp.status == .enabled)
    if SMAppService.mainApp.status == .requiresApproval {
      _ = action(sub, tr("打开登录项设置", "Open Login Items"), #selector(loginSettings))
    }
  }
  @objc func selectDisplay(_ sender: NSMenuItem) {
    guard let key = sender.representedObject as? String else { return }
    defaults.set(sender.tag, forKey: key)
    status = ""
    draw()
  }
  @objc func loginSettings() { SMAppService.openSystemSettingsLoginItems() }
  @objc func toggleLogin() {
    do {
      let s = SMAppService.mainApp
      if s.status == .enabled { try s.unregister() } else { try s.register() }
      status =
        s.status == .requiresApproval
        ? tr("请在系统设置中批准登录项", "Approve login launch in System Settings") : ""
    } catch { status = tr("登录项设置失败，请检查系统设置", "Check Login Items in System Settings") }
    draw()
  }
  @objc func changeInterval(_ a: NSMenuItem) {
    defaults.set(a.tag, forKey: "interval")
    refresh()
  }
  @objc func changeThreshold(_ a: NSMenuItem) {
    defaults.set(a.tag, forKey: "threshold")
    draw()
  }
  @objc func toggleAlerts() {
    if defaults.bool(forKey: "alerts") {
      defaults.set(false, forKey: "alerts")
      status = ""
      draw()
      return
    }
    UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
      DispatchQueue.main.async {
        defaults.set(ok, forKey: "alerts")
        self.status =
          ok
          ? tr("已开启低额度通知", "Low quota alerts enabled")
          : tr("请在系统设置中允许通知", "Allow notifications in System Settings")
        self.draw()
      }
    }
  }
  func notify(_ s: Snapshot) {
    guard !testing, !s.restricted, defaults.bool(forKey: "alerts") else { return }
    for w in s.values {
      guard let r = w.reset, let v = w.remaining(now()), v <= Double(threshold) else { continue }
      let key = "\(w.minutes)-\(r)"
      if history.sent.contains(key) { continue }
      let c = UNMutableNotificationContent()
      c.title = tr("PlusMeter · Codex 额度偏低", "PlusMeter · Low Codex quota")
      c.body =
        w.name + String(format: tr(" 剩余 %.0f%%，", " %.0f%% left, "), v) + stamp(r)
        + tr(" 重置", " reset")
      c.sound = .default
      history.sent = Array((history.sent + [key]).suffix(8))
      UNUserNotificationCenter.current().add(
        UNNotificationRequest(identifier: key, content: c, trigger: nil)
      ) { error in
        if error != nil {
          DispatchQueue.main.async {
            self.status = tr("通知发送失败，请检查权限", "Notification failed. Check permissions.")
            self.history.sent.removeAll { $0 == key }
            self.save()
          }
        }
      }
    }
  }
  func save() {
    guard !testing else { return }
    if history.scope != nil {
      defaults.set(try? JSONEncoder().encode(history), forKey: "history")
    } else {
      defaults.removeObject(forKey: "history")
    }
  }
  func draw() {
    let t = now()
    var title = latest?.title(t) ?? tr("额度 —", "Quota —")
    if failure != nil {
      title = tr("⚠ 旧数据 · ", "⚠ Stale · ") + title
      if latest == nil { title = tr("额度 —", "Quota —") }
    }
    item.button?.title = title + (busy ? " ↻" : "")
    menu.removeAllItems()
    line(menu, tr("PlusMeter   ·   Codex 用量", "PlusMeter   ·   Codex usage"))
    if let failure {
      line(menu, "⚠ " + failure.message)
      if latest != nil { line(menu, tr("上次成功结果，仅供参考", "Last successful reading")) }
    }
    if let s = latest {
      if s.restricted { line(menu, tr("⚠ 常规用量受限，暂停预测", "⚠ Usage restricted. Forecasts paused.")) }
      for w in s.values {
        menu.addItem(.separator())
        let v = w.remaining(t)
        line(
          menu,
          (w.minutes == 300 ? tr("5 小时", "5 hours") : tr("每周", "Weekly"))
            + tr("     剩余 ", "     Remaining ")
            + (v.map {
              String(format: "%.0f%%", $0)
                + ($0 <= Double(threshold) ? tr("   ⚠ 额度偏低", "   ⚠ Low") : "")
            }
              ?? "—"))
        if let v { bar(menu, v, threshold) }
        if let end = w.reset {
          line(
            menu,
            end > t
              ? stamp(end) + tr(" 重置  ·  还剩 ", " reset  ·  in ") + duration(end - t)
              : tr("已到重置点，等待新数据", "Reset reached. Waiting for data."))
        } else {
          line(menu, tr("重置时间未知", "Reset unknown"))
        }
        if !s.restricted && failure == nil && v != nil {
          line(menu, w.forecast(history.samples, t))
        }
      }
      menu.addItem(.separator())
      line(menu, tr("更新于 ", "Updated ") + stamp(s.time) + " · " + displayZone.identifier)
    }
    if !status.isEmpty { line(menu, status) }
    if busy {
      line(menu, tr("正在读取额度…", "Checking quota…"))
    } else {
      line(
        menu,
        (due - t < 60 ? String(max(0, Int(ceil(due - t)))) + tr(" 秒", "s") : duration(due - t))
          + (failure == nil ? tr("后刷新", " until refresh") : tr("后重试", " until retry")))
    }
    menu.addItem(.separator())
    let refreshItem = action(menu, tr("立即刷新", "Refresh now"), #selector(refresh), "r")
    refreshItem.isEnabled = !busy
    settings()
    menu.addItem(
      withTitle: tr("退出 PlusMeter", "Quit PlusMeter"),
      action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
  }
  func schedule(_ seconds: Double) {
    timer?.invalidate()
    due = now() + seconds
    timer = Timer(fire: Date().addingTimeInterval(max(0.1, seconds)), interval: 0, repeats: false) {
      _ in self.refresh()
    }
    RunLoop.main.add(timer!, forMode: .common)
  }
  @objc func refresh() {
    guard !busy else { return }
    timer?.invalidate()
    busy = true
    draw()
    DispatchQueue.global().async {
      let result = Result { try query() }
      DispatchQueue.main.async { self.finish(result) }
    }
  }
  func finish(_ result: Result<Snapshot, Error>) {
    busy = false
    var delay = interval
    switch result {
    case .success(let s):
      latest = s
      failure = nil
      failures = 0
      history.record(s)
      notify(s)
      save()
      for w in s.values {
        if let end = w.reset { delay = min(delay, end > now() ? end - now() : 60) }
      }
    case .failure(let error):
      failure = error as? Failure ?? .service
      failures += 1
      if failure == .login {
        latest = nil
        history = History()
        save()
      }
      delay = min(delay, [15.0, 60, 180, 300][min(failures - 1, 3)])
      if let s = latest {
        for w in s.values { if let end = w.reset, end > now() { delay = min(delay, end - now()) } }
      }
    }
    schedule(pending ? 1 : delay)
    pending = false
    draw()
  }
}
func fixture(_ used: Any, _ t: Double, _ end: Double, _ restricted: Bool = false) -> Snapshot {
  Snapshot(
    [
      "ordinaryUsageAllowed": !restricted,
      "rateLimitsByLimitId": [
        "codex": [
          "secondary": ["windowDurationMins": 300, "usedPercent": used, "resetsAt": end],
          "primary": ["windowDurationMins": 10080, "usedPercent": 12, "resetsAt": end + 86400],
        ]
      ],
    ], t)
}
signal(SIGPIPE, SIG_IGN)
defaults.register(defaults: ["threshold": 15, "interval": 0])
let args = CommandLine.arguments
if args.contains("--test") {
  let t = now()
  if defaults.integer(forKey: "zone") == 1 { precondition(stamp(0) == "01/01 08:00") }
  if defaults.integer(forKey: "zone") == 2 { precondition(stamp(0) == "01/01 00:00") }
  let end = t + 9000
  for bad: Any in [-1, 101, true, "10", NSNull()] {
    precondition(fixture(bad, t, end).title(t) == tr("5h — · 周 88%", "5h — · Week 88%"))
  }
  precondition(fixture(89, t, end).title(t) == tr("5h 11% · 周 88%", "5h 11% · Week 88%"))
  precondition(fixture(89, t, end).title(end).contains("5h —"))
  precondition(fixture(10, t, end, true).title(t).contains(tr("受限", "restricted")))
  precondition(
    Snapshot(
      [
        "rateLimits": [
          "limitId": "other", "primary": ["usedPercent": 2, "windowDurationMins": 300],
        ]
      ], t
    ).title(t) == tr("5h — · 周 —", "5h — · Week —"))
  var h = History()
  h.record(fixture(10, t - 600, end))
  let s = fixture(30, t, end)
  h.record(s)
  precondition(s.values[0].forecast(h.samples, t).contains(tr("可能提前", "May run out")))
  precondition(s.values[1].forecast(h.samples, t).contains(tr("积累", "Collecting")))
  h.record(fixture(1, t + 120, end))
  precondition(h.samples.filter { $0.minutes == 300 }.count == 1)
  let slow = fixture(2, t + 720, end)
  h.record(slow)
  precondition(slow.values[0].forecast(h.samples, t + 720).contains(tr("预计够用", "On track")))
  precondition(
    classify(["error": "401 unauthorized"]) == .login && classify(["error": "dns"]) == .network)
  precondition(duration(88200) == tr("1 天 30 分", "1d 30m"))
  if let i = args.firstIndex(of: "--fake"), args.count > i + 1 {
    do {
      _ = try query(path: args[i + 1], limit: 0.3)
      exit(1)
    } catch Failure.timeout { print("timeout OK") } catch {
      print(error)
      exit(1)
    }
  }
  print("tests OK")
  exit(0)
}
if args.contains("--check") {
  do {
    let s = try query()
    print(s.title(now()), displayZone.identifier)
    for w in s.values { print(w.name, w.reset.map(stamp) ?? "—") }
    exit(0)
  } catch {
    print(error)
    exit(1)
  }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let meter = Meter()
if args.contains("--ui-test") {
  meter.testing = true
  let t = now()
  meter.finish(.success(fixture(10, t, t + 9000, true)))
  precondition(!meter.menu.items.contains { $0.title.contains(tr("积累", "Collecting")) })
  meter.finish(.success(fixture(89, t, t + 9000)))
  precondition(meter.menu.items.filter { $0.view != nil }.count == 2)
  meter.finish(.failure(Failure.network))
  precondition(meter.item.button!.title.contains(tr("旧数据", "Stale")) && meter.due - t < 17)
  meter.finish(.failure(Failure.login))
  precondition(meter.latest == nil)
  func waitRead() {
    let end = Date().addingTimeInterval(25)
    while meter.busy && Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.05)) }
    guard !meter.busy, meter.failure == nil, let s = meter.latest else {
      print("failed", String(describing: meter.failure))
      exit(1)
    }
    print(s.title(now()), "next", Int(meter.due - now()))
  }
  meter.start()
  waitRead()
  meter.schedule(0.1)
  RunLoop.current.run(until: Date().addingTimeInterval(0.2))
  precondition(meter.busy)
  waitRead()
  NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
  precondition(meter.busy)
  waitRead()
  meter.menu.performActionForItem(at: meter.menu.indexOfItem(withTitle: tr("立即刷新", "Refresh now")))
  precondition(meter.busy)
  waitRead()
  print("UI OK")
  exit(0)
}
meter.start()
app.run()
