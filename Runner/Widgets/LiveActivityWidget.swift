import ActivityKit
import SwiftUI
import WidgetKit

// Actividad en directo de Life OS: entreno (descanso entre series), foco y
// desconexión, en la pantalla de bloqueo y en la Dynamic Island.

struct LifeOSLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: LifeOSActivityAttributes.self) { context in
            LiveLockScreenView(kind: context.attributes.kind, state: context.state)
                .activityBackgroundTint(Color.black.opacity(0.82))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(context.attributes.kind.deepLink)
        } dynamicIsland: { context in
            let kind = context.attributes.kind
            let state = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text(state.title).font(.headline).lineLimit(1)
                    } icon: {
                        Image(systemName: kind.symbol).foregroundStyle(LiveStyle.tint(kind))
                    }
                    .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    LiveTimerText(state: state)
                        .font(.title2.monospacedDigit().weight(.semibold))
                        .foregroundStyle(LiveStyle.tint(kind))
                        .frame(maxWidth: 96, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(state.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                            Spacer()
                            if let label = state.countdownLabel {
                                Text(label.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            }
                        }
                        LiveProgress(kind: kind, state: state)
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: kind.symbol).foregroundStyle(LiveStyle.tint(kind))
            } compactTrailing: {
                LiveTimerText(state: state)
                    .monospacedDigit()
                    .foregroundStyle(LiveStyle.tint(kind))
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: kind.symbol).foregroundStyle(LiveStyle.tint(kind))
            }
            .widgetURL(kind.deepLink)
            .keylineTint(LiveStyle.tint(kind))
        }
    }
}

enum LiveStyle {
    static func tint(_ kind: LifeOSActivityAttributes.Kind) -> Color {
        switch kind {
        case .workout: Color(red: 0.0, green: 0.85, blue: 0.56)
        case .focus: Color(red: 0.72, green: 0.61, blue: 0.94)
        case .detox: Color(red: 0.42, green: 0.80, blue: 0.47)
        }
    }
}

/// Cuenta atrás si hay fin; si no, tiempo transcurrido.
struct LiveTimerText: View {
    let state: LifeOSActivityAttributes.ContentState

    var body: some View {
        if let end = state.end, end > Date() {
            Text(timerInterval: Date()...end, countsDown: true)
                .multilineTextAlignment(.trailing)
        } else {
            Text(state.start, style: .timer)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct LiveProgress: View {
    let kind: LifeOSActivityAttributes.Kind
    let state: LifeOSActivityAttributes.ContentState

    var body: some View {
        if let end = state.end, end > Date() {
            ProgressView(timerInterval: Date()...end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(LiveStyle.tint(kind))
        } else if let p = state.progress {
            ProgressView(value: p).tint(LiveStyle.tint(kind))
        }
    }
}

struct LiveLockScreenView: View {
    let kind: LifeOSActivityAttributes.Kind
    let state: LifeOSActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: kind.symbol)
                    .font(.title3)
                    .foregroundStyle(LiveStyle.tint(kind))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(LiveStyle.tint(kind).opacity(0.18)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(state.title).font(.headline).foregroundStyle(.white).lineLimit(1)
                    Text(state.subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    if let label = state.countdownLabel, state.end.map({ $0 > Date() }) == true {
                        Text(label.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.6))
                    }
                    LiveTimerText(state: state)
                        .font(.title.monospacedDigit().weight(.semibold))
                        .foregroundStyle(LiveStyle.tint(kind))
                        .frame(maxWidth: 120, alignment: .trailing)
                }
            }
            LiveProgress(kind: kind, state: state)
        }
        .padding(16)
    }
}
