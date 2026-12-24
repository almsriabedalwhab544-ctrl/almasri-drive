# ALMASRI DRIVE - independent Stardive fork (build 8)

Based on upstream Stardive v0.1.0-beta.2 (Apache-2.0). No third-party credentials and no device data are included.
- Speech-language choice populated from Apple-supported Arabic and English locales; prefers ar-JO, then ar-SA, then another supported Arabic locale. Arabic speech recognition is not guaranteed for every dialect. Core UI is Arabic, with a burgundy/ivory light palette.
- Apple Speech uses the selected locale; Soniox uses the selected language hint; OpenRouter transcription remains automatic.
- English commands remain unchanged. Exact Arabic stop/home/scroll phrases are local commands, not partial matches of longer requests.
- The original XCUITest runner and safety countdown logic are unchanged.
- GitHub Actions uses the official xcode-27 image, builds unsigned IPA and retains the Live Activity extension. A real-device installation, permissions, pairing and audio test are still required. Signing is performed on the user's device/computer, not in CI.
- Review the upstream privacy documentation. Do not leave sessions unattended, expose the runner on the network, or enter passwords/payment information while control is active.
