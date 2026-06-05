---
name: final-summary-audio
description: Use when Codex should play, speak, narrate, or read aloud a final task summary through local audio or text-to-speech.
---

# Final Summary Audio

This plugin installs a `Stop` lifecycle hook that reads Codex's latest assistant message and plays a concise version with local Windows text-to-speech.

## Use

When this skill is active, make the final response suitable for both reading and speech:

1. Put the actual outcome in the first 1-3 sentences.
2. Keep code blocks, long diffs, raw logs, and file lists out of the spoken-critical opening.
3. State verification results plainly.
4. Do not call the TTS script yourself during normal work; the plugin hook runs after the turn stops.

## Local Controls

The hook script supports these environment variables:

- `CODEX_SUMMARY_AUDIO=0` disables playback.
- `CODEX_SUMMARY_AUDIO_MAX_CHARS` overrides the spoken text limit.
- `CODEX_SUMMARY_AUDIO_RATE` sets Windows TTS rate from `-10` to `10`.
- `CODEX_SUMMARY_AUDIO_VOLUME` sets volume from `0` to `100`.

The hook script is `scripts/speak-stop-summary.ps1` in this plugin.
