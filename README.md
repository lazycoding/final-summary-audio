# Final Summary Audio

Final Summary Audio is a local Codex plugin that speaks final task summaries through Windows text-to-speech.

The plugin installs a `Stop` lifecycle hook. When a Codex turn ends, the hook reads the latest assistant message, extracts a concise speech-friendly version, and plays it through the local Windows audio device.

## Requirements

- Windows
- Codex CLI or Codex app with plugin support
- Git
- Windows PowerShell 5.1 or later
- A working local audio output device

Codex feature flags `hooks` and `plugin_hooks` must be enabled. They are enabled by default in current Codex versions.

## Install From GitHub

Clone the repository into your personal plugin source directory:

```powershell
New-Item -ItemType Directory -Force "$HOME\plugins" | Out-Null
git clone git@github.com:lazycoding/final-summary-audio.git "$HOME\plugins\final-summary-audio"
```

Create or update your personal Codex marketplace file at `$HOME\.agents\plugins\marketplace.json`:

```json
{
  "name": "personal",
  "interface": {
    "displayName": "Personal"
  },
  "plugins": [
    {
      "name": "final-summary-audio",
      "source": {
        "source": "local",
        "path": "./plugins/final-summary-audio"
      },
      "policy": {
        "installation": "AVAILABLE",
        "authentication": "ON_INSTALL"
      },
      "category": "Productivity"
    }
  ]
}
```

Install the plugin from the personal marketplace:

```powershell
codex plugin add final-summary-audio@personal
```

Confirm it is installed and enabled:

```powershell
codex plugin list
```

You should see:

```text
final-summary-audio@personal  installed, enabled
```

## Trust The Hook

Codex requires non-managed command hooks to be reviewed before they run.

In a new Codex thread, open:

```text
/hooks
```

Review and trust the `final-summary-audio` `Stop` hook. After the hook is trusted, it can run at the end of matching turns.

If the plugin does not appear in an existing Codex thread, start a new thread or restart Codex so plugin and hook discovery refreshes.

## Behavior

By default, the hook only speaks completion-style messages. It looks for final-summary words such as:

- completed
- verified
- installed
- updated
- fixed
- summary
- failed
- blocked
- Chinese equivalents such as completed, verified, installed, updated, and summary wording

This avoids speaking every short intermediate Codex update.

## Configuration

Set environment variables before starting Codex to adjust behavior:

```powershell
$env:CODEX_SUMMARY_AUDIO = "1"
$env:CODEX_SUMMARY_AUDIO_MODE = "completion"
$env:CODEX_SUMMARY_AUDIO_MAX_CHARS = "260"
$env:CODEX_SUMMARY_AUDIO_RATE = "0"
$env:CODEX_SUMMARY_AUDIO_VOLUME = "100"
```

Available settings:

| Variable | Default | Description |
| --- | --- | --- |
| `CODEX_SUMMARY_AUDIO` | enabled | Set to `0` to disable playback. |
| `CODEX_SUMMARY_AUDIO_MODE` | `completion` | Use `completion`, `always`, or `marker`. |
| `CODEX_SUMMARY_AUDIO_MAX_CHARS` | `260` | Maximum number of characters spoken. |
| `CODEX_SUMMARY_AUDIO_RATE` | `0` | Windows TTS rate from `-10` to `10`. |
| `CODEX_SUMMARY_AUDIO_VOLUME` | `100` | Windows TTS volume from `0` to `100`. |

Mode details:

- `completion`: Speak only completion-style summaries.
- `always`: Speak every final assistant message at turn stop.
- `marker`: Speak only messages containing `<!-- codex-summary-audio -->`.

## Test The Script

Run a no-audio smoke test:

```powershell
'{"last_assistant_message":"已完成安装，验证通过。"}' |
  powershell.exe -NoProfile -ExecutionPolicy Bypass `
    -File "$HOME\plugins\final-summary-audio\scripts\speak-stop-summary.ps1" `
    -NoSpeak
```

Expected output:

```text
{}
```

Run an audio test:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File "$HOME\plugins\final-summary-audio\scripts\speak-stop-summary.ps1" `
  -Text "Codex audio summary plugin verification completed." `
  -MaxChars 80
```

Expected output:

```text
{}
```

You should also hear the spoken test sentence.

## Update

Pull the latest source:

```powershell
git -C "$HOME\plugins\final-summary-audio" pull
```

Reinstall the plugin so Codex refreshes its installed cache:

```powershell
codex plugin add final-summary-audio@personal
```

Start a new Codex thread or restart Codex if the previous thread does not pick up updated hooks or skills.

## Files

```text
.codex-plugin/plugin.json
hooks/hooks.json
scripts/speak-stop-summary.ps1
skills/final-summary-audio/SKILL.md
```

## Notes

- The hook exits with status `0` and writes `{}` to stdout so it satisfies Codex hook output rules.
- The script is ASCII-only for compatibility with Windows PowerShell 5.1 script decoding.
- The plugin uses local Windows TTS only. It does not call a cloud speech API.
