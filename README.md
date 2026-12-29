<div align="center">

# AI Meter for macOS

Track **Claude Code** and **OpenAI Codex** usage limits in your Mac’s menu bar.<br>
See recent usage increases, check when your limits reset, and choose when to get alerts.

**[Download](https://github.com/francisbrero/claude-meter/releases/latest/download/AIMeter.zip)** · [Setup](#get-started) · [Screenshots](#read-your-usage)

macOS 13 Ventura or later · Runs natively on Apple silicon and Intel Macs

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="screenshot-dark.png">
  <img alt="AI Meter in Auto mode. Claude’s five-hour usage rose 18 percentage points to 92% in 30 minutes. Codex weekly usage rose 3 points to 78% in 12 minutes." src="screenshot.png" width="380" />
</picture>

*Auto mode with sample data*

</div>

## Get started

If you’re already signed in to Claude Code or Codex, skip to step 2.

1. Connect one or both accounts in Terminal. API keys alone don’t provide subscription usage.
   - [Install Claude Code](https://code.claude.com/docs/en/quickstart), then run `claude auth login` and sign in with Claude.
   - [Install Codex CLI](https://developers.openai.com/codex/cli/), then run `codex login` and choose **Sign in with ChatGPT**.
2. Unzip [AIMeter.zip](https://github.com/francisbrero/claude-meter/releases/latest/download/AIMeter.zip), drag **AI Meter.app** into **Applications**, and open it.
3. Click the provider icons in the menu bar at the top of your screen. If you see [Connect an account](docs/screenshots/connect.png), sign in and click **↻**. Allow notifications if you want alerts.

On **first launch**, macOS may warn that it can’t verify the developer. AI Meter uses an ad hoc signature and hasn’t been notarized by Apple. Review [Apple’s guidance](https://support.apple.com/en-us/102445) and use **System Settings → Privacy & Security → Open Anyway** only if you trust the download. You can also [build from source with Xcode](SETUP.md).

To update, quit AI Meter from the menu bar, replace the copy in **Applications**, and reopen it. Your preferences are preserved.

## Read your usage

The menu bar shows **percentage used**. At 92%, you have 8% left. Numbers turn orange at 70% and red at 90%.

Choose a display mode at the bottom of the panel. The examples below use the same readings. Click any mode to open its full screenshot.

| [5 hours](docs/screenshots/5-hours.png) | [Weekly](docs/screenshots/weekly.png) | [Auto](screenshot.png) |
| :---: | :---: | :---: |
| [<img src="docs/screenshots/bar-5-hours.png" alt="Five hours. Claude 92%, Codex 12%." width="144">](docs/screenshots/5-hours.png) | [<img src="docs/screenshots/bar-weekly.png" alt="Weekly. Claude 34%, Codex 78%." width="144">](docs/screenshots/weekly.png) | [<img src="docs/screenshots/bar-auto.png" alt="Auto. Claude 92%, Codex 78%." width="144">](screenshot.png) |

**Auto** shows the highest percentage for each provider. Here, Claude has used 34% of its weekly allowance but 92% of its five-hour allowance. Codex is closer to its weekly limit at 78%. Hover over AI Meter to see which limits it picked.

**Recent increases** show how much each capped limit changed over the last 30 minutes. In the screenshot, Claude went from 74% to 92%, a gain of **18 percentage points**. Codex has only 12 minutes of readings, so the panel shows that shorter interval.

AI Meter compares successful readings within the same allowance window. The change appears once usage rises. It disappears after a reset, during a refresh error, or when there’s no comparable reading.

Open the panel to see all reported limits, including Codex code review. Hover over a countdown for the exact reset time. AI Meter refreshes every **two minutes** by default. Click **↻** or press **⌘R** with the panel open to refresh immediately.

<details>
<summary>See Claude model limits and monthly spending</summary>

In this example, Auto shows **Sonnet at 82%**. The account has also spent **$36 of $60** this month. If your plan has no spending cap, [AI Meter shows the dollar amount](docs/screenshots/monthly-spend.png).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/limits-dark.png">
  <img src="docs/screenshots/limits.png" alt="Claude usage with Sonnet at 82%, five hours at 26%, weekly at 45% and monthly spending at 60%." width="380">
</picture>

</details>

### Settings and notifications

Click the **gear** in the upper-right corner of the panel. Changes take effect immediately.

- **Icon Only in Menu Bar** shows a single gauge. Hover to see the readings for your selected display mode.
- **Refresh Interval** lets you check usage every **2**, **5**, or **10 minutes**.
- **Usage Warnings** defaults to **80%** and **90%**. Choose any combination of 50%, 70%, 80%, 90%, 95%, and 100%. Clear all checks to silence usage warnings.
- **Notify When a Full Limit Resets** alerts you when a refresh confirms that an exhausted allowance is available again. This works even when usage warnings are off.
- **Launch at Login** opens AI Meter automatically when you sign in to your Mac.

**Alerts work independently** for each limit. You still get a five-hour warning when weekly usage is already at 95%. Crossing several thresholds in one refresh triggers a single alert for that limit.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/settings-dark.png">
  <img src="docs/screenshots/settings.png" alt="AI Meter settings with icon-only mode, refresh interval, usage warnings, reset notifications, launch at login and quit." width="276">
</picture>

## Privacy

AI Meter [reads CLI credentials](ClaudeMeter/ClaudeMeter/Services/KeychainService.swift) from macOS Keychain or, for file-based Codex logins, `~/.codex/auth.json`. It [sends each token only to its provider](ClaudeMeter/ClaudeMeter/Services/UsageProvider.swift) to request usage. It collects no analytics and doesn’t read prompts or project files.

The [usage cache](ClaudeMeter/ClaudeMeter/Services/UsageManager.swift) in `~/Library/Application Support/AIMeter/Cache/` stores only the latest reading per provider and excludes credentials. On launch, AI Meter can restore readings less than an hour old. A reading up to 30 minutes old can start a new comparison. The [rolling history](ClaudeMeter/ClaudeMeter/Models/ProviderState.swift) stays in memory and clears when you quit.

## Troubleshooting

| Problem | What to try |
| --- | --- |
| No Dock icon | AI Meter runs in the menu bar. Look for the provider percentages or the [gauge icon](docs/screenshots/connect.png). |
| Missing provider or expired sign-in | [Sign in again](#get-started), then click **↻**. |
| Stale reading | Check the update time. AI Meter keeps the last reading and retries after network errors and rate limits. |
| No alerts | Check [your warning choices](#settings-and-notifications) and allow notifications in **System Settings → Notifications → AI Meter**. |
| No Auto option | [Update to the latest release](https://github.com/francisbrero/claude-meter/releases/latest). Auto requires v2.3.0 or later. |

AI Meter is an independent, open-source Swift app. It relies on undocumented provider endpoints that can change. If something breaks, [report an issue](https://github.com/francisbrero/claude-meter/issues) with your macOS version, AI Meter release and affected provider. Never share credentials.

[Release notes](https://github.com/francisbrero/claude-meter/releases/latest) · [Contributing](CONTRIBUTING.md) · [MIT license](LICENSE) · [@francisbrero](https://github.com/francisbrero)
