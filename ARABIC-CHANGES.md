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

## v17 - smart content authoring

- Distinguish literal dictation ("اكتب: ...", quoted text, "بالحرف"/"verbatim", numeric typing) from authoring requests ("اكتبلي حل...", "صغلي رد احترافي", "اكتبلي منشور عن...", "write/draft/compose ..."). `WritingIntent` classifies the instruction in `StardiveProtocol`; the prompt adds explicit dictation/authoring and writing-mode guidance.
- Authoring uses the visible app, screen and conversation as context, matches the requested language/dialect/register (Jordanian Arabic by default when asked that way), avoids inventing facts, and writes the composed text into the intended field. Opening an editor is not completion until the text is visible on the next screen.
- Deterministic send gate (`ContentWriting` in `AgentLoop`): authored text cannot be sent/posted/entered unless the same instruction explicitly asks to send it (e.g. "وأرسله", "وانشره", "send it"); when asked, at most one send-like action is allowed per task and completion verification cannot send again. Composer buttons such as "Compose post"/"New post" and text fields stay allowed; "لا ترسل"/"بدون إرسال"/"don't send" overrides forbid sending.
- Tests: `WritingIntentTests` (2), `GeneralPromptTests` (3), `ContentWritingTests` (9 scenarios: solution in Notes, post in X editor without posting, professional reply from visible chat without sending, send/enter refusal without permission, explicit send once + verification, second-send block across batches, literal dictation, send gate names). Existing suites unchanged: StardiveProtocol 4/0, ActionModels 84/0 (5 skipped), AgentLoop 171/0 (10/10 stable runs), RunnerClient 35/0, SonioxSpeech 83/0 (1 skipped) on Linux Swift 6.0.3 via WSL; mock/fake-phone coverage only, live iOS/model/app checks still require Xcode and a device.
- Stable snapshot: saved separately as `ALMASRI-DRIVE-STABLE` after this feature with its commit hash and test results; that copy is never modified afterwards.

## v18 - Jordanian dialect commands, app names and task rules

- Arabic text folding (`ArabicText`) removes diacritics/tatweel and folds hamza, taa marbuta and alif maqsura spellings, so dialect spellings of the same word match. Used by both local commands and app-name lookup.
- Local commands (`LocalCommand`) now recognise Jordanian stop/home/scroll phrases ("يا مصري وقّف", "يا المصري درايف خلاص", "بس", "كفى", "وقف", "توقف", "إلغاء", "روح عالرئيسية", "رجعني للرئيسية", "انزل", "اطلع لفوق"). Both the spoken words and the phrase table are folded, so "الرئيسية" and "الشاشه الرئيسيه" match. Longer mixed instructions ("نزّل شوي", "اطلع من التطبيق", "stop the timer", "go home and open Maps") still go to the model.
- `AppNames` maps common Jordanian app names ("واتساب", "الواتساب", "تلجرام", "انستقرام", "الملاحظات", "الخرائط", "الاعدادات", ...) to the runner's app names at action time, after the model replies and before risk checks, so risk/screen checks see the canonical action. Unknown names pass through untouched.
- `ActionPrompt` adds explicit rules for: treating corrections ("لا، قصدي...", "مش هيك", "بدّل...") as changes to the current task while keeping completed steps; finding files/photos/conversations via visible Search or Spotlight; creating reminders/calendar events/drafts and asking one precise question when a date, time or recipient is ambiguous.
- Tests: `LocalCommandTests` (+Jordanian phrase cases), `ArabicControlTests` (app-name folding, canonical open through the loop), `GeneralPromptTests` (new rules). All packages re-run on Linux Swift 6.0.3 via WSL: StardiveProtocol 4/0, ActionModels 84/0 (5 skipped), AgentLoop 174/0, RunnerClient 35/0 (1 skipped), SonioxSpeech 83/0 (1 skipped). Mock/fake-phone tests only; live iPhone/iCTRL/model/Deepgram checks still require Xcode and a device. Real device audio-route, dialect recognition and app UI behaviour are unverified.
- iOS limits documented in README: no public API for capturing another app's internal audio, no silent background microphone start, no universal "back" action; app-audio listening remains opt-in and unavailable without supported screen/audio capture.

## v19 - prohibited automation guard

- New deterministic `ProhibitedAutomation` guard in `AgentLoop`: refuses clearly prohibited automation before the model is called and before any action reaches the phone. Covered: scripted/bulk contest or giveaway entries, ticket-sniping bots, fake or multiple accounts, vote manipulation, and mass/spam messaging. Works on finished utterances and on early partial speech when `startsWhileSpeaking` is enabled, and returns an Arabic explanation shown as "Not allowed" status. Matching folds Arabic spelling and strips common proclitics ("و", "ب", "ل", "ال", "وال", "بال", "لل", ...) so "المسابقة"/"بالمسابقة" match.
- Deliberately narrow: a normal one-off request ("سجلني في المسابقة", "اشتري تذكرة لحفل زيد", "افتح حساب جديد", "send a message to mom") still reaches the model. `ActionPrompt` adds the corresponding rule for general phrasings the matcher does not catch: decline in the user's language without touching the phone, offer the manual route.
- Tests: `ProhibitedAutomationTests` (5 tests: refusals, normal requests left alone, loop refusal without model/phone use, partial-speech refusal, normal contest page still reaches model), `GeneralPromptTests` asserts the new prompt rule. On Linux Swift 6.0.3 via WSL: StardiveProtocol 4/0, ActionModels 84/0 (5 skipped), AgentLoop 179/0 (3 consecutive stable runs), RunnerClient 35/0 (1 skipped), SonioxSpeech 83/0 (1 skipped). Mock/fake-phone only; live iOS/iCTRL/model/Deepgram behaviour still requires Xcode and a device.

## v20 - user-approved preferences, corrections, shortcuts

- New `UserMemory` model in `StardiveProtocol`: `UserMemoryEntry` (preference, correction, shortcut), `UserMemoryPolicy`, `UserMemoryCommand` and file-backed `UserMemoryStore` in Application Support (`ALMASRI-DRIVE/user-memory.json`).
- Explicit consent only: persistence is off by default; while off, saving is refused with an Arabic status and nothing is sent to the model. Turning consent off immediately stops both saving and use without deleting entries. The Settings screen allows individual deletion, "delete all", and shows the saved list.
- Only explicit spoken commands are stored: "احفظ تفضيل: ...", "احفظ تصحيح: ...", "احفظ اختصار: العبارة = الأمر" (and English "save preference/correction/shortcut: ..."). Nothing is extracted automatically from conversations. Conversation text and memory commands are handled locally before the model/phone.
- Entries are bounded (50 items, 280/400 chars) and cleaned; anything resembling keys, tokens, passwords, PIN/CVV/OTP, IBAN or card numbers is rejected. Secrets and API keys remain in the Keychain only and are never included in memory.
- When enabled, saved preferences/corrections are added to the model request (`ModelRequest.userMemory`) and shortcuts replace their exact folded trigger phrase before the prohibited-automation guard runs, so a shortcut cannot bypass v19. The prompt marks saved memory as context only and never permission for a risky action; sending/payment/deletion guards are unchanged.
- Early partial speech never starts a turn on a memory command or a shortcut trigger; only the finished utterance is handled deterministically.
- Tests: new `UserMemoryTests` (8) and `UserMemoryLoopTests` (7), plus `GeneralPromptTests` memory-context test. Linux Swift 6.0.3 via WSL: StardiveProtocol 12/0, ActionModels 85/0 (5 skipped), AgentLoop 186/0, RunnerClient 35/0 (1 skipped), SonioxSpeech 83/0 (1 skipped). Mock/fake-phone only; the new SwiftUI screens and file storage on iOS still require Xcode and a real device.

## v21 - fast simple commands, wake gate, safe log, recovery

- Fast local path (`FastSimpleCommand`, behind `AgentLoopConfig.fastSimpleCommands` in app config): obvious safe app-open commands like "افتح واتساب" / "open WhatsApp" run locally without a model call when the app name resolves through `AppNames`. Complex/mixed instructions still go to the model; shortcuts (v20) resolve before this path.
- Optional wake-phrase gate (`AgentLoopConfig.requireWakePhrase`, Settings toggle): when enabled, spoken utterances/partials are ignored unless they include a wake phrase ("يا مصري/hey stardive/...") or are an explicit stop command. This helps distinguish authorized instructions from random speech. Listening remains session-started by the user and uses official iOS speech/microphone APIs only; no hidden mic, no internal app-audio capture.
- Immediate stop: the main stop button also cancels a pending confirmation and then tears down loop/speech/mic/tasks/monitor; the Dynamic Island stop/cancel intents remain wired.
- Speech recovery (app-side): on transient recognizer failure the session attempts a bounded restart of listening instead of stopping immediately; real behaviour still needs device validation.
- Safe local operation log: `SessionLog` redacts typed/say/quoted bodies and token/secret-like strings, stores bounded redacted summaries (not raw utterance text), persists locally to Application Support, and can be cleared from Settings. Debug log/status still shows redacted lines only.
- Tests: `FastSimpleCommandTests` (4) and `WakePhraseGateTests` (4). Linux Swift 6.0.3 via WSL: StardiveProtocol 12/0, ActionModels 85/0 (5 skipped), AgentLoop 194/0, RunnerClient 35/0 (1 skipped), SonioxSpeech 83/0 (1 skipped). Mock/fake-phone only. Still needs Xcode + real iPhone/iCTRL/Deepgram to verify UI, wake-phrase UX, microphone route changes, speech restart, file persistence, and actual app control.

## Local v22 Gemma recovery (not built or pushed)
- Independent output budget (2048/4096/8192), default 2048, and a real Gemma thinking on/off switch. Both are saved independently without altering API keys.
- Same-provider recovery once after an invalid/empty reply, including max_tokens before the first action. Recovery disables thinking and uses at least 4096 tokens; no retries after an emitted action, rate limit or cancellation. No provider change. Primary timeout 20/30s, recovery 20s.
- iCTRL source review: existing stale-screen validation may deliberately block a late tap if the target changed; retained safety checks. No modifications to the separate runner. Device behavior is not verified by simulation.
- WSL test: Swift parse passed; 46/47 selected model tests passed including all three new tests; Linux HTTP fallback message differs only in capitalization (503 Service Unavailable). Existing compatible runner suite: 13 element tests passed, 1 gesture loopback skipped; current phone-control source matched the tested checkout. Real iPhone and macOS build not verified.
