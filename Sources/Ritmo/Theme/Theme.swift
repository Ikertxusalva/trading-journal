import SwiftUI
import UIKit

// MARK: - Tokens

/// Sistema de diseño de Ritmo: colores semánticos que se adaptan a claro/oscuro,
/// escala tipográfica, espaciados y radios. Toda la app usa solo estos valores.
enum Theme {
    // Superficies
    static let background = Color.dynamic(light: 0xF2F2F4, dark: 0x000000)
    static let card = Color.dynamic(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let cardHighlight = Color.dynamic(light: 0xFFFFFF, dark: 0x262628)
    static let fill = Color.dynamic(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.05, darkAlpha: 0.08)
    static let fillStrong = Color.dynamic(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.09, darkAlpha: 0.14)
    static let stroke = Color.dynamic(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.06, darkAlpha: 0.08)

    // Texto
    static let textPrimary = Color.dynamic(light: 0x0B0B0F, dark: 0xFFFFFF)
    static let textSecondary = Color.dynamic(light: 0x3C3C43, dark: 0xEBEBF5, lightAlpha: 0.62, darkAlpha: 0.62)
    static let textTertiary = Color.dynamic(light: 0x3C3C43, dark: 0xEBEBF5, lightAlpha: 0.32, darkAlpha: 0.32)
    /// Color "invertido": negro en modo claro, blanco en modo oscuro.
    static let inverse = Color.dynamic(light: 0x0B0B0F, dark: 0xFFFFFF)
    static let onInverse = Color.dynamic(light: 0xFFFFFF, dark: 0x0B0B0F)

    // Acentos por sección
    static let accent = Color.dynamic(light: 0x1E9E5A, dark: 0x9EEDB3)     // verde (éxito, "Activo")
    static let workout = Color.dynamic(light: 0x5E9B00, dark: 0xA3E635)    // lima
    static let calendar = Color.dynamic(light: 0x2F6BEA, dark: 0x73A8FF)   // azul
    static let reminder = Color.dynamic(light: 0xD9822B, dark: 0xFFB85C)   // ámbar
    static let habit = Color.dynamic(light: 0x7B5CE0, dark: 0xC79EFF)      // lavanda
    static let danger = Color.dynamic(light: 0xD93B45, dark: 0xFF7A85)

    static let palette: [Color] = [calendar, accent, reminder, habit, danger, workout]

    static func color(_ index: Int) -> Color {
        palette[((index % palette.count) + palette.count) % palette.count]
    }

    // Formas y espacios
    static let radius: CGFloat = 22
    static let padding: CGFloat = 20
    enum Space {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24, xxl: CGFloat = 32
    }

    // Tipografía (todas escalan con Dynamic Type)
    enum Font {
        static let largeTitle = SwiftUI.Font.system(.largeTitle, design: .rounded).weight(.bold)
        static let title = SwiftUI.Font.system(.title2, design: .rounded).weight(.bold)
        static let section = SwiftUI.Font.system(.title3, design: .rounded).weight(.semibold)
        static let headline = SwiftUI.Font.system(.headline, design: .rounded)
        static let body = SwiftUI.Font.system(.body)
        static let callout = SwiftUI.Font.system(.callout)
        static let caption = SwiftUI.Font.system(.caption)
        static let metric = SwiftUI.Font.system(.title2, design: .rounded).weight(.semibold).monospacedDigit()
    }
}

extension Color {
    /// Color que cambia según el modo claro/oscuro.
    static func dynamic(light: UInt32, dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

// MARK: - Tarjeta

struct CardModifier: ViewModifier {
    var padding: CGFloat = 18
    var radius: CGFloat = Theme.radius
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Theme.card)
                    .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.05), radius: 10, y: 4)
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

/// Círculos concéntricos difuminados (pantalla de Rutinas). Se atenúan en modo claro.
struct ConcentricBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack {
                ForEach(0..<4, id: \.self) { i in
                    let size = w * (0.7 + CGFloat(i) * 0.5)
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [Theme.inverse.opacity(0), Theme.inverse.opacity(scheme == .dark ? 0.07 : 0.035)],
                                center: .center, startRadius: 0, endRadius: size / 2
                            )
                        )
                        .frame(width: size, height: size)
                        .shadow(color: .black.opacity(scheme == .dark ? 0.8 : 0.06), radius: 30)
                }
            }
            .position(x: w * 0.2, y: w * 0.35)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

// MARK: - Cabeceras

struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(Theme.Font.largeTitle)
                .foregroundStyle(Theme.textPrimary)
            if let subtitle {
                Text(subtitle)
                    .font(Theme.Font.callout)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(Theme.Font.section)
                .foregroundStyle(Theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let trailing, let action {
                Button(action: action) {
                    HStack(spacing: 2) {
                        Text(trailing)
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold))
                    }
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

// MARK: - Laureles (SF Symbols)

struct LaurelTitle: View {
    let text: String
    var tint: Color = Theme.textTertiary
    var size: CGFloat = 20

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "laurel.leading")
                .font(.system(size: size * 1.7, weight: .regular))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: size, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Image(systemName: "laurel.trailing")
                .font(.system(size: size * 1.7, weight: .regular))
                .foregroundStyle(tint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

// MARK: - Anillo de progreso

struct ProgressRing: View {
    var progress: Double
    var lineWidth: CGFloat = 8
    var color: Color = Theme.inverse
    var track: Color = Theme.fill

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, progress)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
        }
        .accessibilityElement()
        .accessibilityLabel("Progreso")
        .accessibilityValue("\(Int(min(1, progress) * 100)) por ciento")
    }
}

// MARK: - Icono en insignia

struct IconBadge: View {
    let systemName: String
    var tint: Color
    var size: CGFloat = 40
    var filled = false

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(filled ? Theme.onInverse : tint)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                    .fill(filled ? tint : tint.opacity(0.15))
            )
            .accessibilityHidden(true)
    }
}

// MARK: - Chip

struct Chip: View {
    let title: String
    var systemImage: String? = nil
    var selected = false
    var tint: Color = Theme.inverse

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage {
                Image(systemName: systemImage).font(.caption2.weight(.semibold))
            }
            if !title.isEmpty {
                Text(title).font(.caption.weight(.semibold))
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 7)
        .foregroundStyle(selected ? Theme.onInverse : Theme.textPrimary)
        .background(Capsule().fill(selected ? tint : Theme.fill))
        .contentShape(Capsule())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Botones

struct PrimaryButton: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = Theme.inverse
    var foreground: Color = Theme.onInverse
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.headline)
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(Capsule().fill(tint))
            .contentShape(Capsule())
        }
        .pressable()
    }
}

struct SecondaryButton: View {
    let title: String
    var systemImage: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(Capsule().fill(Theme.fill))
            .contentShape(Capsule())
        }
        .pressable()
    }
}

// MARK: - Estado vacío

/// Estado vacío con borde discontinuo y, opcionalmente, una acción clara.
struct DashedEmptyState: View {
    let text: String
    var systemImage: String? = nil
    var height: CGFloat = 170
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 12) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(Theme.textTertiary)
            }
            Text(text)
                .font(.system(.body, design: .rounded).weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .foregroundStyle(Theme.onInverse)
                        .background(Capsule().fill(Theme.inverse))
                }
                .pressable()
            }
        }
        .padding()
        .frame(maxWidth: .infinity, minHeight: height)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                .foregroundStyle(Theme.textTertiary)
        )
    }
}

// MARK: - Toast con deshacer

struct ToastView: View {
    let toast: Toast
    var onUndo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: toast.icon)
                .foregroundStyle(Theme.onInverse.opacity(0.8))
            Text(toast.message)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.onInverse)
                .lineLimit(2)
            Spacer(minLength: 0)
            if toast.undo != nil {
                Button("Deshacer", action: onUndo)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(Capsule().fill(Theme.inverse))
        .shadow(color: .black.opacity(0.25), radius: 16, y: 6)
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
    }
}
