import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var session: SessionController
    @State private var showingCountdownWarning = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(KeyProvider.allCases, id: \.self) { provider in
                        ProviderRow(provider: provider)
                    }
                } header: {
                    Text("مفاتيح API")
                } footer: {
                    Label("Keys are stored in this iPhone’s Keychain.", systemImage: "lock.fill")
                }

                Section("النماذج") {
                    ModelPickers()
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }

                Section {
                    NavigationLink("التفضيلات والاختصارات والتصحيحات") { UserMemoryView() }
                        .accessibilityIdentifier("user-memory")
                } header: {
                    Text("الذاكرة")
                } footer: {
                    Text("لا شيء يُحفظ دون تفعيلك الصريح. لا أسرار ولا محادثات تلقائيًا، ويمكنك الحذف في أي وقت.")
                }

                Section {
                    Toggle("يتطلب كلمة تنبيه (يا مصري)", isOn: $session.requireWakePhrase)
                        .accessibilityIdentifier("require-wake-phrase")
                } header: {
                    Text("الاستماع")
                } footer: {
                    Text("الاستماع يعمل فقط أثناء جلسة بدأتَها أنت وبواجهات iOS الرسمية (Speech/Microphone). عند التفعيل يتم تجاهل الكلام العشوائي ولا تُنفَّذ إلا الأوامر التي تبدأ بكلمة تنبيه مثل: \"يا مصري ...\". أمر الإيقاف يعمل دائماً. لا يوجد تسجيل خفي ولا التقاط لصوت التطبيقات الداخلية.")
                }

                Section {
                    Toggle("تجاوز مهلة التأكيد", isOn: Binding(
                        get: { session.skipActionCountdowns },
                        set: { skip in
                            if skip { showingCountdownWarning = true }
                            else { session.skipActionCountdowns = false }
                        }
                    ))
                    .accessibilityIdentifier("skip-action-countdowns")
                    .alert("تجاوز مهلة التأكيد؟", isPresented: $showingCountdownWarning) {
                        Button("إلغاء", role: .cancel) {}
                        Button("تجاوز المهلة", role: .destructive) {
                            session.skipActionCountdowns = true
                        }
                    } message: {
                        Text("Stardive can send messages, post, make payments, or delete items immediately, even if it misunderstands you. You won’t have time to cancel. This stays on until you turn it off.")
                    }
                } header: {
                    Text("الأمان")
                } footer: {
                    Text(session.skipActionCountdowns
                         ? "تُنفذ الإجراءات دون مهلة. أوقف هذا الخيار لاستعادة مهلة الإلغاء."
                         : "افتراضيًا يمنحك التطبيق ثلاث ثوانٍ لإلغاء الإجراءات التي يحددها كخطرة.")
                }

                Section("التشخيصات") {
                    NavigationLink("الضغطات الأخيرة") { RecentTapsView() }
                        .accessibilityIdentifier("recent-taps")
                    NavigationLink("سجل العمليات") { OperationLogView() }
                        .accessibilityIdentifier("operation-log")
                }
            }
            .navigationTitle("الإعدادات")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("تم", systemImage: "checkmark") { dismiss() }
                        .accessibilityIdentifier("settings-done")
                }
            }
        }
    }
}

private struct RecentTapsView: View {
    @EnvironmentObject private var session: SessionController
    @State private var taps: [String] = []

    var body: some View {
        List {
            if taps.isEmpty {
                Text("لا ضغطات حديثة").foregroundStyle(.secondary)
            } else {
                Section {
                    ForEach(taps.indices, id: \.self) { index in
                        Text(taps[index]).monospacedDigit()
                    }
                } footer: {
                    Text("Newest first. Each attempted tap shows the target, screen coordinates and age of the screen used to choose it. Up to 20 entries stay in memory until the app quits.")
                }
                Button("مسح سجل الضغطات", role: .destructive) {
                    session.clearTaps()
                    taps = []
                }
            }
        }
        .navigationTitle("الضغطات الأخيرة")
        .onAppear { taps = session.recentTaps }
    }
}

private struct ProviderRow: View {
    let provider: KeyProvider
    @State private var saved = false

    var body: some View {
        NavigationLink {
            KeyEditor(provider: provider, saved: $saved)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: provider == .openRouter ? "arrow.triangle.branch" : "waveform")
                    .font(.body.weight(.medium))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(provider == .openRouter ? Color.blue : Color.indigo, in: .rect(cornerRadius: 9))
                VStack(alignment: .leading, spacing: 3) {
                    Text(provider.rawValue)
                    Text(provider == .openRouter ? "التحكم وتفريغ الصوت" : provider == .cloudflare ? "التحكم وتفريغ الصوت" : provider == .deepgram ? "Nova-3 العربية مباشرة" : "تفريغ مباشر اختياري")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if saved {
                    Label("محفوظ", systemImage: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.green)
                } else {
                    Text("إضافة").foregroundStyle(.tint)
                }
            }
            .padding(.vertical, 5)
        }
        .accessibilityIdentifier("provider-\(provider.account.rawValue)")
        .onAppear { saved = SecretStore.get(provider.account) != nil }
    }
}

private struct OperationLogView: View {
    @EnvironmentObject private var session: SessionController
    @State private var lines: [String] = []
    @State private var confirmingClear = false

    var body: some View {
        List {
            Section {
                if lines.isEmpty {
                    Text("لا يوجد سجل بعد")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                    }
                }
            } footer: {
                Text("السجل المحلي يحفظ ملخصات التشغيل والأخطاء فقط. يتم إخفاء النصوص المكتوبة/المنطوقة والأسرار قدر الإمكان، ويمكنك حذفه في أي وقت.")
            }

            Section {
                Button("حذف السجل", role: .destructive) {
                    confirmingClear = true
                }
                .disabled(lines.isEmpty)
                .accessibilityIdentifier("clear-operation-log")
            }
        }
        .navigationTitle("سجل العمليات")
        .onAppear { lines = session.recentLog }
        .refreshable { lines = session.recentLog }
        .confirmationDialog("حذف سجل العمليات؟", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("حذف", role: .destructive) {
                session.clearLog()
                lines = []
            }
            Button("إلغاء", role: .cancel) {}
        }
    }
}

private struct KeyEditor: View {
    let provider: KeyProvider
    @Binding var saved: Bool
    @EnvironmentObject private var session: SessionController
    @AppStorage(CloudflareSettings.accountKey) private var cloudflareAccountID = ""
    @State private var draft = ""
    @State private var replacing = false
    @State private var confirmingRemoval = false
    @State private var testing = false
    @State private var result: KeyProvider.Check?
    @State private var storageError: String?

    private var editing: Bool { !saved || replacing }
    private var input: String? { KeyProvider.cleaned(draft) }

    var body: some View {
        Form {
            if provider == .cloudflare {
                Section {
                    TextField("Cloudflare Account ID", text: $cloudflareAccountID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .privacySensitive()
                } footer: {
                    Text("أدخل معرف الحساب من Workers AI ومفتاح API مخصص لـ Workers AI فقط.")
                }
            }
            Section {
                if editing {
                    HStack {
                        Image(systemName: "key.fill").foregroundStyle(.secondary)
                        SecureField(replacing ? "مفتاح API جديد" : "ألصق مفتاح API", text: $draft)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .privacySensitive()
                            .accessibilityIdentifier("key-input")
                            .onChange(of: draft) { resetFeedback() }
                    }
                    if !draft.isEmpty && input == nil {
                        Text("أدخل مفتاحًا واحدًا دون مسافات.").foregroundStyle(.red)
                    }
                    Button(replacing ? "حفظ البديل" : "حفظ المفتاح", action: save)
                        .disabled(input == nil || result == .rejected)
                        .accessibilityIdentifier("save-key")
                    if replacing {
                        Button("إلغاء الاستبدال", role: .cancel) { finishEditing() }
                    }
                } else {
                    Label("محفوظ في سلسلة المفاتيح", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Button("استبدال المفتاح") {
                        resetFeedback()
                        replacing = true
                    }
                }
            } header: {
                Text("مفتاح API")
            } footer: {
                if replacing {
                    Text("The saved key stays in use until you save its replacement.")
                } else {
                    Text(provider == .cloudflare
                         ? "عند اختيار Cloudflare تُرسل الشاشة والأمر إلى Cloudflare فقط؛ راقب حد حسابك المجاني."
                         : provider == .openRouter
                         ? "OpenRouter powers actions and can also transcribe your voice."
                         : provider == .deepgram
                         ? "أدخل مفتاح Deepgram الخاص بك لتفريغ الصوت. لا يُرسل الصوت إليه إلا عند اختيار Deepgram Nova-3؛ راقب رصيدك ولا تضف طريقة دفع إذا كنت تريد التجربة المجانية فقط."
                         : "Soniox transcribes as you speak. Without a key, Automatic uses Apple Speech.")
                }
            }

            Section {
                Button {
                    resetFeedback()
                    testing = true
                } label: {
                    HStack {
                        Label("اختبار الاتصال", systemImage: "network")
                        Spacer()
                        if testing { ProgressView() }
                    }
                }
                .disabled((editing && input == nil) || (provider == .cloudflare && CloudflareSettings.endpoint == nil))
                .accessibilityIdentifier("test-key")
                if let result {
                    Label(result.message, systemImage: result == .accepted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(result == .accepted ? Color.green : Color.orange)
                        .font(.subheadline)
                }
            } footer: {
                Text("Checks the key with \(provider.rawValue) without sending audio or screenshots.")
            }

            Section {
                Link(destination: provider.dashboard) {
                    Label("Get API key from \(provider.rawValue)", systemImage: "arrow.up.right.square")
                }
                if !editing {
                    Button("إزالة المفتاح", role: .destructive) { confirmingRemoval = true }
                        .accessibilityIdentifier("remove-key")
                }
            }
        }
        .disabled(testing)
        .navigationTitle(provider.rawValue)
        .task(id: testing) {
            guard testing else { return }
            guard let key = editing ? input : SecretStore.get(provider.account) else {
                storageError = "Couldn’t read the key. Reopen Settings and try again."
                testing = false
                return
            }
            let check = await provider.check(key: key)
            guard !Task.isCancelled else { return }
            result = check
            testing = false
        }
        .alert("Remove \(provider.rawValue) key?", isPresented: $confirmingRemoval) {
            Button("إزالة", role: .destructive) {
                guard session.canConfigure else { return }
                guard SecretStore.remove(provider.account) else {
                    storageError = "Couldn’t remove the key. Try again."
                    return
                }
                saved = false
                finishEditing()
                session.settingsDidChange()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("This deletes the key from this iPhone. It won’t revoke it at \(provider.rawValue).")
        }
        .alert("Keychain", isPresented: Binding(get: { storageError != nil }, set: { if !$0 { storageError = nil } })) {
            Button("موافق") {}
        } message: {
            Text(storageError ?? "")
        }
    }

    private func save() {
        guard session.canConfigure, let input else { return }
        guard SecretStore.set(input, for: provider.account) else {
            storageError = "Couldn’t save the key. Try again."
            return
        }
        saved = true
        finishEditing()
        session.settingsDidChange()
    }

    private func finishEditing() {
        draft = ""
        replacing = false
        resetFeedback()
    }

    private func resetFeedback() {
        result = nil
        storageError = nil
    }
}
