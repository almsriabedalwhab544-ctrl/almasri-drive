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

## Build 14
Nova-3 requests now use only the selected language hint. On HTTP 400 in Arabic mode, at most one same-model automatic-language-detection retry is attempted for the same clip. Results without Arabic letters are rejected, never executed. A successful Arabic auto-detection path is reused for the session. Cloudflare errors now expose bounded provider error fields with credentials redacted, not raw responses. Cloudflare-hosted Nova language support is not guaranteed to match Deepgram's hosted models; live Arabic testing remains required.

## Build 15
Added opt-in Deepgram Nova-3 direct transcription with separate Keychain API key and documented Arabic dialect codes. Only the chosen provider receives the completed WAV clip; direct mode never retries through Cloudflare or OpenRouter. Existing action provider, confidence filter, safety settings and other speech choices remain unchanged. Device/API-key and Arabic live validation required.

## v16 — goal-oriented Arabic control

- Preserve short, in-memory references to the last opened app for explicit follow-up navigation, not previous messages or authorizations.
- Require a fresh model observation after an action when it proposes completion in the same reply.
- Teach natural Jordanian Arabic goal decomposition, normal multi-step interface flows and verification. Add documented long-press, double-tap and a portrait Control Center gesture. Screen/trust and risk checks remain intact.
- Reject certain caption hallucinations and weak Nova word confidence; discard sustained noisy recordings until a quiet interval and resume listening.
- Expand the bounded per-task budget to 40 actions and 18 model calls. Keep Deepgram selection and the existing user settings.
- Mock tests do not prove a particular app or iPhone will expose every control; verify on-device after installation.
- Owner-specific numeric chat command: "اكتب رقم N" writes and sends once only in a clearly identified chat composer; regular input remains typing only. Completion verification guards against a second committing action.
- Follow-up references now include scroll commands such as "نزّل شوي" and "كمّل", and the prompt explicitly requires entering the actual WhatsApp conversation for "افتح محادثة فلان على واتساب", not merely opening the app.
- Freshness re-checking covers Control Center; a stale attempt is skipped without blocking a fresh retry on the new screen. Targeted hold and double-tap rejections carry distinct messages.
- Mock unit tests cover the full loop flows (WhatsApp search to conversation, numeric chat send once, stale Control Center, scroll follow-up). The fake model's cancellation counter no longer mislabels replies whose events were all delivered, removing a test race. Tests were run on Linux Swift 6.0.3; building the App target and live device checks still require Xcode/a real iPhone.
