import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case home, calendar, workout, routines, health
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Inicio"
        case .calendar: "Agenda"
        case .workout: "Entreno"
        case .routines: "Rutina"
        case .health: "Salud"
        }
    }

    var icon: String {
        switch self {
        case .home: "circle.circle"
        case .calendar: "calendar"
        case .workout: "dumbbell"
        case .routines: "square.grid.2x2"
        case .health: "heart"
        }
    }

    var selectedIcon: String {
        switch self {
        case .home: "circle.circle.fill"
        case .calendar: "calendar"
        case .workout: "dumbbell.fill"
        case .routines: "square.grid.2x2.fill"
        case .health: "heart.fill"
        }
    }
}

enum QuickAdd: String, Identifiable {
    case capture, event, reminder, habit, routine
    var id: String { rawValue }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var tab: AppTab = .home
    @State private var quickAdd: QuickAdd?
    @State private var showActiveWorkout = false

    /// Con `-tour YES` la app se recorre sola (para grabar una demo).
    private func runTour() async {
        guard UserDefaults.standard.bool(forKey: "tour") else { return }
        func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1_000_000_000)) }
        await wait(3.5)
        for t in [AppTab.calendar, .workout, .routines, .health, .home] {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { tab = t }
            await wait(3.5)
        }
        quickAdd = .capture
        await wait(3.5)
        quickAdd = nil
        await wait(1.5)
        if store.activeSession == nil { store.startWorkout(from: store.data.templates.first) }
        showActiveWorkout = true
        await wait(4.5)
        showActiveWorkout = false
        await wait(2)
        store.discardWorkout()
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()

            Group {
                switch tab {
                case .home: HomeView(tab: $tab, quickAdd: $quickAdd)
                case .calendar: CalendarScreen()
                case .workout: WorkoutHomeView()
                case .routines: HabitsScreen()
                case .health: HealthScreen()
                }
            }
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: store.activeSession == nil ? 84 : 146) }
            .transition(.opacity)

            VStack(spacing: 10) {
                if let toast = store.toast {
                    ToastView(toast: toast) { store.performUndo() }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .id(toast.id)
                }
                if store.activeSession != nil {
                    ActiveWorkoutBanner { showActiveWorkout = true }
                        .padding(.horizontal, 16)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                FloatingTabBar(tab: $tab, quickAdd: $quickAdd)
            }
            .padding(.bottom, 2)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.activeSession != nil)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.toast?.id)
        // Aviso del arranque (p. ej. elementos que no se pudieron abrir): una vez, ya en la app.
        .onAppear { store.showPendingDataNotice() }
        .sensoryFeedback(.selection, trigger: tab)
        .task { await runTour() }
        // Siri y Atajos: abren una pestaña o el entreno en curso.
        .onChange(of: store.requestedTab) { _, target in
            guard let target else { return }
            quickAdd = nil
            tab = target
            store.requestedTab = nil
        }
        .onChange(of: store.openActiveWorkout) { _, open in
            guard open else { return }
            if store.activeSession != nil { showActiveWorkout = true }
            store.openActiveWorkout = false
        }
        // Enlaces de los widgets: ritmo://home, ritmo://routines, ritmo://workout…
        .onOpenURL { url in
            guard url.scheme == "ritmo", let target = AppTab(rawValue: url.host ?? "") else { return }
            quickAdd = nil
            tab = target
        }
        .sheet(item: $quickAdd) { kind in
            switch kind {
            case .capture: SmartCaptureSheet()
            case .event: EventEditor(event: nil, defaultDate: Date())
            case .reminder: ReminderEditor(reminder: nil)
            case .habit: HabitEditor(habit: nil)
            case .routine: RoutineEditor(routine: nil)
            }
        }
        .fullScreenCover(isPresented: $showActiveWorkout) {
            ActiveWorkoutView()
        }
        .fullScreenCover(isPresented: Binding(
            get: { !store.data.onboarded },
            set: { if !$0 { store.data.onboarded = true } }
        )) {
            OnboardingView()
        }
    }
}

/// Barra de pestañas flotante tipo cápsula con un botón "+" que abre la captura rápida.
/// Mantén pulsado el "+" para elegir qué crear.
struct FloatingTabBar: View {
    @EnvironmentObject var store: AppStore
    @Binding var tab: AppTab
    @Binding var quickAdd: QuickAdd?
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases) { item in
                let selected = tab == item
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { tab = item }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: selected ? item.selectedIcon : item.icon)
                            .font(.system(size: 17, weight: .semibold))
                            .symbolEffect(.bounce, value: selected)
                            .frame(height: 24)
                        Text(item.title)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                    }
                    .foregroundStyle(selected ? Theme.textPrimary : Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Theme.card)
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.stroke))
                                .matchedGeometryEffect(id: "pill", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
                .accessibilityIdentifier("tab.\(item.rawValue)")
                .accessibilityAddTraits(selected ? .isSelected : [])
            }

            Menu {
                Button { quickAdd = .event } label: { Label("Evento", systemImage: "calendar.badge.plus") }
                Button { quickAdd = .reminder } label: { Label("Recordatorio", systemImage: "bell") }
                Button { quickAdd = .habit } label: { Label("Hábito", systemImage: "checkmark.seal") }
                Button { quickAdd = .routine } label: { Label("Rutina", systemImage: "repeat") }
                Button {
                    if store.activeSession == nil { store.startWorkout(from: nil) }
                    tab = .workout
                } label: { Label("Entreno libre", systemImage: "figure.strengthtraining.traditional") }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.onInverse)
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.inverse))
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            } primaryAction: {
                quickAdd = .capture
            }
            .accessibilityLabel("Añadir")
            .accessibilityIdentifier("tab.add")
            .accessibilityHint("Toca para escribir rápido. Mantén pulsado para elegir qué crear.")
            .padding(.leading, 4)
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.ultraThinMaterial)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.background.opacity(0.6)))
                .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.stroke))
                .shadow(color: .black.opacity(0.12), radius: 24, y: 10)
        )
        .padding(.horizontal, 14)
    }
}

struct ActiveWorkoutBanner: View {
    @EnvironmentObject var store: AppStore
    var onTap: () -> Void
    @State private var confirmDiscard = false

    var body: some View {
        HStack(spacing: 2) {
            Button(action: onTap) {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    HStack(spacing: 12) {
                        IconBadge(systemName: "figure.strengthtraining.traditional", tint: Theme.workout, size: 36, filled: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.activeSession?.name ?? "")
                                .font(.subheadline.weight(.semibold))
                            Text("En curso · \((store.activeSession?.duration ?? 0).clock) · \(store.activeSession?.completedSets ?? 0) series")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Text("Abrir")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .foregroundStyle(Theme.onInverse)
                            .background(Capsule().fill(Theme.workout))
                    }
                    .foregroundStyle(Theme.textPrimary)
                    .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Entreno en curso. Abrir.")

            Button { confirmDiscard = true } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.fillStrong))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Descartar entreno")
        }
        .padding(.vertical, 10).padding(.leading, 10).padding(.trailing, 3)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(.regularMaterial)
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.stroke))
        )
        .confirmationDialog("¿Descartar entreno?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Descartar", role: .destructive) {
                NotificationService.cancelRest()
                store.discardWorkout()
            }
            Button("Seguir entrenando", role: .cancel) {}
        } message: {
            Text("Se borrará el entreno en curso y no se guardará nada.")
        }
    }
}
