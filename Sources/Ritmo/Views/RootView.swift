import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case home, calendar, workout, routines
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Inicio"
        case .calendar: "Agenda"
        case .workout: "Entreno"
        case .routines: "Rutina"
        }
    }

    var icon: String {
        switch self {
        case .home: "circle.circle"
        case .calendar: "calendar"
        case .workout: "dumbbell"
        case .routines: "square.grid.3x3"
        }
    }
}

enum QuickAdd: String, Identifiable {
    case event, reminder, habit, routine
    var id: String { rawValue }
}

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @State private var tab: AppTab = .home
    @State private var showQuickAdd = false
    @State private var quickAdd: QuickAdd?
    @State private var showActiveWorkout = false

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()

            Group {
                switch tab {
                case .home: HomeView(tab: $tab)
                case .calendar: CalendarScreen()
                case .workout: WorkoutHomeView()
                case .routines: HabitsScreen()
                }
            }
            .safeAreaInset(edge: .bottom) { Color.clear.frame(height: store.activeSession == nil ? 90 : 150) }

            VStack(spacing: 10) {
                if store.activeSession != nil {
                    ActiveWorkoutBanner { showActiveWorkout = true }
                        .padding(.horizontal, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                FloatingTabBar(tab: $tab) { showQuickAdd = true }
            }
            .padding(.bottom, 4)
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: store.activeSession != nil)
        .confirmationDialog("Añadir", isPresented: $showQuickAdd, titleVisibility: .hidden) {
            Button("Evento") { quickAdd = .event }
            Button("Recordatorio") { quickAdd = .reminder }
            Button("Hábito") { quickAdd = .habit }
            Button("Rutina") { quickAdd = .routine }
            Button(store.activeSession == nil ? "Empezar entreno libre" : "Volver al entreno") {
                if store.activeSession == nil { store.startWorkout(from: nil) }
                showActiveWorkout = true
            }
            Button("Cancelar", role: .cancel) {}
        }
        .sheet(item: $quickAdd) { kind in
            switch kind {
            case .event: EventEditor(event: nil, defaultDate: Date())
            case .reminder: ReminderEditor(reminder: nil)
            case .habit: HabitEditor(habit: nil)
            case .routine: RoutineEditor(routine: nil)
            }
        }
        .fullScreenCover(isPresented: $showActiveWorkout) {
            ActiveWorkoutView()
        }
    }
}

struct FloatingTabBar: View {
    @Binding var tab: AppTab
    var onAdd: () -> Void
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(AppTab.allCases) { item in
                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { tab = item }
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            if tab == item {
                                Circle().fill(.white).frame(width: 34, height: 34)
                            }
                            Image(systemName: item.icon)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(tab == item ? .black : .white)
                        }
                        .frame(height: 34)
                        Text(item.title)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                            .foregroundStyle(.white)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background {
                        if tab == item {
                            Capsule().fill(Color.white.opacity(0.12))
                                .matchedGeometryEffect(id: "pill", in: ns)
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
            }
            .buttonStyle(.plain)
        }
        .padding(6)
        .background(
            Capsule()
                .fill(.ultraThinMaterial)
                .overlay(Capsule().fill(Color.black.opacity(0.55)))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.12)))
        )
        .padding(.horizontal, 16)
    }
}

struct ActiveWorkoutBanner: View {
    @EnvironmentObject var store: AppStore
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                HStack {
                    Image(systemName: "figure.strengthtraining.traditional")
                        .foregroundStyle(.black)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.workout))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(store.activeSession?.name ?? "")
                            .font(.subheadline.weight(.semibold))
                        Text("En curso · \((store.activeSession?.duration ?? 0).clock)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.up")
                        .foregroundStyle(Theme.textSecondary)
                }
                .foregroundStyle(.white)
            }
            .card(padding: 12, radius: 20)
        }
        .pressable()
    }
}
