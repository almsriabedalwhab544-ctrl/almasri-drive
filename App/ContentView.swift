import SonioxSpeech
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var session: SessionController
    @State private var showingSettings = false

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 6) {
                Text("المصري درايف")
                    .font(.largeTitle.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .trailing) {
                        Button("الإعدادات", systemImage: "gearshape") { showingSettings = true }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.glass)
                            .buttonBorderShape(.circle)
                            .controlSize(.large)
                            .accessibilityIdentifier("settings")
                            .disabled(!session.canConfigure)
                            .padding(.trailing, 20)
                    }
                Text(session.isRunning || session.isStarting ? session.label : "اضغط تحدث، ثم انتقل لأي تطبيق وتكلم.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 40)

            LevelBar(level: session.isRunning ? session.level : 0)
                .frame(height: 6)
                .padding(.horizontal, 48)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ModelPickers()
                        .disabled(!session.canConfigure)

                    ForEach(Array(session.utterances.enumerated()), id: \.offset) { _, text in
                        Text(text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
                    }
                    if session.isRunning, !session.heard.isEmpty, session.heard != session.utterances.last {
                        Text(session.heard)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                }
                .padding(.horizontal, 20)
            }

            if !session.problem.isEmpty {
                Text(session.problem)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            if session.isRunning, session.phase == .confirming {
                Button {
                    Task { await session.cancelConfirmation() }
                } label: {
                    Label("إلغاء الإجراء الخطر", systemImage: "xmark.shield")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.bordered)
                .tint(.orange)
                .accessibilityIdentifier("cancel-confirmation")
                .padding(.horizontal, 24)
            }

            Button {
                Task {
                    if session.isRunning || session.isStarting {
                        await session.cancelConfirmation()
                        await session.stop()
                    } else {
                        await session.start()
                    }
                }
            } label: {
                Label(buttonTitle, systemImage: session.isRunning || session.isStarting ? "stop.fill" : "waveform")
                    .font(.title3.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color(red: 0.64, green: 0.09, blue: 0.18))
            .disabled(session.isStopping)
            .accessibilityIdentifier("talk-button")
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .background(Color(red: 0.98, green: 0.96, blue: 0.92).ignoresSafeArea())
        .accessibilityHidden(showingSettings)
        .sheet(isPresented: $showingSettings) {
            SettingsView()
                .disabled(!session.canConfigure)
        }
        .onChange(of: session.canConfigure) { _, idle in
            if !idle { showingSettings = false }
        }
        .onChange(of: session.actionChoice) { session.settingsDidChange() }
        .onChange(of: session.voiceChoice) { session.settingsDidChange() }
        .onChange(of: session.speechLanguage) { session.settingsDidChange() }
    }

    private var buttonTitle: String {
        if session.isStarting { return "إلغاء" }
        if session.isStopping { return "جارٍ الإيقاف" }
        return session.isRunning ? "إيقاف" : "تحدث"
    }
}

struct ModelPickers: View {
    @EnvironmentObject private var session: SessionController
    @State private var showingActions = false

    private var actionTitle: String {
        switch session.actionChoice {
        case .automatic: "تلقائي"
        case .model(let id): id == ActionChoice.cloudflareID ? "Cloudflare · Gemma 4" : session.actionCatalog.model(id).name
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 0) {
                Button {
                    showingActions = true
                } label: {
                    HStack {
                        Label("نموذج التحكم", systemImage: "hand.tap")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text(actionTitle)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(.tint)
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.trailing, 8)
                    .frame(minHeight: 48)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("action-model")
                .sheet(isPresented: $showingActions) {
                    ActionModelPicker(catalog: session.actionCatalog)
                }
                .onChange(of: session.canConfigure) { _, idle in
                    if !idle { showingActions = false }
                }
                Divider()
                LabeledContent {
                    Picker("تحويل الصوت", selection: $session.voiceChoice) {
                        ForEach([VoiceChoice.deepgramNova, .cloudflareNova, .cloudflareWhisper, .automatic, .soniox, .apple], id: \.self) { choice in
                            Text(choice.title).tag(choice)
                        }
                        Section("OpenRouter · Live (alpha)") {
                            options(live: true)
                        }
                        Section("OpenRouter · After a pause") {
                            options(live: false)
                        }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("voice-model")
                } label: {
                    Label("تحويل الصوت", systemImage: "waveform")
                }
                .frame(minHeight: 48)
                Divider()
                LabeledContent {
                    Picker("لغة الكلام", selection: $session.speechLanguage) {
                        ForEach(session.voiceChoice.usesNovaLanguageList ? SpeechLanguage.novaCases : SpeechLanguage.allCases, id: \.self) { language in
                            Text(language.title).tag(language)
                        }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("speech-language")
                } label: {
                    Label("لغة الكلام", systemImage: "globe")
                }
                .frame(minHeight: 48)
            }
            .pickerStyle(.menu)
            .buttonStyle(.borderless)
            .padding(.leading, 16)
            .padding(.trailing, 8)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))

            Text(hint)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
        }
    }

    private func options(live: Bool) -> some View {
        ForEach(OpenRouterSpeechRecognizer.Model.allCases.filter { $0.isLive == live }, id: \.self) { model in
            let choice = VoiceChoice.openRouter(model)
            Text(choice.title).tag(choice)
        }
    }

    private var hint: String {
        if session.isRunning { return "أوقف الجلسة لتغيير النماذج." }
        switch session.voiceChoice {
        case .automatic: return "يستخدم Soniox إذا توفر مفتاحه، وإلا يستخدم Apple Speech."
        case .apple: return "يستخدم Apple التعرف على الكلام على الجهاز عند توفره."
        case .soniox: return "تفريغ صوتي مباشر بمفتاح Soniox."
        case .cloudflareNova: return "Nova-3 عبر Cloudflare؛ قد لا تتوفر العربية. استخدم Deepgram المباشر للعربية."
        case .deepgramNova: return "Nova-3 مباشرة عبر Deepgram؛ يدعم اللهجة الأردنية. يرسل مقاطع الكلام بعد وقفة قصيرة ويستخدم رصيد Deepgram."
        case .cloudflareWhisper: return "يحوّل Cloudflare كلامك بعد وقفة قصيرة، باستخدام نفس المفتاح والحصة اليومية."
        case .openRouter(let model):
            return model.isLive
                ? "يُرسل الصوت إلى OpenRouter وقد يترتب عليه تكلفة أثناء الاتصال."
                : "يتعرف OpenRouter على الكلام بعد التوقف. استخدم زر الإيقاف فورًا."
        }
    }
}

private struct LevelBar: View {
    let level: Float

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12))
                Capsule()
                     .fill(Color(red: 0.64, green: 0.09, blue: 0.18))
                    .frame(width: max(6, proxy.size.width * CGFloat(level)))
                    .animation(.linear(duration: 0.1), value: level)
            }
        }
    }
}
