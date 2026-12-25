import StardiveProtocol
import SwiftUI

/// Lets the user explicitly opt into persistent preferences/corrections/shortcuts, review what
/// is saved and delete individual entries or everything. Nothing here is a credential; keys stay
/// in the Keychain and conversation text is never saved automatically.
struct UserMemoryView: View {
    @EnvironmentObject private var session: SessionController
    @State private var enabled = false
    @State private var entries: [UserMemoryEntry] = []
    @State private var confirmingClear = false

    var body: some View {
        List {
            Section {
                Toggle("السماح بحفظ التفضيلات بين الجلسات", isOn: Binding(
                    get: { enabled },
                    set: { newValue in
                        session.memory.isEnabled = newValue
                        refresh()
                    }
                ))
                .accessibilityIdentifier("memory-enabled")
            } header: {
                Text("الموافقة الصريحة")
            } footer: {
                Text("عند التفعيل فقط تُحفظ العناصر التي تطلبها بصوتك صراحةً (احفظ تفضيل / تصحيح / اختصار). لا تُسجَّل المحادثات تلقائيًا ولا تُحفظ مفاتيح API أو كلمات المرور أو أرقام البطاقات. عند الإيقاف يتوقف الحفظ والاستخدام دون حذف العناصر. عند التفعيل تُرسل العناصر المحفوظة ضمن طلب النموذج حتى يطبّقها، ولا تمنح أي إذن لإرسال أو دفع أو حذف.")
            }

            Section {
                if entries.isEmpty {
                    Text(enabled ? "لا يوجد شيء محفوظ بعد" : "الحفظ بين الجلسات متوقف")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(entries) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(label(for: entry.kind))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.tint)
                            Text(entry.text)
                            if !entry.value.isEmpty {
                                Text("← \(entry.value)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                session.memory.remove(id: entry.id)
                                refresh()
                            } label: {
                                Label("حذف", systemImage: "trash")
                            }
                        }
                    }
                }
            } header: {
                Text("المحفوظ")
            } footer: {
                Text("اسحب أي عنصر لحذفه.")
            }

            Section {
                Button("حذف كل المحفوظات", role: .destructive) {
                    confirmingClear = true
                }
                .disabled(entries.isEmpty)
                .accessibilityIdentifier("memory-clear-all")
            }

            Section("أوامر الحفظ الصوتية") {
                Text("احفظ تفضيل: أحب الردود القصيرة")
                Text("احفظ تصحيح: لا تقل حضرتك")
                Text("احفظ اختصار: روح عالبيت = افتح الخرائط وابحث عن البيت")
            }
        }
        .navigationTitle("التفضيلات والذاكرة")
        .onAppear { refresh() }
        .confirmationDialog("حذف كل المحفوظات؟", isPresented: $confirmingClear, titleVisibility: .visible) {
            Button("حذف الكل", role: .destructive) {
                session.memory.removeAll()
                refresh()
            }
            Button("إلغاء", role: .cancel) {}
        } message: {
            Text("لا يمكن التراجع عن الحذف.")
        }
    }

    private func refresh() {
        enabled = session.memory.isEnabled
        entries = session.memory.entries
    }

    private func label(for kind: UserMemoryKind) -> String {
        switch kind {
        case .preference: "تفضيل"
        case .correction: "تصحيح"
        case .shortcut: "اختصار"
        }
    }
}
