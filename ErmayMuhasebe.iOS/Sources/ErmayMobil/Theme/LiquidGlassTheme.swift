import SwiftUI

public enum MobileLiquidGlassTheme: String, CaseIterable, Identifiable {
    case tahoeClearNight = "tahoe_clear_night"
    case activityRings = "activity_rings"
    case visionOsSpatial = "vision_os_spatial"
    case obsidianChrome = "obsidian_chrome"
    case sheetPanorama = "sheet_panorama"
    case bentoTower = "bento_tower"
    case gaugeDial = "gauge_dial"
    case dynamicIsland = "dynamic_island"
    case cupertinoAurora = "cupertino_aurora"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .tahoeClearNight: return "Tahoe Clear Liquid Glass (Gece)"
        case .activityRings: return "Liquid Glass Activity (Halkalı)"
        case .visionOsSpatial: return "VisionOS Spatial Liquid Glass"
        case .obsidianChrome: return "Obsidian Chrome Liquid Glass"
        case .sheetPanorama: return "Cam Çekmece (Sheet Panorama)"
        case .bentoTower: return "Asimetrik Cam Bento Kule"
        case .gaugeDial: return "Cam Kadran (Gauge Liquid Glass)"
        case .dynamicIsland: return "Dynamic Island Cam Panel"
        case .cupertinoAurora: return "Cupertino Aurora Glass"
        }
    }

    public var subtitle: String {
        switch self {
        case .tahoeClearNight: return "Derin safir aurora arka plan & şeffaf optik cam"
        case .activityRings: return "3 iç içe parlak hedef halkalı Liquid Glass"
        case .visionOsSpatial: return "Apple Vision Pro uzamsal cam & yüksek kenar ışığı"
        case .obsidianChrome: return "Siyah titanyum & krom kenar parıltılı cam"
        case .sheetPanorama: return "Üstte dalgalı canlı grafik, altta süzülen cam çekmece"
        case .bentoTower: return "Solda 2 kat yüksek Net/Hedef kulesi, sağda KPI mozaikleri"
        case .gaugeDial: return "Merkezde yarı saydam hedef kadranı & yuvarlak küreler"
        case .dynamicIsland: return "Üstte genişletilmiş canlı kur/ciro Dynamic Island paneli"
        case .cupertinoAurora: return "Turkuaz-mor kuzey ışığı arka plan & yarı mat cam"
        }
    }

    public var accentColor: Color {
        switch self {
        case .tahoeClearNight: return Color(hex: "38BDF8")
        case .activityRings: return Color(hex: "FA114F")
        case .visionOsSpatial: return Color(hex: "E2E8F0")
        case .obsidianChrome: return Color(hex: "60A5FA")
        case .sheetPanorama: return Color(hex: "7DD3FC")
        case .bentoTower: return Color(hex: "60A5FA")
        case .gaugeDial: return Color(hex: "38BDF8")
        case .dynamicIsland: return Color(hex: "2DD4BF")
        case .cupertinoAurora: return Color(hex: "2DD4BF")
        }
    }

    public var bgGradientColors: [Color] {
        switch self {
        case .tahoeClearNight:
            return [Color(hex: "091938"), Color(hex: "0F2C59"), Color(hex: "1E1B4B"), Color(hex: "050A18")]
        case .activityRings:
            return [Color(hex: "111827"), Color(hex: "0F172A"), Color(hex: "1E293B")]
        case .visionOsSpatial:
            return [Color(hex: "1E293B"), Color(hex: "334155"), Color(hex: "0F172A")]
        case .obsidianChrome:
            return [Color(hex: "09090B"), Color(hex: "18181B"), Color(hex: "09090B")]
        case .sheetPanorama:
            return [Color(hex: "0369A1"), Color(hex: "0F172A"), Color(hex: "060A12")]
        case .bentoTower:
            return [Color(hex: "0F172A"), Color(hex: "1E3A8A"), Color(hex: "090D16")]
        case .gaugeDial:
            return [Color(hex: "0C1428"), Color(hex: "1E293B"), Color(hex: "090D16")]
        case .dynamicIsland:
            return [Color(hex: "091E2C"), Color(hex: "134E4A"), Color(hex: "041219")]
        case .cupertinoAurora:
            return [Color(hex: "08222B"), Color(hex: "132136"), Color(hex: "1E1B4B")]
        }
    }

    public var primaryOrbColor: Color {
        switch self {
        case .tahoeClearNight: return Color(hex: "0EA5E9")
        case .activityRings: return Color(hex: "FA114F")
        case .visionOsSpatial: return Color(hex: "CBD5E1")
        case .obsidianChrome: return Color(hex: "71717A")
        case .sheetPanorama: return Color(hex: "38BDF8")
        case .bentoTower: return Color(hex: "60A5FA")
        case .gaugeDial: return Color(hex: "38BDF8")
        case .dynamicIsland: return Color(hex: "2DD4BF")
        case .cupertinoAurora: return Color(hex: "2DD4BF")
        }
    }

    public var secondaryOrbColor: Color {
        switch self {
        case .tahoeClearNight: return Color(hex: "8B5CF6")
        case .activityRings: return Color(hex: "00D7FF")
        case .visionOsSpatial: return Color(hex: "38BDF8")
        case .obsidianChrome: return Color(hex: "3B82F6")
        case .sheetPanorama: return Color(hex: "2563EB")
        case .bentoTower: return Color(hex: "818CF8")
        case .gaugeDial: return Color(hex: "22C55E")
        case .dynamicIsland: return Color(hex: "0EA5E9")
        case .cupertinoAurora: return Color(hex: "818CF8")
        }
    }
}

@MainActor
public final class ThemeManager: ObservableObject {
    public static let shared = ThemeManager()
    private let themeKey = "ermay_ios_liquid_glass_theme"

    @Published public var currentTheme: MobileLiquidGlassTheme

    private init() {
        if let saved = UserDefaults.standard.string(forKey: themeKey),
           let parsed = MobileLiquidGlassTheme(rawValue: saved) {
            self.currentTheme = parsed
        } else {
            self.currentTheme = .tahoeClearNight
        }
    }

    public func setTheme(_ theme: MobileLiquidGlassTheme) {
        self.currentTheme = theme
        UserDefaults.standard.set(theme.rawValue, forKey: themeKey)
    }
}

public struct LiquidGlassWallpaperView: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    private let overrideTheme: MobileLiquidGlassTheme?

    public init(theme: MobileLiquidGlassTheme? = nil) {
        self.overrideTheme = theme
    }

    public var body: some View {
        let active = overrideTheme ?? themeManager.currentTheme
        ZStack {
            LinearGradient(
                colors: active.bgGradientColors,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            Circle()
                .fill(active.primaryOrbColor.opacity(0.32))
                .frame(width: 240, height: 240)
                .blur(radius: 55)
                .offset(x: -110, y: -220)

            Circle()
                .fill(active.secondaryOrbColor.opacity(0.28))
                .frame(width: 260, height: 260)
                .blur(radius: 65)
                .offset(x: 120, y: 180)
        }
        .ignoresSafeArea()
    }
}

public struct LiquidGlassCardModifier: ViewModifier {
    public let cornerRadius: CGFloat
    public let rimOpacity: Double

    public func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.14),
                                    Color.white.opacity(0.03),
                                    Color.white.opacity(0.08)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(rimOpacity),
                                Color.white.opacity(0.10),
                                Color.white.opacity(rimOpacity * 0.6)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(color: Color.black.opacity(0.32), radius: 14, x: 0, y: 8)
    }
}

extension View {
    public func liquidGlassCard(cornerRadius: CGFloat = 24, rimOpacity: Double = 0.34) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, rimOpacity: rimOpacity))
    }
}
