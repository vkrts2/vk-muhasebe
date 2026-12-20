import SwiftUI

public struct CariVadeAgingBreakdown: Identifiable {
    public let id = UUID()
    public let evrakNo: String
    public let faturaTarihi: String
    public let vadeTarihi: String
    public let kalanTutar: Double
    public let gecikmeGun: Int
}

public struct CariVadeAgingCard: Identifiable {
    public let id: String
    public let cari: CariKart
    public let isAlacak: Bool
    public let isTersBakiye: Bool
    public let netBakiye: Double
    public let enEskiVadeTarihi: String
    public let gecikmeGun: Int // >0 gecikti, 0 bugün, <0 gün var
    public let kirilimlar: [CariVadeAgingBreakdown]
}

public struct VadeTakipView: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedTimeFilter: String = "Tümü"
    @State private var searchText: String = ""
    @State private var agingCards: [CariVadeAgingCard] = []
    @State private var expandedCariIds: Set<String> = []
    @State private var isLoading: Bool = false

    private let timeFilters = ["Tümü", "Gecikenler", "Müşteri Alacağı", "Tedarikçi Borcu"]

    public init() {}

    public var filteredCards: [CariVadeAgingCard] {
        agingCards.filter { card in
            if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !card.cari.unvan.localizedCaseInsensitiveContains(q) &&
                   !(card.cari.cariKodu ?? "").localizedCaseInsensitiveContains(q) {
                    return false
                }
            }
            switch selectedTimeFilter {
            case "Gecikenler":
                return !card.isTersBakiye && card.gecikmeGun > 0
            case "Müşteri Alacağı":
                return card.isAlacak && !card.isTersBakiye
            case "Tedarikçi Borcu":
                return !card.isAlacak && !card.isTersBakiye
            default:
                return true
            }
        }
    }

    private var toplamAlacak: Double {
        agingCards.filter { $0.isAlacak && !$0.isTersBakiye }.reduce(0.0) { $0 + $1.netBakiye }
    }

    private var toplamBorc: Double {
        agingCards.filter { !$0.isAlacak && !$0.isTersBakiye }.reduce(0.0) { $0 + $1.netBakiye }
    }

    private var gecikmisCariSayisi: Int {
        agingCards.filter { !$0.isTersBakiye && $0.gecikmeGun > 0 }.count
    }

    public var body: some View {
        ZStack {
            LiquidGlassWallpaperView(theme: themeManager.currentTheme)

            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Vade Takip (Cari FIFO)")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(AppTheme.textPrimary)
                        Text("Açık bakiye, gecikme günü ve fatura vade kırılımı")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textMuted)
                    }
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.top, 6)

                // Özet KPI
                HStack(spacing: 8) {
                    vadeKpi(title: "Müşteri Alacağı", value: AppFormatters.money(toplamAlacak), color: AppTheme.success)
                    vadeKpi(title: "Tedarikçi Borcu", value: AppFormatters.money(toplamBorc), color: AppTheme.danger)
                    vadeKpi(title: "Geciken Cari", value: "\(gecikmisCariSayisi)", color: AppTheme.warning)
                }
                .padding(.horizontal)

                // Arama
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(AppTheme.textMuted)
                    TextField("Cari ünvanı veya kodu ara...", text: $searchText)
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.textPrimary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(AppTheme.cardBackground)
                .cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.border, lineWidth: 1))
                .padding(.horizontal)

                // Filtreler
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(timeFilters, id: \.self) { filter in
                            let isSelected = selectedTimeFilter == filter
                            Button {
                                selectedTimeFilter = filter
                            } label: {
                                Text(filter)
                                    .font(.system(size: 12, weight: isSelected ? .bold : .medium))
                                    .foregroundColor(isSelected ? .white : AppTheme.textSecondary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(isSelected ? AppTheme.primary : AppTheme.cardBackground)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 10)
                                                    .stroke(isSelected ? AppTheme.primary : AppTheme.border, lineWidth: 1)
                                            )
                                    )
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                ScrollView {
                    LazyVStack(spacing: 10) {
                        if isLoading && filteredCards.isEmpty {
                            ProgressView("Vade yaşlandırma hesaplanıyor...")
                                .tint(AppTheme.primary)
                                .padding(.top, 40)
                        } else if filteredCards.isEmpty {
                            Text("Açık bakiyesi veya vadesi bekleyen cari bulunmuyor.")
                                .font(.system(size: 13))
                                .foregroundColor(AppTheme.textMuted)
                                .padding(.top, 40)
                        } else {
                            ForEach(filteredCards) { card in
                                renderCariCard(card)
                            }
                        }
                        Spacer().frame(height: 80)
                    }
                    .padding(.horizontal)
                }
                .refreshable {
                    await loadFifoVadeData()
                }
            }
        }
        .navigationBarHidden(true)
        .task {
            await loadFifoVadeData()
        }
        .onReceive(NotificationCenter.default.publisher(for: .supabaseRealtimeDataChanged)) { _ in
            Task {
                await loadFifoVadeData()
            }
        }
    }

    @ViewBuilder
    private func vadeKpi(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10, weight: .bold))
                .foregroundColor(AppTheme.textMuted)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13, weight: .heavy))
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(AppTheme.cardBackground)
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.border, lineWidth: 1))
    }

    @ViewBuilder
    private func renderCariCard(_ card: CariVadeAgingCard) -> some View {
        let isExpanded = expandedCariIds.contains(card.id)
        GlassCard(cornerRadius: 14, padding: 14) {
            VStack(spacing: 10) {
                HStack {
                    if card.isTersBakiye {
                        StatusBadge(
                            title: card.isAlacak ? "MÜŞTERİ AVANSI" : "ÖNDEN ÖDEME",
                            color: AppTheme.purple
                        )
                    } else {
                        StatusBadge(
                            title: card.isAlacak ? "MÜŞTERİ ALACAĞI" : "TEDARİKÇİ BORCU",
                            color: card.isAlacak ? AppTheme.success : AppTheme.danger
                        )
                    }

                    Spacer()

                    if !card.isTersBakiye {
                        if card.gecikmeGun > 0 {
                            StatusBadge(title: "\(card.gecikmeGun) GÜN GERİDE", color: AppTheme.danger)
                        } else if card.gecikmeGun == 0 {
                            StatusBadge(title: "VADESİ BUGÜN", color: AppTheme.warning)
                        } else {
                            StatusBadge(title: "\(abs(card.gecikmeGun)) GÜN VAR", color: AppTheme.info)
                        }
                    }
                }

                HStack(alignment: .bottom) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(card.cari.unvan)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(AppTheme.textPrimary)
                        Text("En Eski Vade: \(card.enEskiVadeTarihi) • \(card.kirilimlar.count) Açık Kalem")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textMuted)
                    }
                    Spacer()
                    Text(AppFormatters.money(card.netBakiye))
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundColor(card.isAlacak ? AppTheme.success : AppTheme.danger)
                }

                if isExpanded && !card.kirilimlar.isEmpty {
                    Divider().background(AppTheme.border)
                    VStack(spacing: 6) {
                        ForEach(card.kirilimlar) { br in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(br.evrakNo)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(AppTheme.textPrimary)
                                    Text("Vade: \(br.vadeTarihi)")
                                        .font(.system(size: 10))
                                        .foregroundColor(AppTheme.textMuted)
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(AppFormatters.money(br.kalanTutar))
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(AppTheme.textPrimary)
                                    Text(br.gecikmeGun > 0 ? "\(br.gecikmeGun) gün geride" : (br.gecikmeGun == 0 ? "Bugün" : "\(abs(br.gecikmeGun)) gün var"))
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundColor(br.gecikmeGun > 0 ? AppTheme.danger : AppTheme.info)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .padding(8)
                    .background(Color.white.opacity(0.03))
                    .cornerRadius(8)
                }

                Divider().background(AppTheme.border)

                HStack {
                    Button {
                        if isExpanded {
                            expandedCariIds.remove(card.id)
                        } else {
                            expandedCariIds.insert(card.id)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isExpanded ? "chevron.up" : "list.bullet.indent")
                            Text(isExpanded ? "Kırılımı Gizle" : "Vade Kırılımını Gör")
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AppTheme.primary)
                    }

                    Spacer()

                    Button {
                        sendWhatsAppReminder(for: card)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "message.fill")
                            Text("WhatsApp Hatırlat")
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: "25D366"))
                    }
                }
            }
        }
    }

    private func loadFifoVadeData() async {
        await MainActor.run { isLoading = true }
        let cariler: [CariKart] = (try? await SupabaseService.shared.fetchCariler()) ?? DataStore.shared.cariler
        let faturalar: [Fatura] = (try? await SupabaseService.shared.fetchFaturalar()) ?? DataStore.shared.faturalar
        let hareketler: [CariHareket] = (try? await SupabaseService.shared.fetch(from: "cari_hareketler", orderBy: "tarih.asc", limit: 10000)) ?? []

        let faturaById = Dictionary(uniqueKeysWithValues: faturalar.map { ($0.id, $0) })
        let faturaByNo = Dictionary(faturalar.map { ($0.faturaNo.uppercased(), $0) }, uniquingKeysWith: { first, _ in first })
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: Date())

        var built: [CariVadeAgingCard] = []

        for cari in cariler {
            let signedBal = cari.signedBakiye
            if abs(signedBal) <= 0.01 { continue }

            let cariHars = hareketler.filter { $0.cariId == cari.id }
            let isMusteri = !(cari.cariTuru ?? "").localizedCaseInsensitiveContains("tedarik") && !(cari.grup ?? "").localizedCaseInsensitiveContains("tedarik")
            let isAlacakSide = signedBal > 0
            let isTers = (isMusteri && signedBal < 0) || (!isMusteri && signedBal > 0)

            var openItems: [(evrak: String, tarih: Date, vade: Date, kalan: Double)] = []
            var totalPayments = 0.0

            let sortedHars = cariHars.sorted { ($0.tarih ?? "") < ($1.tarih ?? "") }
            for h in sortedHars {
                let hDate = AppFormatters.parseDate(String((h.tarih ?? "").prefix(10))) ?? todayStart
                let matchedFatura = h.faturaId.flatMap { faturaById[String($0)] }
                    ?? (h.belgeNo.flatMap { faturaByNo[$0.uppercased()] })
                let vadeDate = matchedFatura.flatMap { AppFormatters.parseDate(String(($0.vadeTarihi ?? $0.tarih).prefix(10))) }
                    ?? cal.date(byAdding: .day, value: cari.vadeGunu ?? 30, to: hDate)
                    ?? hDate

                if isAlacakSide {
                    if h.borc > 0 {
                        openItems.append((h.belgeNo ?? matchedFatura?.faturaNo ?? "Fatura", hDate, vadeDate, h.borc))
                    } else if h.alacak > 0 {
                        totalPayments += h.alacak
                    }
                } else {
                    if h.alacak > 0 {
                        openItems.append((h.belgeNo ?? matchedFatura?.faturaNo ?? "Fatura", hDate, vadeDate, h.alacak))
                    } else if h.borc > 0 {
                        totalPayments += h.borc
                    }
                }
            }

            // FIFO mahsup
            openItems.sort { $0.vade < $1.vade }
            var remainingPayment = totalPayments
            var kirilimlar: [CariVadeAgingBreakdown] = []

            for item in openItems {
                var kalan = item.kalan
                if remainingPayment > 0 {
                    let deducted = min(kalan, remainingPayment)
                    kalan -= deducted
                    remainingPayment -= deducted
                }
                if kalan > 0.01 {
                    let vadeStart = cal.startOfDay(for: item.vade)
                    let gecikme = cal.dateComponents([.day], from: vadeStart, to: todayStart).day ?? 0
                    kirilimlar.append(CariVadeAgingBreakdown(
                        evrakNo: item.evrak,
                        faturaTarihi: AppFormatters.shortDate.string(from: item.tarih),
                        vadeTarihi: AppFormatters.shortDate.string(from: item.vade),
                        kalanTutar: kalan,
                        gecikmeGun: gecikme
                    ))
                }
            }

            let oldest = kirilimlar.first
            let maxGecikme = oldest?.gecikmeGun ?? 0
            let oldestVadeStr = oldest?.vadeTarihi ?? AppFormatters.shortDate.string(from: todayStart)

            built.append(CariVadeAgingCard(
                id: cari.id,
                cari: cari,
                isAlacak: isAlacakSide,
                isTersBakiye: isTers,
                netBakiye: abs(signedBal),
                enEskiVadeTarihi: oldestVadeStr,
                gecikmeGun: maxGecikme,
                kirilimlar: kirilimlar
            ))
        }

        built.sort { $0.gecikmeGun > $1.gecikmeGun }

        await MainActor.run {
            self.agingCards = built
            self.isLoading = false
        }
    }

    private func sendWhatsAppReminder(for card: CariVadeAgingCard) {
        let msg = "Sayın \(card.cari.unvan), güncel \(AppFormatters.money(card.netBakiye)) bakiyenizin en eski vadesi \(card.enEskiVadeTarihi) tarihindedir. Bilgilerinize sunar, iyi çalışmalar dileriz."
        let encoded = msg.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "https://wa.me/?text=\(encoded)") {
            #if canImport(UIKit)
            UIApplication.shared.open(url)
            #endif
        }
    }
}
