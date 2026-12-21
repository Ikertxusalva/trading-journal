import SwiftUI
import UIKit

/// Entreno en curso: registro de series, temporizador de descanso y detección de marcas.
struct ActiveWorkoutView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    @State var showPicker = false
    @State var restEnd: Date?
    @State var restTotal: Int = 90
    @State var confirmFinish = false
    @State var confirmDiscard = false
    @State var prMessage: String?
    @State var setsDone = 0
    // Modo foco
    @State var focusMode = true
    @State var focusIndex = 0
    @State var lastSetAt: Date?
    @State var dismissedSuggestions: Set<UUID> = []

    var body: some View {
        Group {
            if focusMode, store.activeSession != nil {
                focusBody
            } else {
                listBody
            }
        }
        .sheet(isPresented: $showPicker) {
            ExercisePicker { ex in
                let prev = store.lastLog(for: ex.id)?.sets.last
                // Cada serie con su propio id (los récords comparan series por id).
                let sets = (0..<3).map { _ in
                    SetLog(reps: prev?.reps ?? 10, weight: prev?.weight ?? 0, seconds: prev?.seconds ?? 40)
                }
                store.activeSession?.exercises.append(ExerciseLog(exerciseID: ex.id, sets: sets))
            }
        }
        .confirmationDialog("¿Terminar entreno?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Guardar y terminar") {
                NotificationService.cancelRest()
                store.finishWorkout()
                haptic(.success)
                dismiss()
            }
            Button("Seguir entrenando", role: .cancel) {}
        } message: {
            Text("Las series sin marcar no se guardarán.")
        }
        .confirmationDialog("¿Descartar entreno?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Descartar", role: .destructive) {
                NotificationService.cancelRest()
                store.discardWorkout()
                dismiss()
            }
            Button("Seguir entrenando", role: .cancel) {}
        } message: {
            Text("Se borrará el entreno en curso y no se guardará nada.")
        }
        .sensoryFeedback(.success, trigger: setsDone)
    }

    private var listBody: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Theme.background.ignoresSafeArea()
                if let session = store.activeSession {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            header(session)
                            ForEach(Array(session.exercises.indices), id: \.self) { i in
                                ExerciseLogCard(index: i, onSetDone: handleSetDone)
                            }
                            Button { showPicker = true } label: {
                                Label("Añadir ejercicio", systemImage: "plus")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(RoundedRectangle(cornerRadius: 16).strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 5])).foregroundStyle(Theme.fillStrong))
                            }
                            .foregroundStyle(Theme.textPrimary)

                            Button("Descartar entreno", role: .destructive) { confirmDiscard = true }
                                .frame(maxWidth: .infinity)
                                .padding(.top, 10)
                        }
                        .padding(20)
                        .padding(.bottom, restEnd == nil ? 20 : 120)
                    }
                    .scrollDismissesKeyboard(.interactively)

                    if let restEnd {
                        RestTimerBar(end: restEnd, total: restTotal,
                                     onAdd: { self.restEnd = restEnd.addingTimeInterval(15); restTotal += 15; rescheduleRest() },
                                     onSkip: { self.restEnd = nil; NotificationService.cancelRest() },
                                     onFinish: { self.restEnd = nil; haptic(.success) })
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    if let prMessage {
                        Text(prMessage)
                            .font(.headline)
                            .foregroundStyle(Theme.onInverse)
                            .padding(.horizontal, 18).padding(.vertical, 12)
                            .multilineTextAlignment(.center)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.reminder))
                    .padding(.horizontal, 20)
                            .frame(maxHeight: .infinity, alignment: .top)
                            .padding(.top, 10)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                } else {
                    VStack(spacing: 14) {
                        Image(systemName: "checkmark.circle.fill").font(.system(size: 60)).foregroundStyle(Theme.workout)
                        Text("No hay ningún entreno en curso").foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxHeight: .infinity)
                }
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: restEnd)
        .onChange(of: restEnd) { _, end in store.setWorkoutRest(end) }
            .animation(.spring, value: prMessage)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "chevron.down") }
                }
                ToolbarItem(placement: .principal) {
                    if store.activeSession != nil {
                        Button { withAnimation(.snappy) { focusMode = true } } label: {
                            Label("Modo foco", systemImage: "scope").font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(Theme.textPrimary)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if store.activeSession != nil {
                        Button("Terminar") { confirmFinish = true }
                            .fontWeight(.bold)
                            .foregroundStyle(Theme.workout)
                    }
                }
            }
        }
    }

    private func header(_ session: WorkoutSession) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Nombre", text: Binding(
                get: { store.activeSession?.name ?? "" },
                set: { store.activeSession?.name = $0 }
            ))
            .font(.system(size: 28, weight: .bold))
            TimelineView(.periodic(from: .now, by: 1)) { _ in
                HStack(spacing: 16) {
                    Label(session.duration.clock, systemImage: "stopwatch").monospacedDigit()
                    Label("\(Int(store.activeSession?.volume ?? 0)) kg", systemImage: "scalemass")
                    Label("\(store.activeSession?.completedSets ?? 0) series", systemImage: "checkmark.circle")
                }
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    func handleSetDone(exerciseIndex: Int, set: SetLog) {
        guard let session = store.activeSession, session.exercises.indices.contains(exerciseIndex) else { return }
        let log = session.exercises[exerciseIndex]
        setsDone += 1
        if store.isPR(exerciseID: log.exerciseID, set: set, in: session) {
            let oneRM = Int(AppStore.oneRM(weight: set.weight, reps: set.reps).rounded())
            prMessage = "🏆 Récord en \(store.exercise(log.exerciseID)?.name ?? "") · \(set.weight.clean) kg × \(set.reps) · 1RM est. \(oneRM) kg"
            haptic(.success)
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { prMessage = nil }
        }
        restTotal = log.restSeconds
        restEnd = Date().addingTimeInterval(TimeInterval(log.restSeconds))
        rescheduleRest()
    }

    func rescheduleRest() {
        guard let restEnd, let session = store.activeSession else { return }
        let name = session.exercises.first.flatMap { store.exercise($0.exerciseID)?.name } ?? "tu entreno"
        NotificationService.scheduleRest(seconds: Int(restEnd.timeIntervalSinceNow), exerciseName: name)
    }
}

func haptic(_ type: UINotificationFeedbackGenerator.FeedbackType) {
    UINotificationFeedbackGenerator().notificationOccurred(type)
}

// MARK: - Tarjeta de ejercicio con sus series

struct ExerciseLogCard: View {
    @EnvironmentObject var store: AppStore
    let index: Int
    var onSetDone: (Int, SetLog) -> Void
    @State private var showInfo = false

    private var log: Binding<ExerciseLog> {
        Binding(
            get: {
                guard let s = store.activeSession, s.exercises.indices.contains(index) else {
                    return ExerciseLog(exerciseID: "", sets: [])
                }
                return s.exercises[index]
            },
            set: { newValue in
                guard store.activeSession?.exercises.indices.contains(index) == true else { return }
                store.activeSession?.exercises[index] = newValue
            }
        )
    }

    var body: some View {
        let exercise = store.exercise(log.wrappedValue.exerciseID)
        let isTime = exercise?.mode == .time
        let previous = store.lastLog(for: log.wrappedValue.exerciseID)?.sets
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(exercise?.name ?? "Ejercicio").font(.headline)
                    Text("\(exercise?.target ?? "") · descanso \(log.wrappedValue.restSeconds) s")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                    if let target = log.wrappedValue.sets.first?.reps,
                       let up = store.overloadSuggestion(for: log.wrappedValue.exerciseID, targetReps: target),
                       !log.wrappedValue.sets.contains(where: \.done) {
                        Label("Toca subir: \(up.clean) kg", systemImage: "arrow.up.right.circle.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.workout)
                    }
                }
                Spacer()
                Menu {
                    Button { showInfo = true } label: { Label("Cómo se hace", systemImage: "info.circle") }
                    Menu("Descanso") {
                        ForEach([30, 60, 90, 120, 180, 240], id: \.self) { s in
                            Button("\(s) s") { log.wrappedValue.restSeconds = s }
                        }
                    }
                    Button(role: .destructive) {
                        store.activeSession?.exercises.remove(at: index)
                    } label: { Label("Quitar ejercicio", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis").frame(width: 32, height: 32)
                        .background(Circle().fill(Theme.fill))
                }
            }

            HStack {
                Text("SERIE").frame(width: 40, alignment: .leading)
                Text("ANTERIOR").frame(maxWidth: .infinity, alignment: .leading)
                if isTime {
                    Text("SEG").frame(width: 70)
                } else {
                    Text("KG").frame(width: 64)
                    Text("REPS").frame(width: 52)
                }
                Image(systemName: "checkmark").frame(width: 38)
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Theme.textTertiary)

            ForEach(Array(log.wrappedValue.sets.indices), id: \.self) { si in
                let set = log.sets[si]
                let prev = previous.flatMap { $0.indices.contains(si) ? $0[si] : nil }
                HStack {
                    Text(set.wrappedValue.isWarmup ? "C" : "\(si + 1)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(set.wrappedValue.isWarmup ? Theme.reminder : Theme.textPrimary)
                        .frame(width: 40, alignment: .leading)
                        .onTapGesture { set.wrappedValue.isWarmup.toggle() }
                    Text(prev.map { isTime ? "\($0.seconds) s" : "\($0.weight.clean)×\($0.reps)" } ?? "—")
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isTime {
                        NumberField(value: Binding(get: { Double(set.wrappedValue.seconds) },
                                                   set: { set.wrappedValue.seconds = Int($0) }), decimals: false)
                            .frame(width: 70)
                    } else {
                        NumberField(value: set.weight, decimals: true).frame(width: 64)
                        NumberField(value: Binding(get: { Double(set.wrappedValue.reps) },
                                                   set: { set.wrappedValue.reps = Int($0) }), decimals: false)
                            .frame(width: 52)
                    }
                    Button {
                        set.wrappedValue.done.toggle()
                        if set.wrappedValue.done { onSetDone(index, set.wrappedValue) }
                    } label: {
                        Image(systemName: "checkmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(set.wrappedValue.done ? Theme.onInverse : Theme.textSecondary)
                            .frame(width: 38, height: 34)
                            .background(RoundedRectangle(cornerRadius: 9)
                                .fill(set.wrappedValue.done ? Theme.workout : Theme.fill))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 2)
                .background(set.wrappedValue.done ? Theme.workout.opacity(0.06) : Color.clear)
            }

            HStack {
                Button {
                    let last = log.wrappedValue.sets.last ?? SetLog(reps: 10)
                    var copy = last
                    copy.id = UUID()
                    copy.done = false
                    copy.isWarmup = false
                    log.wrappedValue.sets.append(copy)
                } label: {
                    Label("Añadir serie", systemImage: "plus").font(.subheadline.weight(.semibold))
                }
                Spacer()
                if log.wrappedValue.sets.count > 1 {
                    Button {
                        log.wrappedValue.sets.removeLast()
                    } label: {
                        Label("Quitar", systemImage: "minus").font(.subheadline)
                    }
                    .foregroundStyle(Theme.textSecondary)
                }
            }
            .foregroundStyle(Theme.textPrimary)
        }
        .foregroundStyle(Theme.textPrimary)
        .card()
        .sheet(isPresented: $showInfo) {
            if let exercise { ExerciseDetailView(exercise: exercise) }
        }
    }
}

/// Campo numérico compacto para kg / reps / segundos.
struct NumberField: View {
    @Binding var value: Double
    var decimals: Bool

    var body: some View {
        TextField("0", value: $value, format: .number.precision(.fractionLength(0...(decimals ? 2 : 0))))
            .keyboardType(decimals ? .decimalPad : .numberPad)
            .multilineTextAlignment(.center)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 9).fill(Theme.fill))
    }
}

// MARK: - Temporizador de descanso

struct RestTimerBar: View {
    let end: Date
    let total: Int
    var onAdd: () -> Void
    var onSkip: () -> Void
    var onFinish: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let remaining = max(0, end.timeIntervalSince(context.date))
            HStack(spacing: 14) {
                ZStack {
                    ProgressRing(progress: remaining / Double(max(1, total)), lineWidth: 4, color: Theme.workout)
                    Image(systemName: "hourglass").font(.caption)
                }
                .frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Descanso").font(.caption).foregroundStyle(Theme.textSecondary)
                    Text(remaining.clock).font(.title2.weight(.semibold).monospacedDigit())
                }
                Spacer()
                Button("+15 s", action: onAdd)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Capsule().fill(Theme.fill))
                Button("Saltar", action: onSkip)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.onInverse)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Capsule().fill(Theme.workout))
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(RoundedRectangle(cornerRadius: 22).fill(Theme.onInverse.opacity(0.4)))
            )
            .onChange(of: remaining == 0) { _, finished in
                if finished { onFinish() }
            }
        }
    }
}
