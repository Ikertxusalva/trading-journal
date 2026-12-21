import SwiftUI

// MARK: - Espectro (acentos de energía y salud)

extension Theme {
    /// Degradado de "energía": rosa → ámbar → verde → turquesa.
    static let spectrumColors: [Color] = [
        Color.dynamic(light: 0xF2A0C4, dark: 0xF58DBB),
        Color.dynamic(light: 0xF4C95D, dark: 0xF7D46A),
        Color.dynamic(light: 0x8CD48F, dark: 0x93E096),
        Color.dynamic(light: 0x5EC2B0, dark: 0x6AD8C4),
    ]
    static var spectrum: LinearGradient {
        LinearGradient(colors: spectrumColors, startPoint: .top, endPoint: .bottom)
    }
    static var spectrumHorizontal: LinearGradient {
        LinearGradient(colors: spectrumColors, startPoint: .leading, endPoint: .trailing)
    }

    // Colores de las métricas de salud
    static let sleep = Color.dynamic(light: 0x9C7BD9, dark: 0xB79CF0)
    static let heart = Color.dynamic(light: 0xD9487A, dark: 0xF06C99)
    static let steps = Color.dynamic(light: 0x3F8FD8, dark: 0x6AB0F0)
    static let energy = Color.dynamic(light: 0xE0922E, dark: 0xF2AE52)
}

/// Anillo segmentado: `segments` arcos con hueco; los primeros `filled`
/// se pintan con el espectro y los demás quedan en gris.
struct SegmentedRing: View {
    var progress: Double
    var segments = 12
    var lineWidth: CGFloat = 10
    var gap: Double = 0.022
    var showKnob = true

    var body: some View {
        let p = min(1, max(0, progress))
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            ZStack {
                ForEach(0..<segments, id: \.self) { i in
                    let from = Double(i) / Double(segments) + gap / 2
                    let to = Double(i + 1) / Double(segments) - gap / 2
                    let lit = Double(i) < p * Double(segments)
                    Circle()
                        .trim(from: from, to: to)
                        .stroke(lit ? AnyShapeStyle(AngularGradient(colors: Theme.spectrumColors + [Theme.spectrumColors[0]],
                                                                    center: .center, startAngle: .degrees(-90), endAngle: .degrees(270)))
                                    : AnyShapeStyle(Theme.fillStrong),
                                style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                if showKnob && p > 0 && p < 1 {
                    let angle = Angle.degrees(360 * p - 90)
                    Circle()
                        .fill(Theme.inverse)
                        .frame(width: lineWidth * 1.1, height: lineWidth * 1.1)
                        .offset(x: cos(angle.radians) * size / 2, y: sin(angle.radians) * size / 2)
                }
            }
            .frame(width: size, height: size)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: p)
        .accessibilityElement()
        .accessibilityLabel("Progreso")
        .accessibilityValue("\(Int(p * 100)) por ciento")
    }
}

/// Barra de progreso con el espectro (mismos colores que «Progreso de hoy»).
struct SpectrumBar: View {
    var progress: Double
    var height: CGFloat = 8
    var label: String = "Progreso"

    var body: some View {
        let p = min(1, max(0, progress))
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.fillStrong)
                Capsule()
                    .fill(Theme.spectrumHorizontal)
                    .frame(width: p > 0 ? max(height, geo.size.width * p) : 0)
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.5, dampingFraction: 0.8), value: p)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int(p * 100)) por ciento")
    }
}

/// Fondo "aurora": manchas de color difusas (sustituye a una foto de portada).
struct AuroraBackground: View {
    var intensity: Double = 1
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let k = (scheme == .dark ? 0.55 : 0.75) * intensity
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                (scheme == .dark ? Color(white: 0.06) : Color(white: 0.97))
                blob(Theme.spectrumColors[3], k, at: CGPoint(x: w * 0.15, y: h * 0.85), r: w * 0.9)
                blob(Theme.spectrumColors[2], k * 0.9, at: CGPoint(x: w * 0.9, y: h * 0.75), r: w * 0.8)
                blob(Theme.spectrumColors[0], k * 0.8, at: CGPoint(x: w * 0.85, y: h * 0.1), r: w * 0.75)
                blob(Theme.spectrumColors[1], k * 0.55, at: CGPoint(x: w * 0.1, y: h * 0.2), r: w * 0.6)
                LinearGradient(colors: [.clear, (scheme == .dark ? Color.black : Color.white).opacity(0.25)],
                               startPoint: .top, endPoint: .bottom)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func blob(_ c: Color, _ o: Double, at p: CGPoint, r: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [c.opacity(o), c.opacity(0)], center: .center, startRadius: 0, endRadius: r / 2))
            .frame(width: r, height: r)
            .position(p)
    }
}

/// Píldora de métrica sobre fondos de color: icono + valor + etiqueta.
struct MetricChip: View {
    let icon: String
    let value: String
    let label: String
    var tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .regular))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.subheadline.weight(.semibold).monospacedDigit())
                    .lineLimit(1).minimumScaleFactor(0.8)
                Text(label).font(.caption2).foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Capsule().fill(Theme.card))
        .overlay(Capsule().strokeBorder(Theme.stroke))
        .accessibilityElement(children: .combine)
    }
}

/// Control −/+ con valor grande en el centro.
struct StepperPill: View {
    let label: String
    let value: String
    var unit: String = ""
    var onMinus: () -> Void
    var onPlus: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onMinus) {
                Image(systemName: "minus")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.card))
                    .overlay(Circle().strokeBorder(Theme.stroke))
            }
            .foregroundStyle(Theme.textPrimary)
            .accessibilityLabel("Menos \(label)")
            Spacer(minLength: 0)
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .font(.system(size: 24, weight: .semibold).monospacedDigit())
                        .contentTransition(.numericText())
                        .lineLimit(1).minimumScaleFactor(0.7)
                    if !unit.isEmpty {
                        Text(unit).font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
                    }
                }
                Text(label).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
            Button(action: onPlus) {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.inverse))
                    .foregroundStyle(Theme.onInverse)
            }
            .accessibilityLabel("Más \(label)")
        }
        .foregroundStyle(Theme.textPrimary)
        .padding(7)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.fill))
        .sensoryFeedback(.selection, trigger: value)
        .accessibilityElement(children: .contain)
    }
}

/// Botón circular (pausa, saltar, play).
struct CircleButton: View {
    let systemImage: String
    var filled = false
    var size: CGFloat = 52
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.32, weight: .semibold))
                .frame(width: size, height: size)
                .foregroundStyle(filled ? Theme.onInverse : Theme.textPrimary)
                .background(Circle().fill(filled ? Theme.inverse : Theme.fill))
        }
        .pressable()
        .accessibilityLabel(label)
    }
}
