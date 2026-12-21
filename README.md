# PlusMeter 1.5 · macOS 菜单栏

[English](README.en.md) · [MIT](LICENSE) · [GitHub](https://github.com/Whisper634/PlusMeter) · [Gitee](https://gitee.com/Whisper634/plus-meter)

直接在菜单栏查看 Codex 五小时和每周额度还剩多少，以及按近期速度能否撑到重置。

<img src="docs/zh.png" width="333" alt="PlusMeter 中文菜单，示例数据">

*截图采用模拟数据。*

## 安装

1. 在 [v1.5.0 发布页](https://github.com/Whisper634/PlusMeter/releases/tag/v1.5.0) 下载 PlusMeter-macOS.zip 和 SHA256SUMS，在下载目录运行 `shasum -a 256 -c SHA256SUMS` 核对文件。
2. 解压，退出旧版，把 PlusMeter.app 拖到应用程序文件夹。请先安装 ChatGPT 桌面端并登录 Codex。
3. 如 macOS 阻止打开，请按下方步骤从源码构建，保留系统安全设置。


本机 Apple Silicon 构建，macOS 13 以上，本地临时签名，未经公证。打开 /Applications/PlusMeter.app，点击菜单栏百分比查看详情。使用 ChatGPT.app 内置 Codex CLI 默认登录，通过 app-server 的 account/rateLimits/read 查询 Codex 额度，不代表 ChatGPT 网页模型消息上限。不会启动模型对话、购买额度或读取浏览器 Cookie。

## 使用

- 语言和时区默认跟随系统。设置中可切换简体中文、英文以及北京时间或 UTC。其他系统语言回退到英文。

- 菜单显示 5 小时和每周剩余量、进度条、重置时间和倒计时。菜单展开时每分钟本地更新，打开时重新计算。⌘R 立即刷新，⌘Q 退出。
- 自动刷新按上次查询结束时的活动判断。键鼠空闲超过 10 分钟时每 15 分钟，否则每 5 分钟。设置可固定为 1、5、10、15 分钟。唤醒和到达重置点时额外刷新。
- 默认低额度阈值 15%，可选 5%、10%、15%、20%、30%。系统通知和登录时启动默认关闭。手动开启后可能需要在系统设置中授权。通知仅在成功查询时触发，同一窗口同一重置点最多一次。
- 仅采用 300 和 10080 分钟窗口。未知、过期或异常数值显示 —。查询响应超时为 20 秒，失败后按 15、60、180、300 秒退避重试，最长不超过当前刷新间隔。临时失败标明旧数据，识别到登录失效时清空。受限时暂停预测。
- 5 小时窗口使用近 1 小时样本，至少跨 5 分钟。周窗口使用近 24 小时样本，至少跨 30 分钟。按两端已用百分比之差计算每小时消耗的额度百分点，假定速度延续。样本不足或未观察到消耗时不推算耗尽时间。剩余额度回升或重置点改变会重新采样。
- 本机 UserDefaults 保存设置、采样时间、窗口、用量、重置时间、通知去重记录和用于区分账号的 SHA-256 摘要。每次采样淘汰超过 24 小时的数据。没有账号标识时仅在内存采样。不会保存原始账号标识、令牌或对话。本地摘要仍可关联同一账号。
- 依赖 /Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex。内置 CLI 路径变更可能需要更新。错误归类按接口信息判断。

## 本地构建与验证

在项目目录执行，构建时请勿覆盖正在运行的应用。

```sh
sh build.sh
.build/PlusMeter.app/Contents/MacOS/PlusMeter --check
open .build/PlusMeter.app
```

需要 Xcode Command Line Tools。构建脚本运行离线测试，产物在 .build 下。--check 读取一次真实额度。--ui-test 使用四次真实查询测试菜单和刷新，不保存采样或发送通知。


## 维护

GitHub Actions 在 main 推送和拉取请求时执行 macOS 构建与离线测试。推送 v 开头的版本标签会触发 Release 发布。维护者在本地配置 origin 和 gitee 后，可用 `sh sync.sh` 推送 main 和带注释的版本标签并核对两端提交。网页端的提交须先拉取至本地再同步。
