import SwiftUI

public struct CarilerView: View {
    @ObservedObject private var dataStore = DataStore.shared
    @State private var cariler: [CariKart] = []
    @State private var dbSearchResults: [CariKart]? = nil
    @State private var isLoading: Bool = false
    @State private var searchQuery: String = ""
    
    // Sıralama & Filtreleme Durumları (Desktop & CarilerScreen.tsx Exact Parity)
    @State private var sortByBakiye: Bool = false
    @State private var bakiyeSortDesc: Bool = true
    @State private var grupSortState: Int = 0 // 0: None, 1: Müşteri first, 2: Tedarikçi first
    @State private var selectedGrupFilter: String = "Tümü" // "Tümü" | "Müşteri" | "Tedarikçi"
    
    // Sheet Formu (Yeni Cari & Düzenle)
    @State private var showFormSheet: Bool = false
    @State private var editingCari: CariKart? = nil
    
    // Hızlı İşlem & Detay Yönlendirme
    @State private var detailTargetCari: CariKart? = nil
    @State private var navigateToCariDetail: Bool = false
    @State private var quickFaturaCari: CariKart? = nil
    @State private var quickFaturaTur: String = "Satış"
    @State private var showQuickFatura: Bool = false
    @State private var quickTxCari: CariKart? = nil
    @State private var quickTxType: String = "Tahsilat"
    @State private var showQuickTx: Bool = false
    @State private var pdfPreviewItem: PDFPreviewItem? = nil
    @State private var isGeneratingPDF: Bool = false
    
    // Rotating Apple icon colors
    private let iconColors: [Color] = [
        Color(hex: "FF9500"),
        Color(hex: "AF52DE"),
        Color(hex: "007AFF"),
        Color(hex: "34C759"),
        Color(hex: "FF2D55")
    ]
    
    public init() {}

    // Filtrelenmiş ve Sıralanmış Liste (SQLite Search Pushdown destekli)
    public var filteredCariler: [CariKart] {
        let baseList: [CariKart]
        if !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let pushedDown = dbSearchResults {
            baseList = pushedDown
        } else {
            baseList = !dataStore.cariler.isEmpty ? dataStore.cariler : cariler
        }
        var list = baseList.filter { c in
            if dbSearchResults == nil && !searchQuery.isEmpty {
                let composite = "\(c.unvan) \(c.cariKodu ?? "") \(c.yetkili ?? "") \(c.telefon ?? "") \(c.gsm ?? "") \(c.vergiNo ?? "")"
                if !composite.localizedCaseInsensitiveContains(searchQuery) { return false }
            }
            
            if selectedGrupFilter == "Müşteri" {
                return c.isMusteri
            }
            if selectedGrupFilter == "Tedarikçi" {
                return c.isTedarikci
            }
            return true
        }
        
        if sortByBakiye {
            list.sort { a, b in
                let netA = a.signedBakiye
                let netB = b.signedBakiye
                return bakiyeSortDesc ? (netB < netA) : (netA < netB)
            }
        } else if grupSortState == 1 {
            list.sort { a, b in
                let rankA = a.normalizedGroupRank
                let rankB = b.normalizedGroupRank
                if rankA != rankB { return rankA < rankB }
                return a.unvan.localizedCompare(b.unvan) == .orderedAscending
            }
        } else if grupSortState == 2 {
            list.sort { a, b in
                let rankA = (a.isTedarikci && !a.isMusteri) ? 0 : ((a.isMusteri && !a.isTedarikci) ? 1 : 2)
                let rankB = (b.isTedarikci && !b.isMusteri) ? 0 : ((b.isMusteri && !b.isTedarikci) ? 1 : 2)
                if rankA != rankB { return rankA < rankB }
                return a.unvan.localizedCompare(b.unvan) == .orderedAscending
            }
        } else {
            list.sort { a, b in a.unvan.localizedCompare(b.unvan) == .orderedAscending }
        }
        
        return list
    }
    
    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassWallpaperView()
                
                VStack(spacing: 12) {
                    // 1. Header (Standard Exact to CarilerScreen.tsx)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Cariler")
                                .font(.system(size: 24, weight: .heavy))
                                .foregroundColor(.white)
                                .tracking(-0.5)
                            Text("Müşteri ve Tedarikçi Listesi")
                                .font(.system(size: 13, weight: .medium))
                                .foregroundColor(Color(hex: "94A3B8"))
                        }
                        
                        Spacer()
                        
                        Button {
                            editingCari = nil
                            showFormSheet = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                    .font(.system(size: 13, weight: .bold))
                                Text("Yeni Cari")
                                    .font(.system(size: 13, weight: .bold))
                            }
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color(hex: "2563EB"))
                            .cornerRadius(10)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    
                    // 2. Search Box
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16))
                            .foregroundColor(Color(hex: "94A3B8"))
                        
                        TextField("Cari unvanı, kodu veya yetkili ara...", text: $searchQuery)
                            .font(.system(size: 14))
                            .foregroundColor(.white)
                        
                        if !searchQuery.isEmpty {
                            Button {
                                searchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(Color(hex: "94A3B8"))
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(hex: "121216"))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
                    .padding(.horizontal, 16)
                    
                    // 3. Kolon Başlıkları & Grup / Bakiye Sıralama Butonları
                    HStack {
                        Button {
                            sortByBakiye = false
                            grupSortState = 0
                            selectedGrupFilter = "Tümü"
                        } label: {
                            HStack(spacing: 4) {
                                Text("Ünvan / Cari")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(Color(hex: "8E8E93"))
                                if !sortByBakiye && grupSortState == 0 && selectedGrupFilter == "Tümü" {
                                    Text("(A-Z)")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(Color(hex: "3B82F6"))
                                }
                            }
                        }
                        
                        Spacer()
                        
                        HStack(spacing: 6) {
                            // Grup Sıralama / Filtreleme Butonu
                            Button {
                                if sortByBakiye { sortByBakiye = false }
                                grupSortState = (grupSortState + 1) % 3
                                HardwareService.shared.hapticSelection()
                            } label: {
                                HStack(spacing: 4) {
                                    Text(selectedGrupFilter != "Tümü" ? selectedGrupFilter : (grupSortState == 1 ? "Müşteri" : (grupSortState == 2 ? "Tedarikçi" : "Grup")))
                                        .font(.system(size: 11, weight: .bold))
                                    Image(systemName: grupSortState == 1 ? "arrow.up" : (grupSortState == 2 ? "arrow.down" : "arrow.up.arrow.down"))
                                        .font(.system(size: 9.5, weight: .bold))
                                }
                                .foregroundColor((grupSortState != 0 || selectedGrupFilter != "Tümü") ? Color(hex: "3B82F6") : Color(hex: "94A3B8"))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.05))
                                .cornerRadius(6)
                            }
                            
                            // Bakiye Sıralama Butonu
                            Button {
                                if grupSortState != 0 { grupSortState = 0 }
                                if !sortByBakiye {
                                    sortByBakiye = true
                                    bakiyeSortDesc = true
                                } else {
                                    bakiyeSortDesc.toggle()
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Text("Bakiye")
                                        .font(.system(size: 11, weight: .bold))
                                    if sortByBakiye {
                                        Text(bakiyeSortDesc ? "▼ (+/-)" : "▲ (-/+)").font(.system(size: 9))
                                    } else {
                                        Text("⇅").font(.system(size: 10))
                                    }
                                }
                                .foregroundColor(sortByBakiye ? Color(hex: "3B82F6") : Color(hex: "94A3B8"))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.05))
                                .cornerRadius(6)
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    
                    // 4. Liste
                    ScrollView(showsIndicators: false) {
                        LazyVStack(spacing: 8) {
                            if isLoading && cariler.isEmpty {
                                ProgressView()
                                    .tint(.white)
                                    .padding(.top, 40)
                            } else if filteredCariler.isEmpty {
                                Text("Hiç cari bulunamadı.")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(hex: "64748B"))
                                    .padding(.top, 40)
                            } else {
                                ForEach(Array(filteredCariler.enumerated()), id: \.element.id) { index, item in
                                    Button {
                                        detailTargetCari = item
                                        navigateToCariDetail = true
                                    } label: {
                                        renderAppleListRow(item: item, index: index)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button {
                                            detailTargetCari = item
                                            navigateToCariDetail = true
                                        } label: {
                                            Label("Cari Detay & Ekstre", systemImage: "person.text.rectangle")
                                        }
                                        Button {
                                            editingCari = item
                                            showFormSheet = true
                                        } label: {
                                            Label("Düzenle", systemImage: "square.and.pencil")
                                        }
                                        Divider()
                                        Button {
                                            quickFaturaCari = item
                                            quickFaturaTur = "Satış"
                                            showQuickFatura = true
                                        } label: {
                                            Label("Satış Faturası", systemImage: "arrow.up.right.square")
                                        }
                                        Button {
                                            quickFaturaCari = item
                                            quickFaturaTur = "Alış"
                                            showQuickFatura = true
                                        } label: {
                                            Label("Alış Faturası", systemImage: "arrow.down.left.square")
                                        }
                                        Button {
                                            quickTxCari = item
                                            quickTxType = "Tahsilat"
                                            showQuickTx = true
                                        } label: {
                                            Label("Tahsilat", systemImage: "plus.circle")
                                        }
                                        Button {
                                            quickTxCari = item
                                            quickTxType = "Ödeme"
                                            showQuickTx = true
                                        } label: {
                                            Label("Ödeme", systemImage: "minus.circle")
                                        }
                                        Divider()
                                        Button {
                                            openCariEkstrePDF(for: item, detayli: false)
                                        } label: {
                                            Label("Ekstre (PDF)", systemImage: "doc.text")
                                        }
                                        Button {
                                            openCariEkstrePDF(for: item, detayli: true)
                                        } label: {
                                            Label("Detaylı Ekstre (Resmi PDF)", systemImage: "doc.text.magnifyingglass")
                                        }
                                    }
                                }
                            }
                            
                            Spacer().frame(height: 110)
                        }
                        .padding(.horizontal, 16)
                    }
                    .refreshable {
                        await loadLiveCariler()
                    }
                }

                if isGeneratingPDF {
                    Color.black.opacity(0.4).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().tint(.white).scaleEffect(1.2)
                        Text("Ekstre PDF Hazırlanıyor...")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                    .background(Color(hex: "1E293B"))
                    .cornerRadius(16)
                }
            }
            .navigationBarHidden(true)
            .navigationDestination(isPresented: $navigateToCariDetail) {
                if let target = detailTargetCari {
                    CariDetailView(
                        cari: target,
                        onUpdate: { updated in
                            if let idx = cariler.firstIndex(where: {
                                $0.id == updated.id ||
                                ($0.syncGuid != nil && $0.syncGuid == updated.syncGuid) ||
                                ($0.cariKodu != nil && !$0.cariKodu!.isEmpty && $0.cariKodu == updated.cariKodu)
                            }) {
                                cariler[idx] = updated
                            }
                            cariler = deduplicatedCariler(cariler)
                        },
                        onDelete: { deleted in
                            let cariUuid = deleted.syncGuid ?? deleted.id
                            cariler.removeAll { $0.id == deleted.id || $0.syncGuid == cariUuid }
                            dataStore.cariler.removeAll { $0.id == deleted.id || $0.syncGuid == cariUuid }
                        }
                    )
                }
            }
            .sheet(isPresented: $showQuickFatura) {
                if let c = quickFaturaCari {
                    FaturaFormView(initialTur: quickFaturaTur, initialCari: c) { _ in
                        Task { await loadLiveCariler() }
                    }
                }
            }
            .sheet(isPresented: $showQuickTx) {
                if let c = quickTxCari {
                    CariTransactionDialogView(initialCari: c, transactionType: quickTxType) { _, _ in
                        Task { await loadLiveCariler() }
                    }
                }
            }
            .sheet(item: $pdfPreviewItem) { item in
                #if canImport(UIKit)
                PDFViewerModal(title: item.title, pdfData: item.data, fileName: item.fileName)
                #endif
            }
            .sheet(isPresented: $showFormSheet) {
                CariFormView(cariToEdit: editingCari) { saved in
                    if let idx = cariler.firstIndex(where: {
                        $0.id == saved.id ||
                        ($0.syncGuid != nil && $0.syncGuid == saved.syncGuid) ||
                        ($0.cariKodu?.isEmpty == false && $0.cariKodu == saved.cariKodu)
                    }) {
                        cariler[idx] = saved
                    } else {
                        cariler.insert(saved, at: 0)
                    }
                    cariler = deduplicatedCariler(cariler)
                    Task {
                        try? await Task.sleep(nanoseconds: 600_000_000)
                        await loadLiveCariler()
                    }
                }
            }
            .onChange(of: searchQuery) { _ in
                dbSearchResults = nil
            }
            .onReceive(NotificationCenter.default.publisher(for: .supabaseRealtimeDataChanged)) { _ in
                Task {
                    await loadLiveCariler()
                }
            }
            .onAppear {
                Task {
                    await loadLiveCariler()
                }
            }
        }
    }
    
    // MARK: - Safe Deduplication
    private func deduplicatedCariler(_ list: [CariKart]) -> [CariKart] {
        var seenIds = Set<String>()
        var seenGuids = Set<String>()
        var seenKodlar = Set<String>()
        var result: [CariKart] = []
        
        for item in list {
            let idKey = item.id.trimmingCharacters(in: .whitespacesAndNewlines)
            let guidKey = item.syncGuid?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let kodKey = item.cariKodu?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            
            let isDuplicate = (!idKey.isEmpty && seenIds.contains(idKey)) ||
                (!guidKey.isEmpty && seenGuids.contains(guidKey)) ||
                (!kodKey.isEmpty && seenKodlar.contains(kodKey))
            
            if !isDuplicate {
                if !idKey.isEmpty { seenIds.insert(idKey) }
                if !guidKey.isEmpty { seenGuids.insert(guidKey) }
                if !kodKey.isEmpty { seenKodlar.insert(kodKey) }
                result.append(item)
            }
        }
        return result
    }
    
    // MARK: - Live Supabase Sync (Cache-First via DataStore)
    private func loadLiveCariler() async {
        isLoading = dataStore.cariler.isEmpty
        await dataStore.loadCarilerCacheFirst(forceCloudRefresh: true)
        self.cariler = dataStore.cariler
        isLoading = false
    }
    
    // MARK: - Apple List Row Component (Exact Parity with CarilerScreen.tsx renderItem)
    private func renderAppleListRow(item: CariKart, index: Int) -> some View {
        let netBakiye = item.signedBakiye
        let isZero = abs(netBakiye) < 0.001
        let isAlacakli = netBakiye < -0.001
        let assignedColor = iconColors[index % iconColors.count]
        
        return HStack(spacing: 12) {
            // Colored Apple Rounded Box Icon
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(assignedColor)
                    .frame(width: 40, height: 40)
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(.white)
            }
            
            // Title & Subtitle
            VStack(alignment: .leading, spacing: 3) {
                Text(item.unvan)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                HStack(spacing: 6) {
                    Text("\(item.cariKodu ?? "CARI-000") • \(item.yetkili ?? "Yetkili Yok")")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: "8E8E93"))
                        .lineLimit(1)
                    
                    // Tag Badge
                    let isTed = item.isTedarikci
                    let badgeTitle = (item.isTedarikci && !item.isMusteri) ? "Tedarikçi" : ((item.isMusteri && !item.isTedarikci) ? "Müşteri" : (item.cariTuru ?? item.grup ?? "Müşteri"))
                    let badgeColor = isTed ? Color(hex: "FF9F0A") : Color(hex: "0A84FF")
                    Text(badgeTitle)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(badgeColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(badgeColor.opacity(0.12))
                        .cornerRadius(4)
                }
            }
            
            Spacer()
            
            // Value & Sub-value
            VStack(alignment: .trailing, spacing: 2) {
                Text(AppFormatters.money(abs(netBakiye)))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(isZero ? Color(hex: "8E8E93") : (isAlacakli ? Color(hex: "30D158") : Color(hex: "FF453A")))
                
                Text(isZero ? "Sıfır" : (isAlacakli ? "Alacak" : "Borç"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(isZero ? Color(hex: "8E8E93") : (isAlacakli ? Color(hex: "30D158") : Color(hex: "FF453A")))
            }
        }
        .padding(14)
        .background(Color(hex: "121216"))
        .cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func openCariEkstrePDF(for cari: CariKart, detayli: Bool) {
        #if canImport(UIKit)
        Task { @MainActor in
            isGeneratingPDF = true
            let hareketler: [CariHareket]
            if Int(cari.id) != nil {
                hareketler = (try? await SupabaseService.shared.fetchCariHareketler(cariId: cari.id)) ?? []
            } else {
                hareketler = (try? await SupabaseService.shared.fetch(
                    from: "cari_hareketler",
                    filters: ["cari_uuid": "eq.\(cari.id)"],
                    orderBy: "tarih.desc",
                    limit: 2000
                )) ?? []
            }
            let data = await PDFService.shared.fetchOrGenerateCariEkstrePDF(
                cari: cari,
                hareketler: hareketler.filter { !$0.isDeleted },
                detayli: detayli
            )
            isGeneratingPDF = false
            if let d = data {
                pdfPreviewItem = PDFPreviewItem(
                    title: detayli ? "\(cari.unvan) — Detaylı Ekstre" : "\(cari.unvan) — Ekstre",
                    data: d,
                    fileName: "CariEkstre_\(cari.cariKodu ?? cari.id).pdf"
                )
            }
        }
        #endif
    }
}
