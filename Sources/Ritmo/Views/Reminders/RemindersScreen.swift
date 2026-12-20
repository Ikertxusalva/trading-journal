import SwiftUI

/// Recordatorios: primero vacías la cabeza, después ordenas.
struct RemindersScreen: View {
    @EnvironmentObject var store: AppStore
    @State private var dump = ""
    @State private var editing: ReminderItem?
    @State private var showDone = false
    @FocusState private var dumpFocused: Bool

    private var inbox: [ReminderItem] {
        store.data.reminders.filter { !$0.isDone && $0.bucket == .inbox }
    }

    private func items(_ bucket: ReminderBucket) -> [ReminderItem] {
        store.data.reminders
            .filter { !$0.isDone && $0.bucket == bucket }
            .sorted { ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture) }
    }

    private var done: [ReminderItem] {
        store.data.reminders.filter(\.isDone).sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Vaciado mental")
                        .font(.system(size: 32, weight: .bold, design: .rounded))
                    Text("Vacía la cabeza primero. Ordénalo después.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }

                dumpBox

                if !inbox.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Por ordenar (\(inbox.count))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                        ForEach(inbox) { item in
                            SortCard(item: item) { editing = item }
                        }
                    }
                }

                bucketSection(.today, color: Theme.accent)
                bucketSection(.tomorrow, color: Theme.calendar)
                bucketSection(.scheduled, color: Theme.reminder)

                if !done.isEmpty {
                    DisclosureGroup(isExpanded: $showDone) {
                        VStack(spacing: 0) {
                            ForEach(done.prefix(30)) { item in
                                ReminderRow(item: item) { editing = item }
                            }
                        }
                    } label: {
                        Text("Completados (\(done.count))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .tint(Theme.textSecondary)
                    .card(padding: 14)
                }
            }
            .padding(.horizontal, Theme.padding)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { editing = ReminderItem(title: "", bucket: .scheduled, dueDate: Date().addingTimeInterval(3600), hasAlarm: true) } label: {
                    Image(systemName: "alarm")
                }
            }
        }
        .sheet(item: $editing) { ReminderEditor(reminder: $0) }
    }

    private var dumpBox: some View {
        VStack(alignment: .trailing, spacing: 10) {
            ZStack(alignment: .topLeading) {
                if dump.isEmpty {
                    Text("Una idea por línea…\nLlamar a mamá\nZapatillas nuevas para correr")
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.top, 8).padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $dump)
                    .focused($dumpFocused)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 100)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.06)))

            Button {
                let lines = dump.split(whereSeparator: \.isNewline).map(String.init)
                withAnimation(.spring) {
                    for line in lines.reversed() { store.addReminder(line) }
                }
                dump = ""
                dumpFocused = false
            } label: {
                Label("Soltar", systemImage: "arrow.down.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .foregroundStyle(.black)
                    .background(Capsule().fill(Color.white))
            }
            .disabled(dump.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(dump.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.4 : 1)
        }
        .card(padding: 12)
    }

    @ViewBuilder
    private func bucketSection(_ bucket: ReminderBucket, color: Color) -> some View {
        let list = items(bucket)
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label(bucket.title, systemImage: bucket.icon)
                    .font(.headline)
                    .foregroundStyle(color)
                VStack(spacing: 0) {
                    ForEach(list) { item in
                        ReminderRow(item: item) { editing = item }
                    }
                }
                .card(padding: 6)
            }
        }
    }
}

/// Tarjeta de la bandeja con chips para clasificar rápido.
struct SortCard: View {
    @EnvironmentObject var store: AppStore
    let item: ReminderItem
    var onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(item.title).font(.system(size: 16, weight: .semibold))
                Spacer()
                Button {
                    withAnimation { store.delete(item) }
                } label: {
                    Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Theme.textTertiary)
                }
            }
            HStack(spacing: 6) {
                Button { withAnimation(.spring) { store.move(item, to: .today) } } label: {
                    Chip(title: "Hoy", systemImage: "sun.max")
                }
                Button { withAnimation(.spring) { store.move(item, to: .tomorrow) } } label: {
                    Chip(title: "Mañana", systemImage: "sunrise")
                }
                Button(action: onEdit) {
                    Chip(title: "Fecha", systemImage: "calendar")
                }
                Button {
                    var r = item
                    r.priority.toggle()
                    store.upsert(r)
                } label: {
                    Chip(title: "Importante", systemImage: "flag", selected: item.priority, tint: Theme.reminder)
                }
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.white)
        .card(padding: 14, radius: 18)
    }
}

struct ReminderRow: View {
    @EnvironmentObject var store: AppStore
    let item: ReminderItem
    var onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.spring) { store.toggle(item) }
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22))
                    .foregroundStyle(item.isDone ? Theme.accent : Theme.textTertiary)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if item.priority { Image(systemName: "flag.fill").font(.caption2).foregroundStyle(Theme.reminder) }
                    Text(item.title)
                        .strikethrough(item.isDone)
                        .foregroundStyle(item.isDone ? Theme.textTertiary : .white)
                }
                if let due = item.dueDate, item.bucket == .scheduled || item.hasAlarm {
                    HStack(spacing: 4) {
                        if item.hasAlarm { Image(systemName: "alarm") }
                        Text(item.hasAlarm ? due.formatted("EEEdMMMHHmm") : due.formatted("EEEdMMM"))
                    }
                    .font(.caption)
                    .foregroundStyle(due < Date() && !item.isDone ? Color.red.opacity(0.8) : Theme.textSecondary)
                }
            }
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .onTapGesture(perform: onEdit)
        .contextMenu {
            ForEach(ReminderBucket.allCases) { b in
                Button { store.move(item, to: b) } label: { Label(b.title, systemImage: b.icon) }
            }
            Button(role: .destructive) { store.delete(item) } label: { Label("Eliminar", systemImage: "trash") }
        }
    }
}

struct ReminderEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let isNew: Bool
    @State private var draft: ReminderItem

    init(reminder: ReminderItem?) {
        isNew = reminder == nil || reminder?.title.isEmpty == true
        _draft = State(initialValue: reminder ?? ReminderItem(title: "", bucket: .today))
    }

    private var hasDate: Binding<Bool> {
        Binding(
            get: { draft.dueDate != nil },
            set: { on in
                draft.dueDate = on ? (draft.dueDate ?? Date().addingTimeInterval(3600)) : nil
                if !on { draft.hasAlarm = false }
                draft.bucket = on ? .scheduled : (draft.bucket == .scheduled ? .today : draft.bucket)
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("¿Qué tienes que recordar?", text: $draft.title, axis: .vertical)
                        .font(.title3.weight(.semibold))
                    TextField("Notas", text: $draft.notes, axis: .vertical)
                    Toggle("Importante", isOn: $draft.priority)
                }
                Section {
                    Picker("Lista", selection: $draft.bucket) {
                        ForEach(ReminderBucket.allCases) { Text($0.title).tag($0) }
                    }
                    Toggle("Fecha", isOn: hasDate)
                    if draft.dueDate != nil {
                        DatePicker("Cuándo", selection: Binding(
                            get: { draft.dueDate ?? Date() },
                            set: { draft.dueDate = $0 }
                        ), displayedComponents: draft.hasAlarm ? [.date, .hourAndMinute] : [.date])
                        Toggle("Avisarme con notificación", isOn: $draft.hasAlarm)
                    }
                }
                if !isNew {
                    Section {
                        Button("Eliminar", role: .destructive) {
                            store.delete(draft)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(isNew ? "Nuevo recordatorio" : "Recordatorio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        store.upsert(draft)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
