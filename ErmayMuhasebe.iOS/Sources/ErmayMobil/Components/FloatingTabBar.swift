import SwiftUI

public enum MainTab: Int, CaseIterable {
    case dashboard = 0
    case cariler = 1
    case siparisler = 2
    case teklifler = 3
    case dahaFazla = 4
    
    public var title: String {
        switch self {
        case .dashboard: return "Ana Sayfa"
        case .cariler: return "Cariler"
        case .siparisler: return "Siparişler"
        case .teklifler: return "Teklifler"
        case .dahaFazla: return "Daha Fazla"
        }
    }
    
    public var icon: String {
        switch self {
        case .dashboard: return "square.grid.2x2.fill"
        case .cariler: return "person.2.fill"
        case .siparisler: return "bag.fill"
        case .teklifler: return "doc.text.fill"
        case .dahaFazla: return "ellipsis.circle.fill"
        }
    }
}

public struct FloatingTabBar: View {
    @Binding public var selectedTab: MainTab
    @ObservedObject private var themeManager = ThemeManager.shared
    
    public init(selectedTab: Binding<MainTab>) {
        self._selectedTab = selectedTab
    }
    
    public var body: some View {
        let accent = themeManager.currentTheme.accentColor
        HStack(spacing: 4) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                let isSelected = selectedTab == tab
                Button {
                    #if canImport(UIKit)
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    #endif
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) {
                        selectedTab = tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.icon)
                            .font(.system(size: isSelected ? 19 : 17, weight: isSelected ? .bold : .regular))
                            .foregroundColor(isSelected ? accent : Color.white.opacity(0.65))
                        
                        Text(tab.title)
                            .font(.system(size: 10, weight: isSelected ? .bold : .medium))
                            .foregroundColor(isSelected ? .white : Color.white.opacity(0.65))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(
                        Group {
                            if isSelected {
                                Capsule(style: .continuous)
                                    .fill(Color.white.opacity(0.18))
                                    .overlay(
                                        Capsule(style: .continuous)
                                            .stroke(Color.white.opacity(0.35), lineWidth: 0.8)
                                    )
                            }
                        }
                    )
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            ZStack {
                Capsule(style: .continuous)
                    .fill(.ultraThinMaterial)
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.16), Color.white.opacity(0.05)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.45), Color.white.opacity(0.14)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.45), radius: 16, x: 0, y: 8)
        .padding(.horizontal, 14)
        .padding(.bottom, 8)
    }
}

