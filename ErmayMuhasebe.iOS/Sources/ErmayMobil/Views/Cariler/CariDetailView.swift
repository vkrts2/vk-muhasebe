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
    @State private var showHareketActionDialog: Bool = false
    @State private var showShareOptionsDialog: Bool = false
    @State private var showSingleDeleteConfirm: Bool = false
    @State private var editingHareket: CariHareket? = nil
    @State private var previewingHareket: CariHareket? = nil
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
    @State private var isLoadingHareketler: Bool = false
    @State private var activeListTab: Int = 0 // 0: Hareketler, 1: Faturalar, 2: Çek / Senetler
    @State private var cariFaturalar: [Fatura] = []
    @State private var cariCekler: [Cek] = []
    @State private var gecikenBorcToplam: Double = 0.0
    @State private var performansSkoru: String = "A+"
    @State private var performansMetni: String = "Zamanında Öder / Gecikme Yok"
    
    public init(cari: CariKart, onUpdate: ((CariKart) -> Void)? = nil, onDelete: ((CariKart) -> Void)? = nil) {
        _currentCari = State(initialValue: cari)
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
                    Text("QuestPDF Ekstresi Hazırlanıyor...")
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
        #if canImport(UIKit)
        .sheet(isPresented: $showActivityShareSheet) {
            ShareSheet(activityItems: shareActivityItems)
        }
        #endif
        .confirmationDialog("Hareket İşlemi", isPresented: $showHareketActionDialog, titleVisibility: .visible) {
            Button("Görüntüle") {
                if let h = selectedHareketForAction {
                    previewingHareket = h
                }
            }
            Button("Düzenle") {
                if let h = selectedHareketForAction {
                    beginEditHareket(h)
                }
            }
            Button("Paylaş") {
                if selectedHareketForAction != nil {
                    showShareOptionsDialog = true
                }
            }
            Button("Sil", role: .destructive) {
                if selectedHareketForAction != nil {
                    showSingleDeleteConfirm = true
                }
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .confirmationDialog("Hareketi Paylaş", isPresented: $showShareOptionsDialog, titleVisibility: .visible) {
            Button("PDF / Makbuz Paylaş") {
                if let h = selectedHareketForAction {
                    Task { await shareHareketPDF(h) }
                }
            }
            Button("WhatsApp ile Paylaş") {
                if let h = selectedHareketForAction {
                    shareHareketWhatsApp(h)
                }
            }
            Button("Metin / E-posta ile Paylaş") {
                if let h = selectedHareketForAction {
                    shareHareketText(h)
                }
            }
            Button("Vazgeç", role: .cancel) {}
        }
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
            CariYaslandirmaModalView(cari: currentCari)
        }
        // Düzenle Formu (onSave bağlı)
        .sheet(isPresented: $showEditForm) {
            CariFormView(cariToEdit: currentCari) { updated in
                currentCari = updated
                onUpdate?(updated)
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
            
            // Hızlı Ekstre PDF Butonu
            Button {
                exportEkstre(detayli: false)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "printer.fill")
                    Text("Ekstre")
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color.white.opacity(0.1))
                .cornerRadius(8)
            }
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
            
            // Bakiye Box (Borç / Alacak)
            let netBakiye = currentCari.signedBakiye
            HStack {
                VStack(spacing: 2) {
                    Text("Toplam Borç")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color(hex: "8E8E93"))
                    Text(AppFormatters.money(netBakiye > 0 ? netBakiye : 0))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color(hex: "EF4444"))
                }
                .frame(maxWidth: .infinity)
                
                Rectangle()
                    .fill(Color.white.opacity(0.1))
                    .frame(width: 1, height: 36)
                
                VStack(spacing: 2) {
                    Text("Toplam Alacak")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(Color(hex: "8E8E93"))
                    Text(AppFormatters.money(netBakiye < 0 ? abs(netBakiye) : 0))
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(Color(hex: "10B981"))
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.04))
            .cornerRadius(12)
            
            // Geciken Borç & Performans Skoru (Masaüstü Birebir)
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "clock.badge.exclamationmark")
                        .foregroundColor(gecikenBorcToplam > 0 ? Color(hex: "EF4444") : Color(hex: "10B981"))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Geciken Borç")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(Color(hex: "8E8E93"))
                        Text(AppFormatters.money(gecikenBorcToplam))
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(gecikenBorcToplam > 0 ? Color(hex: "EF4444") : .white)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color.white.opacity(0.04))
                .cornerRadius(10)
                
                HStack(spacing: 6) {
                    Text(performansSkoru)
                        .font(.system(size: 13, weight: .black))
                        .foregroundColor(performansSkoru.hasPrefix("A") ? Color(hex: "10B981") : (performansSkoru == "B" ? Color(hex: "F59E0B") : Color(hex: "EF4444")))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(6)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ödeme Skoru")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(Color(hex: "8E8E93"))
                        Text(performansMetni)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(Color.white.opacity(0.04))
                .cornerRadius(10)
            }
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
    private func renderTabbedLists() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            // Tab Selector
            HStack(spacing: 6) {
                tabSelectorBtn(title: "Hareketler (\(hareketler.count))", index: 0)
                tabSelectorBtn(title: "Faturalar (\(cariFaturalar.count))", index: 1)
                tabSelectorBtn(title: "Çek/Senet (\(cariCekler.count))", index: 2)
            }
            
            if activeListTab == 0 {
                renderHareketlerContent()
            } else if activeListTab == 1 {
                renderFaturalarContent()
            } else {
                renderCekSenetContent()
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
        } label: {
            Text(title)
                .font(.system(size: 11, weight: isSel ? .bold : .medium))
                .foregroundColor(isSel ? .white : Color(hex: "8E8E93"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(isSel ? Color(hex: "2563EB") : Color.white.opacity(0.05))
                .cornerRadius(8)
        }
    }
    
    @ViewBuilder
    private func renderHareketlerContent() -> some View {
        VStack(spacing: 8) {
            if !hareketler.isEmpty {
                HStack(spacing: 8) {
                    if isSelectionMode {
                        let allSelected = selectedHareketIds.count == hareketler.count
                        Button {
                            if allSelected {
                                selectedHareketIds.removeAll()
                            } else {
                                selectedHareketIds = Set(hareketler.map(\.id))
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
                        Text("İşlemler (\(hareketler.count))")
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
                .padding(.bottom, 4)
            }
            
            if hareketler.isEmpty && !isLoadingHareketler {
                Text("Henüz hareket kaydı bulunmuyor.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "64748B"))
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ForEach(Array(hareketler.enumerated()), id: \.element.id) { idx, h in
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
                            selectedHareketForAction = h
                            showHareketActionDialog = true
                        }
                    } label: {
                        HStack(spacing: 10) {
                            if isSelectionMode {
                                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 18))
                                    .foregroundColor(isSelected ? Color(hex: "3B82F6") : Color(hex: "64748B"))
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(h.islemTuru ?? "İşlem") • \(h.aciklama ?? "")")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text("\(String((h.tarih ?? "-").prefix(10))) • \(h.belgeNo ?? "")")
                                    .font(.system(size: 10))
                                    .foregroundColor(Color(hex: "8E8E93"))
                            }
                            
                            Spacer()
                            
                            let isBorc = h.borc > 0
                            let val = isBorc ? h.borc : h.alacak
                            Text("\(isBorc ? "-" : "+")\(AppFormatters.money(val))")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(isBorc ? Color(hex: "EF4444") : Color(hex: "10B981"))
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, isSelectionMode ? 6 : 0)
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
                    
                    if idx < hareketler.count - 1 {
                        Divider().background(Color.white.opacity(0.06))
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func renderFaturalarContent() -> some View {
        VStack(spacing: 0) {
            if cariFaturalar.isEmpty {
                Text("Bu cariye ait fatura bulunamadı.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "64748B"))
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ForEach(Array(cariFaturalar.enumerated()), id: \.element.id) { idx, f in
                    let isAlis = f.faturaTuru.localizedCaseInsensitiveContains("alış") || f.faturaTuru.localizedCaseInsensitiveContains("alis")
                    let vDate = AppFormatters.isoDate.date(from: f.vadeTarihi ?? "") ?? (AppFormatters.shortDate.date(from: f.vadeTarihi ?? "") ?? Date())
                    let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: vDate)).day ?? 0
                    
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(f.faturaNo) • \(isAlis ? "Alış Faturası" : "Satış Faturası")")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                            Text("\(String(f.tarih.prefix(10))) • Vade: \(String((f.vadeTarihi ?? "-").prefix(10)))")
                                .font(.system(size: 10))
                                .foregroundColor(Color(hex: "8E8E93"))
                        }
                        
                        Spacer()
                        
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(AppFormatters.money(f.genelToplam))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(isAlis ? Color(hex: "D97706") : Color(hex: "10B981"))
                            
                            Text(days < 0 ? "\(abs(days)) GÜN GECİKTİ" : (days == 0 ? "BUGÜN" : "\(days) Gün Kaldı"))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(days < 0 ? Color(hex: "EF4444") : Color(hex: "10B981"))
                        }
                    }
                    .padding(.vertical, 10)
                    
                    if idx < cariFaturalar.count - 1 {
                        Divider().background(Color.white.opacity(0.06))
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func renderCekSenetContent() -> some View {
        VStack(spacing: 0) {
            if cariCekler.isEmpty {
                Text("Bu cariye ait bekleyen çek / senet bulunamadı.")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "64748B"))
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                ForEach(Array(cariCekler.enumerated()), id: \.element.id) { idx, c in
                    let vDate = AppFormatters.isoDate.date(from: c.vadeTarihi) ?? (AppFormatters.shortDate.date(from: c.vadeTarihi) ?? Date())
                    let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: vDate)).day ?? 0
                    
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(c.cekSenetNo) • \(c.banka ?? (c.borclu ?? "Evrak"))")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(.white)
                            Text("Vade: \(String(c.vadeTarihi.prefix(10))) • \(c.durum)")
                                .font(.system(size: 10))
                                .foregroundColor(Color(hex: "8E8E93"))
                        }
                        
                        Spacer()
                        
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(AppFormatters.money(c.tutar))
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(Color(hex: "3B82F6"))
                            
                            Text(days < 0 ? "\(abs(days)) GÜN GECİKTİ" : (days == 0 ? "BUGÜN" : "\(days) Gün Kaldı"))
                                .font(.system(size: 9, weight: .bold))
                                .foregroundColor(days < 0 ? Color(hex: "EF4444") : Color(hex: "10B981"))
                        }
                    }
                    .padding(.vertical, 10)
                    
                    if idx < cariCekler.count - 1 {
                        Divider().background(Color.white.opacity(0.06))
                    }
                }
            }
        }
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
        let bakiyeVal = max(0.0, currentCari.signedBakiye)
        let limit = currentCari.riskLimiti ?? 50000.0
        let pct = limit > 0 ? min(max(0.0, bakiyeVal / limit), 1.0) : 0.0
        let isCritical = pct > 0.85
        
        VStack(alignment: .leading, spacing: 12) {
            Text("Risk ve Limit Durumu")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)
            
            HStack {
                Text("Kullanılan Limit")
                    .font(.system(size: 12))
                    .foregroundColor(Color(hex: "8E8E93"))
                Spacer()
                Text("\(AppFormatters.money(bakiyeVal)) / \(AppFormatters.money(limit))")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
            }
            
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.white.opacity(0.08))
                        .frame(height: 8)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isCritical ? Color(hex: "EF4444") : Color(hex: "10B981"))
                        .frame(width: max(geo.size.width * CGFloat(pct), 6), height: 8)
                }
            }
            .frame(height: 8)
            
            HStack {
                Text("Doluluk: %\(Int(pct * 100))")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(isCritical ? Color(hex: "EF4444") : Color(hex: "10B981"))
                Spacer()
                Text("Kalan: \(AppFormatters.money(max(0, limit - bakiyeVal)))")
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: "8E8E93"))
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
    private func loadAllCariDetails() async {
        isLoadingHareketler = true
        do {
            let fetched = try await SupabaseService.shared.fetchCariHareketler(cariId: currentCari.id)
            
            // Faturalar
            let faturalar = DataStore.shared.faturalar.filter { f in
                !f.isDeleted && (f.cariId == currentCari.id || (f.cariUnvan ?? "").localizedCaseInsensitiveContains(currentCari.unvan))
            }.sorted { $0.tarih > $1.tarih }
            
            // Çek & Senetler
            var cekList: [Cek] = []
            if let intId = Int(currentCari.id) {
                let fetchedCekler: [Cek] = (try? await SupabaseService.shared.fetch(from: "cekler", filters: ["cari_id": "eq.\(intId)"])) ?? []
                let fetchedSenetler: [Cek] = (try? await SupabaseService.shared.fetch(from: "senetler", filters: ["cari_id": "eq.\(intId)"])) ?? []
                cekList = fetchedCekler + fetchedSenetler
            }
            
            // Geciken Borç & Performans Skoru Hesaplama (Masaüstü Birebir)
            let today = Calendar.current.startOfDay(for: Date())
            var overdueSum: Double = 0.0
            var overdueFaturalar: [Fatura] = []
            
            for f in faturalar where !f.isKapaliOrPaid {
                let isAlis = f.faturaTuru.localizedCaseInsensitiveContains("alış") || f.faturaTuru.localizedCaseInsensitiveContains("alis")
                // Müşteri için satış faturaları borç oluşturur
                if !isAlis {
                    let vDate = AppFormatters.isoDate.date(from: f.vadeTarihi ?? "") ?? (AppFormatters.shortDate.date(from: f.vadeTarihi ?? "") ?? Date())
                    let days = Calendar.current.dateComponents([.day], from: today, to: Calendar.current.startOfDay(for: vDate)).day ?? 0
                    if days < 0 {
                        overdueSum += f.genelToplam
                        overdueFaturalar.append(f)
                    }
                }
            }
            
            let score: String
            let desc: String
            if overdueFaturalar.isEmpty {
                score = "A+"
                desc = "Zamanında Öder / Gecikme Yok"
            } else {
                var totalDelayDays = 0
                for f in overdueFaturalar {
                    let vDate = AppFormatters.isoDate.date(from: f.vadeTarihi ?? "") ?? (AppFormatters.shortDate.date(from: f.vadeTarihi ?? "") ?? Date())
                    let days = abs(Calendar.current.dateComponents([.day], from: today, to: Calendar.current.startOfDay(for: vDate)).day ?? 0)
                    totalDelayDays += days
                }
                let avgDelay = Double(totalDelayDays) / Double(overdueFaturalar.count)
                if avgDelay <= 5 {
                    score = "A"
                    desc = "Güvenilir (Ort. \(Int(avgDelay)) gün gecikmeli)"
                } else if avgDelay <= 15 {
                    score = "B"
                    desc = "Standart (Ort. \(Int(avgDelay)) gün gecikmeli)"
                } else if avgDelay <= 30 {
                    score = "C"
                    desc = "Riskli (Ort. \(Int(avgDelay)) gün gecikmeli)"
                } else {
                    score = "F"
                    desc = "Kritik (Ort. \(Int(avgDelay)) gün gecikmeli)"
                }
            }
            
            await MainActor.run {
                self.hareketler = fetched
                self.cariFaturalar = faturalar
                self.cariCekler = cekList
                self.gecikenBorcToplam = overdueSum
                self.performansSkoru = score
                self.performansMetni = desc
                self.isLoadingHareketler = false
            }
        } catch {
            print("[CariDetail] Detaylar çekilemedi: \(error)")
            await MainActor.run {
                self.isLoadingHareketler = false
            }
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
        
        let netBakiye = currentCari.signedBakiye
        let bakiyeTuruMetin = netBakiye < 0 ? "Alacak" : "Borç"
        let bakiyeStr = AppFormatters.money(abs(netBakiye))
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
    
    // MARK: - PDF Ekstre Üretimi & Önizleme (QuestPDF Destekli)
    private func exportEkstre(detayli: Bool) {
        #if canImport(UIKit)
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
        let header = "Tarih;Belge No;İşlem Türü;Açıklama;Borç;Alacak\n"
        let rows = hareketler.map { h in
            "\(h.tarih ?? "");\(h.belgeNo ?? "");\(h.islemTuru ?? "");\(h.aciklama ?? "");\(String(format: "%.2f", h.borc));\(String(format: "%.2f", h.alacak))"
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
        let netBakiye = currentCari.signedBakiye
        if abs(netBakiye) > 0.01 {
            deleteErrorMessage = "Bakiyesi sıfır olmayan (\(AppFormatters.money(abs(netBakiye)))) cari kart silinemez."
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
        if doc.hasPrefix("KPL-") || doc.hasPrefix("FTR") || doc.hasPrefix("FAT") || doc.hasPrefix("MB-FTR") {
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
        if combined.contains("eft") || combined.contains("havale") { return "Havale / EFT" }
        if combined.contains("çek") || combined.contains("cek") || combined.contains("senet") || combined.contains("ck-") { return "Çek / Senet" }
        if combined.contains("dekont") || combined.contains("dkt-") { return "Dekont" }
        if combined.contains("nakit") || combined.contains("kasa") { return "Nakit" }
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
        let tutar = h.borc > 0 ? h.borc : h.alacak
        if let data = await PDFService.shared.fetchOrGenerateMakbuzPDF(
            makbuzTipi: h.islemTuru ?? "Tahsilat",
            cariUnvan: currentCari.unvan,
            tarih: h.tarih ?? AppFormatters.isoDate.string(from: Date()),
            tutar: tutar,
            aciklama: h.aciklama,
            firma: .varsayilan
        ) {
            let safeDoc = (h.belgeNo ?? h.id).replacingOccurrences(of: "/", with: "_")
            return (data, "Makbuz_\(safeDoc).pdf")
        }
        #endif
        return nil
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
        let netBakiye = currentCari.signedBakiye
        let bakiyeYon = netBakiye < 0 ? "Alacak" : "Borç"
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
        lines.append("Güncel Bakiye: \(AppFormatters.money(abs(netBakiye))) (\(bakiyeYon))")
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
