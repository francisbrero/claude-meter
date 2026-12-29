<div align="center">

# AI Meter for macOS

Track **Claude Code** and **OpenAI Codex** usage limits in your Mac’s menu bar.<br>
See when your five-hour and weekly limits reset. Get alerts at **80%** and **90%**.

**[Download](https://github.com/francisbrero/claude-meter/releases/latest/download/AIMeter.zip)** · [Setup](#get-started) · [Build from source](SETUP.md)

macOS 13 Ventura or later · Runs natively on Apple silicon and Intel Macs

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="screenshot-dark.png">
  <img alt="AI Meter in Auto mode. The menu bar shows Claude at 92% and Codex at 78%. The panel identifies their five-hour and weekly limits and reset times." src="screenshot.png" width="380" />
</picture>

*Auto mode with sample data*

</div>

## Get started

If you’re already signed in to Claude Code or Codex, skip to step 2.

1. Connect one or both accounts in Terminal. API keys alone don’t provide subscription usage.
   - [Install Claude Code](https://code.claude.com/docs/en/quickstart), then run `claude auth login` and sign in with Claude.
   - [Install Codex CLI](https://developers.openai.com/codex/cli/), then run `codex login` and choose **Sign in with ChatGPT**.
2. Unzip [AIMeter.zip](https://github.com/francisbrero/claude-meter/releases/latest/download/AIMeter.zip), drag **AI Meter.app** into **Applications**, and open it.
3. Look for the provider icons at the top of your screen. Click them to open AI Meter. There’s no Dock icon. Allow notifications if you want alerts.

On **first launch**, macOS may warn that it can’t verify the developer. AI Meter uses an ad hoc signature and hasn’t been notarized by Apple. Review [Apple’s guidance](https://support.apple.com/en-us/102445) and use **System Settings → Privacy & Security → Open Anyway** only if you trust the download.

To update, quit AI Meter from the menu bar, replace the copy in **Applications**, and reopen it. Your display choice is preserved.

## Read your usage

The menu bar shows **percentage used**. At 92%, you have 8% left. The numbers turn orange at 70% and red at 90%.

Choose **Auto** to see each provider’s highest percentage. In the example above, that’s Claude’s five-hour limit and Codex’s weekly limit. Hover over AI Meter to see which limits it picked. To pin one window, choose **Weekly** or **5 hours**.

Open the panel to see all limits your plan reports, including Claude model quotas, monthly spending and Codex code review. Uncapped spending appears in dollars. Hover over a countdown for the exact reset time.

AI Meter refreshes every **two minutes** by default. Click **↻** or press **⌘R** with the panel open to refresh immediately. Enable **Launch at Login** in the gear menu to start it automatically.

### Notifications

**Alerts work independently** for each limit. You still get a five-hour warning when weekly usage is already at 95%. Crossing both thresholds in one refresh triggers a single alert for that limit.

**Reset notifications** tell you when a limit that reached 100% becomes available again. AI Meter waits for a successful refresh. To keep only threshold warnings, turn off **Notify When a Full Limit Resets** in the gear menu.

## Privacy

AI Meter [reads CLI credentials](ClaudeMeter/ClaudeMeter/Services/KeychainService.swift) from macOS Keychain or, for file-based Codex logins, `~/.codex/auth.json`. It [sends each token only to its provider](ClaudeMeter/ClaudeMeter/Services/UsageProvider.swift) to request usage. It collects no analytics and doesn’t read prompts or project files.

The [usage cache](ClaudeMeter/ClaudeMeter/Services/UsageManager.swift) in `~/Library/Application Support/AIMeter/Cache/` excludes credentials. On launch, AI Meter can restore readings less than an hour old.

## Troubleshooting

| Problem | What to try |
| --- | --- |
| Missing provider or expired sign-in | [Sign in again](#get-started), then click **↻**. |
| Stale reading | Check the update time. AI Meter keeps the last reading and retries after network errors and rate limits. |
| No alerts | Allow notifications in **System Settings → Notifications → AI Meter**. |
| No Auto option | [Update to the latest release](https://github.com/francisbrero/claude-meter/releases/latest). Auto requires v2.3.0 or later. |

AI Meter is an independent, open-source Swift app. It relies on undocumented provider endpoints that can change. If something breaks, [report an issue](https://github.com/francisbrero/claude-meter/issues) with your macOS version, AI Meter release and affected provider. Never share credentials.

[Release notes](https://github.com/francisbrero/claude-meter/releases/latest) · [Contributing](CONTRIBUTING.md) · [MIT license](LICENSE) · [@francisbrero](https://github.com/francisbrero)
