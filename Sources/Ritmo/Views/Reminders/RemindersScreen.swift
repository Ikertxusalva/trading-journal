import SwiftUI

/// Recordatorios: primero vacías la cabeza, después ordenas.
/// Desliza a la derecha para completar y a la izquierda para aplazar o borrar.
struct RemindersScreen: View {
    @EnvironmentObject var store: AppStore
    @State private var dump = ""
    @State private var editing: ReminderItem?
    @State private var showDone = false
    @State private var completedCount = 0
    @FocusState private var dumpFocused: Bool

    private func items(_ bucket: ReminderBucket) -> [ReminderItem] {
        store.data.reminders
            .filter { !$0.isDone && $0.bucket == bucket }
            .sorted {
                if $0.priority != $1.priority { return $0.priority }
                return ($0.dueDate ?? .distantFuture) < ($1.dueDate ?? .distantFuture)
            }
    }

    private var done: [ReminderItem] {
        store.data.reminders.filter(\.isDone).sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }

    private var overdue: [ReminderItem] {
        store.data.reminders.filter { !$0.isDone && ($0.dueDate.map { $0 < Date().startOfDay } ?? false) }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Vaciado mental")
                        .font(Theme.Font.largeTitle)
                    Text("Vacía la cabeza primero. Ordénalo después.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 8, trailing: 4))

                dumpBox
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            }
            .listRowSeparator(.hidden)

            if !overdue.isEmpty {
                Section {
                    ForEach(overdue) { row($0) }
                } header: {
                    sectionLabel("Atrasados", icon: "exclamationmark.circle", color: Theme.danger, count: overdue.count)
                }
            }

            let inbox = items(.inbox)
            if !inbox.isEmpty {
                Section {
                    ForEach(inbox) { item in
                        SortCard(item: item) { editing = item }
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .trailing) { deleteButton(item) }
                    }
                } header: {
                    sectionLabel("Por ordenar", icon: "tray", color: Theme.textSecondary, count: inbox.count)
                }
            }

            bucketSection(.today, color: Theme.accent)
            bucketSection(.tomorrow, color: Theme.calendar)
            bucketSection(.scheduled, color: Theme.reminder)

            if store.data.reminders.filter({ !$0.isDone }).isEmpty {
                Section {
                    DashedEmptyState(text: "Mente despejada. No tienes nada pendiente.", systemImage: "checkmark.circle", height: 140)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }

            if !done.isEmpty {
                Section {
                    if showDone {
                        ForEach(done.prefix(40)) { row($0) }
                    }
                } header: {
                    Button {
                        withAnimation(.snappy) { showDone.toggle() }
                    } label: {
                        HStack {
                            sectionLabel("Completados", icon: "checkmark.circle", color: Theme.textSecondary, count: done.count)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .rotationEffect(.degrees(showDone ? 90 : 0))
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editing = ReminderItem(title: "", bucket: .scheduled, dueDate: Date().addingTimeInterval(3600), hasAlarm: true)
                } label: {
                    Image(systemName: "alarm")
                }
                .accessibilityLabel("Nuevo recordatorio con alarma")
            }
        }
        .sheet(item: $editing) { ReminderEditor(reminder: $0) }
        .sensoryFeedback(.success, trigger: completedCount)
    }

    // MARK: Piezas

    private func sectionLabel(_ title: String, icon: String, color: Color, count: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(title)
            Text("\(count)").foregroundStyle(Theme.textTertiary)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(color)
        .textCase(nil)
    }

    private func row(_ item: ReminderItem) -> some View {
        ReminderRow(item: item, onToggle: {
            if !item.isDone { completedCount += 1 }
        }) { editing = item }
            .listRowBackground(Theme.card)
            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                Button {
                    withAnimation { store.toggle(item) }
                    if !item.isDone { completedCount += 1 }
                } label: {
                    Label(item.isDone ? "Pendiente" : "Hecho", systemImage: item.isDone ? "arrow.uturn.backward" : "checkmark")
                }
                .tint(Theme.accent)
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                deleteButton(item)
                if !item.isDone {
                    Button { withAnimation { store.postpone(item) } } label: {
                        Label("Mañana", systemImage: "arrow.uturn.forward")
                    }
                    .tint(Theme.calendar)
                }
            }
    }

    private func deleteButton(_ item: ReminderItem) -> some View {
        Button(role: .destructive) {
            withAnimation { store.delete(item) }
        } label: {
            Label("Eliminar", systemImage: "trash")
        }
    }

    @ViewBuilder
    private func bucketSection(_ bucket: ReminderBucket, color: Color) -> some View {
        let list = items(bucket).filter { r in !overdue.contains(where: { $0.id == r.id }) }
        if !list.isEmpty {
            Section {
                ForEach(list) { row($0) }
            } header: {
                sectionLabel(bucket.title, icon: bucket.icon, color: color, count: list.count)
            }
        }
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
                    .frame(minHeight: 96)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.fill))

            HStack {
                Text("Escribe fechas si quieres: \"pagar luz el viernes\"")
                    .font(.caption2)
                    .foregroundStyle(Theme.textTertiary)
                Spacer()
                Button(action: dropAll) {
                    Label("Soltar", systemImage: "arrow.down.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .foregroundStyle(Theme.onInverse)
                        .background(Capsule().fill(Theme.inverse))
                }
                .buttonStyle(.plain)
                .disabled(dump.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .opacity(dump.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.35 : 1)
            }
        }
        .card(padding: 12)
    }

    /// Cada línea se interpreta: si lleva fecha, va directamente a su lista.
    private func dropAll() {
        let lines = dump.split(whereSeparator: \.isNewline).map(String.init)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        withAnimation(.spring) {
            for line in lines.reversed() {
                let parsed = SmartParser.parse(line)
                store.capture(parsed, as: .reminder)
            }
        }
        store.show(lines.count == 1 ? "1 idea guardada" : "\(lines.count) ideas guardadas", icon: "tray.and.arrow.down.fill")
        dump = ""
        dumpFocused = false
    }
}

/// Tarjeta de la bandeja con chips para clasificar rápido.
struct SortCard: View {
    @EnvironmentObject var store: AppStore
    let item: ReminderItem
    var onEdit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                if item.priority { Image(systemName: "flag.fill").font(.caption).foregroundStyle(Theme.reminder) }
                Text(item.title).font(.system(.body, design: .rounded).weight(.semibold))
                Spacer()
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onEdit)
            ViewThatFits(in: .horizontal) {
                sortChips(compact: false)
                sortChips(compact: true)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .card(padding: 14, radius: 18)
    }

    @ViewBuilder
    private func sortChips(compact: Bool) -> some View {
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
                    Chip(title: compact ? "" : "Importante", systemImage: item.priority ? "flag.fill" : "flag", selected: item.priority, tint: Theme.reminder)
                        .accessibilityLabel("Importante")
                }
            }
            .buttonStyle(.plain)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}

struct ReminderRow: View {
    @EnvironmentObject var store: AppStore
    let item: ReminderItem
    var onToggle: () -> Void = {}
    var onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.spring) { store.toggle(item) }
                onToggle()
            } label: {
                Image(systemName: item.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 23))
                    .foregroundStyle(item.isDone ? Theme.accent : (item.priority ? Theme.reminder : Theme.textTertiary))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.isDone ? "Marcar como pendiente" : "Completar")

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if item.priority { Image(systemName: "flag.fill").font(.caption2).foregroundStyle(Theme.reminder) }
                    Text(item.title)
                        .strikethrough(item.isDone)
                        .foregroundStyle(item.isDone ? Theme.textTertiary : Theme.textPrimary)
                }
                if let due = item.dueDate, item.bucket == .scheduled || item.hasAlarm || due < Date().startOfDay {
                    HStack(spacing: 4) {
                        if item.hasAlarm { Image(systemName: "alarm") }
                        Text(item.hasAlarm ? due.formatted("EEEdMMMHHmm") : due.formatted("EEEdMMM"))
                    }
                    .font(.caption)
                    .foregroundStyle(due < Date() && !item.isDone ? Theme.danger : Theme.textSecondary)
                }
                if !item.notes.isEmpty {
                    Text(item.notes).font(.caption).foregroundStyle(Theme.textTertiary).lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(.vertical, 4)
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
                        .font(.system(.title3, design: .rounded).weight(.semibold))
                    TextField("Notas", text: $draft.notes, axis: .vertical)
                    Toggle(isOn: $draft.priority) { Label("Importante", systemImage: "flag") }
                }
                Section {
                    Picker(selection: $draft.bucket) {
                        ForEach(ReminderBucket.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                    } label: { Label("Lista", systemImage: "list.bullet") }
                    Toggle(isOn: hasDate) { Label("Fecha", systemImage: "calendar") }
                    if draft.dueDate != nil {
                        DatePicker("Cuándo", selection: Binding(
                            get: { draft.dueDate ?? Date() },
                            set: { draft.dueDate = $0 }
                        ), displayedComponents: draft.hasAlarm ? [.date, .hourAndMinute] : [.date])
                        Toggle(isOn: $draft.hasAlarm) { Label("Avisarme", systemImage: "bell.badge") }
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
                    .fontWeight(.bold)
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
