import SwiftUI
import UIKit

// MARK: - Tokens

/// Sistema de diseño "Life OS 3": base monocroma de alto contraste (inspirada en
/// Vest Markets y Geist), un único verde de marca y color solo donde añade
/// significado. Superficies con borde hairline en lugar de sombras.
enum Theme {
    // Superficies
    static let background = Color.dynamic(light: 0xEEEEEE, dark: 0x0A0A0A)
    static let card = Color.dynamic(light: 0xFFFFFF, dark: 0x121413)
    static let cardHighlight = Color.dynamic(light: 0xF8F8F8, dark: 0x181B19)
    static let fill = Color.dynamic(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.045, darkAlpha: 0.07)
    static let fillStrong = Color.dynamic(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.12)
    static let stroke = Color.dynamic(light: 0xE1E1E1, dark: 0x262626)
    static let strokeStrong = Color.dynamic(light: 0xCFCFCF, dark: 0x3A3A3A)

    // Texto
    static let textPrimary = Color.dynamic(light: 0x0B0B0B, dark: 0xF2F2F2)
    static let textSecondary = Color.dynamic(light: 0x737373, dark: 0x9E9E9E)
    static let textTertiary = Color.dynamic(light: 0xA3A3A3, dark: 0x5E5E5E)
    /// Color "invertido": negro en modo claro, blanco en modo oscuro.
    static let inverse = Color.dynamic(light: 0x0B0B0B, dark: 0xF2F2F2)
    static let onInverse = Color.dynamic(light: 0xF8F8F8, dark: 0x0B0B0B)

    // Marca y señales
    static let brand = Color.dynamic(light: 0x194430, dark: 0x57BC8A)
    static let brandSoft = Color.dynamic(light: 0xDAE9E0, dark: 0x0E2A1C)
    static let positive = Color.dynamic(light: 0x00AB60, dark: 0x00D98F)
    static let warning = Color.dynamic(light: 0xC98F00, dark: 0xEFB300)
    static let info = Color.dynamic(light: 0x0077C6, dark: 0x3FA3F0)

    // Acentos por sección (contenidos, legibles en ambos modos)
    static let accent = positive
    static let workout = Color.dynamic(light: 0x008F76, dark: 0x2FD3A8)    // verde azulado
    static let calendar = info                                             // azul
    static let reminder = Color.dynamic(light: 0xCF752D, dark: 0xEE8545)   // naranja
    static let habit = Color.dynamic(light: 0x7A55C4, dark: 0xA88AE0)      // violeta
    static let danger = Color.dynamic(light: 0xDE1C4E, dark: 0xF0466F)

    static let palette: [Color] = [calendar, workout, reminder, habit, danger, warning]

    static func color(_ index: Int) -> Color {
        palette[((index % palette.count) + palette.count) % palette.count]
    }

    // Formas y espacios (base 4)
    static let radius: CGFloat = 16
    static let radiusControl: CGFloat = 10
    static let padding: CGFloat = 20
    enum Space {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24, xxl: CGFloat = 32
    }

    // Tipografía: sans neutra para UI, mono para metadatos y cifras pequeñas.
    enum Font {
        static let largeTitle = SwiftUI.Font.system(.largeTitle).weight(.semibold)
        static let title = SwiftUI.Font.system(.title2).weight(.semibold)
        static let section = SwiftUI.Font.system(.title3).weight(.semibold)
        static let headline = SwiftUI.Font.system(.headline)
        static let body = SwiftUI.Font.system(.body)
        static let callout = SwiftUI.Font.system(.callout)
        static let caption = SwiftUI.Font.system(.caption)
        static let metric = SwiftUI.Font.system(.title2).weight(.semibold).monospacedDigit()
        /// Etiquetas técnicas en mayúsculas: "SERIE", "HOY", "PNL".
        static let label = SwiftUI.Font.system(.caption2, design: .monospaced).weight(.medium)
        static let mono = SwiftUI.Font.system(.footnote, design: .monospaced)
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
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .background(shape.fill(Theme.card))
            .overlay(shape.strokeBorder(Theme.stroke, lineWidth: 1))
            // Brillo hairline arriba (bisel sutil, como las cards de Vest)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.07 : 0.0), .clear],
                                   startPoint: .top, endPoint: .center),
                    lineWidth: 1)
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

// MARK: - Fondo con trama de puntos

/// Trama de puntos sutil que se desvanece hacia abajo, con un halo de marca
/// muy tenue arriba. Se usa en las cabeceras de pantalla.
struct ConcentricBackground: View {
    var height: CGFloat = 420
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            Canvas { ctx, size in
                let step: CGFloat = 14
                let dot = Theme.inverse.opacity(scheme == .dark ? 0.16 : 0.13)
                var y: CGFloat = step / 2
                while y < size.height {
                    var x: CGFloat = step / 2
                    while x < size.width {
                        ctx.fill(Path(ellipseIn: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)), with: .color(dot))
                        x += step
                    }
                    y += step
                }
            }
            .frame(height: height)
            .mask(LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .top) {
                Ellipse()
                    .fill(RadialGradient(colors: [Theme.brand.opacity(scheme == .dark ? 0.22 : 0.10), .clear],
                                         center: .center, startRadius: 0, endRadius: 220))
                    .frame(width: 520, height: 300)
                    .offset(y: -90)
            }
            Spacer(minLength: 0)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - Cabeceras

struct ScreenHeader: View {
    let title: String
    var subtitle: String? = nil
    var eyebrow: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let eyebrow {
                MonoLabel(text: eyebrow)
            }
            Text(title)
                .font(.system(size: 36, weight: .semibold))
                .tracking(-1.2)
                .foregroundStyle(
                    LinearGradient(colors: [Theme.textPrimary, Theme.textPrimary.opacity(0.55)],
                                   startPoint: .leading, endPoint: .trailing)
                )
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

/// Etiqueta monoespaciada en mayúsculas para metadatos.
struct MonoLabel: View {
    let text: String
    var color: Color = Theme.textSecondary

    var body: some View {
        Text(text.uppercased())
            .font(Theme.Font.label)
            .tracking(0.6)
            .foregroundStyle(color)
    }
}

/// Cifra protagonista con decimales más pequeños: 76.4 → "76" + ".4".
struct BigNumber: View {
    let value: Double
    var decimals = 1
    var prefix = ""
    var suffix = ""
    var size: CGFloat = 34
    var color: Color = Theme.textPrimary

    var body: some View {
        let text = String(format: "%.\(decimals)f", value)
        let parts = text.split(separator: ".", maxSplits: 1).map(String.init)
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(prefix + parts[0])
                .font(.system(size: size, weight: .semibold).monospacedDigit())
                .tracking(-size * 0.03)
            if parts.count > 1 && decimals > 0 {
                Text("," + parts[1])
                    .font(.system(size: size * 0.58, weight: .semibold).monospacedDigit())
                    .opacity(0.7)
            }
            if !suffix.isEmpty {
                Text(" " + suffix)
                    .font(.system(size: size * 0.4, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .foregroundStyle(color)
        .contentTransition(.numericText())
    }
}

/// Barra segmentada (estilo "Account Health"): n segmentos, k encendidos.
struct SegmentedBar: View {
    var progress: Double
    var segments = 5
    var tint: Color = Theme.positive
    var height: CGFloat = 6

    var body: some View {
        let lit = Int((min(1, max(0, progress)) * Double(segments)).rounded(.up))
        HStack(spacing: 4) {
            ForEach(0..<segments, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(i < lit ? tint : Theme.fill)
            }
        }
        .frame(height: height)
        .animation(.spring(response: 0.4), value: lit)
        .accessibilityElement()
        .accessibilityLabel("Progreso")
        .accessibilityValue("\(Int(min(1, progress) * 100)) por ciento")
    }
}

/// Punto de estado con halo ("Online", "Activo").
struct StatusDot: View {
    var color: Color = Theme.positive
    var body: some View {
        Circle().fill(color).frame(width: 7, height: 7)
            .background(Circle().fill(color.opacity(0.25)).frame(width: 13, height: 13))
            .accessibilityHidden(true)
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
                .font(.system(size: size, weight: .semibold))
                .tracking(-0.4)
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
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .fill(filled ? tint : tint.opacity(0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(filled ? .clear : tint.opacity(0.22), lineWidth: 1)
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
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(selected ? tint : Theme.card))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(selected ? .clear : Theme.stroke))
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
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
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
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
                .font(.system(.body).weight(.medium))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .foregroundStyle(Theme.onInverse)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.inverse))
                }
                .pressable()
            }
        }
        .padding()
        .frame(maxWidth: .infinity, minHeight: height)
        .background(
            RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
                .strokeBorder(style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                .foregroundStyle(Theme.strokeStrong)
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
                    .foregroundStyle(Theme.positive)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.inverse))
        .shadow(color: .black.opacity(0.22), radius: 24, y: 10)
        .padding(.horizontal, 20)
        .accessibilityElement(children: .combine)
    }
}
