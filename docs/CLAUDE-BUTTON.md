# Claude button (Android fork change)

This fork modifies rustudio (GPL-3.0) by adding a **Claude** button to the
AI tab on Android. Nothing changes on desktop or web.

## What it does

Tapping **Claude** in the AI tab header:

1. Builds a prompt with the script you last edited (or the script you have
   selected): its path, type and full Luau source.
2. Copies that prompt to the clipboard.
3. Opens `https://claude.ai/new?q=…`, which Android hands to the Claude app if
   it's installed, or to the browser if not. The prompt is prefilled where
   Claude supports it; if it isn't, paste from the clipboard.

Claude runs on your own Claude plan. No API key and no Roblox sign-in are
needed. Very long scripts are cut off in the link (Claude limits prefilled
text to about 14,000 characters), but the clipboard always has the full text.

## Files changed

- `src/assistant/open_claude.rs` (new): prompt, link and clipboard logic, with unit tests.
- `src/assistant/mod.rs`: registers the module.
- `src/assistant/ui.rs`: draws the button in the AI tab header on Android only.

## Building

Build the APK as usual with `tools/android/build-apk.sh` (needs the Android
SDK and NDK). Output: `target/android/rustudio-<version>-arm64-v8a.apk`.
