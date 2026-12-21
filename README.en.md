# PlusMeter 1.5 for macOS

[简体中文](README.md) · [MIT](LICENSE) · [GitHub](https://github.com/Whisper634/PlusMeter) · [Gitee](https://gitee.com/Whisper634/plus-meter)

See how much Codex quota remains in the five-hour and weekly windows. The menu shows when each window resets and whether your recent pace could exhaust it sooner. ChatGPT web message limits are outside its scope.

<img src="docs/en.png" width="310" alt="English PlusMeter menu with example data">

*The screenshot uses simulated data.*

## Install

1. Use an Apple Silicon Mac running macOS 13 or later with ChatGPT.app in Applications and an active Codex login.
2. Download PlusMeter-macOS.zip and SHA256SUMS from [v1.5.0](https://github.com/Whisper634/PlusMeter/releases/tag/v1.5.0). Run `shasum -a 256 -c SHA256SUMS` in the download directory. Quit the previous version, unzip the archive and drag PlusMeter.app to Applications.
3. Open the app and click the percentages in your menu bar. The build is ad-hoc signed and has no Apple notarization. If macOS blocks it, build locally without changing security settings.

## Settings and forecasts

Language and time zone follow your system by default. Choose English or Simplified Chinese and switch to Beijing time or UTC in Settings. Press ⌘R to refresh or ⌘Q to quit with the menu open.

Automatic refresh runs every five minutes or every fifteen minutes after ten minutes of inactivity. Fixed intervals are 1, 5, 10 and 15 minutes. Wake and reset events also trigger refreshes. Notifications and launch at login are opt-in. Set the low threshold to 5, 10, 15 (default), 20 or 30 percent.

The short forecast needs five minutes of samples from the last hour. The weekly forecast needs thirty minutes from the last day. Both extrapolate the change between the earliest and latest eligible samples. No change means no depletion estimate. A dash means expired or unavailable data. Temporary failures mark readings stale and trigger retries. Restrictions pause forecasts.

## Local build

Install Xcode Command Line Tools, then run from the project folder.

```sh
sh build.sh
.build/PlusMeter.app/Contents/MacOS/PlusMeter --check
open .build/PlusMeter.app
```

The build includes offline tests. The optional --check command makes one live request. The --ui-test option makes four and skips saving samples and sending notifications.

## Data and troubleshooting

PlusMeter launches `/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex` and calls `account/rateLimits/read` through app-server. Check that path, your Codex login and connectivity if readings fail. It does not read browser cookies, start model conversations or buy quota.

Settings, alert deduplication keys, usage samples and an account digest are stored locally in UserDefaults. Samples older than 24 hours are pruned on sampling. Without an account ID, samples remain in memory. The digest can associate readings with the same account. PlusMeter does not store raw account IDs, tokens or conversations.
