import SwiftUI

struct MoreModuleItem: Identifiable {
    let id = UUID()
    let title: String
    let icon: String
    let color: Color
    let destination: AnyView
}

private enum MoreDeepLinkDestination {
    case fatura(Fatura)
    case vadeTakip
    case cari(CariKart)
    case siparis(Siparis)
    case teklif(Teklif)
    case kanban(String?)
    case finans(String)
    case stok(String?)
    case musteriTakipDetay(MusteriTakipKlasor, String?)
}

public struct MoreStackView: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    @ObservedObject private var notificationRouter = NotificationRouter.shared

    @State private var deepLinkDestination: MoreDeepLinkDestination? = nil
    @State private var isDeepLinkPresented: Bool = false

    public init() {}
    
    private var menuItems: [MoreModuleItem] {
        [
            MoreModuleItem(title: "Faturalar", icon: "doc.text.fill", color: Color(hex: "30D158"), destination: AnyView(FaturalarView().enableSwipeBack())),
            MoreModuleItem(title: "Stoklar", icon: "shippingbox.fill", color: Color(hex: "0A84FF"), destination: AnyView(StoklarView().enableSwipeBack())),
            MoreModuleItem(title: "Müşteri Takip", icon: "folder.fill", color: Color(hex: "3B82F6"), destination: AnyView(MusteriTakipView().enableSwipeBack())),
            MoreModuleItem(title: "Finans", icon: "creditcard.fill", color: Color(hex: "FF416C"), destination: AnyView(FinansView())),
            MoreModuleItem(title: "Vade Takibi", icon: "calendar", color: Color(hex: "8B5CF6"), destination: AnyView(VadeTakipView().enableSwipeBack())),
            MoreModuleItem(title: "Raporlar", icon: "chart.pie.fill", color: Color(hex: "0061FF"), destination: AnyView(RaporlarView().enableSwipeBack())),
            MoreModuleItem(title: "Görev Panosu", icon: "square.grid.2x2.fill", color: Color(hex: "00FF87"), destination: AnyView(KanbanView().enableSwipeBack())),
            MoreModuleItem(title: "Hesap Makinası", icon: "plus.forwardslash.minus", color: Color(hex: "0D9488"), destination: AnyView(MaliyetHesaplamaView().enableSwipeBack())),
            MoreModuleItem(title: "Araçlar", icon: "wrench.and.screwdriver.fill", color: Color(hex: "F59E0B"), destination: AnyView(AraclarView())),
            MoreModuleItem(title: "Ayarlar", icon: "gearshape.fill", color: Color(hex: "94A3B8"), destination: AnyView(AyarlarView()))
        ]
    }
    
    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassWallpaperView(theme: themeManager.currentTheme)
                
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        // Header
                        Text("Diğer Modüller")
                            .font(.system(size: 24, weight: .heavy))
                            .foregroundColor(AppTheme.textPrimary)
                            .padding(.horizontal, 20)
                            .padding(.top, 16)
                        
                        // Menü Kartı (Exact 10 Items from DahaFazlaScreen.tsx)
                        VStack(spacing: 0) {
                            ForEach(Array(menuItems.enumerated()), id: \.element.id) { index, item in
                                NavigationLink(destination: item.destination) {
                                    HStack(spacing: 14) {
                                        ZStack {
                                            RoundedRectangle(cornerRadius: 12)
                                                .fill(item.color.opacity(0.15))
                                                .frame(width: 38, height: 38)
                                            Image(systemName: item.icon)
                                                .font(.system(size: 18, weight: .semibold))
                                                .foregroundColor(item.color)
                                        }
                                        
                                        Text(item.title)
                                            .font(.system(size: 15, weight: .semibold))
                                            .foregroundColor(Color(hex: "E2E8F0"))
                                        
                                        Spacer()
                                        
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(Color(hex: "64748B"))
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 13)
                                }
                                
                                if index < menuItems.count - 1 {
                                    Divider()
                                        .background(Color.white.opacity(0.06))
                                        .padding(.leading, 68)
                                }
                            }
                        }
                        .liquidGlassCard(cornerRadius: 22, rimOpacity: 0.32)
                        .padding(.horizontal, 16)
                        
                        Spacer().frame(height: 100)
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $isDeepLinkPresented) {
                deepLinkDestinationView
            }
        }
        .onAppear {
            if let route = notificationRouter.pendingRoute {
                handlePendingRoute(route)
            }
        }
        .onChange(of: notificationRouter.pendingRoute) { route in
            if let route = route {
                handlePendingRoute(route)
            }
        }
    }

    @ViewBuilder
    private var deepLinkDestinationView: some View {
        switch deepLinkDestination {
        case .fatura(let fatura):
            FaturaDetailView(fatura: fatura).enableSwipeBack()
        case .vadeTakip:
            VadeTakipView().enableSwipeBack()
        case .cari(let cari):
            CariDetailView(cari: cari).enableSwipeBack()
        case .siparis(let siparis):
            SiparisDetailView(siparis: siparis).enableSwipeBack()
        case .teklif(let teklif):
            TeklifDetailView(teklif: teklif).enableSwipeBack()
        case .kanban(let gorevId):
            KanbanView(initialGorevId: gorevId).enableSwipeBack()
        case .finans(let tab):
            FinansView(initialTab: tab)
        case .stok(let stokId):
            StoklarView(initialStokId: stokId).enableSwipeBack()
        case .musteriTakipDetay(let klasor, let initialTab):
            MusteriTakipDetayView(klasor: klasor, initialTab: initialTab).enableSwipeBack()
        case .none:
            EmptyView()
        }
    }

    private func presentDestination(_ resolved: MoreDeepLinkDestination) {
        if isDeepLinkPresented {
            isDeepLinkPresented = false
            deepLinkDestination = resolved
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                isDeepLinkPresented = true
            }
        } else {
            deepLinkDestination = resolved
            isDeepLinkPresented = true
        }
    }

    private func handlePendingRoute(_ route: NotificationRoute) {
        notificationRouter.clearRoute()

        Task {
            let resolved: MoreDeepLinkDestination?
            switch route {
            case .vadeTakip:
                resolved = .vadeTakip

            case .kanban(let gorevId):
                resolved = .kanban(gorevId)

            case .finans(let tab):
                resolved = .finans(tab)

            case .stokDetail(let stokId):
                resolved = .stok(stokId)

            case .faturaDetail(let id):
                if let cached = DataStore.shared.faturalar.first(where: { $0.id == id || $0.uuid == id }) {
                    resolved = .fatura(cached)
                } else {
                    let key = Int(id) != nil ? "id" : "uuid"
                    let fetched: [Fatura] = (try? await SupabaseService.shared.fetch(from: "faturalar", filters: [key: "eq.\(id)"], limit: 1)) ?? []
                    if let f = fetched.first {
                        resolved = .fatura(f)
                    } else {
                        resolved = .vadeTakip
                    }
                }

            case .cariDetail(let id):
                if let cached = DataStore.shared.cariler.first(where: { $0.id == id || $0.syncGuid == id }) {
                    resolved = .cari(cached)
                } else {
                    let key = Int(id) != nil ? "id" : "uuid"
                    let fetched: [CariKart] = (try? await SupabaseService.shared.fetch(from: "cariler", filters: [key: "eq.\(id)"], limit: 1)) ?? []
                    if let c = fetched.first {
                        resolved = .cari(c)
                    } else {
                        resolved = .vadeTakip
                    }
                }

            case .siparisDetail(let id):
                let key = Int(id) != nil ? "id" : "uuid"
                let fetched: [Siparis] = (try? await SupabaseService.shared.fetch(from: "siparisler", filters: [key: "eq.\(id)"], limit: 1)) ?? []
                resolved = fetched.first.map { .siparis($0) }

            case .teklifDetail(let id):
                let key = Int(id) != nil ? "id" : "uuid"
                let fetched: [Teklif] = (try? await SupabaseService.shared.fetch(from: "teklifler", filters: [key: "eq.\(id)"], limit: 1)) ?? []
                resolved = fetched.first.map { .teklif($0) }

            case .musteriTakipDetay(let klasorId, let initialTab):
                if let cached = DataStore.shared.mtKlasorler.first(where: {
                    !($0.isDeleted ?? false) &&
                    (String($0.id) == klasorId || ($0.uuid?.caseInsensitiveCompare(klasorId) == .orderedSame))
                }) {
                    resolved = .musteriTakipDetay(cached, initialTab)
                } else {
                    let key = Int(klasorId) != nil ? "id" : "uuid"
                    let fetched: [MusteriTakipKlasor] = (try? await SupabaseService.shared.fetch(from: "musteri_takip_klasorler", filters: [key: "eq.\(klasorId)"], limit: 1)) ?? []
                    resolved = fetched.first.map { .musteriTakipDetay($0, initialTab) }
                }
            }

            if let resolved = resolved {
                await MainActor.run {
                    presentDestination(resolved)
                }
            }
        }
    }
}
