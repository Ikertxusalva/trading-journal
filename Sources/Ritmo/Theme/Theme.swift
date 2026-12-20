import SwiftUI

/// Paleta y estilos de Ritmo. Fondo negro profundo, tarjetas grafito,
/// tipografía redondeada de sistema y un único acento por sección.
enum Theme {
    static let background = Color.black
    static let card = Color(red: 0.11, green: 0.11, blue: 0.12)
    static let cardHighlight = Color(red: 0.16, green: 0.16, blue: 0.17)
    static let stroke = Color.white.opacity(0.08)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.6)
    static let textTertiary = Color.white.opacity(0.35)

    static let accent = Color(red: 0.62, green: 0.93, blue: 0.70)      // verde menta ("Activo")
    static let workout = Color(red: 0.64, green: 0.90, blue: 0.21)     // lima energética
    static let calendar = Color(red: 0.45, green: 0.66, blue: 1.00)    // azul cielo
    static let reminder = Color(red: 1.00, green: 0.72, blue: 0.36)    // ámbar
    static let habit = Color(red: 0.78, green: 0.62, blue: 1.00)       // lavanda

    static let radius: CGFloat = 22
    static let padding: CGFloat = 20

    static let palette: [Color] = [
        Color(red: 0.45, green: 0.66, blue: 1.00),
        Color(red: 0.62, green: 0.93, blue: 0.70),
        Color(red: 1.00, green: 0.72, blue: 0.36),
        Color(red: 0.78, green: 0.62, blue: 1.00),
        Color(red: 1.00, green: 0.47, blue: 0.52),
        Color(red: 0.64, green: 0.90, blue: 0.21),
    ]

    static func color(_ index: Int) -> Color {
        palette[((index % palette.count) + palette.count) % palette.count]
    }
}

// MARK: - Tarjeta

struct CardModifier: ViewModifier {
    var padding: CGFloat = 18
    var radius: CGFloat = Theme.radius

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.cardHighlight, Theme.card],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.stroke, lineWidth: 1)
            )
    }
}

extension View {
    func card(padding: CGFloat = 18, radius: CGFloat = Theme.radius) -> some View {
        modifier(CardModifier(padding: padding, radius: radius))
    }

    /// Botón con ligero "press" al estilo iOS.
    func pressable() -> some View {
        buttonStyle(PressableStyle())
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Fondo de círculos concéntricos

/// Fondo con círculos concéntricos difuminados, como en la pantalla de Rutinas.
struct ConcentricBackground: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                ForEach(0..<4, id: \.self) { i in
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Color.white.opacity(0.0), Color.white.opacity(0.07)],
                                center: .center,
                                startRadius: 0,
                                endRadius: w * (0.35 + CGFloat(i) * 0.25)
                            )
                        )
                        .frame(width: w * (0.7 + CGFloat(i) * 0.5),
                               height: w * (0.7 + CGFloat(i) * 0.5))
                        .shadow(color: .black.opacity(0.8), radius: 30)
                }
            }
            .position(x: w * 0.25, y: w * 0.45)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Cabecera de sección

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            if let trailing, let action {
                Button(trailing, action: action)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

// MARK: - Laureles

/// Rama de laurel dibujada con hojas, usada en las tarjetas de retos.
struct LaurelBranch: View {
    var mirrored = false
    var color: Color = Color.white.opacity(0.45)

    var body: some View {
        Canvas { ctx, size in
            let leaves = 6
            let h = size.height
            let w = size.width
            // Tallo curvo
            var stem = Path()
            stem.move(to: CGPoint(x: w * 0.75, y: h))
            stem.addQuadCurve(to: CGPoint(x: w * 0.55, y: 0), control: CGPoint(x: w * 0.05, y: h * 0.5))
            ctx.stroke(stem, with: .color(color), lineWidth: 1.4)
            for i in 0..<leaves {
                let t = CGFloat(i) / CGFloat(leaves)
                let y = h * (0.92 - t * 0.85)
                let x = w * (0.62 - 0.38 * sin(t * .pi))
                let leaf = Path(ellipseIn: CGRect(x: -w * 0.16, y: -h * 0.045, width: w * 0.32, height: h * 0.09))
                let leftT = CGAffineTransform(translationX: x - w * 0.12, y: y).rotated(by: -.pi / 4)
                let rightT = CGAffineTransform(translationX: x + w * 0.12, y: y - h * 0.03).rotated(by: .pi / 4)
                ctx.fill(leaf.applying(leftT), with: .color(color))
                ctx.fill(leaf.applying(rightT), with: .color(color))
            }
        }
        .frame(width: 22, height: 44)
        .scaleEffect(x: mirrored ? -1 : 1, y: 1)
    }
}

struct LaurelTitle: View {
    let text: String
    var body: some View {
        HStack(spacing: 10) {
            LaurelBranch()
            Text(text)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
            LaurelBranch(mirrored: true)
        }
    }
}

// MARK: - Anillo de progreso

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 8
    var color: Color = .white
    var track: Color = Color.white.opacity(0.08)

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
        }
    }
}

// MARK: - Chip

struct Chip: View {
    let title: String
    var systemImage: String? = nil
    var selected = false
    var tint: Color = .white

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage).font(.caption2.weight(.semibold))
            }
            Text(title).font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .foregroundStyle(selected ? Color.black : Theme.textPrimary)
        .background(
            Capsule().fill(selected ? tint : Color.white.opacity(0.08))
        )
    }
}

// MARK: - Botón principal

struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = .white
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.headline)
            .foregroundStyle(.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Capsule().fill(tint))
        }
        .pressable()
    }
}

// MARK: - Estado vacío con borde discontinuo

struct DashedEmptyState: View {
    let text: String
    var height: CGFloat = 190

    var body: some View {
        Text(text)
            .font(.system(size: 17, weight: .medium, design: .rounded))
            .foregroundStyle(Theme.textPrimary)
            .multilineTextAlignment(.center)
            .padding()
            .frame(maxWidth: .infinity, minHeight: height)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                    .foregroundStyle(Color.white.opacity(0.3))
            )
    }
}
