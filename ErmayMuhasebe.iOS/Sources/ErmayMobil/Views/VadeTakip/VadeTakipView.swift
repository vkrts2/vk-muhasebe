import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct VadeTakipView: View {
    @ObservedObject private var themeManager = ThemeManager.shared
    @State private var selectedFilter: String = "Tümü"
    @State private var searchText: String = ""
    @State private var summaries: [CariVadeSummary] = []
    @State private var isLoading: Bool = false
    @State private var isGeneratingPDF: Bool = false

    @State private var selectedBreakdownItem: CariVadeSummary? = nil
    @State private var selectedCariForEkstre: CariKart? = nil
    @State private var navigateToEkstre: Bool = false
    @State private var isResolvingCari: Bool = false
    @State private var pdfPreviewItem: PDFPreviewItem? = nil
    @State private var selectedCariIds: Set<String> = []

    private let filters: [String] = [
        "Tümü",
        "Müşteriler (Alacak)",
        "Tedarikçiler (Borç)",
        "Vadesi Geçmişler",
        "Vadesi Yaklaşanlar (0-30 Gün)",
        "Avans / Ters Bakiye"
    ]

    public init() {}

    public var filteredCards: [CariVadeSummary] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return summaries.filter { item in
            if !q.isEmpty {
                let matches = item.cariAdi.localizedCaseInsensitiveContains(q) ||
                              item.cariKod.localizedCaseInsensitiveContains(q) ||
                              item.tur.localizedCaseInsensitiveContains(q)
                if !matches { return false }
            }

            switch selectedFilter {
            case "Müşteriler (Alacak)":
                return item.badgeKind == "CustomerReceivable"
            case "Tedarikçiler (Borç)":
                return item.badgeKind == "SupplierDebt"
            case "Vadesi Geçmişler":
                return item.isOverdue
            case "Vadesi Yaklaşanlar (0-30 Gün)":
                return !item.isReverseBalance && item.gecikmeGunu <= 0 && item.gecikmeGunu >= -30
            case "Avans / Ters Bakiye":
                return item.isReverseBalance
            default:
                return true
            }
        }
    }

    private var musteriItems: [CariVadeSummary] {
        filteredCards.filter { $0.badgeKind == "CustomerReceivable" }
    }

    private var tedarikciItems: [CariVadeSummary] {
        filteredCards.filter { $0.badgeKind == "SupplierDebt" }
    }

    private var gecikmisItems: [CariVadeSummary] {
        filteredCards.filter { $0.isOverdue }
    }

    private var toplamAlacak: Double {
        musteriItems.reduce(0.0) { $0 + $1.acikBakiye }
    }

    private var toplamBorc: Double {
        tedarikciItems.reduce(0.0) { $0 + $1.acikBakiye }
    }

    private var gecikenAlacak: Double {
        musteriItems.filter { $0.vadesiGecmisTutar > 0 }.reduce(0.0) { $0 + $1.vadesiGecmisTutar }
    }

    private var gecikenBorc: Double {
        tedarikciItems.filter { $0.vadesiGecmisTutar > 0 }.reduce(0.0) { $0 + $1.vadesiGecmisTutar }
    }

    private var gecikmisAdet: Int {
        gecikmisItems.count
    }

    private var maxGecikmeGunu: Int {
        gecikmisItems.map(\.gecikmeGunu).max() ?? 0
    }

    private var alacakOzetText: String {
        let count = musteriItems.count
        if count == 0 { return "Borçlu müşteri yok" }
        if gecikenAlacak > 0 {
            return "\(count) müşteri · Vadesi Geçen: \(AppFormatters.money(gecikenAlacak))"
        }
        return "\(count) müşteri · Vadesi geçmiş yok"
    }

    private var borcOzetText: String {
        let count = tedarikciItems.count
        if count == 0 { return "Borçlu olunan tedarikçi yok" }
        if gecikenBorc > 0 {
            return "\(count) tedarikçi · Vadesi Geçen: \(AppFormatters.money(gecikenBorc))"
        }
        return "\(count) tedarikçi · Vadesi geçmiş yok"
    }

    private var gecikmeOzetText: String {
        if gecikmisAdet > 0 {
            return "En yüksek: \(maxGecikmeGunu) gün geride"
        }
        return "Vadesi geçmiş cari yok"
    }

    public var body: some View {
        ZStack {
            LiquidGlassWallpaperView(theme: themeManager.currentTheme)

            VStack(spacing: 12) {
                // Header + PDF & CSV & Refresh Actions
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cari Vade Takip")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(AppTheme.textPrimary)
                        Text("Müşteri alacakları, tedarikçi borçları ve FIFO açık bakiye")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.textMuted)
                            .lineLimit(1)
                    }
                    Spacer()

                    Button {
                        exportVadeCSV()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "tablecells.fill")
                            Text("CSV")
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(Color(hex: "D97706"))
                        .cornerRadius(8)
                    }
                    .disabled(filteredCards.isEmpty)

                    Button {
                        exportVadePDF()
                    } label: {
                        HStack(spacing: 4) {
                            if isGeneratingPDF {
                                ProgressView().tint(.white).scaleEffect(0.75)
                            } else {
                                Image(systemName: "doc.text.fill")
                            }
                            Text("PDF")
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(AppTheme.primary)
                        .cornerRadius(8)
                    }
                    .disabled(filteredCards.isEmpty || isGeneratingPDF)

                    Button {
                        Task { await loadFifoVadeData() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(AppTheme.primary)
                            .padding(8)
                            .background(AppTheme.cardBackground)
                            .cornerRadius(8)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.border, lineWidth: 1))
                    }
                }
                .padding(.horizontal)
                .padding(.top, 6)

                // 3 Desktop Parity KPI Cards (calculated from filteredCards)
                HStack(spacing: 8) {
                    vadeKpi(
                        title: "MÜŞTERİ ALACAKLARI",
                        value: AppFormatters.money(toplamAlacak),
                        subtitle: alacakOzetText,
                        color: AppTheme.success
                    )
                    vadeKpi(
                        title: "TEDARİKÇİ BORÇLARI",
                        value: AppFormatters.money(toplamBorc),
                        subtitle: borcOzetText,
                        color: AppTheme.danger
                    )
                    vadeKpi(
                        title: "VADESİ GEÇMİŞ CARİ",
                        value: "\(gecikmisAdet) Cari",
                        subtitle: gecikmeOzetText,
                        color: AppTheme.warning
                    )
                }
                .padding(.horizontal)

                // Search Bar
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(AppTheme.textMuted)
                    TextField("Cari ünvanı, kodu veya tür ara...", text: $searchText)
                        .font(.system(size: 13))
                        .foregroundColor(AppTheme.textPrimary)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(AppTheme.textMuted)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(AppTheme.cardBackground)
                .cornerRadius(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.border, lineWidth: 1))
                .padding(.horizontal)

                // 6 Desktop Parity Filters
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(filters, id: \.self) { filter in
                            let isSelected = selectedFilter == filter
                            Button {
                                selectedFilter = filter
                                HardwareService.shared.hapticSelection()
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

                // Data List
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
                            ForEach(filteredCards) { item in
                                renderCariCard(item)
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
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(isPresented: $navigateToEkstre) {
            if let cari = selectedCariForEkstre {
                CariDetailView(
                    cari: cari,
                    onUpdate: { _ in
                        Task { await loadFifoVadeData() }
                    },
                    onDelete: { _ in
                        Task { await loadFifoVadeData() }
                    }
                )
            }
        }
        .task {
            await loadFifoVadeData()
        }
        .onChange(of: DataStore.shared.currentFiscalYear) { _ in
            Task {
                await loadFifoVadeData()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .supabaseRealtimeDataChanged)) { _ in
            Task {
                await loadFifoVadeData()
            }
        }
        .sheet(item: $selectedBreakdownItem) { item in
            VadeBreakdownSheet(
                item: item,
                onGoToEkstre: {
                    selectedBreakdownItem = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        openCariEkstre(for: item)
                    }
                }
            )
        }
        .sheet(item: $pdfPreviewItem) { item in
            #if canImport(UIKit)
            PDFViewerModal(title: item.title, pdfData: item.data, fileName: item.fileName)
            #endif
        }
    }

    @ViewBuilder
    private func vadeKpi(title: String, value: String, subtitle: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(color)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13, weight: .heavy))
                .foregroundColor(AppTheme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(subtitle)
                .font(.system(size: 9))
                .foregroundColor(AppTheme.textMuted)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(color.opacity(0.08))
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(color.opacity(0.28), lineWidth: 1))
    }

    private func badgeColor(for badgeKind: String) -> Color {
        switch badgeKind {
        case "CustomerReceivable": return AppTheme.success
        case "SupplierDebt": return AppTheme.danger
        case "SupplierPrepayment": return AppTheme.info
        default: return AppTheme.purple
        }
    }

    private func statusColor(for statusKind: String) -> Color {
        switch statusKind {
        case "Overdue": return AppTheme.danger
        case "Today": return AppTheme.warning
        case "Upcoming": return AppTheme.info
        default: return AppTheme.purple
        }
    }

    @ViewBuilder
    private func renderCariCard(_ item: CariVadeSummary) -> some View {
        let tColor = badgeColor(for: item.badgeKind)
        let sColor = statusColor(for: item.statusKind)

        let isChecked = selectedCariIds.contains(item.id)
        GlassCard(cornerRadius: 14, padding: 14) {
            VStack(spacing: 10) {
                HStack {
                    Button {
                        if isChecked { selectedCariIds.remove(item.id) } else { selectedCariIds.insert(item.id) }
                    } label: {
                        Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                            .font(.system(size: 18))
                            .foregroundColor(isChecked ? AppTheme.primary : AppTheme.textMuted)
                    }
                    StatusBadge(title: item.tur, color: tColor)
                    Spacer()
                    HStack(spacing: 5) {
                        Circle()
                            .fill(sColor)
                            .frame(width: 7, height: 7)
                        Text(item.durumText)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(sColor)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(sColor.opacity(0.12))
                    .cornerRadius(6)
                }

                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        NavigationLink(destination: ekstreDestination(for: item)) {
                            Text(item.cariAdi)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(Color(hex: "60A5FA"))
                                .multilineTextAlignment(.leading)
                        }

                        if !item.kirilimOzetText.isEmpty {
                            Text(item.kirilimOzetText)
                                .font(.system(size: 10.5))
                                .foregroundColor(AppTheme.textSecondary)
                                .lineLimit(2)
                        }

                        HStack(spacing: 8) {
                            Text("En Eski Vade: \(AppFormatters.shortDate.string(from: item.enEskiAcikVadeTarihi))")
                            Text("·")
                            Text("Son İşlem: \(item.sonOdemeText)")
                        }
                        .font(.system(size: 10))
                        .foregroundColor(AppTheme.textMuted)
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 3) {
                        Text(AppFormatters.money(item.acikBakiye))
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundColor(tColor)
                        Text(item.altBilgiText)
                            .font(.system(size: 9.5))
                            .foregroundColor(AppTheme.textMuted)
                            .multilineTextAlignment(.trailing)
                    }
                }

                Divider().background(AppTheme.border)

                HStack(spacing: 10) {
                    Button {
                        selectedBreakdownItem = item
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "calendar")
                            Text("Dağılım")
                        }
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(AppTheme.warning)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppTheme.warning.opacity(0.14))
                        .cornerRadius(8)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.warning.opacity(0.35), lineWidth: 1))
                    }

                    NavigationLink(destination: ekstreDestination(for: item)) {
                        HStack(spacing: 5) {
                            Text("Ekstre")
                            Image(systemName: "arrow.right")
                        }
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(AppTheme.info)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(AppTheme.info.opacity(0.14))
                        .cornerRadius(8)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(AppTheme.info.opacity(0.35), lineWidth: 1))
                    }

                    Spacer()

                    Button {
                        sendWhatsAppReminder(for: item)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "message.fill")
                            Text("WhatsApp")
                        }
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: "25D366"))
                    }
                }
            }
        }
    }

    private func resolvedLocalCari(for item: CariVadeSummary) -> CariKart {
        let baseCari = item.cari
        if let storeMatch = DataStore.shared.cariler.first(where: {
            $0.id == baseCari.id ||
            (!(baseCari.syncGuid ?? "").isEmpty && $0.syncGuid == baseCari.syncGuid)
        }) {
            return storeMatch
        }
        return baseCari
    }

    @ViewBuilder
    private func ekstreDestination(for item: CariVadeSummary) -> some View {
        CariDetailView(
            cari: resolvedLocalCari(for: item),
            onUpdate: { _ in
                Task { await loadFifoVadeData() }
            },
            onDelete: { _ in
                Task { await loadFifoVadeData() }
            }
        )
    }

    private func openCariEkstre(for item: CariVadeSummary) {
        guard !isResolvingCari else { return }
        let baseCari = item.cari
        if let storeMatch = DataStore.shared.cariler.first(where: {
            $0.id == baseCari.id ||
            (!(baseCari.syncGuid ?? "").isEmpty && $0.syncGuid == baseCari.syncGuid)
        }) {
            let needsRemote = storeMatch.riskLimiti == nil &&
                storeMatch.telefon == nil &&
                storeMatch.email == nil &&
                storeMatch.vergiNo == nil &&
                storeMatch.adres == nil
            if !needsRemote {
                selectedCariForEkstre = storeMatch
                navigateToEkstre = true
                return
            }
        }

        let hasLocalDetails = baseCari.riskLimiti != nil ||
            baseCari.telefon != nil ||
            baseCari.email != nil ||
            baseCari.vergiNo != nil ||
            baseCari.vergiDairesi != nil ||
            baseCari.adres != nil

        if hasLocalDetails {
            selectedCariForEkstre = baseCari
            navigateToEkstre = true
            return
        }

        isResolvingCari = true
        Task {
            let filterKey = Int(baseCari.id) != nil ? "id" : "uuid"
            let fetched: [CariKart]? = try? await SupabaseService.shared.fetch(
                from: "cariler",
                filters: [filterKey: "eq.\(baseCari.id)"],
                limit: 1
            )
            await MainActor.run {
                self.isResolvingCari = false
                self.selectedCariForEkstre = fetched?.first ?? baseCari
                self.navigateToEkstre = true
            }
        }
    }

    private func loadFifoVadeData() async {
        await MainActor.run { isLoading = true }

        async let carilerTask: [CariKart]? = try? await SupabaseService.shared.fetchCariler()
        async let hareketlerTask: [CariHareket]? = try? await SupabaseService.shared.fetch(from: "cari_hareketler", orderBy: "tarih.asc", limit: 10000)
        async let faturalarTask: [Fatura]? = try? await SupabaseService.shared.fetchFaturalar()

        let fetchedCariler = await carilerTask
        let fetchedHareketler = await hareketlerTask
        let fetchedFaturalar = await faturalarTask

        let cariler = fetchedCariler ?? DataStore.shared.cariler
        let hareketler = fetchedHareketler ?? []
        let faturalar = fetchedFaturalar ?? DataStore.shared.faturalar

        let computed = CariVadeAgingService.calculate(
            cariler: cariler,
            hareketler: hareketler,
            faturalar: faturalar
        )

        await MainActor.run {
            self.summaries = computed
            self.isLoading = false
        }
    }

    private func exportVadePDF() {
        #if canImport(UIKit)
        let selected = filteredCards.filter { selectedCariIds.contains($0.id) }
        let targetList = selected.isEmpty ? filteredCards : selected
        guard !targetList.isEmpty else { return }

        Task { @MainActor in
            isGeneratingPDF = true
            let headers = [
                "Tür", "Cari Kodu", "Cari Ünvanı", "En Eski Vade",
                "Son Tahsilat / Ödeme", "Toplam Kalan", "Vadesi Geçmiş",
                "Vade Durumu", "Tarih Dağılımı"
            ]
            var rows: [[String]] = targetList.map { item in
                [
                    item.tur,
                    item.cariKod.isEmpty ? "CARİ-\(item.cariId)" : item.cariKod,
                    item.cariAdi,
                    AppFormatters.shortDate.string(from: item.enEskiAcikVadeTarihi),
                    item.sonOdemeText,
                    AppFormatters.money(item.acikBakiye),
                    AppFormatters.money(item.vadesiGecmisTutar),
                    item.durumText,
                    item.kirilimOzetText.isEmpty ? item.altBilgiText : item.kirilimOzetText
                ]
            }
            let sumKalan = targetList.reduce(0.0) { $0 + $1.acikBakiye }
            let sumGeciken = targetList.reduce(0.0) { $0 + $1.vadesiGecmisTutar }
            rows.append([
                "TOPLAM", "", "\(targetList.count) Cari", "", "",
                AppFormatters.money(sumKalan),
                AppFormatters.money(sumGeciken),
                "", ""
            ])
            let subtitle = "Filtre: \(selectedFilter) · \(targetList.count) Cari"
            let data: Data
            if let remote = await PDFService.shared.fetchRemoteGenericTablePDF(
                title: "CARİ VADE TAKİP RAPORU",
                headers: headers,
                rows: rows,
                subtitle: subtitle
            ) {
                data = remote
            } else {
                data = PDFService.shared.generateGenericReportPDF(
                    title: "CARİ VADE TAKİP RAPORU",
                    subtitle: subtitle,
                    headers: headers,
                    rows: rows
                )
            }
            isGeneratingPDF = false
            pdfPreviewItem = PDFPreviewItem(
                title: "Cari Vade Takip Raporu",
                data: data,
                fileName: "CariVadeRaporu_\(AppFormatters.isoDate.string(from: Date())).pdf"
            )
        }
        #endif
    }

    private func exportVadeCSV() {
        #if canImport(UIKit)
        let selected = filteredCards.filter { selectedCariIds.contains($0.id) }
        let targetList = selected.isEmpty ? filteredCards : selected
        guard !targetList.isEmpty else { return }

        let bom = "\u{FEFF}"
        let header = "Tür;Cari Kodu;Cari Adı;En Eski Açık Vade;Son Ödeme/Tahsilat;Toplam Kalan;Vadesi Geçmiş Tutar;Vade Durumu;Tarih Dağılımı;Detay\n"
        let csvRows = targetList.map { x in
            let safeAdi = x.cariAdi.replacingOccurrences(of: ";", with: ",")
            let safeKirilim = x.kirilimOzetText.replacingOccurrences(of: ";", with: ",")
            let safeAlt = x.altBilgiText.replacingOccurrences(of: ";", with: ",")
            return "\(x.tur);\(x.cariKod);\"\(safeAdi)\";\(AppFormatters.shortDate.string(from: x.enEskiAcikVadeTarihi));\(x.sonOdemeText);\(String(format: "%.2f", x.acikBakiye));\(String(format: "%.2f", x.vadesiGecmisTutar));\(x.durumText);\"\(safeKirilim)\";\"\(safeAlt)\""
        }.joined(separator: "\n")

        let fileName = "CariVadeTakip_\(AppFormatters.isoDate.string(from: Date())).csv"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        do {
            try (bom + header + csvRows).write(to: tempURL, atomically: true, encoding: .utf8)
            let av = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let rootVC = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController ?? windowScene.windows.first?.rootViewController {
                var topVC = rootVC
                while let presented = topVC.presentedViewController {
                    topVC = presented
                }
                if let popover = av.popoverPresentationController {
                    popover.sourceView = topVC.view
                    popover.sourceRect = CGRect(x: topVC.view.bounds.midX, y: topVC.view.bounds.midY, width: 0, height: 0)
                    popover.permittedArrowDirections = []
                }
                topVC.present(av, animated: true)
            }
        } catch {
            print("[VadeTakipView] CSV dışa aktarım hatası: \(error)")
        }
        #endif
    }

    private func sendWhatsAppReminder(for item: CariVadeSummary) {
        let phone = (item.cari.gsm ?? item.cari.telefon ?? "").filter { $0.isNumber }
        var formattedPhone = phone
        if formattedPhone.hasPrefix("0") {
            formattedPhone = "90" + formattedPhone.dropFirst()
        } else if !formattedPhone.hasPrefix("90") && !formattedPhone.isEmpty {
            formattedPhone = "90" + formattedPhone
        }

        let vadeStr = AppFormatters.shortDate.string(from: item.enEskiAcikVadeTarihi)
        let msg = "Sayın \(item.cariAdi), güncel \(AppFormatters.money(item.acikBakiye)) bakiyenizin en eski vadesi \(vadeStr) tarihindedir (\(item.durumText)). Bilgilerinize sunar, iyi çalışmalar dileriz."
        let encoded = msg.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlStr = !formattedPhone.isEmpty ? "https://wa.me/\(formattedPhone)?text=\(encoded)" : "https://wa.me/?text=\(encoded)"
        if let url = URL(string: urlStr) {
            #if canImport(UIKit)
            UIApplication.shared.open(url)
            #endif
        }
    }
}

private struct VadeBreakdownSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: CariVadeSummary
    let onGoToEkstre: () -> Void

    private var badgeColor: Color {
        switch item.badgeKind {
        case "CustomerReceivable": return AppTheme.success
        case "SupplierDebt": return AppTheme.danger
        case "SupplierPrepayment": return AppTheme.info
        default: return AppTheme.purple
        }
    }

    private func sliceStatusColor(_ statusKind: String) -> Color {
        switch statusKind {
        case "Overdue": return AppTheme.danger
        case "Today": return AppTheme.warning
        case "Upcoming": return AppTheme.info
        default: return AppTheme.purple
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: "09090B").ignoresSafeArea()

                VStack(spacing: 14) {
                    // Header Info
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            StatusBadge(title: item.tur, color: badgeColor)
                            Text("FIFO Açık Bakiye Tarih Dağılımı")
                                .font(.system(size: 12))
                                .foregroundColor(AppTheme.textMuted)
                        }
                        Text(item.cariAdi)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)

                    // 3 Summary Boxes (Desktop Parity)
                    HStack(spacing: 8) {
                        summaryBox(
                            title: "TOPLAM FATURA / BORÇ",
                            value: AppFormatters.money(item.toplamOlusanTutar),
                            accent: AppTheme.textSecondary
                        )
                        summaryBox(
                            title: "ÖDENEN / TAHSİL EDİLEN",
                            value: AppFormatters.money(item.toplamKapananTutar),
                            accent: AppTheme.success
                        )
                        summaryBox(
                            title: "AÇIK KALAN BAKİYE",
                            value: AppFormatters.money(item.acikBakiye),
                            accent: AppTheme.warning
                        )
                    }
                    .padding(.horizontal)

                    // FIFO Open Slices List
                    ScrollView {
                        LazyVStack(spacing: 8) {
                            ForEach(item.acikKalemler) { slice in
                                let sColor = sliceStatusColor(slice.statusKind)
                                VStack(spacing: 8) {
                                    HStack(alignment: .top) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(slice.evrakNo)
                                                .font(.system(size: 13, weight: .bold))
                                                .foregroundColor(.white)
                                            Text("Vade: \(AppFormatters.shortDate.string(from: slice.vadeTarihi)) · İşlem: \(AppFormatters.shortDate.string(from: slice.islemTarihi))")
                                                .font(.system(size: 10.5))
                                                .foregroundColor(AppTheme.textMuted)
                                        }
                                        Spacer()
                                        HStack(spacing: 5) {
                                            Circle().fill(sColor).frame(width: 6, height: 6)
                                            Text(slice.durumText)
                                                .font(.system(size: 10.5, weight: .bold))
                                                .foregroundColor(sColor)
                                        }
                                    }

                                    HStack {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text("Fatura Tutarı").font(.system(size: 9)).foregroundColor(AppTheme.textMuted)
                                            Text(AppFormatters.money(slice.orijinalTutar)).font(.system(size: 11.5, weight: .semibold)).foregroundColor(AppTheme.textSecondary)
                                        }
                                        Spacer()
                                        VStack(alignment: .center, spacing: 1) {
                                            Text("Kapanan").font(.system(size: 9)).foregroundColor(AppTheme.textMuted)
                                            Text(AppFormatters.money(slice.kapananTutar)).font(.system(size: 11.5, weight: .semibold)).foregroundColor(AppTheme.success)
                                        }
                                        Spacer()
                                        VStack(alignment: .trailing, spacing: 1) {
                                            Text("Kalan Açık").font(.system(size: 9)).foregroundColor(AppTheme.textMuted)
                                            Text(AppFormatters.money(slice.kalanTutar)).font(.system(size: 12.5, weight: .heavy)).foregroundColor(.white)
                                        }
                                    }
                                }
                                .padding(12)
                                .background(Color(hex: "121216"))
                                .cornerRadius(12)
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
                            }
                        }
                        .padding(.horizontal)
                    }

                    // Footer
                    VStack(spacing: 10) {
                        Text("Tahsilat ve ödemeler FIFO kuralıyla en eski vadeden başlayarak düşülür.")
                            .font(.system(size: 10.5))
                            .foregroundColor(AppTheme.textMuted)
                            .multilineTextAlignment(.center)

                        HStack(spacing: 10) {
                            Button {
                                onGoToEkstre()
                            } label: {
                                HStack(spacing: 6) {
                                    Text("Carinin Ekstresine Git")
                                    Image(systemName: "arrow.right")
                                }
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(AppTheme.primary)
                                .cornerRadius(10)
                            }

                            Button {
                                dismiss()
                            } label: {
                                Text("Kapat")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 18)
                                    .padding(.vertical, 12)
                                    .background(Color.white.opacity(0.1))
                                    .cornerRadius(10)
                            }
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 12)
                }
                .padding(.top, 12)
            }
            .navigationTitle("Vade Dağılımı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                        .foregroundColor(Color(hex: "60A5FA"))
                }
            }
        }
    }

    @ViewBuilder
    private func summaryBox(title: String, value: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 8.5, weight: .bold))
                .foregroundColor(accent)
                .lineLimit(2)
            Text(value)
                .font(.system(size: 13, weight: .heavy))
                .foregroundColor(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(accent.opacity(0.1))
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(accent.opacity(0.3), lineWidth: 1))
    }
}
