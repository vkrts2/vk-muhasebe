import SwiftUI

public struct TekliflerView: View {
    @State private var teklifler: [Teklif] = []
    @State private var searchText: String = ""
    @State private var showForm: Bool = false
    @State private var selectedTeklif: Teklif? = nil
    @State private var actionTeklif: Teklif? = nil
    @State private var showTeklifActionMenu: Bool = false
    @State private var pdfPreviewItem: PDFPreviewItem? = nil
    @State private var isGeneratingPDF: Bool = false
    @State private var editingTeklif: Teklif? = nil
    @State private var teklifToDelete: Teklif? = nil
    @State private var showDeleteConfirm: Bool = false
    @State private var isLoading: Bool = false
    
    public init() {}
    
    public var filteredTeklifler: [Teklif] {
        teklifler.filter { t in
            searchText.isEmpty ||
                t.teklifNo.localizedCaseInsensitiveContains(searchText) ||
                (t.cariUnvan?.localizedCaseInsensitiveContains(searchText) ?? false)
        }
    }
    
    public var body: some View {
        NavigationStack {
            ZStack {
                LiquidGlassWallpaperView()
                
                VStack(spacing: 14) {
                    // Header Bar (Exact match to TekliflerScreen.tsx)
                    HStack {
                        Text("Fiyat Teklifleri")
                            .font(.system(size: 24, weight: .black))
                            .foregroundColor(AppTheme.textPrimary)
                        
                        Spacer()
                        
                        Button {
                            showForm = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "plus")
                                Text("Yeni Teklif")
                            }
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color(hex: "0061FF"))
                            .cornerRadius(10)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top, 8)
                    
                    // Search Bar
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(Color(hex: "94A3B8"))
                        TextField("Cari veya teklif no ara...", text: $searchText)
                            .foregroundColor(.white)
                            .font(.system(size: 14))
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(Color(hex: "94A3B8"))
                            }
                        }
                    }
                    .padding(12)
                    .background(Color(hex: "121216"))
                    .cornerRadius(12)
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
                    .padding(.horizontal)
                    
                    if isLoading && teklifler.isEmpty {
                        Spacer()
                        ProgressView().tint(AppTheme.primary)
                        Spacer()
                    } else if filteredTeklifler.isEmpty {
                        Spacer()
                        VStack(spacing: 8) {
                            Image(systemName: "tag.slash.fill")
                                .font(.system(size: 40))
                                .foregroundColor(AppTheme.textMuted)
                            Text("Teklif bulunamadı")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(AppTheme.textSecondary)
                        }
                        Spacer()
                    } else {
                        List {
                            ForEach(filteredTeklifler) { teklif in
                                Button {
                                    actionTeklif = teklif
                                    showTeklifActionMenu = true
                                } label: {
                                    ExactTeklifCard(teklif: teklif)
                                }
                                .buttonStyle(.plain)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        teklifToDelete = teklif
                                        showDeleteConfirm = true
                                    } label: {
                                        Label("Sil", systemImage: "trash")
                                    }
                                    Button {
                                        editingTeklif = teklif
                                    } label: {
                                        Label("Düzenle", systemImage: "square.and.pencil")
                                    }
                                    .tint(.orange)
                                }
                                .contextMenu {
                                    Button {
                                        selectedTeklif = teklif
                                    } label: {
                                        Label("Detayları Gör", systemImage: "eye")
                                    }
                                    Button {
                                        editingTeklif = teklif
                                    } label: {
                                        Label("Düzenle", systemImage: "square.and.pencil")
                                    }
                                    Button(role: .destructive) {
                                        teklifToDelete = teklif
                                        showDeleteConfirm = true
                                    } label: {
                                        Label("Sil", systemImage: "trash")
                                    }
                                }
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                            }
                        }
                        .listStyle(.plain)
                        .refreshable {
                            await loadTeklifler()
                        }
                    }
                    
                    Spacer().frame(height: 70)
                }
            }
            .navigationBarHidden(true)
            .confirmationDialog(actionTeklif?.teklifNo ?? "Teklif İşlemleri", isPresented: $showTeklifActionMenu, titleVisibility: .visible) {
                Button("Detayları Gör") {
                    if let t = actionTeklif { selectedTeklif = t }
                }
                Button("Düzenle") {
                    if let t = actionTeklif { editingTeklif = t }
                }
                Button("Resmi Teklif PDF Aç") {
                    if let t = actionTeklif { openTeklifPDF(t) }
                }
                Button("Sil", role: .destructive) {
                    if let t = actionTeklif {
                        teklifToDelete = t
                        showDeleteConfirm = true
                    }
                }
                Button("Vazgeç", role: .cancel) {}
            }
            .sheet(item: $pdfPreviewItem) { item in
                #if canImport(UIKit)
                PDFViewerModal(title: item.title, pdfData: item.data, fileName: item.fileName)
                #endif
            }
            .sheet(isPresented: $showForm) {
                TeklifFormView { newTek in
                    teklifler.insert(newTek, at: 0)
                    Task { await loadTeklifler() }
                }
                .enableSwipeBack()
            }
            .sheet(item: $editingTeklif) { tek in
                TeklifFormView(editingTeklif: tek) { updated in
                    if let idx = teklifler.firstIndex(where: { $0.id == updated.id || ($0.syncGuid != nil && $0.syncGuid == updated.syncGuid) }) {
                        teklifler[idx] = updated
                    }
                    Task { await loadTeklifler() }
                }
                .enableSwipeBack()
            }
            .sheet(item: $selectedTeklif) { tek in
                TeklifDetailView(
                    teklif: tek,
                    onUpdate: { updated in
                        if let idx = teklifler.firstIndex(where: { $0.id == updated.id || ($0.syncGuid != nil && $0.syncGuid == updated.syncGuid) }) {
                            teklifler[idx] = updated
                        }
                        Task { await loadTeklifler() }
                    },
                    onDelete: { deleted in
                        teklifler.removeAll { $0.id == deleted.id || ($0.syncGuid != nil && $0.syncGuid == deleted.syncGuid) }
                        selectedTeklif = nil
                        Task { await loadTeklifler() }
                    }
                )
                .enableSwipeBack()
            }
            .alert("Teklifi Sil", isPresented: $showDeleteConfirm) {
                Button("Evet, Sil", role: .destructive) {
                    if let target = teklifToDelete {
                        Task { await deleteTeklifFromList(target) }
                    }
                }
                Button("Vazgeç", role: .cancel) {
                    teklifToDelete = nil
                }
            } message: {
                Text("\(teklifToDelete?.teklifNo ?? "") numaralı teklifi silmek istediğinize emin misiniz?")
            }
            .task {
                await loadTeklifler()
            }
            .onReceive(NotificationCenter.default.publisher(for: .supabaseRealtimeDataChanged)) { _ in
                Task {
                    await loadTeklifler()
                }
            }
        }
    }
    
    private func openTeklifPDF(_ teklif: Teklif) {
        #if canImport(UIKit)
        Task { @MainActor in
            isGeneratingPDF = true
            let kalemler: [TeklifKalem]
            if let intId = Int(teklif.id) {
                kalemler = (try? await SupabaseService.shared.fetch(from: "teklif_detaylar", filters: ["teklif_id": "eq.\(intId)"])) ?? []
            } else {
                kalemler = []
            }
            let cari = DataStore.shared.cariler.first(where: { $0.id == teklif.cariId })
            let data = await PDFService.shared.fetchOrGenerateTeklifPDF(teklif: teklif, kalemler: kalemler, cari: cari)
            isGeneratingPDF = false
            if let d = data {
                pdfPreviewItem = PDFPreviewItem(title: "\(teklif.teklifNo) — Teklif", data: d, fileName: "Teklif_\(teklif.teklifNo).pdf")
            }
        }
        #endif
    }

    private func loadTeklifler() async {
        isLoading = true
        do {
            let items: [Teklif] = try await SupabaseService.shared.fetch(from: "teklifler")
            await MainActor.run {
                self.teklifler = items
            }
        } catch {
            print("Teklifler fetch error: \(error)")
            await MainActor.run {
                self.teklifler = []
            }
        }
        isLoading = false
    }
    
    private func deleteTeklifFromList(_ teklif: Teklif) async {
        do {
            if let intId = Int(teklif.id), intId > 0 {
                try? await SupabaseService.shared.deleteWhere(table: "teklif_detaylar", filter: "teklif_id=eq.\(intId)")
            }
            try await SupabaseService.shared.delete(table: "teklifler", id: teklif.id)
            await MainActor.run {
                teklifler.removeAll { $0.id == teklif.id || ($0.syncGuid != nil && $0.syncGuid == teklif.syncGuid) }
                teklifToDelete = nil
                HardwareService.shared.hapticSuccess()
            }
        } catch {
            await MainActor.run {
                teklifToDelete = nil
                NotificationCenter.default.post(
                    name: .userToastNotification,
                    object: nil,
                    userInfo: ["message": "Teklif silinemedi: \(error.localizedDescription)"]
                )
            }
        }
    }
}

// MARK: - ExactTeklifCard (Exact match to TekliflerScreen.tsx)
public struct ExactTeklifCard: View {
    public let teklif: Teklif
    
    public init(teklif: Teklif) {
        self.teklif = teklif
    }
    
    private var durumColor: Color {
        switch teklif.durum.uppercased() {
        case "SIPARISLESTI", "SİPARİŞLEŞTİ", "ONAYLANDI", "KABUL":
            return Color(hex: "10B981")
        case "RED", "REDDEDILDI", "REDDEDİLDİ", "IPTAL":
            return Color(hex: "EF4444")
        default:
            return Color(hex: "F59E0B")
        }
    }
    
    public var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(teklif.cariUnvan ?? "Cari Belirtilmedi")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)
                
                Text("Teklif No: \(teklif.teklifNo)")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: "94A3B8"))
                
                Text("Tarih: \(teklif.tarih) • Geçerlilik: \(teklif.gecerlilikTarihi ?? "-")")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: "64748B"))
            }
            
            Spacer()
            
            VStack(alignment: .trailing, spacing: 4) {
                Text(AppFormatters.money(teklif.genelToplam))
                    .font(.system(size: 14, weight: .heavy))
                    .foregroundColor(.white)
                
                Text(teklif.durum)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(durumColor)
                    .textCase(.uppercase)
            }
        }
        .padding(16)
        .background(Color(hex: "0F0F0F"))
        .cornerRadius(16)
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.white.opacity(0.08), lineWidth: 1)
        )
    }
}
