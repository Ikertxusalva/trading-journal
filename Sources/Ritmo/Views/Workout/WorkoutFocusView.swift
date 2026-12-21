import SwiftUI

// MARK: - Modo foco del entreno en curso

/// Un ejercicio a la vez: anillo de series, sugerencia de carga, controles
/// grandes de reps y peso, y botón "Completar serie".
extension ActiveWorkoutView {
    var focusBody: some View {
        let session = store.activeSession!
        let count = session.exercises.count
        let idx = count == 0 ? 0 : min(focusIndex, count - 1)
        return ZStack(alignment: .bottom) {
            Theme.background.ignoresSafeArea()
            AuroraBackground(intensity: 0.3).ignoresSafeArea()

            VStack(spacing: 0) {
                focusHeader(session, idx)
                    .padding(.horizontal, Theme.padding)
                if count == 0 {
                    Spacer()
                    DashedEmptyState(text: "Añade tu primer ejercicio", systemImage: "plus",
                                     height: 160, actionTitle: "Añadir ejercicio") { showPicker = true }
                        .padding(Theme.padding)
                    Spacer()
                } else {
                    exerciseProgress(session, idx)
                        .padding(.horizontal, Theme.padding)
                        .padding(.top, 14)
                    ScrollView {
                        VStack(spacing: 18) {
                            setsRing(session.exercises[idx])
                            exerciseTitle(session.exercises[idx])
                            statsPill(session, idx)
                        }
                        .padding(.horizontal, Theme.padding)
                        .padding(.top, 12)
                        .padding(.bottom, 16)
                    }
                    .scrollIndicators(.hidden)
                    controlPanel(session, idx)
                }
            }

            if let restEnd {
                RestTimerBar(end: restEnd, total: restTotal,
                             onAdd: { self.restEnd = restEnd.addingTimeInterval(15); restTotal += 15; rescheduleRest() },
                             onSkip: { self.restEnd = nil; NotificationService.cancelRest() },
                             onFinish: { self.restEnd = nil; haptic(.success) })
                    .padding(.horizontal, 16)
                    .padding(.bottom, 300)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let prMessage {
                Text(prMessage)
                    .font(.headline)
                    .foregroundStyle(Theme.onInverse)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .multilineTextAlignment(.center)
                    .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.energy))
                    .padding(.horizontal, 20)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .padding(.top, 124)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: restEnd)
        .onChange(of: restEnd) { _, end in store.setWorkoutRest(end) }
        .animation(.spring, value: prMessage)
        .animation(.snappy, value: focusIndex)
        .onAppear {
            if let first = session.exercises.firstIndex(where: { $0.sets.contains { !$0.done } }) {
                focusIndex = first
            }
        }
    }

    // MARK: Cabecera

    private func focusHeader(_ s: WorkoutSession, _ idx: Int) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                CircleButton(systemImage: "chevron.down", size: 46, label: "Minimizar") { dismiss() }
                Spacer()
                Menu {
                    Button { confirmFinish = true } label: { Label("Terminar y guardar", systemImage: "checkmark") }
                    Button { withAnimation(.snappy) { focusMode = false } } label: { Label("Ver todas las series", systemImage: "list.bullet") }
                    Button { showPicker = true } label: { Label("Añadir ejercicio", systemImage: "plus") }
                    Button(role: .destructive) { confirmDiscard = true } label: { Label("Descartar entreno", systemImage: "trash") }
                } label: {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        HStack(spacing: 6) {
                            Image(systemName: "clock").font(.caption.weight(.semibold))
                            Text(s.duration.clock).font(.subheadline.weight(.semibold).monospacedDigit())
                        }
                        .padding(.horizontal, 14).padding(.vertical, 11)
                        .background(Capsule().fill(Theme.card))
                        .overlay(Capsule().strokeBorder(Theme.stroke))
                    }
                }
                .foregroundStyle(Theme.textPrimary)
                .accessibilityLabel("Tiempo y opciones del entreno")
                CircleButton(systemImage: "xmark", size: 46, label: "Descartar entreno") { confirmDiscard = true }
            }
            VStack(spacing: 2) {
                Text(s.name).font(.system(size: 20, weight: .semibold)).tracking(-0.4).lineLimit(1)
                Text(s.exercises.isEmpty ? "Sin ejercicios" : "Ejercicio \(idx + 1) de \(s.exercises.count)")
                    .font(.subheadline).foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(.top, 8)
    }

    private func exerciseProgress(_ s: WorkoutSession, _ idx: Int) -> some View {
        VStack(spacing: 8) {
            HStack {
                Text(store.exercise(s.exercises[idx].exerciseID)?.name ?? "")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                if s.exercises.indices.contains(idx + 1) {
                    (Text("Siguiente ").foregroundStyle(Theme.textSecondary) +
                     Text(store.exercise(s.exercises[idx + 1].exerciseID)?.name ?? ""))
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
            }
            HStack(spacing: 5) {
                ForEach(Array(s.exercises.enumerated()), id: \.offset) { i, log in
                    let done = Double(log.sets.filter(\.done).count) / Double(max(1, log.sets.count))
                    Button { focusIndex = i } label: {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Theme.fillStrong)
                                Capsule()
                                    .fill(i == idx ? AnyShapeStyle(Theme.spectrumHorizontal) : AnyShapeStyle(Theme.inverse))
                                    .frame(width: geo.size.width * done)
                            }
                        }
                        .frame(height: 4)
                        .contentShape(Rectangle().inset(by: -8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Ir al ejercicio \(i + 1)")
                }
            }
        }
    }

    // MARK: Anillo

    private func setsRing(_ log: ExerciseLog) -> some View {
        let total = log.sets.count
        let done = log.sets.filter(\.done).count
        let left = total - done
        return ZStack {
            Circle().fill(Theme.card.opacity(0.6))
                .overlay(Circle().strokeBorder(Theme.stroke))
                .padding(26)
            SegmentedRing(progress: Double(done) / Double(max(1, total)),
                          segments: max(1, total) * 3, lineWidth: 12)
            VStack(spacing: 0) {
                MonoLabel(text: "Series")
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text("\(done)")
                        .font(.system(size: 92, weight: .light).monospacedDigit())
                        .tracking(-3)
                        .contentTransition(.numericText())
                    Text("/\(total)")
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(Theme.textSecondary)
                }
                Text(left == 0 ? "¡Completado!" : "\(left) por hacer")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.positive)
            }
        }
        .frame(width: 270, height: 270)
        .padding(.top, 6)
        .accessibilityElement(children: .combine)
    }

    private func exerciseTitle(_ log: ExerciseLog) -> some View {
        let ex = store.exercise(log.exerciseID)
        let current = log.sets.first { !$0.done } ?? log.sets.last
        var detail: [String] = []
        if let w = current?.weight, w > 0 { detail.append("\(w.clean) kg") }
        detail.append("descanso \(log.restSeconds) s")
        if let t = ex?.target, !t.isEmpty { detail.append(t) }
        return VStack(spacing: 6) {
            Text(ex?.name ?? "Ejercicio")
                .font(.system(size: 32, weight: .semibold))
                .tracking(-1)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            Text(detail.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
        }
    }

    private func statsPill(_ s: WorkoutSession, _ idx: Int) -> some View {
        let log = s.exercises[idx]
        let volume = log.sets.filter(\.done).reduce(0.0) { $0 + Double($1.reps) * $1.weight }
        return TimelineView(.periodic(from: .now, by: 1)) { _ in
            let kcal = Int(s.duration / 60 * 6)
            let setTime = Date().timeIntervalSince(lastSetAt ?? s.start)
            HStack(spacing: 0) {
                pillItem(icon: "scalemass", tint: Theme.steps, value: "\(Int(volume))", label: "kg volumen")
                Divider().frame(height: 30).overlay(Theme.stroke)
                pillItem(icon: "flame", tint: Theme.energy, value: "\(kcal)", label: "kcal aprox.")
                Divider().frame(height: 30).overlay(Theme.stroke)
                pillItem(icon: "stopwatch", tint: Theme.heart, value: setTime.clock, label: "desde la serie")
            }
            .padding(.vertical, 12)
            .background(Capsule().fill(Theme.card))
            .overlay(Capsule().strokeBorder(Theme.stroke))
        }
    }

    private func pillItem(icon: String, tint: Color, value: String, label: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 16)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.system(size: 18, weight: .semibold).monospacedDigit()).lineLimit(1)
                Text(label).font(.caption2).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Panel inferior

    private func currentSetIndex(_ log: ExerciseLog) -> Int? { log.sets.firstIndex { !$0.done } }

    private func updateCurrent(_ idx: Int, _ change: (inout SetLog) -> Void) {
        guard var s = store.activeSession, s.exercises.indices.contains(idx),
              let si = currentSetIndex(s.exercises[idx]) else { return }
        change(&s.exercises[idx].sets[si])
        // Propaga el cambio a las series siguientes pendientes (como en el gimnasio).
        let updated = s.exercises[idx].sets[si]
        for j in s.exercises[idx].sets.indices where j > si && !s.exercises[idx].sets[j].done {
            s.exercises[idx].sets[j].weight = updated.weight
        }
        store.activeSession = s
    }

    private func suggestion(_ log: ExerciseLog) -> (String, Double)? {
        // En la versión suave no se propone subir peso.
        guard store.activeSession?.isLight != true, !dismissedSuggestions.contains(log.id),
              let si = currentSetIndex(log), si > 0 else { return nil }
        let prev = log.sets[si - 1], cur = log.sets[si]
        guard prev.done, prev.weight > 0, prev.reps >= cur.reps, cur.weight <= prev.weight else { return nil }
        let up = prev.weight + store.data.weightIncrement
        return ("Serie \(si) completa con \(prev.reps) reps. ¿Prueba \(up.clean) kg?", up)
    }

    private func controlPanel(_ s: WorkoutSession, _ idx: Int) -> some View {
        let log = s.exercises[idx]
        let isTime = store.exercise(log.exerciseID)?.mode == .time
        let si = currentSetIndex(log)
        let cur = si.map { log.sets[$0] }
        let hasNext = s.exercises.indices.contains(idx + 1)
        return VStack(spacing: 12) {
            Capsule().fill(Theme.fillStrong).frame(width: 36, height: 4)
            if let sug = suggestion(log) {
                let text = sug.0, up = sug.1
                HStack(spacing: 10) {
                    Image(systemName: "sparkle")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.card))
                    Text(text).font(.subheadline.weight(.medium)).lineLimit(2).minimumScaleFactor(0.85)
                    Spacer(minLength: 4)
                    Button {
                        updateCurrent(idx) { $0.weight = up }
                        dismissedSuggestions.insert(log.id)
                    } label: {
                        Text("Usar \(up.clean) kg")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.onInverse)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(Capsule().fill(Theme.inverse))
                    }
                }
                .padding(6)
                .padding(.leading, 2)
                .background(Capsule().fill(LinearGradient(colors: Theme.spectrumColors.map { $0.opacity(0.22) },
                                                          startPoint: .leading, endPoint: .trailing)))
                .overlay(Capsule().strokeBorder(Theme.spectrumHorizontal, lineWidth: 1.5))
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let cur {
                HStack(spacing: 10) {
                    if isTime {
                        StepperPill(label: "Segundos", value: "\(cur.seconds)",
                                    onMinus: { updateCurrent(idx) { $0.seconds = max(5, $0.seconds - 5) } },
                                    onPlus: { updateCurrent(idx) { $0.seconds += 5 } })
                    } else {
                        StepperPill(label: "Reps", value: "\(cur.reps)",
                                    onMinus: { updateCurrent(idx) { $0.reps = max(1, $0.reps - 1) } },
                                    onPlus: { updateCurrent(idx) { $0.reps += 1 } })
                    }
                    StepperPill(label: "Peso", value: cur.weight.clean, unit: "kg",
                                onMinus: { updateCurrent(idx) { $0.weight = max(0, $0.weight - store.data.weightIncrement) } },
                                onPlus: { updateCurrent(idx) { $0.weight += store.data.weightIncrement } })
                }
            }
            HStack(spacing: 12) {
                CircleButton(systemImage: "list.bullet", size: 58, label: "Ver todas las series") {
                    withAnimation(.snappy) { focusMode = false }
                }
                if let si {
                    Button {
                        completeSet(idx, si)
                    } label: {
                        Label("Completar serie", systemImage: "checkmark")
                            .font(.headline)
                            .foregroundStyle(Theme.onInverse)
                            .frame(maxWidth: .infinity)
                            .frame(height: 58)
                            .background(Capsule().fill(Theme.inverse))
                    }
                    .pressable()
                } else {
                    Button {
                        if hasNext { focusIndex = idx + 1 } else { confirmFinish = true }
                    } label: {
                        Label(hasNext ? "Siguiente ejercicio" : "Terminar entreno", systemImage: hasNext ? "arrow.right" : "flag.checkered")
                            .font(.headline)
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 58)
                            .background(Capsule().fill(Theme.spectrumHorizontal))
                    }
                    .pressable()
                }
                CircleButton(systemImage: "forward.end", size: 58, label: "Saltar al siguiente ejercicio") {
                    if hasNext { focusIndex = idx + 1 }
                }
                .disabled(!hasNext)
                .opacity(hasNext ? 1 : 0.4)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
                .fill(Theme.card)
                .shadow(color: .black.opacity(0.08), radius: 20, y: -4)
                .ignoresSafeArea(edges: .bottom)
        )
        .animation(.snappy, value: suggestion(log)?.1)
    }

    private func completeSet(_ idx: Int, _ si: Int) {
        guard var s = store.activeSession, s.exercises.indices.contains(idx) else { return }
        s.exercises[idx].sets[si].done = true
        let set = s.exercises[idx].sets[si]
        store.activeSession = s
        lastSetAt = Date()
        handleSetDone(exerciseIndex: idx, set: set)
        // Al terminar todas las series, pasa solo al siguiente ejercicio.
        if !s.exercises[idx].sets.contains(where: { !$0.done }), s.exercises.indices.contains(idx + 1) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { focusIndex = idx + 1 }
        }
    }
}
