---
name: plusmeter
description: Check remaining five-hour and weekly Codex quota on macOS, explain reset times, or build and troubleshoot the PlusMeter menu bar app from Swift source.
---

# PlusMeter

Use on a Mac with Xcode Command Line Tools and the ChatGPT desktop app containing the Codex CLI. This checks Codex usage only. It cannot determine ChatGPT web message limits.

From the directory containing this file, run `sh build.sh` to compile the included source, sign locally and run offline tests. For a quota request, run `.build/PlusMeter.app/Contents/MacOS/PlusMeter --check` once. It uses the local Codex login and contacts the quota service. Do not request tokens or copy account files.

Report both remaining percentages and reset times in the time zone printed by the command. Treat a dash as unavailable and give restrictions priority over percentages. If the query fails, report the failure category and check the CLI path listed in README.md. Avoid repeated queries.

For menu bar monitoring, launch `open .build/PlusMeter.app` when requested. Explain that forecasts need at least five minutes of samples for the short window and thirty minutes for the weekly window. The app stores local usage history and an account digest when available. Leave notifications and login items to the user's preference.
