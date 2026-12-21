import SwiftUI

enum CalendarMode: String, CaseIterable, Identifiable {
    case day = "Día", week = "Semana", month = "Mes"
    var id: String { rawValue }
}

struct CalendarScreen: View {
    @EnvironmentObject var store: AppStore
    @State private var mode: CalendarMode = .month
    @State private var anchor = Date()
    @State private var selected = Date()
    @State private var editing: CalendarEvent?
    @State private var creating = false
    @State private var showReminders = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ScreenHeader(title: "Agenda", subtitle: "Por día, semana o mes, todo en un sitio.")

                    modePicker
                    navigator

                    switch mode {
                    case .month:
                        MonthGrid(month: anchor, selected: $selected)
                            .gesture(
                                DragGesture(minimumDistance: 30).onEnded { v in
                                    guard abs(v.translation.width) > abs(v.translation.height) else { return }
                                    withAnimation(.snappy) { shift(v.translation.width < 0 ? 1 : -1) }
                                }
                            )
                            .id(anchor.startOfMonth)
                            .transition(.opacity)
                        dayList(selected)
                    case .week:
                        weekList
                    case .day:
                        DayHoursView(date: anchor) { editing = $0 }
                    }

                    remindersShortcut
                }
                .padding(.horizontal, Theme.padding)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
            .background { ZStack(alignment: .top) { Theme.background; ConcentricBackground() }.ignoresSafeArea() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { creating = true } label: { Label("Escribir rápido", systemImage: "sparkles") }
                        Button { editing = CalendarEvent(title: "", start: defaultStart, end: defaultStart.addingTimeInterval(3600)) } label: {
                            Label("Evento detallado", systemImage: "calendar.badge.plus")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Theme.fill))
                    } primaryAction: {
                        creating = true
                    }
                    .accessibilityLabel("Añadir")
                }
            }
            .sheet(item: $editing) { EventEditor(event: $0, defaultDate: selected) }
            .sheet(isPresented: $creating) { SmartCaptureSheet(defaultDate: mode == .day ? anchor : selected) }
            .sensoryFeedback(.selection, trigger: selected)
            .navigationDestination(isPresented: $showReminders) { RemindersScreen() }
        }
    }

    private var defaultStart: Date {
        let base = mode == .day ? anchor : selected
        let h = min(22, Calendar.app.component(.hour, from: Date()) + 1)
        return Calendar.app.date(bySettingHour: h, minute: 0, second: 0, of: base) ?? base
    }

    private var modePicker: some View {
        HStack(spacing: 4) {
            ForEach(CalendarMode.allCases) { m in
                Button {
                    withAnimation(.snappy) { mode = m }
                } label: {
                    Text(m.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .foregroundStyle(mode == m ? Theme.onInverse : Theme.textPrimary)
                        .background(Capsule().fill(mode == m ? Theme.inverse : Color.clear))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(Capsule().fill(Theme.fill))
    }

    private var title: String {
        switch mode {
        case .month: return anchor.formatted("MMMMyyyy").sentenceCased
        case .week:
            let s = anchor.startOfWeek, e = s.adding(days: 6)
            return "\(s.formatted("dMMM")) – \(e.formatted("dMMMyyyy"))"
        case .day: return anchor.formatted("EEEEdMMMM").sentenceCased
        }
    }

    private func shift(_ sign: Int) {
        let c = Calendar.app
        switch mode {
        case .month: anchor = c.date(byAdding: .month, value: sign, to: anchor) ?? anchor
        case .week: anchor = anchor.adding(days: 7 * sign)
        case .day: anchor = anchor.adding(days: sign)
        }
    }

    private var navigator: some View {
        HStack(spacing: 10) {
            Button { withAnimation { shift(-1) } } label: { Image(systemName: "chevron.left") }
            Button { withAnimation { shift(1) } } label: { Image(systemName: "chevron.right") }
            Text(title)
                .font(.system(size: 19, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer()
            Button("Hoy") {
                withAnimation { anchor = Date(); selected = Date() }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().strokeBorder(Theme.fillStrong))
        }
        .foregroundStyle(Theme.textPrimary)
    }

    private func dayList(_ date: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(date.formatted("EEEEdMMMM").sentenceCased)
                .font(.headline)
                .foregroundStyle(Theme.textSecondary)
            let items = store.agenda(on: date)
            if items.isEmpty {
                DashedEmptyState(text: "Sin planes este día", systemImage: "calendar",
                                 height: 120, actionTitle: "Añadir") { creating = true }
            } else {
                VStack(spacing: 0) {
                    ForEach(items) { item in
                        Button {
                            if item.kind == .event, let ev = store.data.events.first(where: { $0.id == item.id }) {
                                editing = ev
                            }
                        } label: { AgendaRow(item: item) }
                        .buttonStyle(.plain)
                    }
                }
                .card(padding: 6)
            }
        }
    }

    private var weekList: some View {
        VStack(spacing: 12) {
            ForEach(0..<7, id: \.self) { i in
                let day = anchor.startOfWeek.adding(days: i)
                let items = store.agenda(on: day)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(day.formatted("d"))
                            .font(.system(size: 28, weight: .semibold))
                        Text(day.formatted("EEE").sentenceCased)
                            .foregroundStyle(Theme.textSecondary)
                        if day.isSameDay(Date()) {
                            Text("Hoy").font(.caption.weight(.bold))
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Capsule().fill(Theme.accent)).foregroundStyle(Theme.onInverse)
                        }
                        Spacer()
                        Button {
                            selected = day
                            creating = true
                        } label: { Image(systemName: "plus").foregroundStyle(Theme.textSecondary) }
                    }
                    if items.isEmpty {
                        Text("Libre").font(.caption).foregroundStyle(Theme.textTertiary)
                    }
                    ForEach(items) { item in
                        HStack(spacing: 8) {
                            Circle().fill(Theme.color(item.colorIndex)).frame(width: 6, height: 6)
                            Text(item.title).font(.subheadline)
                                .strikethrough(item.done)
                            Spacer()
                            if let t = item.time {
                                Text(t.timeString).font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if let ev = store.data.events.first(where: { $0.id == item.id }) { editing = ev }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(padding: 14, radius: 18)
            }
        }
    }

    private var remindersShortcut: some View {
        Button { showReminders = true } label: {
            HStack {
                Image(systemName: "bell.badge")
                    .foregroundStyle(Theme.onInverse)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.reminder))
                VStack(alignment: .leading) {
                    Text("Recordatorios").font(.headline)
                    let pending = store.data.reminders.filter { !$0.isDone }.count
                    Text("\(pending) pendientes").font(.caption).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(Theme.textTertiary)
            }
            .foregroundStyle(Theme.textPrimary)
            .card(padding: 14, radius: 20)
        }
        .pressable()
        .padding(.bottom, 20)
    }
}

// MARK: - Cuadrícula mensual

struct MonthGrid: View {
    @EnvironmentObject var store: AppStore
    let month: Date
    @Binding var selected: Date

    private var days: [Date?] {
        let c = Calendar.app
        let start = month.startOfMonth
        let count = c.range(of: .day, in: .month, for: start)?.count ?? 30
        // Lunes = 0
        let lead = (start.weekday + 5) % 7
        var result: [Date?] = Array(repeating: nil, count: lead)
        result += (0..<count).map { Optional(start.adding(days: $0)) }
        while result.count % 7 != 0 { result.append(nil) }
        return result
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                ForEach(Weekdays.ordered, id: \.self) { wd in
                    Text(Weekdays.name(wd))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity)
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day)
                    } else {
                        Color.clear.frame(height: 46)
                    }
                }
            }
        }
        .padding(12)
        // Misma paleta aurora que la tarjeta de Entreno y el calendario de Inicio.
        .background(AuroraBackground(intensity: 0.8))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Theme.stroke))
    }

    private func dayCell(_ day: Date) -> some View {
        let isSel = day.isSameDay(selected)
        let isToday = day.isSameDay(Date())
        let items = store.agenda(on: day)
        return Button {
            withAnimation(.snappy) { selected = day }
        } label: {
            VStack(spacing: 4) {
                Text(day.formatted("d"))
                    .font(.system(size: 15, weight: isToday ? .bold : .medium))
                HStack(spacing: 2) {
                    ForEach(Array(items.prefix(3).enumerated()), id: \.offset) { _, item in
                        Circle().fill(isSel ? Theme.onInverse : Theme.color(item.colorIndex)).frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .foregroundStyle(isSel ? Theme.onInverse : Theme.textPrimary)
            .background {
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                if isSel {
                    shape.fill(Theme.inverse)
                } else {
                    shape.fill(.ultraThinMaterial)
                        .overlay(shape.strokeBorder(isToday ? Theme.textPrimary.opacity(0.35) : Theme.stroke))
                }
            }
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Vista por horas

struct DayHoursView: View {
    @EnvironmentObject var store: AppStore
    let date: Date
    var onSelect: (CalendarEvent) -> Void

    private let hourHeight: CGFloat = 54
    private let startHour = 6

    var body: some View {
        let events = store.events(on: date).filter { !$0.allDay }
        let others = store.agenda(on: date).filter { $0.kind != .event }
        VStack(alignment: .leading, spacing: 12) {
            if !others.isEmpty {
                VStack(spacing: 0) {
                    ForEach(others) { AgendaRow(item: $0) }
                }
                .card(padding: 6)
            }
            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ForEach(startHour..<24, id: \.self) { h in
                        HStack(alignment: .top, spacing: 8) {
                            Text(String(format: "%02d:00", h))
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(Theme.textTertiary)
                                .frame(width: 40, alignment: .trailing)
                            Rectangle().fill(Theme.stroke).frame(height: 1)
                        }
                        .frame(height: hourHeight, alignment: .top)
                    }
                }
                ForEach(events) { ev in
                    let c = Calendar.app
                    let startMin = CGFloat(c.component(.hour, from: ev.start) * 60 + c.component(.minute, from: ev.start) - startHour * 60)
                    let dur = CGFloat(max(20, ev.end.timeIntervalSince(ev.start) / 60))
                    Button { onSelect(ev) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ev.title).font(.caption.weight(.semibold))
                            Text("\(ev.start.timeString) – \(ev.end.timeString)").font(.caption2)
                        }
                        .foregroundStyle(Theme.onInverse)
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .frame(height: dur / 60 * hourHeight - 2, alignment: .top)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Theme.color(ev.colorIndex)))
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 52)
                    .offset(y: max(0, startMin) / 60 * hourHeight + 6)
                }
                if date.isSameDay(Date()) {
                    let c = Calendar.app
                    let now = CGFloat(c.component(.hour, from: Date()) * 60 + c.component(.minute, from: Date()) - startHour * 60)
                    if now > 0 {
                        HStack(spacing: 0) {
                            Circle().fill(Theme.reminder).frame(width: 8, height: 8)
                            Rectangle().fill(Theme.reminder).frame(height: 1.5)
                        }
                        .padding(.leading, 44)
                        .offset(y: now / 60 * hourHeight + 2)
                    }
                }
            }
            .padding(.bottom, 20)
        }
    }
}

// MARK: - Editor de eventos

struct EventEditor: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let original: CalendarEvent?
    @State private var draft: CalendarEvent

    init(event: CalendarEvent?, defaultDate: Date) {
        // Un evento sin título es uno nuevo con valores precargados.
        original = (event?.title.isEmpty == false) ? event : nil
        let c = Calendar.app
        let hour = min(22, c.component(.hour, from: Date()) + 1)
        let start = c.date(bySettingHour: hour, minute: 0, second: 0, of: defaultDate) ?? defaultDate
        _draft = State(initialValue: event ?? CalendarEvent(title: "", start: start, end: start.addingTimeInterval(3600)))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Título", text: $draft.title)
                        .font(.title3.weight(.semibold))
                    Toggle("Todo el día", isOn: $draft.allDay)
                    DatePicker("Empieza", selection: $draft.start,
                               displayedComponents: draft.allDay ? [.date] : [.date, .hourAndMinute])
                    if !draft.allDay {
                        DatePicker("Termina", selection: $draft.end, in: draft.start..., displayedComponents: [.date, .hourAndMinute])
                    }
                }
                Section("Aviso") {
                    Picker("Avisarme", selection: $draft.alertMinutes) {
                        Text("Sin aviso").tag(Int?.none)
                        Text("A la hora").tag(Int?.some(0))
                        Text("5 min antes").tag(Int?.some(5))
                        Text("10 min antes").tag(Int?.some(10))
                        Text("30 min antes").tag(Int?.some(30))
                        Text("1 hora antes").tag(Int?.some(60))
                        Text("1 día antes").tag(Int?.some(1440))
                    }
                }
                Section("Color") {
                    ColorPickerRow(selection: $draft.colorIndex)
                }
                Section("Notas") {
                    TextField("Notas", text: $draft.notes, axis: .vertical)
                        .lineLimit(3...8)
                }
                if original != nil {
                    Section {
                        Button("Eliminar evento", role: .destructive) {
                            store.delete(draft)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(original == nil ? "Nuevo evento" : "Editar evento")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: draft.start) { old, new in
                // Mantener la duración al mover el inicio.
                let duration = draft.end.timeIntervalSince(old)
                draft.end = new.addingTimeInterval(max(900, duration))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancelar") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") {
                        if draft.allDay {
                            draft.start = draft.start.startOfDay
                            draft.end = draft.start.adding(days: 1)
                        }
                        store.upsert(draft)
                        dismiss()
                    }
                    .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

struct ColorPickerRow: View {
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 12) {
            ForEach(0..<Theme.palette.count, id: \.self) { i in
                Circle()
                    .fill(Theme.color(i))
                    .frame(width: 30, height: 30)
                    .overlay(Circle().strokeBorder(Theme.inverse, lineWidth: selection == i ? 3 : 0))
                    .accessibilityLabel("Color \(i + 1)")
                    .accessibilityAddTraits(selection == i ? .isSelected : [])
                    .onTapGesture { selection = i }
            }
        }
        .padding(.vertical, 4)
    }
}
