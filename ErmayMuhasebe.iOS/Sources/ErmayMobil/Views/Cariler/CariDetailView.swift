import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public struct CariDetailView: View {
    @Environment(\.presentationMode) var presentationMode
    
    @State public var currentCari: CariKart
    public var onUpdate: ((CariKart) -> Void)?
    public var onDelete: ((CariKart) -> Void)?
    
    // Quick Modals
    @State private var showSatisForm: Bool = false
    @State private var showAlisForm: Bool = false
    @State private var showTransactionModal: Bool = false
    @State private var activeTransactionType: String = "Tahsilat"
    @State private var selectedHareketForAction: CariHareket? = nil
    @State private var showSingleDeleteConfirm: Bool = false
    @State private var editingHareket: CariHareket? = nil
    @State private var previewingHareket: CariHareket? = nil
    @State private var selectedFaturaForDetail: Fatura? = nil
    @State private var previewingEvrak: CariEvrakDisplayItem? = nil
    @State private var editingFatura: Fatura? = nil
    @State private var editingFaturaKalemler: [FaturaKalem] = []
    @State private var showFaturaEditSheet: Bool = false
    
    // Çoklu Seçim Modu (Hareketler)
    @State private var isSelectionMode: Bool = false
    @State private var selectedHareketIds: Set<String> = []
    @State private var showMultiDeleteConfirm: Bool = false
    @State private var isDeletingHareketler: Bool = false
    
    // Paylaşım
    @State private var shareActivityItems: [Any] = []
    @State private var showActivityShareSheet: Bool = false
    @State private var actionErrorMessage: String? = nil
    
    @State private var showYaslandirma: Bool = false
    @State private var showEditForm: Bool = false
    @State private var showDeleteConfirm: Bool = false
    @State private var deleteErrorMessage: String? = nil
    
    // PDF Modal
    @State private var pdfPreviewItem: PDFPreviewItem? = nil
    @State private var isGeneratingPDF: Bool = false
    
    // Canlı Cari Hareketler, Faturalar ve Çek/Senetler
    @State private var hareketler: [CariHareket] = []
    @State private var ekstreRows: [CariEkstreRow] = []
    @State private var isLoadingHareketler: Bool = false
    @State private var activeListTab: Int = 0 // 0: Hesap Ekstresi, 1: Fatura Vadeleri, 2: Çek / Senet, 3: Analiz & Grafikler
    @State private var ekstreFilterMode: String = "Tümü" // "Tümü" | "Sadece Borçlar" | "Sadece Alacaklar"
    @State private var useEkstreDateFilter: Bool = false
    @State private var ekstreStartDate: Date = Calendar.current.date(byAdding: .month, value: -1, to: Date()) ?? Date()
    @State private var ekstreEndDate: Date = Date()
    @State private var selectedFutureBinId: String? = nil

    @State private var cariFaturalar: [Fatura] = []
    @State private var cariCekler: [Cek] = []
    @State private var cariSenetler: [Senet] = []
    @State private var activeEvraklar: [CariEvrakDisplayItem] = []

    @State private var toplamBorc: Double = 0.0
    @State private var toplamAlacak: Double = 0.0
    @State private var netBakiye: Double = 0.0
    @State private var gecikenBorcToplam: Double = 0.0
    @State private var detailAging: CariDetailAgingResult? = nil
    @State private var performansSkoru: String = "A+"
    @State private var performansMetni: String = "Zamanında Öder / Gecikme Yok"
    
    public init(cari: CariKart, onUpdate: ((CariKart) -> Void)? = nil, onDelete: ((CariKart) -> Void)? = nil) {
        _currentCari = State(initialValue: cari)
        let signed = cari.signedBakiye
        _toplamBorc = State(initialValue: signed > 0 ? signed : 0.0)
        _toplamAlacak = State(initialValue: signed < 0 ? abs(signed) : 0.0)
        _netBakiye = State(initialValue: signed)
        self.onUpdate = onUpdate
        self.onDelete = onDelete
    }
    
    public var body: some View {
        ZStack {
            Color(hex: "080A0C").ignoresSafeArea()
            
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    renderHeaderBar()
                    renderMainCard()
                    renderActionGrid()
                    renderTabbedLists()
                    renderIletisim()
                    renderFinansal()
                    renderRiskDurum()
                    renderFooterButtons()
                    Spacer().frame(height: 50)
                }
                .padding(.horizontal, 16)
            }
            .refreshable {
                await loadAllCariDetails()
            }
            
            // PDF Hazırlanıyor HUD
            if isGeneratingPDF {
                Color.black.opacity(0.4).ignoresSafeArea()
                VStack(spacing: 14) {
                    ProgressView()
                        .progressViewStyle(CircularProgressViewStyle(tint: .white))
                        .scaleEffect(1.2)
                    Text("Ekstre PDF Hazırlanıyor...")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .background(Color(hex: "1E293B"))
                .cornerRadius(16)
                .shadow(color: .black.opacity(0.5), radius: 15, x: 0, y: 8)
            }
        }
        .navigationBarHidden(true)
        .onAppear {
            Task {
                await loadAllCariDetails()
            }
        }
        .sheet(isPresented: $showSatisForm) {
            FaturaFormView(initialTur: "Satış", initialCari: currentCari)
        }
        .sheet(isPresented: $showAlisForm) {
            FaturaFormView(initialTur: "Alış", initialCari: currentCari)
        }
        // Masaüstü Birebir: Tahsilat, Ödeme, Düzenleme Formu
        .sheet(isPresented: $showTransactionModal, onDismiss: {
            editingHareket = nil
        }) {
            CariTransactionDialogView(
                initialCari: currentCari,
                transactionType: activeTransactionType,
                editingHareket: editingHareket
            ) { _, guncelCari in
                currentCari = guncelCari
                editingHareket = nil
                onUpdate?(guncelCari)
                Task { await loadAllCariDetails() }
            }
        }
        .sheet(isPresented: $showFaturaEditSheet, onDismiss: {
            editingFatura = nil
            editingFaturaKalemler = []
        }) {
            if let fat = editingFatura {
                FaturaFormView(
                    initialTur: fat.faturaTuru,
                    initialCari: currentCari,
                    faturaToEdit: fat,
                    initialKalemler: editingFaturaKalemler
                ) { _ in
                    editingFatura = nil
                    editingFaturaKalemler = []
                    Task {
                        await DataStore.shared.loadCariler(force: true)
                        if let refreshed = DataStore.shared.cariler.first(where: { $0.id == currentCari.id }) {
                            currentCari = refreshed
                            onUpdate?(refreshed)
                        }
                        await loadAllCariDetails()
                    }
                }
            }
        }
        .sheet(item: $previewingHareket) { h in
            CariHareketPreviewSheet(
                cari: currentCari,
                hareket: h,
                isInvoiceLinked: isInvoiceMovement(h),
                paymentMethodText: resolvedPaymentMethod(for: h),
                onEdit: {
                    beginEditHareket(h)
                },
                onViewPDF: {
                    await generateHareketPDFData(h)
                },
                onSharePDF: {
                    await shareHareketPDF(h)
                },
                onShareWhatsApp: {
                    shareHareketWhatsApp(h)
                },
                onShareText: {
                    shareHareketText(h)
                }
            )
        }
        .sheet(item: $selectedFaturaForDetail) { f in
            NavigationStack {
                FaturaDetailView(fatura: f)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Kapat") {
                                selectedFaturaForDetail = nil
                            }
                            .foregroundColor(Color(hex: "94A3B8"))
                        }
                    }
            }
            .enableSwipeBack()
        }
        .sheet(item: $previewingEvrak) { ev in
            CariEvrakPreviewSheet(
                cari: currentCari,
                evrak: ev,
                onViewPDF: {
                    await generateEvrakPDFData(ev)
                }
            )
        }
        #if canImport(UIKit)
        .sheet(isPresented: $showActivityShareSheet) {
            ShareSheet(activityItems: shareActivityItems)
        }
        #endif
        .alert("Hareketi Sil", isPresented: $showSingleDeleteConfirm) {
            Button("Sil", role: .destructive) {
                if let h = selectedHareketForAction {
                    Task { await deleteSingleHareket(h) }
                }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            if let h = selectedHareketForAction, isInvoiceMovement(h) {
                Text("Bu hareket bir faturaya bağlıdır. Bağlı fatura, stok ve finansal hareketler de silinecektir. Onaylıyor musunuz?")
            } else {
                Text("Seçili cari hareketi ve bağlı kasa/banka/evrak kayıtlarını silmek istediğinize emin misiniz?")
            }
        }
        .alert("Seçilenleri Sil", isPresented: $showMultiDeleteConfirm) {
            Button("Seçilenleri Sil (\(selectedHareketIds.count))", role: .destructive) {
                Task { await deleteSelectedHareketler() }
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("\(selectedHareketIds.count) adet hareket silinecektir. Fatura içeren hareketler bağlı faturası ve stok hareketleriyle birlikte silinir. Devam etmek istiyor musunuz?")
        }
        .alert("İşlem Hatası", isPresented: Binding<Bool>(
            get: { actionErrorMessage != nil },
            set: { if !$0 { actionErrorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) { actionErrorMessage = nil }
        } message: {
            Text(actionErrorMessage ?? "")
        }
        // Yaşlandırma Analizi Sayfası
        .sheet(isPresented: $showYaslandirma) {
            CariYaslandirmaModalView(
                cari: currentCari,
                preloadedHareketler: hareketler,
                preloadedFaturalar: cariFaturalar
            )
        }
        // Düzenle Formu (onSave bağlı)
        .sheet(isPresented: $showEditForm) {
            CariFormView(cariToEdit: currentCari) { updated in
                currentCari = updated
                onUpdate?(updated)
                Task { await loadAllCariDetails() }
            }
        }
        // PDF Ekstre Önizleme Modalı
        .sheet(item: $pdfPreviewItem) { item in
            PDFViewerModal(
                title: item.title,
                pdfData: item.data,
                fileName: item.fileName
            )
        }
        .enableSwipeBack()
        // Silme Onay Uyarısı
        .alert("Cari Kartı Sil", isPresented: $showDeleteConfirm) {
            Button("Sil", role: .destructive) {
                performDelete()
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("\(currentCari.unvan) adlı cari kartı silmek istediğinize emin misiniz?")
        }
        .alert("Silme Engellendi", isPresented: Binding<Bool>(
            get: { deleteErrorMessage != nil },
            set: { if !$0 { deleteErrorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) { deleteErrorMessage = nil }
        } message: {
            Text(deleteErrorMessage ?? "")
        }
    }
    
    // MARK: - Subviews
    @ViewBuilder
    private func renderHeaderBar() -> some View {
        HStack {
            Button {
                presentationMode.wrappedValue.dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                    .padding(8)
            }
            
            Text("Cari Detayı")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.white)
            
            Spacer()
            
            // Konsolide Cari Detay Raporu (Swiss Audit PDF - Masaüstü PrintCommand 1:1)
            Button {
                exportCariDetayRaporuPDF()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "printer.fill")
                    Text("Yazdır / PDF")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(hex: "2563EB"))
                .cornerRadius(8)
            }
            .disabled(isGeneratingPDF)
        }
        .padding(.top, 6)
    }
    
    @ViewBuilder
    private func renderMainCard() -> some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 64))
                .foregroundColor(Color(hex: "0061FF"))
                .padding(.top, 4)
            
            Text(currentCari.unvan)
                .font(.system(size: 18, weight: .heavy))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
            
            Text("\(currentCari.cariTuru ?? "Alıcı") • \(currentCari.grupAdi ?? "Müşteri") • \(currentCari.cariKodu ?? "CARI-000")")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(hex: "8E8E93"))
            
            // 4 KPI Kartı (Masaüstü CariDetayWindow 1:1: Toplam Borç, Toplam Alacak, Net Bakiye, Geciken Toplam)
            let netColor: Color = netBakiye > 0.001
                ? Color(hex: "EF4444")
                : (netBakiye < -0.001 ? Color(hex: "10B981") : Color(hex: "94A3B8"))
            let netLabel: String = netBakiye > 0.001
                ? "Borçlu"
                : (netBakiye < -0.001 ? "Alacaklı" : "Dengede")

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                kpiSummaryCard(
                    title: "Toplam Borç",
                    value: AppFormatters.money(toplamBorc),
                    subtitle: nil,
                    valueColor: Color(hex: "EF4444")
                )
                kpiSummaryCard(
                    title: "Toplam Alacak",
                    value: AppFormatters.money(toplamAlacak),
                    subtitle: nil,
                    valueColor: Color(hex: "10B981")
                )
                kpiSummaryCard(
                    title: "Net Bakiye",
                    value: AppFormatters.money(netBakiye),
                    subtitle: netLabel,
                    valueColor: netColor
                )
                kpiSummaryCard(
                    title: "Geciken Toplam",
                    value: AppFormatters.money(gecikenBorcToplam),
                    subtitle: (detailAging?.maksimumGecikmeGunu ?? 0) > 0 ? "En fazla \(detailAging?.maksimumGecikmeGunu ?? 0) gün" : "Gecikme yok",
                    valueColor: gecikenBorcToplam > 0.001 ? Color(hex: "EF4444") : Color(hex: "10B981")
                )
            }

            // Ödeme Performans Skoru Şeridi
            HStack(spacing: 10) {
                Text(performansSkoru)
                    .font(.system(size: 15, weight: .black))
                    .foregroundColor(performansSkoru.hasPrefix("A") ? Color(hex: "10B981") : (performansSkoru == "B" ? Color(hex: "F59E0B") : Color(hex: "EF4444")))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background((performansSkoru.hasPrefix("A") ? Color(hex: "10B981") : (performansSkoru == "B" ? Color(hex: "F59E0B") : Color(hex: "EF4444"))).opacity(0.16))
                    .cornerRadius(8)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Ödeme Performans Skoru")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Color(hex: "8E8E93"))
                    Text(performansMetni)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(2)
                }
                Spacer()
            }
            .padding(10)
            .background(Color.white.opacity(0.04))
            .cornerRadius(12)
        }
        .padding(16)
        .background(Color(hex: "121216"))
        .cornerRadius(20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
    
    @ViewBuilder
    private func renderActionGrid() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("HIZLI İŞLEMLER")
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(Color(hex: "8E8E93"))
            
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                // SATIŞ
                actionGridBtn(title: "SATIŞ", iconName: "arrow.up.right", color: Color(hex: "2563EB")) {
                    showSatisForm = true
                }
                // ALIŞ
                actionGridBtn(title: "ALIŞ", iconName: "arrow.down.right", color: Color(hex: "D97706")) {
                    showAlisForm = true
                }
                // TAHSİLAT (Masaüstü Birebir Form)
                actionGridBtn(title: "TAHSİLAT", iconName: "arrow.down.left", color: Color(hex: "10B981")) {
                    editingHareket = nil
                    activeTransactionType = "Tahsilat"
                    showTransactionModal = true
                }
                // ÖDEME (Masaüstü Birebir Form)
                actionGridBtn(title: "ÖDEME", iconName: "arrow.up.right", color: Color(hex: "EF4444")) {
                    editingHareket = nil
                    activeTransactionType = "Ödeme"
                    showTransactionModal = true
                }
                // Ekstre (PDF - QuestPDF)
                actionGridBtn(title: "Ekstre (PDF)", iconName: "doc.text.fill", color: Color(hex: "1E293B")) {
                    exportEkstre(detayli: false)
                }
                // Det. Ekstre (PDF - QuestPDF)
                actionGridBtn(title: "Det. Ekstre", iconName: "doc.text.magnifyingglass", color: Color(hex: "1E293B")) {
                    exportEkstre(detayli: true)
                }
                // WhatsApp Ekstre Gönder
                actionGridBtn(title: "WhatsApp", iconName: "message.fill", color: Color(hex: "25D366")) {
                    shareViaWhatsApp()
                }
                // Excel (CSV)
                actionGridBtn(title: "Excel (CSV)", iconName: "tablecells.fill", color: Color(hex: "1E293B")) {
                    exportExcel()
                }
            }
            // Yaşlandırma (Tam Genişlik Simetri)
            actionGridBtn(title: "Vade Yaşlandırma Analizi", iconName: "chart.bar.xaxis", color: Color(hex: "1E293B")) {
                showYaslandirma = true
            }
        }
        .padding(16)
        .background(Color(hex: "121216"))
        .cornerRadius(20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
    
    @ViewBuilder
    private func kpiSummaryCard(title: String, value: String, subtitle: String?, valueColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(Color(hex: "8E8E93"))
            Text(value)
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
            if let sub = subtitle, !sub.isEmpty {
                Text(sub)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(Color(hex: "94A3B8"))
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.white.opacity(0.04))
        .cornerRadius(12)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.06), lineWidth: 1))
    }

    @ViewBuilder
    private func renderTabbedLists() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // 4 Desktop Parity Tabs
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    tabSelectorBtn(title: "Hesap Ekstresi (\(filteredEkstreRows.count))", index: 0)
                    tabSelectorBtn(title: "Fatura Vadeleri (\(cariFaturalar.count))", index: 1)
                    tabSelectorBtn(title: "Çek / Senet (\(activeEvraklar.count))", index: 2)
                    tabSelectorBtn(title: "Analiz & Grafikler", index: 3)
                }
            }

            if activeListTab == 0 {
                renderHareketlerContent()
            } else if activeListTab == 1 {
                renderFaturalarContent()
            } else if activeListTab == 2 {
                renderCekSenetContent()
            } else {
                renderAnalizGrafiklerContent()
            }
        }
        .padding(16)
        .background(Color(hex: "121216"))
        .cornerRadius(20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func tabSelectorBtn(title: String, index: Int) -> some View {
        let isSel = activeListTab == index
        return Button {
            activeListTab = index
            HardwareService.shared.hapticSelection()
        } label: {
            Text(title)
                .font(.system(size: 11, weight: isSel ? .bold : .medium))
                .foregroundColor(isSel ? .white : Color(hex: "8E8E93"))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(isSel ? Color(hex: "2563EB") : Color.white.opacity(0.05))
                .cornerRadius(8)
        }
    }

    private var filteredEkstreRows: [CariEkstreRow] {
        let cal = Calendar.current
        let sDay = cal.startOfDay(for: min(ekstreStartDate, ekstreEndDate))
        let eDay = cal.startOfDay(for: max(ekstreStartDate, ekstreEndDate))
        return ekstreRows.filter { row in
            switch ekstreFilterMode {
            case "Sadece Borçlar":
                if row.hareket.borc <= 0.0001 { return false }
            case "Sadece Alacaklar":
                if row.hareket.alacak <= 0.0001 { return false }
            default:
                break
            }
            if useEkstreDateFilter {
                let d = cal.startOfDay(for: row.tarihDate)
                if d < sDay || d > eDay { return false }
            }
            return true
        }
    }

    @ViewBuilder
    private func renderHareketlerContent() -> some View {
        let rows = filteredEkstreRows
        VStack(spacing: 10) {
            // Quick Filters (Tümü / Sadece Borçlar / Sadece Alacaklar + Tarih Aralığı)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(["Tümü", "Sadece Borçlar", "Sadece Alacaklar"], id: \.self) { mode in
                        let isSel = ekstreFilterMode == mode
                        Button {
                            ekstreFilterMode = mode
                            HardwareService.shared.hapticSelection()
                        } label: {
                            Text(mode)
                                .font(.system(size: 10.5, weight: isSel ? .bold : .medium))
                                .foregroundColor(isSel ? .white : Color(hex: "94A3B8"))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(isSel ? Color(hex: "1D4ED8") : Color.white.opacity(0.05))
                                .cornerRadius(7)
                        }
                    }

                    Button {
                        useEkstreDateFilter.toggle()
                        HardwareService.shared.hapticSelection()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "calendar")
                            Text(useEkstreDateFilter ? "Tarih Açık" : "Tarih Aralığı")
                        }
                        .font(.system(size: 10.5, weight: useEkstreDateFilter ? .bold : .medium))
                        .foregroundColor(useEkstreDateFilter ? .white : Color(hex: "94A3B8"))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(useEkstreDateFilter ? Color(hex: "0EA5E9").opacity(0.8) : Color.white.opacity(0.05))
                        .cornerRadius(7)
                    }
                }
            }

            if useEkstreDateFilter {
                HStack(spacing: 8) {
                    DatePicker("Başlangıç", selection: $ekstreStartDate, displayedComponents: .date)
                        .labelsHidden()
                        .colorScheme(.dark)
                    Text("—")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(Color(hex: "8E8E93"))
                    DatePicker("Bitiş", selection: $ekstreEndDate, displayedComponents: .date)
                        .labelsHidden()
                        .colorScheme(.dark)
                    Spacer()
                    Button("Sıfırla") {
                        ekstreFilterMode = "Tümü"
                        useEkstreDateFilter = false
                    }
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(Color(hex: "60A5FA"))
                }
                .padding(8)
                .background(Color.white.opacity(0.04))
                .cornerRadius(8)
            }

            if !rows.isEmpty {
                HStack(spacing: 8) {
                    if isSelectionMode {
                        let allSelected = selectedHareketIds.count == rows.count
                        Button {
                            if allSelected {
                                selectedHareketIds.removeAll()
                            } else {
                                selectedHareketIds = Set(rows.map { $0.hareket.id })
                            }
                            HardwareService.shared.hapticSelection()
                        } label: {
                            Text(allSelected ? "Temizle" : "Tümünü Seç")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Color(hex: "60A5FA"))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color(hex: "2563EB").opacity(0.15))
                                .cornerRadius(8)
                        }
                        
                        Spacer()
                        
                        Button {
                            showMultiDeleteConfirm = true
                        } label: {
                            HStack(spacing: 4) {
                                if isDeletingHareketler {
                                    ProgressView().tint(.white).scaleEffect(0.75)
                                } else {
                                    Image(systemName: "trash.fill")
                                }
                                Text("Seçilenleri Sil (\(selectedHareketIds.count))")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(selectedHareketIds.isEmpty ? Color.white.opacity(0.12) : Color(hex: "EF4444"))
                            .cornerRadius(8)
                        }
                        .disabled(selectedHareketIds.isEmpty || isDeletingHareketler)
                        
                        Button {
                            isSelectionMode = false
                            selectedHareketIds.removeAll()
                        } label: {
                            Text("Vazgeç")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(Color(hex: "94A3B8"))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                        }
                    } else {
                        Text("Tüm Hesap Hareketleri (\(rows.count) Kayıt)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Color(hex: "8E8E93"))
                        
                        Spacer()
                        
                        Button {
                            isSelectionMode = true
                            selectedHareketIds.removeAll()
                            HardwareService.shared.hapticSelection()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "checklist")
                                Text("Çoklu Seç")
                            }
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(hex: "60A5FA"))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color(hex: "2563EB").opacity(0.14))
                            .cornerRadius(8)
                        }
                    }
                }
                .padding(.bottom, 2)

                // Desktop Column Strip Header: Tarih | İşlem Türü | Açıklama | Borç | Alacak | Bakiye
                HStack(spacing: 6) {
                    Text("Tarih · İşlem Türü · Açıklama")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text("Borç / Alacak / Bakiye")
                        .frame(alignment: .trailing)
                }
                .font(.system(size: 9.5, weight: .bold))
                .foregroundColor(Color(hex: "64748B"))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.04))
                .cornerRadius(6)
            }
            
            if rows.isEmpty && !isLoadingHareketler {
                Text(hareketler.isEmpty ? "Henüz hareket kaydı bulunmuyor." : "Seçili filtreye uygun hareket bulunamadı.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "64748B"))
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                    let h = row.hareket
                    let isSelected = selectedHareketIds.contains(h.id)
                    Button {
                        if isSelectionMode {
                            if isSelected {
                                selectedHareketIds.remove(h.id)
                            } else {
                                selectedHareketIds.insert(h.id)
                            }
                            HardwareService.shared.hapticSelection()
                        } else {
                            previewingHareket = h
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            if isSelectionMode {
                                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 18))
                                    .foregroundColor(isSelected ? Color(hex: "3B82F6") : Color(hex: "64748B"))
                                    .padding(.top, 2)
                            }
                            
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(row.tarihText)
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundColor(Color(hex: "94A3B8"))
                                    Text(row.islemTuruText)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                }

                                Text(row.aciklamaText)
                                    .font(.system(size: 11))
                                    .foregroundColor(Color(hex: "CBD5E1"))
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)

                                HStack(spacing: 6) {
                                    if let doc = h.belgeNo, !doc.isEmpty {
                                        Text(doc)
                                    }
                                    if let vade = row.vadeText {
                                        Text("Vade: \(vade)")
                                            .foregroundColor(Color(hex: "F59E0B"))
                                    }
                                }
                                .font(.system(size: 9.5))
                                .foregroundColor(Color(hex: "64748B"))
                            }
                            
                            Spacer(minLength: 8)
                            
                            VStack(alignment: .trailing, spacing: 2) {
                                if h.borc > 0 {
                                    Text("B: \(AppFormatters.money(h.borc))")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(Color(hex: "EF4444"))
                                }
                                if h.alacak > 0 {
                                    Text("A: \(AppFormatters.money(h.alacak))")
                                        .font(.system(size: 11.5, weight: .bold))
                                        .foregroundColor(Color(hex: "10B981"))
                                }
                                Text("Bky: \(AppFormatters.money(row.kalanBakiye))")
                                    .font(.system(size: 10.5, weight: .heavy))
                                    .foregroundColor(row.kalanBakiye > 0.001 ? Color(hex: "FCA5A5") : (row.kalanBakiye < -0.001 ? Color(hex: "6EE7B7") : Color(hex: "94A3B8")))
                            }
                        }
                        .padding(.vertical, 9)
                        .padding(.horizontal, isSelectionMode ? 6 : 2)
                        .background(isSelectionMode && isSelected ? Color(hex: "2563EB").opacity(0.12) : Color.clear)
                        .cornerRadius(8)
                    }
                    .contextMenu {
                        Button {
                            previewingHareket = h
                        } label: {
                            Label("Görüntüle", systemImage: "eye")
                        }
                        Button {
                            beginEditHareket(h)
                        } label: {
                            Label("Düzenle", systemImage: "square.and.pencil")
                        }
                        Menu {
                            Button {
                                Task { await shareHareketPDF(h) }
                            } label: {
                                Label("PDF / Makbuz Paylaş", systemImage: "doc.fill")
                            }
                            Button {
                                shareHareketWhatsApp(h)
                            } label: {
                                Label("WhatsApp ile Paylaş", systemImage: "message.fill")
                            }
                            Button {
                                shareHareketText(h)
                            } label: {
                                Label("Metin / E-posta ile Paylaş", systemImage: "envelope.fill")
                            }
                        } label: {
                            Label("Paylaş", systemImage: "square.and.arrow.up")
                        }
                        Button(role: .destructive) {
                            selectedHareketForAction = h
                            showSingleDeleteConfirm = true
                        } label: {
                            Label("Sil", systemImage: "trash")
                        }
                    }
                    
                    if idx < rows.count - 1 {
                        Divider().background(Color.white.opacity(0.06))
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func renderFaturalarContent() -> some View {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        VStack(spacing: 8) {
            if !cariFaturalar.isEmpty {
                HStack {
                    Text("Fatura Bazında Ödeme ve Kalan Durumları")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(Color(hex: "8E8E93"))
                    Spacer()
                    Text("\(cariFaturalar.count) Fatura")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(Color(hex: "60A5FA"))
                }
            }

            if cariFaturalar.isEmpty {
                Text("Bu cariye ait fatura bulunamadı.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "64748B"))
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ForEach(Array(cariFaturalar.enumerated()), id: \.element.id) { idx, f in
                    let isAlis = f.faturaTuru.lowercased(with: Locale(identifier: "tr_TR")).contains("alış") ||
                                 f.faturaTuru.lowercased(with: Locale(identifier: "tr_TR")).contains("alis")
                    let odenen = f.effectiveOdenen
                    let kalan = f.kalanTutar
                    let odemeDurum = f.effectiveOdemeDurumu
                    let isPaid = kalan <= 0.01

                    let vDate = parseFlexibleDate(f.vadeTarihi) ?? parseFlexibleDate(f.tarih) ?? today
                    let days = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: vDate)).day ?? 0

                    let vadeText: String = isPaid
                        ? "Ödendi"
                        : (days < 0 ? "\(abs(days)) GÜN GECİKTİ" : (days == 0 ? "BUGÜN" : "\(days) Gün Kaldı"))
                    let vadeColor: Color = isPaid
                        ? Color(hex: "94A3B8")
                        : (days < 0 ? Color(hex: "EF4444") : Color(hex: "10B981"))
                    let durumBadgeColor: Color = isPaid
                        ? Color(hex: "10B981")
                        : (odenen > 0.01 ? Color(hex: "F59E0B") : Color(hex: "EF4444"))

                    Button {
                        selectedFaturaForDetail = f
                    } label: {
                        VStack(spacing: 6) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(f.faturaNo) • \(isAlis ? "Alış Faturası" : "Satış Faturası")")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.white)
                                    Text("Tarih: \(formatShortDisplayDate(f.tarih)) • Vade: \(formatShortDisplayDate(f.vadeTarihi ?? f.tarih))")
                                        .font(.system(size: 10))
                                        .foregroundColor(Color(hex: "8E8E93"))
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 3) {
                                    Text(odemeDurum)
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(durumBadgeColor)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(durumBadgeColor.opacity(0.14))
                                        .cornerRadius(5)

                                    Text(vadeText)
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(vadeColor)
                                }
                            }

                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text("Toplam").font(.system(size: 9)).foregroundColor(Color(hex: "64748B"))
                                    Text(AppFormatters.money(f.genelToplam)).font(.system(size: 11, weight: .semibold)).foregroundColor(Color(hex: "CBD5E1"))
                                }
                                Spacer()
                                VStack(alignment: .center, spacing: 1) {
                                    Text("Ödenen").font(.system(size: 9)).foregroundColor(Color(hex: "64748B"))
                                    Text(AppFormatters.money(odenen)).font(.system(size: 11, weight: .semibold)).foregroundColor(Color(hex: "10B981"))
                                }
                                Spacer()
                                VStack(alignment: .trailing, spacing: 1) {
                                    Text("Kalan").font(.system(size: 9)).foregroundColor(Color(hex: "64748B"))
                                    Text(AppFormatters.money(kalan)).font(.system(size: 11.5, weight: .heavy)).foregroundColor(isPaid ? Color(hex: "94A3B8") : .white)
                                }
                            }
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            selectedFaturaForDetail = f
                        } label: {
                            Label("Detayı Aç", systemImage: "eye")
                        }
                        Button {
                            openFaturaPDF(f)
                        } label: {
                            Label("PDF Aç", systemImage: "doc.text.fill")
                        }
                    }
                    
                    if idx < cariFaturalar.count - 1 {
                        Divider().background(Color.white.opacity(0.06))
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func renderCekSenetContent() -> some View {
        VStack(spacing: 8) {
            if !activeEvraklar.isEmpty {
                HStack {
                    Text("Portföydeki ve Borçlu Evraklar")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(Color(hex: "8E8E93"))
                    Spacer()
                    Text("\(activeEvraklar.count) Evrak")
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(Color(hex: "60A5FA"))
                }
            }

            if activeEvraklar.isEmpty {
                Text("Bu cariye ait aktif çek / senet bulunamadı.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "64748B"))
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ForEach(Array(activeEvraklar.enumerated()), id: \.element.id) { idx, ev in
                    Button {
                        previewingEvrak = ev
                    } label: {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(ev.type)
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(Color(hex: "60A5FA"))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color(hex: "2563EB").opacity(0.16))
                                        .cornerRadius(4)

                                    Text(ev.yon)
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(ev.yon == "Alınan" ? Color(hex: "10B981") : Color(hex: "EF4444"))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background((ev.yon == "Alınan" ? Color(hex: "10B981") : Color(hex: "EF4444")).opacity(0.14))
                                        .cornerRadius(4)

                                    Text(ev.no)
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.white)
                                }

                                Text("Vade: \(ev.vadeText) • Banka: \(ev.banka)")
                                    .font(.system(size: 10))
                                    .foregroundColor(Color(hex: "94A3B8"))

                                Text("Durum: \(ev.durum)")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(Color(hex: "64748B"))
                            }

                            Spacer()

                            VStack(alignment: .trailing, spacing: 3) {
                                Text(AppFormatters.money(ev.tutar))
                                    .font(.system(size: 13, weight: .heavy))
                                    .foregroundColor(Color(hex: "3B82F6"))

                                Text(ev.kalanGunText)
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(ev.isOverdue ? Color(hex: "EF4444") : Color(hex: "10B981"))
                            }
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            previewingEvrak = ev
                        } label: {
                            Label("Detayı Aç", systemImage: "eye")
                        }
                        Button {
                            openEvrakPDF(ev)
                        } label: {
                            Label("PDF Aç", systemImage: "doc.text.fill")
                        }
                    }
                    
                    if idx < activeEvraklar.count - 1 {
                        Divider().background(Color.white.opacity(0.06))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func renderAnalizGrafiklerContent() -> some View {
        let bins = detailAging?.futureTimelineBins ?? [
            CariFutureTimelineBin(id: "0-7 Gün", label: "0-7 Gün", incoming: 0, outgoing: 0),
            CariFutureTimelineBin(id: "8-14 Gün", label: "8-14 Gün", incoming: 0, outgoing: 0),
            CariFutureTimelineBin(id: "15-21 Gün", label: "15-21 Gün", incoming: 0, outgoing: 0),
            CariFutureTimelineBin(id: "22-30 Gün", label: "22-30 Gün", incoming: 0, outgoing: 0),
            CariFutureTimelineBin(id: "30+ Gün", label: "30+ Gün", incoming: 0, outgoing: 0)
        ]
        let buckets = detailAging?.overdueBuckets ?? []
        let overdueTotal = detailAging?.gecikenToplam ?? gecikenBorcToplam
        let maxDelay = detailAging?.maksimumGecikmeGunu ?? 0

        VStack(spacing: 14) {
            renderFutureScheduleChart(bins: bins)
            renderOverdueAgingChart(buckets: buckets, overdueTotal: overdueTotal, maxDelay: maxDelay)
        }
    }

    @ViewBuilder
    private func renderFutureScheduleChart(bins: [CariFutureTimelineBin]) -> some View {
        let maxVal = max(1.0, bins.map { max($0.incoming, $0.outgoing) }.max() ?? 1.0)
        let hasAnyFuture = bins.contains { $0.incoming > 0 || $0.outgoing > 0 }

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.clock")
                    .foregroundColor(Color(hex: "10B981"))
                Text("Ödeme / Tahsilat Takvimi (Gelecek)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
            }

            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3).fill(Color(hex: "10B981")).frame(width: 10, height: 10)
                    Text("Gelecek Tahsilat").font(.system(size: 10.5, weight: .semibold)).foregroundColor(Color(hex: "CBD5E1"))
                }
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3).fill(Color(hex: "EF4444")).frame(width: 10, height: 10)
                    Text("Gelecek Ödeme").font(.system(size: 10.5, weight: .semibold)).foregroundColor(Color(hex: "CBD5E1"))
                }
                Spacer()
            }

            VStack(spacing: 6) {
                GeometryReader { geo in
                    let chartHeight = max(80.0, geo.size.height - 24.0)
                    ZStack(alignment: .bottomLeading) {
                        VStack {
                            HStack(spacing: 4) {
                                Text(hasAnyFuture ? compactTl(maxVal) : "0 ₺")
                                    .font(.system(size: 8.5))
                                    .foregroundColor(Color(hex: "64748B"))
                                    .frame(width: 44, alignment: .trailing)
                                Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
                            }
                            Spacer()
                            HStack(spacing: 4) {
                                Text(hasAnyFuture ? compactTl(maxVal / 2.0) : "")
                                    .font(.system(size: 8.5))
                                    .foregroundColor(Color(hex: "64748B"))
                                    .frame(width: 44, alignment: .trailing)
                                Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
                            }
                            Spacer()
                            HStack(spacing: 4) {
                                Text("0 ₺")
                                    .font(.system(size: 8.5))
                                    .foregroundColor(Color(hex: "64748B"))
                                    .frame(width: 44, alignment: .trailing)
                                Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1)
                            }
                        }
                        .frame(height: chartHeight)
                        .offset(y: -24)

                        HStack(alignment: .bottom, spacing: 8) {
                            Spacer().frame(width: 48)
                            ForEach(bins) { bin in
                                let incH = hasAnyFuture && bin.incoming > 0
                                    ? max(6.0, CGFloat(bin.incoming / maxVal) * (chartHeight - 10))
                                    : 2.0
                                let outH = hasAnyFuture && bin.outgoing > 0
                                    ? max(6.0, CGFloat(bin.outgoing / maxVal) * (chartHeight - 10))
                                    : 2.0
                                Button {
                                    selectedFutureBinId = (selectedFutureBinId == bin.id) ? nil : bin.id
                                } label: {
                                    VStack(spacing: 6) {
                                        HStack(alignment: .bottom, spacing: 4) {
                                            RoundedRectangle(cornerRadius: 4)
                                                .fill(Color(hex: "10B981"))
                                                .frame(width: 14, height: incH)
                                            RoundedRectangle(cornerRadius: 4)
                                                .fill(Color(hex: "EF4444"))
                                                .frame(width: 14, height: outH)
                                        }
                                        .frame(height: chartHeight, alignment: .bottom)

                                        Text(bin.label)
                                            .font(.system(size: 9, weight: selectedFutureBinId == bin.id ? .bold : .medium))
                                            .foregroundColor(selectedFutureBinId == bin.id ? .white : Color(hex: "94A3B8"))
                                            .lineLimit(1)
                                            .minimumScaleFactor(0.75)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .frame(height: 145)

                if let selId = selectedFutureBinId, let sel = bins.first(where: { $0.id == selId }) {
                    HStack {
                        Text(sel.label)
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                        Text("Tahsilat: \(AppFormatters.money(sel.incoming))")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(Color(hex: "10B981"))
                        Text("•")
                            .foregroundColor(Color(hex: "64748B"))
                        Text("Ödeme: \(AppFormatters.money(sel.outgoing))")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(Color(hex: "EF4444"))
                    }
                    .padding(8)
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(8)
                } else if !hasAnyFuture {
                    Text("Gelecek vadeli açık fatura veya evrak bulunmuyor.")
                        .font(.system(size: 10.5))
                        .foregroundColor(Color(hex: "64748B"))
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.03))
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.07), lineWidth: 1))
    }

    @ViewBuilder
    private func renderOverdueAgingChart(buckets: [CariAgingBucket], overdueTotal: Double, maxDelay: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundColor(Color(hex: "F59E0B"))
                Text("Vade Yaşlandırma Analizi (Geciken)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                if maxDelay > 0 {
                    Text("Maks: \(maxDelay) gün")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Color(hex: "F59E0B"))
                }
            }

            if overdueTotal <= 0.01 {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .stroke(Color(hex: "10B981").opacity(0.45), lineWidth: 10)
                            .frame(width: 56, height: 56)
                        Image(systemName: "checkmark")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(Color(hex: "10B981"))
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Vadesi Geçen Borç/Alacak Yok")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(Color(hex: "10B981"))
                        Text("FIFO açık bakiye analizine göre gecikmiş bakiye bulunmamaktadır.")
                            .font(.system(size: 10.5))
                            .foregroundColor(Color(hex: "94A3B8"))
                    }
                    Spacer()
                }
                .padding(12)
                .background(Color(hex: "10B981").opacity(0.08))
                .cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(hex: "10B981").opacity(0.25), lineWidth: 1))
            } else {
                let donutSlices = agingDonutSegments(from: buckets)
                HStack(spacing: 16) {
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.07), lineWidth: 16)
                            .frame(width: 112, height: 112)

                        ForEach(donutSlices) { seg in
                            Circle()
                                .trim(from: seg.startFraction, to: seg.endFraction)
                                .stroke(seg.color, style: StrokeStyle(lineWidth: 16, lineCap: .butt))
                                .frame(width: 112, height: 112)
                                .rotationEffect(.degrees(-90))
                        }

                        VStack(spacing: 2) {
                            Text("GECİKEN")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundColor(Color(hex: "94A3B8"))
                            Text(compactTl(overdueTotal))
                                .font(.system(size: 12.5, weight: .heavy))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(width: 74)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(buckets) { bucket in
                            let pctStr = formatTrPercent(bucket.ratio * 100.0)
                            HStack(spacing: 7) {
                                Circle()
                                    .fill(Color(hex: bucket.colorHex))
                                    .frame(width: 9, height: 9)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(bucket.displayTitle)
                                        .font(.system(size: 11, weight: .bold))
                                        .foregroundColor(.white)
                                    Text("%\(pctStr) • \(bucket.itemCount) kalem")
                                        .font(.system(size: 9.5))
                                        .foregroundColor(Color(hex: "94A3B8"))
                                }
                                Spacer()
                                Text(AppFormatters.money(bucket.amount))
                                    .font(.system(size: 11, weight: .heavy))
                                    .foregroundColor(Color(hex: bucket.colorHex))
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color.white.opacity(0.03))
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.07), lineWidth: 1))
    }
    
    @ViewBuilder
    private func renderIletisim() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("İletişim Bilgileri")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
            
            detailRow(icon: "person.circle", text: "Yetkili: \(currentCari.yetkili ?? "-")")
            detailRow(icon: "phone.fill", text: "Telefon: \(currentCari.telefon ?? "-")")
            detailRow(icon: "phone.fill", text: "Cep Telefonu: \(currentCari.gsm ?? "-")")
            detailRow(icon: "envelope.fill", text: "E-Posta: \(currentCari.email ?? "-")")
            detailRow(icon: "mappin.and.ellipse", text: "Adres: \(currentCari.adres ?? "-") \(currentCari.ilce ?? "") / \(currentCari.sehir ?? "")")
            detailRow(icon: "shippingbox.fill", text: "Sevk Adresi: \(currentCari.sevkAdresi ?? "-")")
        }
        .padding(16)
        .background(Color(hex: "121216"))
        .cornerRadius(20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
    
    @ViewBuilder
    private func renderFinansal() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Finansal & Vergi Bilgileri")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
            
            infoRow(label: "Vergi Dairesi", val: currentCari.vergiDairesi ?? "-")
            infoRow(label: "Vergi No", val: currentCari.vergiNo ?? "-")
            infoRow(label: "TC Kimlik No", val: currentCari.tcKimlikNo ?? "-")
            infoRow(label: "Vade Günü", val: "\(currentCari.vadeGunu ?? 30) Gün")
            infoRow(label: "Ödeme Planı", val: currentCari.odemePlani ?? "Peşin")
            infoRow(label: "Ticaret Sicil No", val: currentCari.ticaretSicilNo ?? "-")
            if let iban = currentCari.iban, !iban.isEmpty {
                infoRow(label: "IBAN", val: iban)
            }
        }
        .padding(16)
        .background(Color(hex: "121216"))
        .cornerRadius(20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
    
    @ViewBuilder
    private func renderRiskDurum() -> some View {
        let limit = currentCari.riskLimiti ?? 0.0
        let hasLimit = limit > 0.001
        let usedAmount = max(0.0, netBakiye)
        let riskOrani = (hasLimit && netBakiye > 0) ? (netBakiye / limit) * 100.0 : 0.0
        let clampedProgress = hasLimit ? min(max(0.0, riskOrani / 100.0), 1.0) : 0.0
        let isExceeded = hasLimit && netBakiye > limit
        let isCritical = isExceeded || riskOrani > 85.0
        
        VStack(alignment: .leading, spacing: 12) {
            Text("Risk ve Limit Durumu")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
            
            HStack {
                Text("Risk Limiti")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "8E8E93"))
                Spacer()
                Text(hasLimit ? AppFormatters.money(limit) : "Risk Limiti Tanımlanmamış")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(hasLimit ? .white : Color(hex: "94A3B8"))
            }

            if hasLimit {
                HStack {
                    Text("Kullanılan Risk")
                        .font(.system(size: 11.5))
                        .foregroundColor(Color(hex: "8E8E93"))
                    Spacer()
                    Text("\(AppFormatters.money(usedAmount)) / \(AppFormatters.money(limit))")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.white)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.white.opacity(0.08))
                            .frame(height: 8)
                        RoundedRectangle(cornerRadius: 6)
                            .fill(isCritical ? Color(hex: "EF4444") : Color(hex: "10B981"))
                            .frame(width: clampedProgress > 0 ? max(geo.size.width * CGFloat(clampedProgress), 6) : 0, height: 8)
                    }
                }
                .frame(height: 8)

                HStack {
                    Text("Kullanım: %\(formatTrPercent(riskOrani))")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(isCritical ? Color(hex: "EF4444") : Color(hex: "10B981"))
                    Spacer()
                    Text("Kalan: \(AppFormatters.money(max(0, limit - usedAmount)))")
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: "8E8E93"))
                }

                if isExceeded {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 13))
                            .foregroundColor(Color(hex: "EF4444"))
                        Text("Risk Limiti Aşılmıştır!")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(Color(hex: "EF4444"))
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(hex: "EF4444").opacity(0.12))
                    .cornerRadius(8)
                }
            } else {
                ProgressView(value: 0.0, total: 1.0)
                    .tint(Color(hex: "64748B"))
                Text("Cari kart düzenleme ekranından risk limiti tanımlayabilirsiniz.")
                    .font(.system(size: 10.5))
                    .foregroundColor(Color(hex: "64748B"))
            }
        }
        .padding(16)
        .background(Color(hex: "121216"))
        .cornerRadius(20)
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
    
    @ViewBuilder
    private func renderFooterButtons() -> some View {
        HStack(spacing: 12) {
            // Düzenle Butonu
            Button {
                showEditForm = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.pencil")
                    Text("Düzenle")
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color(hex: "2563EB"))
                .cornerRadius(12)
            }
            
            // Sil Butonu
            Button {
                showDeleteConfirm = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "trash.fill")
                    Text("Sil")
                }
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(Color(hex: "EF4444"))
                .cornerRadius(12)
            }
        }
        .padding(.top, 4)
    }
    
    private func actionGridBtn(title: String, iconName: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .font(.system(size: 11, weight: .bold))
                Text(title)
                    .font(.system(size: 11, weight: .bold))
            }
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(color)
            .cornerRadius(8)
        }
    }
    
    private func detailRow(icon: String, text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(Color(hex: "64748B"))
                .frame(width: 18)
            Text(text)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: "E2E8F0"))
            Spacer()
        }
    }
    
    private func infoRow(label: String, val: String, valColor: Color = .white) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: "8E8E93"))
            Spacer()
            Text(val)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(valColor)
        }
    }
    
    // MARK: - Live Supabase Hareketler & Detaylar Çekimi
    private func parseFlexibleDate(_ raw: String?) -> Date? {
        guard let str = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !str.isEmpty else { return nil }
        return AppFormatters.parseDate(String(str.prefix(10))) ?? AppFormatters.parseDate(str)
    }

    private func formatShortDisplayDate(_ raw: String?) -> String {
        guard let d = parseFlexibleDate(raw) else {
            let s = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? "-" : String(s.prefix(10))
        }
        return AppFormatters.shortDate.string(from: d)
    }

    private func formatTrPercent(_ value: Double) -> String {
        let fmt = NumberFormatter()
        fmt.locale = Locale(identifier: "tr_TR")
        fmt.numberStyle = .decimal
        fmt.minimumFractionDigits = 1
        fmt.maximumFractionDigits = 1
        return fmt.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)
    }

    private func compactTl(_ value: Double) -> String {
        let absVal = abs(value)
        if absVal >= 1_000_000 {
            return "\(formatTrPercent(value / 1_000_000))M ₺"
        }
        if absVal >= 1_000 {
            return "\(formatTrPercent(value / 1_000))B ₺"
        }
        return "\(Int(value.rounded())) ₺"
    }

    private func agingDonutSegments(from buckets: [CariAgingBucket]) -> [AgingDonutSegment] {
        var current: Double = 0.0
        var segments: [AgingDonutSegment] = []
        for b in buckets where b.amount > 0 && b.ratio > 0 {
            let start = current
            let end = min(1.0, start + b.ratio)
            segments.append(AgingDonutSegment(
                id: b.id,
                startFraction: start,
                endFraction: end,
                color: Color(hex: b.colorHex)
            ))
            current = end
        }
        return segments
    }

    private func loadAllCariDetails() async {
        await MainActor.run { isLoadingHareketler = true }
        let targetCariId = currentCari.id
        let targetCariGuid = (currentCari.syncGuid ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        async let freshCariTask: [CariKart]? = {
            let filterKey = Int(targetCariId) != nil ? "id" : "uuid"
            return try? await SupabaseService.shared.fetch(
                from: "cariler",
                filters: [filterKey: "eq.\(targetCariId)"],
                limit: 1
            )
        }()
        async let hareketTask: [CariHareket]? = {
            if Int(targetCariId) != nil {
                return try? await SupabaseService.shared.fetchCariHareketler(cariId: targetCariId)
            }
            return try? await SupabaseService.shared.fetch(
                from: "cari_hareketler",
                filters: ["cari_uuid": "eq.\(targetCariId)"],
                orderBy: "tarih.desc",
                limit: 2000
            )
        }()
        async let faturaTask: [Fatura]? = {
            let filterKey = Int(targetCariId) != nil ? "cari_id" : "cari_uuid"
            return try? await SupabaseService.shared.fetch(
                from: "faturalar",
                filters: [filterKey: "eq.\(targetCariId)"],
                orderBy: "tarih.desc",
                limit: 2000
            )
        }()
        async let cekTask: [Cek]? = {
            guard let intId = Int(targetCariId) else { return nil }
            return try? await SupabaseService.shared.fetch(from: "cekler", filters: ["cari_id": "eq.\(intId)"])
        }()
        async let senetTask: [Senet]? = {
            guard let intId = Int(targetCariId) else { return nil }
            return try? await SupabaseService.shared.fetch(from: "senetler", filters: ["cari_id": "eq.\(intId)"])
        }()

        let resolvedCari = (await freshCariTask)?.first ?? currentCari
        let fetchedHareketler = ((await hareketTask) ?? []).filter { !$0.isDeleted }

        let remoteFaturalar = await faturaTask
        let storeFaturalar = await MainActor.run { DataStore.shared.faturalar }
        let rawFaturalar = remoteFaturalar ?? storeFaturalar
        let trLocale = Locale(identifier: "tr_TR")
        let filteredFaturalar = rawFaturalar.filter { f in
            guard !f.isDeleted, !f.iptalMi else { return false }
            let d = f.durum.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(with: trLocale)
            if d == "IPTAL" || d == "İPTAL" { return false }
            if let fCid = f.cariId, !fCid.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return fCid == resolvedCari.id
            }
            if !targetCariGuid.isEmpty, let fUnvan = f.cariUnvan, fUnvan.caseInsensitiveCompare(resolvedCari.unvan) == .orderedSame {
                return true
            }
            return (f.cariUnvan ?? "").caseInsensitiveCompare(resolvedCari.unvan) == .orderedSame
        }.sorted {
            let d1 = parseFlexibleDate($0.tarih) ?? .distantPast
            let d2 = parseFlexibleDate($1.tarih) ?? .distantPast
            if d1 != d2 { return d1 > d2 }
            return (Int($0.id) ?? 0) > (Int($1.id) ?? 0)
        }

        let fetchedCekler = (await cekTask) ?? []
        let fetchedSenetler = (await senetTask) ?? []

        // Chronological sort (oldest-first) to compute cumulative running balance (kalanBakiye)
        let chronological = fetchedHareketler.sorted { lhs, rhs in
            let d1 = parseFlexibleDate(lhs.tarih) ?? .distantPast
            let d2 = parseFlexibleDate(rhs.tarih) ?? .distantPast
            if d1 != d2 { return d1 < d2 }
            let i1 = Int(lhs.id) ?? 0
            let i2 = Int(rhs.id) ?? 0
            if i1 != i2 { return i1 < i2 }
            return lhs.id < rhs.id
        }

        var runningBalance = 0.0
        var builtEkstre: [CariEkstreRow] = []
        builtEkstre.reserveCapacity(chronological.count)
        for h in chronological {
            runningBalance += (h.borc - h.alacak)
            let tDate = parseFlexibleDate(h.tarih) ?? Date()
            let vStr = (h.vadeTarihi?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                ? formatShortDisplayDate(h.vadeTarihi)
                : nil
            builtEkstre.append(CariEkstreRow(
                hareket: h,
                tarihDate: tDate,
                tarihText: formatShortDisplayDate(h.tarih),
                vadeText: vStr,
                islemTuruText: (h.islemTuru ?? "").isEmpty ? "İşlem" : h.islemTuru!,
                aciklamaText: (h.aciklama ?? "").isEmpty ? "-" : h.aciklama!,
                kalanBakiye: runningBalance
            ))
        }
        let newestFirstEkstre = Array(builtEkstre.reversed())
        let newestFirstHareketler = Array(chronological.reversed())

        let evrakItems = CariVadeAgingService.buildActiveEvrakList(cekler: fetchedCekler, senetler: fetchedSenetler)
        let aging = CariVadeAgingService.calculateDetailAging(
            cari: resolvedCari,
            hareketler: fetchedHareketler,
            faturalar: filteredFaturalar,
            cekler: fetchedCekler,
            senetler: fetchedSenetler
        )

        // Ödeme Performans Skoru: strictly evaluate genuinely unpaid overdue invoices (kalan > 0.01 && vadeTarihi < today)
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var overdueInvoiceDelays: [Int] = []
        for f in filteredFaturalar where f.kalanTutar > 0.01 {
            let vDate = cal.startOfDay(for: parseFlexibleDate(f.vadeTarihi) ?? parseFlexibleDate(f.tarih) ?? today)
            if vDate < today {
                let delay = cal.dateComponents([.day], from: vDate, to: today).day ?? 0
                if delay > 0 { overdueInvoiceDelays.append(delay) }
            }
        }

        let score: String
        let desc: String
        if overdueInvoiceDelays.isEmpty {
            score = "A+"
            desc = "Zamanında Öder / Gecikme Yok"
        } else {
            let avgDelay = Double(overdueInvoiceDelays.reduce(0, +)) / Double(overdueInvoiceDelays.count)
            let roundedDelay = Int(avgDelay.rounded())
            if avgDelay <= 5 {
                score = "A"
                desc = "Güvenilir (Ortalama \(roundedDelay) gün gecikmeli)"
            } else if avgDelay <= 15 {
                score = "B"
                desc = "Standart (Ortalama \(roundedDelay) gün gecikmeli)"
            } else if avgDelay <= 30 {
                score = "C"
                desc = "Riskli (Ortalama \(roundedDelay) gün gecikmeli)"
            } else {
                score = "F"
                desc = "Kritik (Ortalama \(roundedDelay) gün gecikmeli)"
            }
        }

        await MainActor.run {
            self.currentCari = resolvedCari
            self.hareketler = newestFirstHareketler
            self.ekstreRows = newestFirstEkstre
            self.cariFaturalar = filteredFaturalar
            self.cariCekler = fetchedCekler
            self.cariSenetler = fetchedSenetler
            self.activeEvraklar = evrakItems
            self.detailAging = aging
            self.toplamBorc = aging.toplamBorc
            self.toplamAlacak = aging.toplamAlacak
            self.netBakiye = aging.netBakiye
            self.gecikenBorcToplam = aging.gecikenToplam
            self.performansSkoru = score
            self.performansMetni = desc
            self.isLoadingHareketler = false
        }
    }
    
    // MARK: - WhatsApp ile Ekstre Gönderme
    private func shareViaWhatsApp() {
        let phone = (currentCari.gsm ?? currentCari.telefon ?? "").filter { $0.isNumber }
        var formattedPhone = phone
        if formattedPhone.hasPrefix("0") {
            formattedPhone = "90" + formattedPhone.dropFirst()
        } else if !formattedPhone.hasPrefix("90") && !formattedPhone.isEmpty {
            formattedPhone = "90" + formattedPhone
        }
        
        let currentNet = netBakiye
        let bakiyeTuruMetin = currentNet < 0 ? "Alacak" : "Borç"
        let bakiyeStr = AppFormatters.money(abs(currentNet))
        var msg = "Sayın \(currentCari.unvan),\n\(currentCari.cariKodu ?? "") nolu cari hesabınızın güncel bakiyesi: \(bakiyeStr) (\(bakiyeTuruMetin)).\n"
        if gecikenBorcToplam > 0 {
            msg += "Geciken Toplam Borç Tutarı: \(AppFormatters.money(gecikenBorcToplam))\n"
        }
        msg += "İyi çalışmalar dileriz."
        
        let encodedMsg = msg.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlStr = !formattedPhone.isEmpty ? "whatsapp://send?phone=\(formattedPhone)&text=\(encodedMsg)" : "whatsapp://send?text=\(encodedMsg)"
        
        #if canImport(UIKit)
        if let url = URL(string: urlStr), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else if let webUrl = URL(string: "https://api.whatsapp.com/send?phone=\(formattedPhone)&text=\(encodedMsg)") {
            UIApplication.shared.open(webUrl)
        }
        #endif
    }
    
    // MARK: - Konsolide Cari Detay Raporu (Swiss Audit PDF - Masaüstü PrintCommand 1:1)
    private func exportCariDetayRaporuPDF() {
        #if canImport(UIKit)
        guard !isGeneratingPDF else { return }
        Task { @MainActor in
            self.isGeneratingPDF = true
            _ = await PDFService.shared.resolveFirmaProfili()

            let reportTitle = "Cari Detay Raporu - \(currentCari.unvan)"
            let limit = currentCari.riskLimiti ?? 0.0
            let riskStatusText = limit > 0 ? AppFormatters.money(limit) : "Risk Limiti Tanımlanmamış"
            let riskOrani = (limit > 0 && netBakiye > 0) ? (netBakiye / limit) * 100.0 : 0.0

            var sections: [[String: Any]] = [
                [
                    "Title": "Finansal Durum",
                    "KeyMetrics": [
                        ["Label": "Toplam Borç", "Actual": toplamBorc, "Target": 0.0],
                        ["Label": "Toplam Alacak", "Actual": toplamAlacak, "Target": 0.0],
                        ["Label": "Net Bakiye", "Actual": abs(netBakiye), "Target": 0.0],
                        ["Label": "Geciken Toplam", "Actual": gecikenBorcToplam, "Target": 0.0]
                    ],
                    "NewPage": false
                ],
                [
                    "Title": "Risk Limiti & Performans",
                    "Headers": ["Bilgi", "Değer"],
                    "Rows": [
                        ["Risk Limiti Durumu", riskStatusText],
                        ["Kullanılan Risk", "% \(formatTrPercent(riskOrani))"],
                        ["Ödeme Performans Skoru", performansSkoru],
                        ["Performans Değerlendirmesi", performansMetni]
                    ],
                    "NewPage": false
                ],
                [
                    "Title": "İletişim Bilgileri",
                    "Headers": ["Bilgi", "Detay"],
                    "Rows": [
                        ["Telefon", currentCari.telefon ?? "-"],
                        ["Cep Telefonu", currentCari.gsm ?? "-"],
                        ["E-Posta", currentCari.email ?? "-"],
                        ["İl / İlçe", "\(currentCari.sehir ?? "-") / \(currentCari.ilce ?? "-")"],
                        ["Açık Adres", currentCari.adres ?? "-"]
                    ],
                    "NewPage": false
                ]
            ]

            let buckets = detailAging?.overdueBuckets ?? []
            if !buckets.isEmpty {
                sections.append([
                    "Title": "Analiz & Grafikler (Vade Yaşlandırma)",
                    "LeftChartTitle": "VADE YAŞLANDIRMA",
                    "ChartData": buckets.map { b in
                        ["Label": b.displayTitle, "Actual": b.amount, "Target": 0.0]
                    },
                    "NewPage": false
                ])
            }

            if !ekstreRows.isEmpty {
                let ekstrePdfRows: [[String]] = ekstreRows.map { r in
                    [
                        r.tarihText,
                        r.islemTuruText,
                        r.aciklamaText,
                        AppFormatters.money(r.hareket.borc),
                        AppFormatters.money(r.hareket.alacak),
                        AppFormatters.money(r.kalanBakiye)
                    ]
                }
                sections.append([
                    "Title": "Hesap Ekstresi",
                    "Headers": ["Tarih", "İşlem Türü", "Açıklama", "Borç", "Alacak", "Bakiye"],
                    "Rows": ekstrePdfRows,
                    "NewPage": false
                ])
            }

            if !cariFaturalar.isEmpty {
                let cal = Calendar.current
                let today = cal.startOfDay(for: Date())
                let faturaPdfRows: [[String]] = cariFaturalar.map { f in
                    let odenen = f.effectiveOdenen
                    let kalan = f.kalanTutar
                    let vDate = parseFlexibleDate(f.vadeTarihi) ?? parseFlexibleDate(f.tarih) ?? today
                    let days = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: vDate)).day ?? 0
                    let vadeDurum = kalan <= 0.01
                        ? "Ödendi"
                        : (days < 0 ? "\(abs(days)) GÜN GECİKTİ" : (days == 0 ? "BUGÜN" : "\(days) Gün Kaldı"))
                    return [
                        f.faturaNo,
                        formatShortDisplayDate(f.tarih),
                        formatShortDisplayDate(f.vadeTarihi ?? f.tarih),
                        AppFormatters.money(f.genelToplam),
                        AppFormatters.money(odenen),
                        AppFormatters.money(kalan),
                        f.effectiveOdemeDurumu,
                        vadeDurum
                    ]
                }
                sections.append([
                    "Title": "Fatura Vadeleri",
                    "Headers": ["Fatura No", "Tarih", "Vade Tarihi", "Genel Toplam", "Ödenen", "Kalan Tutar", "Durum", "Vade Durumu"],
                    "Rows": faturaPdfRows,
                    "NewPage": true
                ])
            }

            if !activeEvraklar.isEmpty {
                let evrakPdfRows: [[String]] = activeEvraklar.map { ev in
                    [
                        ev.type,
                        ev.no,
                        ev.vadeText,
                        AppFormatters.money(ev.tutar),
                        ev.yon,
                        ev.durum,
                        ev.kalanGunText
                    ]
                }
                sections.append([
                    "Title": "Bekleyen Evraklar (Çek / Senet)",
                    "Headers": ["Tür", "Seri/Evrak No", "Vade Tarihi", "Tutar", "Yönü", "Durum", "Vade Durumu"],
                    "Rows": evrakPdfRows,
                    "NewPage": true
                ])
            }

            let pdfData: Data
            if let remoteData = await PDFService.shared.fetchRemoteConsolidatedReportPDF(title: reportTitle, sections: sections) {
                pdfData = remoteData
            } else {
                pdfData = PDFService.shared.generateConsolidatedReportPDF(title: reportTitle, sections: sections)
            }

            self.isGeneratingPDF = false
            let safeKod = (currentCari.cariKodu ?? "Cari").replacingOccurrences(of: "/", with: "_")
            self.pdfPreviewItem = PDFPreviewItem(
                title: reportTitle,
                data: pdfData,
                fileName: "CariDetay_\(safeKod)_\(ISO8601DateFormatter().string(from: Date()).prefix(10)).pdf"
            )
        }
        #endif
    }

    // MARK: - PDF Ekstre Üretimi & Önizleme (QuestPDF Destekli)
    private func exportEkstre(detayli: Bool) {
        #if canImport(UIKit)
        guard !isGeneratingPDF else { return }
        Task { @MainActor in
            self.isGeneratingPDF = true
            let title = "\(currentCari.unvan) (\(detayli ? "Detaylı Ekstre" : "Hesap Ekstresi"))"
            let pdfData = await PDFService.shared.fetchOrGenerateCariEkstrePDF(
                cari: currentCari,
                hareketler: hareketler,
                detayli: detayli
            )
            self.isGeneratingPDF = false
            if let data = pdfData {
                self.pdfPreviewItem = PDFPreviewItem(
                    title: title,
                    data: data,
                    fileName: "Ekstre_\(currentCari.cariKodu ?? "Cari")_\(ISO8601DateFormatter().string(from: Date()).prefix(10)).pdf"
                )
            }
        }
        #endif
    }
    
    // MARK: - Excel (CSV) Dosya Olarak Dışa Aktarma (Masaüstü Birebir & UTF-8 BOM Destekli)
    private func exportExcel() {
        #if canImport(UIKit)
        // UTF-8 BOM ekleyerek Excel'de Türkçe karakterlerin düzgün açılmasını sağlıyoruz
        let bom = "\u{FEFF}"
        let header = "Tarih;Belge No;İşlem Türü;Açıklama;Borç;Alacak;Bakiye\n"
        let rows = ekstreRows.map { r in
            let h = r.hareket
            return "\(r.tarihText);\(h.belgeNo ?? "");\(r.islemTuruText);\(r.aciklamaText);\(String(format: "%.2f", h.borc));\(String(format: "%.2f", h.alacak));\(String(format: "%.2f", r.kalanBakiye))"
        }.joined(separator: "\n")
        
        let csvContent = bom + header + rows
        
        let safeKod = (currentCari.cariKodu ?? "Cari").replacingOccurrences(of: "/", with: "_")
        let fileName = "Ekstre_\(safeKod)_\(ISO8601DateFormatter().string(from: Date()).prefix(10)).csv"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        
        do {
            try csvContent.write(to: tempURL, atomically: true, encoding: .utf8)
            let av = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let rootVC = windowScene.windows.first?.rootViewController {
                if let popover = av.popoverPresentationController {
                    popover.sourceView = rootVC.view
                    popover.sourceRect = CGRect(x: rootVC.view.bounds.midX, y: rootVC.view.bounds.midY, width: 0, height: 0)
                    popover.permittedArrowDirections = []
                }
                rootVC.present(av, animated: true)
            }
        } catch {
            print("CSV dışa aktarım hatası: \(error)")
        }
        #endif
    }
    
    // MARK: - Silme İşlemi (Canlı Supabase & UI)
    private func performDelete() {
        let currentNet = netBakiye
        if abs(currentNet) > 0.01 {
            deleteErrorMessage = "Bakiyesi sıfır olmayan (\(AppFormatters.money(abs(currentNet)))) cari kart silinemez."
            return
        }
        let cariId = currentCari.id
        guard !cariId.isEmpty else {
            deleteErrorMessage = "Cari kimliği doğrulanamadı."
            return
        }
        Task {
            do {
                try await SupabaseService.shared.delete(table: "cariler", id: cariId)
                await MainActor.run {
                    onDelete?(currentCari)
                    presentationMode.wrappedValue.dismiss()
                }
            } catch {
                await MainActor.run {
                    deleteErrorMessage = "Cari silinemedi: \(error.localizedDescription)"
                }
            }
        }
    }
    
    // MARK: - Hareket İşlemleri (Görüntüle, Düzenle, Paylaş, Tekli & Çoklu Sil)
    private func isInvoiceMovement(_ h: CariHareket) -> Bool {
        let tur = (h.islemTuru ?? "").lowercased(with: Locale(identifier: "tr_TR"))
        if tur.contains("fatura") || tur == "satış" || tur == "satis" || tur == "alış" || tur == "alis" {
            return true
        }
        if let fid = h.faturaId, let intFid = Int(fid), intFid > 0 {
            return true
        }
        let doc = (h.belgeNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if doc.hasPrefix("KPL-") || doc.hasPrefix("FTR") || doc.hasPrefix("FAT") || doc.hasPrefix("MB-FTR") || doc.hasPrefix("MBL-FTR") {
            return true
        }
        let ack = h.aciklama ?? ""
        if ack.localizedCaseInsensitiveContains("FTR-") || ack.localizedCaseInsensitiveContains("Fatura No") {
            return true
        }
        return false
    }
    
    private func resolvedPaymentMethod(for h: CariHareket) -> String {
        let combined = "\(h.islemTuru ?? "") \(h.aciklama ?? "") \(h.belgeNo ?? "")".lowercased(with: Locale(identifier: "tr_TR"))
        if combined.contains("kredi") || combined.contains("kk-") { return "Kredi Kartı" }
        if combined.contains("eft") || combined.contains("havale") || combined.contains("hvl-") { return "Havale / EFT" }
        if combined.contains("çek") || combined.contains("cek") || combined.contains("senet") || combined.contains("ck-") || combined.contains("cek-") { return "Çek / Senet" }
        if combined.contains("dekont") || combined.contains("dkt-") { return "Dekont" }
        if combined.contains("nakit") || combined.contains("kasa") || combined.contains("nkt-") { return "Nakit" }
        if isInvoiceMovement(h) { return "Fatura" }
        return "Nakit"
    }
    
    private func findLinkedFatura(for h: CariHareket) async -> Fatura? {
        let cached = await MainActor.run { DataStore.shared.faturalar }
        if let fid = h.faturaId, !fid.isEmpty, (Int(fid) ?? 0) > 0 {
            if let match = cached.first(where: { !$0.isDeleted && $0.id == fid }) {
                return match
            }
            if let fetched: [Fatura] = try? await SupabaseService.shared.fetch(from: "faturalar", filters: ["id": "eq.\(fid)"], limit: 1),
               let first = fetched.first {
                return first
            }
        }
        
        var cleanNo = (h.belgeNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanNo.uppercased().hasPrefix("KPL-") {
            cleanNo = String(cleanNo.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        var extractedNo = ""
        if let ack = h.aciklama, !ack.isEmpty,
           let regex = try? NSRegularExpression(pattern: "((?:EV-|IS-|MB-)?(?:FTR|FAT|SF|AF)-[\\w\\d\\-]+)", options: .caseInsensitive),
           let match = regex.firstMatch(in: ack, range: NSRange(ack.startIndex..., in: ack)),
           let range = Range(match.range(at: 1), in: ack) {
            extractedNo = String(ack[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        
        if !cleanNo.isEmpty || !extractedNo.isEmpty {
            if let match = cached.first(where: { f in
                let fNo = f.faturaNo.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !f.isDeleted && !fNo.isEmpty else { return false }
                if !cleanNo.isEmpty && (fNo.caseInsensitiveCompare(cleanNo) == .orderedSame || fNo.lowercased().hasPrefix(cleanNo.lowercased()) || cleanNo.lowercased().hasPrefix(fNo.lowercased())) {
                    return true
                }
                if !extractedNo.isEmpty && (fNo.caseInsensitiveCompare(extractedNo) == .orderedSame || fNo.lowercased().hasPrefix(extractedNo.lowercased())) {
                    return true
                }
                return false
            }) {
                return match
            }
            let searchNo = !cleanNo.isEmpty ? cleanNo : extractedNo
            if let encoded = searchNo.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
               let fetched: [Fatura] = try? await SupabaseService.shared.fetch(from: "faturalar", filters: ["fatura_no": "eq.\(encoded)"], limit: 1),
               let first = fetched.first {
                return first
            }
        }
        
        if isInvoiceMovement(h) {
            let hDate = String((h.tarih ?? "").prefix(10))
            let hAmount = h.borc > 0 ? h.borc : h.alacak
            if let matchByAmt = cached.first(where: { f in
                !f.isDeleted &&
                f.cariId == h.cariId &&
                String(f.tarih.prefix(10)) == hDate &&
                abs(f.genelToplam - hAmount) < 0.01
            }) {
                return matchByAmt
            }
        }
        return nil
    }
    
    private func loadFaturaKalemler(for fatura: Fatura) async -> [FaturaKalem] {
        if let k = fatura.kalemler, !k.isEmpty { return k }
        let fetched: [FaturaKalem] = (try? await SupabaseService.shared.fetch(
            from: "fatura_detaylar",
            filters: ["fatura_id": "eq.\(fatura.id)"],
            applyTenantFilter: true
        )) ?? []
        return fetched
    }
    
    private func beginEditHareket(_ h: CariHareket) {
        if isInvoiceMovement(h) {
            Task {
                if let fatura = await findLinkedFatura(for: h) {
                    let kalemler = await loadFaturaKalemler(for: fatura)
                    await MainActor.run {
                        self.editingFatura = fatura
                        self.editingFaturaKalemler = kalemler
                        self.showFaturaEditSheet = true
                    }
                } else {
                    await MainActor.run {
                        self.actionErrorMessage = "Bu harekete bağlı fatura kaydı bulunamadı."
                    }
                }
            }
        } else {
            let t = (h.islemTuru ?? "").lowercased(with: Locale(identifier: "tr_TR"))
            if t.contains("borç dekont") || t.contains("borc dekont") {
                activeTransactionType = "Borç Dekontu"
            } else if t.contains("alacak dekont") {
                activeTransactionType = "Alacak Dekontu"
            } else if h.borc > 0 || t.contains("ödeme") || t.contains("odeme") || t.contains("tediye") {
                activeTransactionType = "Ödeme"
            } else {
                activeTransactionType = "Tahsilat"
            }
            editingHareket = h
            showTransactionModal = true
        }
    }
    
    private func generateHareketPDFData(_ h: CariHareket) async -> (Data, String)? {
        #if canImport(UIKit)
        if isInvoiceMovement(h), let fatura = await findLinkedFatura(for: h) {
            let kalemler = await loadFaturaKalemler(for: fatura)
            if let data = await PDFService.shared.fetchOrGenerateFaturaPDF(fatura: fatura, kalemler: kalemler, firma: .varsayilan) {
                return (data, "Fatura_\(fatura.faturaNo).pdf")
            }
        }
        return await PDFService.shared.fetchOrGenerateHareketPDF(hareket: h, cari: currentCari, firma: .varsayilan)
        #else
        return nil
        #endif
    }

    private func openFaturaPDF(_ fatura: Fatura) {
        #if canImport(UIKit)
        Task { @MainActor in
            isGeneratingPDF = true
            let kalemler = await loadFaturaKalemler(for: fatura)
            let data = await PDFService.shared.fetchOrGenerateFaturaPDF(
                fatura: fatura,
                kalemler: kalemler,
                firma: .varsayilan
            )
            isGeneratingPDF = false
            if let d = data {
                pdfPreviewItem = PDFPreviewItem(
                    title: "Fatura - \(fatura.faturaNo)",
                    data: d,
                    fileName: "Fatura_\(fatura.faturaNo).pdf"
                )
            } else {
                actionErrorMessage = "Fatura PDF belgesi oluşturulamadı."
            }
        }
        #endif
    }

    private func generateEvrakPDFData(_ ev: CariEvrakDisplayItem) async -> (Data, String)? {
        #if canImport(UIKit)
        let vadeIso = AppFormatters.isoDate.string(from: ev.vadeDate)
        let syntheticHareket = CariHareket(
            id: ev.id,
            cariId: currentCari.id,
            tarih: vadeIso,
            belgeNo: ev.no,
            islemTuru: "\(ev.type) (\(ev.yon))",
            aciklama: "Banka: \(ev.banka) • Durum: \(ev.durum)",
            borc: ev.yon == "Verilen" ? ev.tutar : 0.0,
            alacak: ev.yon == "Alınan" ? ev.tutar : 0.0,
            vadeTarihi: vadeIso
        )
        return await PDFService.shared.fetchOrGenerateHareketPDF(
            hareket: syntheticHareket,
            cari: currentCari,
            firma: .varsayilan
        )
        #else
        return nil
        #endif
    }

    private func openEvrakPDF(_ ev: CariEvrakDisplayItem) {
        #if canImport(UIKit)
        Task { @MainActor in
            isGeneratingPDF = true
            let generated = await generateEvrakPDFData(ev)
            isGeneratingPDF = false
            if let (data, fileName) = generated {
                pdfPreviewItem = PDFPreviewItem(
                    title: "\(ev.type) - \(ev.no)",
                    data: data,
                    fileName: fileName
                )
            } else {
                actionErrorMessage = "Evrak PDF belgesi oluşturulamadı."
            }
        }
        #endif
    }
    
    private func shareHareketPDF(_ h: CariHareket) async {
        #if canImport(UIKit)
        await MainActor.run { self.isGeneratingPDF = true }
        let generated = await generateHareketPDFData(h)
        await MainActor.run {
            self.isGeneratingPDF = false
            if let (data, fileName) = generated {
                PDFService.shared.sharePDF(data: data, fileName: fileName)
            } else {
                self.actionErrorMessage = "İşlem PDF belgesi oluşturulamadı."
            }
        }
        #endif
    }
    
    private func formattedHareketSummary(_ h: CariHareket) -> String {
        let tarih = String((h.tarih ?? "-").prefix(10))
        let tur = h.islemTuru ?? "Cari Hareket"
        let doc = h.belgeNo ?? "-"
        let tutar = h.borc > 0 ? h.borc : h.alacak
        let yon = h.borc > 0 ? "Borç" : "Alacak"
        let currentNet = netBakiye
        let bakiyeYon = currentNet < 0 ? "Alacak" : "Borç"
        var lines = [
            "Sayın \(currentCari.unvan),",
            "Tarih: \(tarih)",
            "Belge No: \(doc)",
            "İşlem: \(tur)",
            "Tutar: \(AppFormatters.money(tutar)) (\(yon))"
        ]
        if let ack = h.aciklama, !ack.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("Açıklama: \(ack)")
        }
        lines.append("Güncel Bakiye: \(AppFormatters.money(abs(currentNet))) (\(bakiyeYon))")
        lines.append("İyi çalışmalar dileriz.")
        return lines.joined(separator: "\n")
    }
    
    private func shareHareketWhatsApp(_ h: CariHareket) {
        let phone = (currentCari.gsm ?? currentCari.telefon ?? "").filter { $0.isNumber }
        var formattedPhone = phone
        if formattedPhone.hasPrefix("0") {
            formattedPhone = "90" + formattedPhone.dropFirst()
        } else if !formattedPhone.hasPrefix("90") && !formattedPhone.isEmpty {
            formattedPhone = "90" + formattedPhone
        }
        let msg = formattedHareketSummary(h)
        let encodedMsg = msg.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlStr = !formattedPhone.isEmpty ? "whatsapp://send?phone=\(formattedPhone)&text=\(encodedMsg)" : "whatsapp://send?text=\(encodedMsg)"
        
        #if canImport(UIKit)
        if let url = URL(string: urlStr), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        } else if let webUrl = URL(string: "https://wa.me/\(formattedPhone)?text=\(encodedMsg)") {
            UIApplication.shared.open(webUrl)
        } else {
            shareHareketText(h)
        }
        #endif
    }
    
    private func shareHareketText(_ h: CariHareket) {
        #if canImport(UIKit)
        let summary = formattedHareketSummary(h)
        Task { @MainActor in
            var items: [Any] = [summary]
            if let (data, fileName) = await generateHareketPDFData(h) {
                let safeName = fileName.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: " ", with: "_")
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
                if (try? data.write(to: tempURL, options: .atomic)) != nil {
                    items.append(tempURL)
                }
            }
            self.shareActivityItems = items
            self.showActivityShareSheet = true
        }
        #endif
    }
    
    private func deleteSingleHareket(_ h: CariHareket) async {
        await MainActor.run { isDeletingHareketler = true }
        do {
            if isInvoiceMovement(h), let fatura = await findLinkedFatura(for: h) {
                try await TransactionService.shared.deleteInvoiceAtomic(fatura: fatura)
            } else {
                try await TransactionService.shared.deleteFinancialHareket(h)
            }
            await MainActor.run {
                if let refreshed = DataStore.shared.cariler.first(where: { $0.id == currentCari.id }) {
                    currentCari = refreshed
                    onUpdate?(refreshed)
                }
                HardwareService.shared.hapticSuccess()
                isDeletingHareketler = false
            }
            await loadAllCariDetails()
        } catch {
            await MainActor.run {
                isDeletingHareketler = false
                actionErrorMessage = "Hareket silinemedi: \(error.localizedDescription)"
            }
        }
    }
    
    private func deleteSelectedHareketler() async {
        let targets = hareketler.filter { selectedHareketIds.contains($0.id) }
        guard !targets.isEmpty else { return }
        await MainActor.run { isDeletingHareketler = true }
        do {
            var processedFaturaIds = Set<String>()
            var financialTargets: [CariHareket] = []
            for h in targets {
                if isInvoiceMovement(h), let fatura = await findLinkedFatura(for: h) {
                    if processedFaturaIds.insert(fatura.id).inserted {
                        try await TransactionService.shared.deleteInvoiceAtomic(fatura: fatura)
                    }
                } else {
                    financialTargets.append(h)
                }
            }
            if !financialTargets.isEmpty {
                try await TransactionService.shared.deleteFinancialHareketler(financialTargets)
            }
            await MainActor.run {
                if let refreshed = DataStore.shared.cariler.first(where: { $0.id == currentCari.id }) {
                    currentCari = refreshed
                    onUpdate?(refreshed)
                }
                selectedHareketIds.removeAll()
                isSelectionMode = false
                isDeletingHareketler = false
                HardwareService.shared.hapticSuccess()
            }
            await loadAllCariDetails()
        } catch {
            await MainActor.run {
                isDeletingHareketler = false
                actionErrorMessage = "Seçilen hareketler silinemedi: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - Hareket Önizleme Sayfası (Görüntüle)
private struct CariHareketPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let cari: CariKart
    let hareket: CariHareket
    let isInvoiceLinked: Bool
    let paymentMethodText: String
    let onEdit: () -> Void
    let onViewPDF: () async -> (Data, String)?
    let onSharePDF: () async -> Void
    let onShareWhatsApp: () -> Void
    let onShareText: () -> Void
    
    @State private var isLoadingPDF: Bool = false
    @State private var localPDFItem: PDFPreviewItem? = nil
    
    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: "080A0C").ignoresSafeArea()
                
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        let isBorc = hareket.borc > 0
                        let tutar = isBorc ? hareket.borc : hareket.alacak
                        
                        VStack(spacing: 8) {
                            Text(hareket.islemTuru ?? "Cari Hareket")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Color(hex: "94A3B8"))
                            
                            Text("\(isBorc ? "-" : "+")\(AppFormatters.money(tutar))")
                                .font(.system(size: 28, weight: .black))
                                .foregroundColor(isBorc ? Color(hex: "EF4444") : Color(hex: "10B981"))
                            
                            Text(cari.unvan)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .background(Color(hex: "121216"))
                        .cornerRadius(16)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
                        
                        VStack(spacing: 10) {
                            previewRow(label: "Tarih", value: String((hareket.tarih ?? "-").prefix(10)))
                            Divider().background(Color.white.opacity(0.06))
                            previewRow(label: "Evrak / Belge No", value: hareket.belgeNo ?? "-")
                            Divider().background(Color.white.opacity(0.06))
                            previewRow(label: "İşlem Türü", value: hareket.islemTuru ?? "-")
                            Divider().background(Color.white.opacity(0.06))
                            previewRow(label: "Ödeme Şekli", value: paymentMethodText)
                            Divider().background(Color.white.opacity(0.06))
                            previewRow(label: "Borç", value: AppFormatters.money(hareket.borc), color: hareket.borc > 0 ? Color(hex: "EF4444") : .white)
                            Divider().background(Color.white.opacity(0.06))
                            previewRow(label: "Alacak", value: AppFormatters.money(hareket.alacak), color: hareket.alacak > 0 ? Color(hex: "10B981") : .white)
                            Divider().background(Color.white.opacity(0.06))
                            previewRow(label: "Vade Tarihi", value: hareket.vadeTarihi.map { String($0.prefix(10)) } ?? "-")
                            Divider().background(Color.white.opacity(0.06))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Açıklama")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(Color(hex: "8E8E93"))
                                Text((hareket.aciklama ?? "").isEmpty ? "-" : (hareket.aciklama ?? "-"))
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(16)
                        .background(Color(hex: "121216"))
                        .cornerRadius(16)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
                        
                        #if canImport(UIKit)
                        Button {
                            Task { @MainActor in
                                isLoadingPDF = true
                                let res = await onViewPDF()
                                isLoadingPDF = false
                                if let (data, fileName) = res {
                                    localPDFItem = PDFPreviewItem(title: fileName, data: data, fileName: fileName)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if isLoadingPDF {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: "doc.text.fill")
                                }
                                Text(isInvoiceLinked ? "Fatura PDF Görüntüle" : "Makbuz / Belge PDF Görüntüle")
                            }
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color(hex: "2563EB"))
                            .cornerRadius(12)
                        }
                        .disabled(isLoadingPDF)
                        #endif
                        
                        HStack(spacing: 8) {
                            #if canImport(UIKit)
                            Button {
                                Task { await onSharePDF() }
                            } label: {
                                Label("PDF", systemImage: "doc.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color(hex: "1E293B"))
                                    .cornerRadius(10)
                            }
                            #endif
                            
                            Button {
                                onShareWhatsApp()
                            } label: {
                                Label("WhatsApp", systemImage: "message.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color(hex: "25D366"))
                                    .cornerRadius(10)
                            }
                            
                            #if canImport(UIKit)
                            Button {
                                dismiss()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    onShareText()
                                }
                            } label: {
                                Label("Metin", systemImage: "envelope.fill")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(Color(hex: "1E293B"))
                                    .cornerRadius(10)
                            }
                            #endif
                        }
                        
                        Button {
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                onEdit()
                            }
                        } label: {
                            Label("Hareketi Düzenle", systemImage: "square.and.pencil")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color(hex: "D97706"))
                                .cornerRadius(12)
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Hareket Detayı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                        .foregroundColor(Color(hex: "94A3B8"))
                }
            }
            #if canImport(UIKit)
            .sheet(item: $localPDFItem) { item in
                PDFViewerModal(title: item.title, pdfData: item.data, fileName: item.fileName)
            }
            #endif
        }
    }
    
    private func previewRow(label: String, value: String, color: Color = .white) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: "8E8E93"))
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(color)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct CariEvrakPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let cari: CariKart
    let evrak: CariEvrakDisplayItem
    let onViewPDF: () async -> (Data, String)?

    @State private var isLoadingPDF: Bool = false
    @State private var localPDFItem: PDFPreviewItem? = nil

    var body: some View {
        NavigationStack {
            ZStack {
                Color(hex: "080A0C").ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        VStack(spacing: 8) {
                            Text("\(evrak.type) • \(evrak.yon)")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Color(hex: "94A3B8"))

                            Text(AppFormatters.money(evrak.tutar))
                                .font(.system(size: 28, weight: .black))
                                .foregroundColor(evrak.yon == "Alınan" ? Color(hex: "10B981") : Color(hex: "EF4444"))

                            Text(cari.unvan)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(18)
                        .background(Color(hex: "121216"))
                        .cornerRadius(16)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))

                        VStack(spacing: 10) {
                            evrakRow(label: "Evrak Türü", value: evrak.type)
                            Divider().background(Color.white.opacity(0.06))
                            evrakRow(label: "Yön", value: evrak.yon)
                            Divider().background(Color.white.opacity(0.06))
                            evrakRow(label: "Seri / Evrak No", value: evrak.no)
                            Divider().background(Color.white.opacity(0.06))
                            evrakRow(label: "Vade Tarihi", value: evrak.vadeText)
                            Divider().background(Color.white.opacity(0.06))
                            evrakRow(label: "Vade Durumu", value: evrak.kalanGunText, color: evrak.isOverdue ? Color(hex: "EF4444") : Color(hex: "10B981"))
                            Divider().background(Color.white.opacity(0.06))
                            evrakRow(label: "Banka / Borçlu", value: evrak.banka)
                            Divider().background(Color.white.opacity(0.06))
                            evrakRow(label: "Durum", value: evrak.durum)
                        }
                        .padding(16)
                        .background(Color(hex: "121216"))
                        .cornerRadius(16)
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))

                        #if canImport(UIKit)
                        Button {
                            Task { @MainActor in
                                isLoadingPDF = true
                                let res = await onViewPDF()
                                isLoadingPDF = false
                                if let (data, fileName) = res {
                                    localPDFItem = PDFPreviewItem(title: "\(evrak.type) - \(evrak.no)", data: data, fileName: fileName)
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                if isLoadingPDF {
                                    ProgressView().tint(.white)
                                } else {
                                    Image(systemName: "doc.text.fill")
                                }
                                Text("\(evrak.type) PDF Görüntüle")
                            }
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(Color(hex: "2563EB"))
                            .cornerRadius(12)
                        }
                        .disabled(isLoadingPDF)
                        #endif
                    }
                    .padding(16)
                }
            }
            .navigationTitle("\(evrak.type) Detayı")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                        .foregroundColor(Color(hex: "94A3B8"))
                }
            }
            #if canImport(UIKit)
            .sheet(item: $localPDFItem) { item in
                PDFViewerModal(title: item.title, pdfData: item.data, fileName: item.fileName)
            }
            #endif
        }
    }

    private func evrakRow(label: String, value: String, color: Color = .white) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 12))
                .foregroundColor(Color(hex: "8E8E93"))
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(color)
                .multilineTextAlignment(.trailing)
        }
    }
}

private struct CariEkstreRow: Identifiable, Hashable {
    var id: String { hareket.id }
    let hareket: CariHareket
    let tarihDate: Date
    let tarihText: String
    let vadeText: String?
    let islemTuruText: String
    let aciklamaText: String
    let kalanBakiye: Double
}

private struct AgingDonutSegment: Identifiable {
    let id: String
    let startFraction: Double
    let endFraction: Double
    let color: Color
}
