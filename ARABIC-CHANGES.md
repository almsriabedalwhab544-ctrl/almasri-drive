# ALMASRI DRIVE - independent Stardive fork (build 8)

Based on upstream Stardive v0.1.0-beta.2 (Apache-2.0). No third-party credentials and no device data are included.
- Speech-language choice populated from Apple-supported Arabic and English locales; prefers ar-JO, then ar-SA, then another supported Arabic locale. Arabic speech recognition is not guaranteed for every dialect. Core UI is Arabic, with a burgundy/ivory light palette.
- Apple Speech uses the selected locale; Soniox uses the selected language hint; OpenRouter transcription remains automatic.
- English commands remain unchanged. Exact Arabic stop/home/scroll phrases are local commands, not partial matches of longer requests.
- The original XCUITest runner and safety countdown logic are unchanged.
- GitHub Actions uses the official xcode-27 image, builds unsigned IPA and retains the Live Activity extension. A real-device installation, permissions, pairing and audio test are still required. Signing is performed on the user's device/computer, not in CI.
- Review the upstream privacy documentation. Do not leave sessions unattended, expose the runner on the network, or enter passwords/payment information while control is active.

## Build 9
Independent Cloudflare Workers AI option (Gemma 4 26B), manually entered account ID and Keychain-scoped API token; no fallback through other providers. Sequential completed utterances, bounded queue cleared on failure/stop, no speculative model calls during partial speech. Exact keyboard focus and numeric typing optimization on unambiguous screen state; send remains on normal guarded action path. No changes to pairing or existing confirmation defaults. Device and live provider validation still required.

## Build 10
Added selectable direct Cloudflare Whisper Large v3 Turbo speech recognition. The existing Cloudflare Account ID and Keychain token are reused, with Arabic or English language hints, one WAV per completed speech clip, no redirect and no fallback to Apple or OpenRouter when explicitly selected. Unit tests use fake API responses; live device testing is still required.
