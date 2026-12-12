import SharedKit
import SwiftUI
import UIKit

// MARK: - Sakura Cat Focus × one sec Design System

public enum SakuraTheme {
    /// Primary Sakura Blossom Pink (`#E55C8A`) matching `AccentColor.colorset` light mode.
    public static let sakuraPink = Color(red: 0.898, green: 0.361, blue: 0.541)
    /// Soft Sakura Petal (`#F7B2CA`).
    public static let sakuraBlush = Color(red: 0.969, green: 0.698, blue: 0.792)
    /// Primary OneSec Cyan (`#52D6EB`) matching `AccentColor.colorset` dark mode.
    public static let oneSecCyan = Color(red: 0.322, green: 0.839, blue: 0.922)
    /// Mint Sage for reclaimed time & streaks.
    public static let matchaMint = Color(red: 0.255, green: 0.745, blue: 0.569)
    /// Warm Amber for delayed / warning indicators.
    public static let warmAmber = Color(red: 0.945, green: 0.635, blue: 0.220)
    /// Strict Lock / Crimson alert.
    public static let strictCrimson = Color(red: 0.863, green: 0.239, blue: 0.322)

    public static var brandGradient: LinearGradient {
        LinearGradient(
            colors: [sakuraPink, oneSecCyan],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static var sakuraCardGradient: LinearGradient {
        LinearGradient(
            colors: [sakuraPink.opacity(0.16), oneSecCyan.opacity(0.12)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    public static func font(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .rounded,
        openDyslexic: Bool = false,
        scale: Double = 1.0
    ) -> Font {
        let scaledSize = size * CGFloat(max(0.85, min(2.4, scale)))
        if openDyslexic {
            // Falls back gracefully to rounded/monospaced accessible styling if OpenDyslexic OTF isn't bundled.
            return .custom("OpenDyslexic", size: scaledSize)
        }
        return .system(size: scaledSize, weight: weight, design: design)
    }

    public static func formatDuration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        }
        if minutes > 0 {
            return String(format: "%dm %02ds", minutes, secs)
        }
        return "\(secs)s"
    }

    public static func formatHoursMinutes(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }
}

// MARK: - Accessibility Environment Keys

private struct OpenDyslexicFontKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct SufficientContrastKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct SakuraReducedMotionKey: EnvironmentKey {
    static let defaultValue: Bool = false
}

private struct AccessibilityFontScaleKey: EnvironmentKey {
    static let defaultValue: Double = 1.0
}

extension EnvironmentValues {
    public var openDyslexicFont: Bool {
        get { self[OpenDyslexicFontKey.self] }
        set { self[OpenDyslexicFontKey.self] = newValue }
    }

    public var sufficientContrast: Bool {
        get { self[SufficientContrastKey.self] }
        set { self[SufficientContrastKey.self] = newValue }
    }

    public var sakuraReducedMotion: Bool {
        get { self[SakuraReducedMotionKey.self] }
        set { self[SakuraReducedMotionKey.self] = newValue }
    }

    public var accessibilityFontScale: Double {
        get { self[AccessibilityFontScaleKey.self] }
        set { self[AccessibilityFontScaleKey.self] = newValue }
    }
}

// MARK: - Liquid Glass Surface Modifier

public struct LiquidGlassCardModifier: ViewModifier {
    @Environment(\.sufficientContrast) private var sufficientContrast
    @Environment(\.colorScheme) private var colorScheme

    let cornerRadius: CGFloat
    let tint: Color?

    public init(cornerRadius: CGFloat = 20, tint: Color? = nil) {
        self.cornerRadius = cornerRadius
        self.tint = tint
    }

    public func body(content: Content) -> some View {
        content
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        if let tint {
                            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                                .fill(tint.opacity(sufficientContrast ? 0.18 : 0.09))
                        }
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [
                                        Color.white.opacity(sufficientContrast ? 0.65 : (colorScheme == .dark ? 0.24 : 0.60)),
                                        (tint ?? SakuraTheme.sakuraPink).opacity(sufficientContrast ? 0.55 : 0.22)
                                    ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: sufficientContrast ? 1.5 : 1.0
                            )
                    }
                    .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.07), radius: 14, x: 0, y: 6)
            }
    }
}

extension View {
    public func sakuraGlassCard(cornerRadius: CGFloat = 20, tint: Color? = nil) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, tint: tint))
    }

    public func sakuraAccessibleFont(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .rounded) -> some View {
        modifier(SakuraAccessibleFontModifier(size: size, weight: weight, design: design))
    }
}

private struct SakuraAccessibleFontModifier: ViewModifier {
    @Environment(\.openDyslexicFont) private var openDyslexic
    @Environment(\.accessibilityFontScale) private var scale

    let size: CGFloat
    let weight: Font.Weight
    let design: Font.Design

    func body(content: Content) -> some View {
        content.font(SakuraTheme.font(size: size, weight: weight, design: design, openDyslexic: openDyslexic, scale: scale))
    }
}

// MARK: - App Icon Preview Badge

public struct AppIconArtworkView: View {
    public let option: AppIconOption
    public let size: CGFloat

    public init(option: AppIconOption, size: CGFloat = 56) {
        self.option = option
        self.size = size
    }

    public var body: some View {
        Group {
            if UIImage(named: option.previewImageName) != nil {
                Image(option.previewImageName)
                    .resizable()
                    .scaledToFill()
            } else {
                fallbackArtwork
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var fallbackArtwork: some View {
        ZStack {
            switch option {
            case .sakuraCatFocus:
                LinearGradient(colors: [SakuraTheme.sakuraPink, SakuraTheme.sakuraBlush], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "cat.fill")
                    .font(.system(size: size * 0.45))
                    .foregroundStyle(.white)
            case .sakuraEmblem:
                LinearGradient(colors: [SakuraTheme.sakuraPink, SakuraTheme.oneSecCyan], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "camera.macro")
                    .font(.system(size: size * 0.45))
                    .foregroundStyle(.white)
            case .sakuraNight:
                LinearGradient(colors: [Color(red: 0.11, green: 0.09, blue: 0.18), SakuraTheme.sakuraPink.opacity(0.85)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "moon.stars.fill")
                    .font(.system(size: size * 0.45))
                    .foregroundStyle(.white)
            case .oneSecClassic:
                LinearGradient(colors: [SakuraTheme.oneSecCyan, Color.blue], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "circle.circle.fill")
                    .font(.system(size: size * 0.45))
                    .foregroundStyle(.white)
            }
        }
    }
}
