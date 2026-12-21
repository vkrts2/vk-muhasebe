import SwiftUI
#if canImport(UIKit)
import UIKit
import PDFKit
#endif

public struct ReportItemInfo: Identifiable, Hashable {
    public let id: String
    public let title: String
    public let category: String
    public let icon: String
    public let desc: String
    public let colorHex: String
    public let requiresCari: Bool
    public let isHeatmap: Bool
    public let headers: [String]
    public let defaultRows: [[String]]

    public init(
        id: String,
        title: String,
        category: String,
        icon: String,
        desc: String,
        colorHex: String,
        requiresCari: Bool = false,
        isHeatmap: Bool = false,
        headers: [String],
        defaultRows: [[String]] = []
    ) {
        self.id = id
        self.title = title
        self.category = category
        self.icon = icon
        self.desc = desc
        self.colorHex = colorHex
        self.requiresCari = requiresCari
        self.isHeatmap = isHeatmap
        self.headers = headers
        self.defaultRows = defaultRows
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public static func == (lhs: ReportItemInfo, rhs: ReportItemInfo) -> Bool {
        lhs.id == rhs.id
    }
}

// Exact 31 Desktop Reports (RaporListViewModel.GetAllReports(), RaporListViewModel.cs:243-273)
public let allReports: [ReportItemInfo] = [
    // --- GENEL DURUM (1) ---
    ReportItemInfo(
        id: "1",
        title: "Genel Özet",
        category: "Genel Durum",
        icon: "chart.pie.fill",
        desc: "İşletmenin genel mali özetini gösterir.",
        colorHex: "0061FF",
        headers: ["Rapor Kalemi", "Tutar"]
    ),

    // --- FİNANS (7) ---
    ReportItemInfo(
        id: "2",
        title: "Aylık Tahsilat ve Ödeme Analizi",
        category: "Finans",
        icon: "calendar",
        desc: "Ay bazlı ödeme türlerine göre tahsilat ve yönlendirme özeti.",
        colorHex: "8B5CF6",
        headers: ["Ay/Yıl", "Nakit (Alınan)", "Nakit (Yönl.)", "K.Kartı (Alınan)", "K.Kartı (Yönl.)", "Havale (Alınan)", "Havale (Yönl.)", "Çek (Alınan)", "Çek (Yönl.)"]
    ),
    ReportItemInfo(
        id: "3",
        title: "Kredi Kartı Detay Raporu",
        category: "Finans",
        icon: "creditcard.fill",
        desc: "Kaydedilen ve yönlendirilen kredi kartı işlem detayları.",
        colorHex: "F59E0B",
        headers: ["Tarih", "Kimden Alındı", "Banka/Kart", "Kime Yönlendirildi", "Tutar", "Durum"]
    ),
    ReportItemInfo(
        id: "4",
        title: "Nakit İşlem Detay Raporu",
        category: "Finans",
        icon: "dollarsign.circle.fill",
        desc: "Tüm nakit kasa hareketlerinin detaylı dökümü.",
        colorHex: "10B981",
        headers: ["Tarih", "Cari Ünvan", "İşlem", "Açıklama", "Giren", "Çıkan"]
    ),
    ReportItemInfo(
        id: "5",
        title: "Çek Detay Raporu",
        category: "Finans",
        icon: "doc.plaintext.fill",
        desc: "Portföydeki ve işlem görmüş çeklerin detayları.",
        colorHex: "60A5FA",
        headers: ["Vade", "Çek No", "Cari Ünvan", "Banka/Şube", "Tutar", "Durum"]
    ),
    ReportItemInfo(
        id: "6",
        title: "Havale / EFT Detay Raporu",
        category: "Finans",
        icon: "paperplane.fill",
        desc: "Banka havale ve EFT işlemlerinin detaylı listesi.",
        colorHex: "3B82F6",
        headers: ["Tarih", "Müşteri", "Banka/Hesap", "Dekont No", "Tutar", "Durum"]
    ),
    ReportItemInfo(
        id: "7",
        title: "Gelir Tablosu",
        category: "Finans",
        icon: "chart.line.uptrend.xyaxis",
        desc: "Dönemsel gelir ve gider özeti.",
        colorHex: "10B981",
        headers: ["Kalem", "Tutar"]
    ),
    ReportItemInfo(
        id: "8",
        title: "Nakit Akış Tablosu",
        category: "Finans",
        icon: "waveform.path.ecg",
        desc: "Nakit giriş ve çıkışlarının takibi.",
        colorHex: "0061FF",
        headers: ["Tarih", "Açıklama", "Giren", "Çıkan", "Bakiye"]
    ),

    // --- CARİ HESAP (5) ---
    ReportItemInfo(
        id: "9",
        title: "Cari Bakiye Raporu",
        category: "Cari Hesap",
        icon: "person.2.fill",
        desc: "Müşteri ve tedarikçi bakiyeleri.",
        colorHex: "3B82F6",
        headers: ["Ünvan", "Şehir", "Borç", "Alacak", "Bakiye", "Durum"]
    ),
    ReportItemInfo(
        id: "10",
        title: "Cari Hareket Dökümü",
        category: "Cari Hesap",
        icon: "list.bullet.rectangle.portrait.fill",
        desc: "Cari hesapların işlem detayları.",
        colorHex: "60A5FA",
        requiresCari: true,
        headers: ["Tarih", "Ünvan", "İşlem", "Borç", "Alacak"]
    ),
    ReportItemInfo(
        id: "11",
        title: "Yaşlandırma Raporu",
        category: "Cari Hesap",
        icon: "clock.badge.exclamationmark.fill",
        desc: "Borç/alacak yaşlandırma analizi.",
        colorHex: "F59E0B",
        headers: ["Ünvan", "0-30 Gün", "31-60 Gün", "61-90 Gün", "90+ Gün", "Toplam"]
    ),
    ReportItemInfo(
        id: "12",
        title: "Hareketsiz Cariler",
        category: "Cari Hesap",
        icon: "person.crop.circle.badge.minus",
        desc: "İşlem görmeyen cari hesaplar.",
        colorHex: "8E8E93",
        headers: ["Ünvan", "Grup", "Telefon", "Son İşlem", "Gün"]
    ),
    ReportItemInfo(
        id: "13",
        title: "Vadesi Geçmiş Alacaklar",
        category: "Cari Hesap",
        icon: "bell.badge.fill",
        desc: "Ödeme süresi geçmiş tahsilatlar.",
        colorHex: "EF4444",
        headers: ["Müşteri", "Cari Bakiyesi", "Ort. Gecikme Günü", "Fatura / Evrak No", "Fatura Bakiyesi", "Gecikme (Gün)"]
    ),

    // --- STOK (5) ---
    ReportItemInfo(
        id: "14",
        title: "Stok Mevcudu",
        category: "Stok",
        icon: "shippingbox.fill",
        desc: "Güncel stok miktarları ve değerleri.",
        colorHex: "10B981",
        headers: ["Stok Kodu", "Stok Adı", "Kategori", "Miktar", "Ort. Alış F.", "Ort. Satış F.", "Satış F."]
    ),
    ReportItemInfo(
        id: "15",
        title: "Stok Hareketleri",
        category: "Stok",
        icon: "arrow.left.arrow.right.square.fill",
        desc: "Giriş-çıkış stok hareket dökümü.",
        colorHex: "0D9488",
        headers: ["Tarih", "Stok Adı", "İşlem", "Giren", "Çıkan", "Birim Fiyat", "Kalan"]
    ),
    ReportItemInfo(
        id: "16",
        title: "Kritik Stok Seviyesi",
        category: "Stok",
        icon: "exclamationmark.triangle.fill",
        desc: "Minimum seviyenin altındaki ürünler.",
        colorHex: "EF4444",
        headers: ["Stok Kodu", "Stok Adı", "Mevcut", "Min. Seviye", "Durum", "Satış Fiyatı"]
    ),
    ReportItemInfo(
        id: "17",
        title: "Ölü Stok Raporu",
        category: "Stok",
        icon: "archivebox.fill",
        desc: "Çakışan stok kartlarının listesi (Birleştirilmesi Gerekenler).",
        colorHex: "6B7280",
        headers: ["Stok Adı", "Barkod", "Stok Kodu", "Mevcut Miktar", "Çakışma Nedeni"]
    ),
    ReportItemInfo(
        id: "18",
        title: "Stok Devir Hızı",
        category: "Stok",
        icon: "arrow.triangle.2.circlepath",
        desc: "Stokların dönüşüm hızı analizi.",
        colorHex: "8B5CF6",
        headers: ["Stok Adı", "Mevcut Stok", "Toplam Satış (Çıkan)", "Stok Devir Hızı", "Kategori"]
    ),

    // --- SATIŞ (2) ---
    ReportItemInfo(
        id: "19",
        title: "Satış Faturası Dökümü",
        category: "Satış",
        icon: "doc.text.fill",
        desc: "Kesilen satış faturalarının listesi.",
        colorHex: "00FF87",
        headers: ["Fatura No", "Tarih", "Müşteri", "Ara Toplam", "KDV", "Genel Toplam"]
    ),
    ReportItemInfo(
        id: "20",
        title: "En Çok Satan Ürünler",
        category: "Satış",
        icon: "star.fill",
        desc: "Satış adedine göre top listeler.",
        colorHex: "F59E0B",
        headers: ["Sıra", "Ürün Adı", "Mevcut Stok", "Satış Fiyatı", "Kategori"]
    ),

    // --- KARLILIK (3) ---
    ReportItemInfo(
        id: "21",
        title: "Ürün Karlılık Raporu",
        category: "Karlılık",
        icon: "chart.bar.fill",
        desc: "Ürün bazlı kar/zarar analizi.",
        colorHex: "00FF87",
        headers: ["Ürün Adı", "Alış Fiyatı", "Satış Fiyatı", "Kar", "Kar Marjı %"]
    ),
    ReportItemInfo(
        id: "22",
        title: "Müşteri Karlılık Analizi",
        category: "Karlılık",
        icon: "person.badge.plus",
        desc: "Müşteri bazlı kar/zarar analizi.",
        colorHex: "8B5CF6",
        headers: ["Müşteri", "Toplam Satış", "Tahmini Maliyet", "Net Kar", "Kar Marjı (%)", "Fatura Sayısı"]
    ),
    ReportItemInfo(
        id: "23",
        title: "Detaylı Gelir ve Maliyet Analizi",
        category: "Karlılık",
        icon: "tablecells.fill",
        desc: "Tarih bazlı ürün satışlarının kime yapıldığı, en son kimden ne kadara alındığı ve satır bazlı kâr analizi.",
        colorHex: "0D9488",
        headers: [
            "Tarih", "Ürün Adı", "Müşteri (Kime)", "Miktar", "Satış Fiyatı",
            "Tutar (Net/KDV)", "Tahsilat Yöntemi & Süresi", "En Son Tedarikçi",
            "Alış Fiyatı & Değişim", "Maliyet", "Net Kar & Durum", "Marj", "Ödeme Yöntemi & Süresi"
        ]
    ),

    // --- STRATEJİK (8) ---
    ReportItemInfo(
        id: "24",
        title: "Müşteri ABC Analizi",
        category: "Stratejik",
        icon: "line.3.horizontal.decrease.circle.fill",
        desc: "Ciroya göre müşteri sınıflandırması. A Sınıfı: En yüksek %80, B Sınıfı: Sonraki %15, C Sınıfı: Kalan %5",
        colorHex: "8B5CF6",
        headers: ["Müşteri", "Toplam Satış", "Yüzde", "Sınıf"]
    ),
    ReportItemInfo(
        id: "25",
        title: "Kar-Zarar Mukayesesi",
        category: "Stratejik",
        icon: "arrow.triangle.swap",
        desc: "Yıllık, aylık ve haftalık bazda performans analizi.",
        colorHex: "0061FF",
        headers: ["Dönem", "Satış Tutarı", "Alış Tutarı", "Net Kar/Zarar"]
    ),
    ReportItemInfo(
        id: "26",
        title: "Müşteri Kayıp (Churn)",
        category: "Stratejik",
        icon: "person.fill.xmark",
        desc: "Kayıp riski olan pasif müşteriler.",
        colorHex: "EF4444",
        headers: ["Müşteri", "Son İşlem", "Geçen Gün", "Kayıp Riski"]
    ),
    ReportItemInfo(
        id: "27",
        title: "Fiyat Dalgalanma Raporu",
        category: "Stratejik",
        icon: "waveform.path.ecg.rectangle.fill",
        desc: "Ürün fiyat değişim trendleri.",
        colorHex: "F59E0B",
        headers: ["Ürün", "Min Fiyat", "Max Fiyat", "Ort Fiyat", "Fark %"]
    ),
    ReportItemInfo(
        id: "28",
        title: "Müşteri Sadakat (LTV)",
        category: "Stratejik",
        icon: "heart.fill",
        desc: "Müşteri yaşam boyu değer analizi.",
        colorHex: "FF416C",
        headers: ["Müşteri", "İlk Alışveriş", "Son Alışveriş", "Toplam Harcama", "Ortalama Sepet"]
    ),
    ReportItemInfo(
        id: "29",
        title: "Finansal Isı Haritası",
        category: "Stratejik",
        icon: "map.fill",
        desc: "Günlük finansal aktivite yoğunluğu.",
        colorHex: "10B981",
        isHeatmap: true,
        headers: ["Tarih", "Satış", "Alış", "Kasa Giren", "Kasa Çıkan", "Net Akış"]
    ),
    ReportItemInfo(
        id: "30",
        title: "Tahsilat Süresi (DSO)",
        category: "Stratejik",
        icon: "speedometer",
        desc: "Ortalama tahsilat hızı (gün).",
        colorHex: "0D9488",
        headers: ["Müşteri", "Ortalama Tahsilat Süresi (Gün)", "Toplam Alacak", "Durum"]
    ),
    ReportItemInfo(
        id: "31",
        title: "Bütçe / Hedef Takibi",
        category: "Stratejik",
        icon: "target",
        desc: "Aylık hedeflere ulaşma durumu.",
        colorHex: "00FF87",
        headers: ["Dönem", "Hedef", "Gerçekleşen", "Fark", "%"]
    )
]

private let categories = ["Tümü", "Genel Durum", "Finans", "Cari Hesap", "Stok", "Satış", "Karlılık", "Stratejik"]

public struct RaporlarView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themeManager = ThemeManager.shared
    @ObservedObject private var dataStore = DataStore.shared
    @State private var searchText: String = ""
    @State private var selectedCategory: String = "Tümü"
    @State private var selectedPeriod: String = "Yearly" // "All", "Weekly", "Monthly", "Yearly", "Custom"
    @State private var customStartDate: Date = RaporlarView.defaultFiscalStart()
    @State private var customEndDate: Date = RaporlarView.defaultFiscalEnd()
    @AppStorage("pdf_theme_is_lacivert") private var isLacivertTheme: Bool = false

    // Cari Selection Overlay for "Cari Hareket Dökümü"
    @State private var isCariOverlayOpen: Bool = false
    @State private var pendingReport: ReportItemInfo? = nil
    @State private var cariSearch: String = ""
    @State private var cariList: [CariKart] = []
    @State private var selectedCariForNav: CariKart? = nil
    @State private var navigateToCariReport: Bool = false
    @State private var directPdfPreviewItem: PDFPreviewItem? = nil
    @State private var isOpeningDirectPDF: Bool = false
    @State private var pendingActionMode: String = "pdf" // "pdf", "share", "table"
    @State private var activeTableReport: ReportItemInfo? = nil
    @State private var navigateToTableReport: Bool = false

    public init() {}

    private static func defaultFiscalStart() -> Date {
        let yr = ReportCalculationService.shared.effectiveActiveYear()
        return Calendar.current.date(from: DateComponents(year: yr, month: 1, day: 1)) ?? Date()
    }

    private static func defaultFiscalEnd() -> Date {
        let yr = ReportCalculationService.shared.effectiveActiveYear()
        return Calendar.current.date(from: DateComponents(year: yr, month: 12, day: 31)) ?? Date()
    }

    private var filteredReports: [ReportItemInfo] {
        allReports.filter { r in
            let matchCat = selectedCategory == "Tümü" || r.category == selectedCategory
            let matchSearch = searchText.isEmpty ||
                r.title.localizedCaseInsensitiveContains(searchText) ||
                r.desc.localizedCaseInsensitiveContains(searchText) ||
                r.category.localizedCaseInsensitiveContains(searchText)
            return matchCat && matchSearch
        }
    }

    private var activeRangeSummary: String {
        ReportCalculationService.shared.formatDateRangeSummary(
            filter: selectedPeriod,
            customStart: customStartDate,
            customEnd: customEndDate
        )
    }

    public var body: some View {
        ZStack {
            LiquidGlassWallpaperView(theme: themeManager.currentTheme)

            VStack(spacing: 0) {
                // Header
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .padding(8)
                            .background(Color.white.opacity(0.08))
                            .clipShape(Circle())
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Raporlar Merkezi")
                            .font(.system(size: 21, weight: .bold))
                            .foregroundColor(.white)
                        Text("Kurumsal İş Zekası (\(allReports.count) Rapor · \(dataStore.currentFiscalYear))")
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: "8E8E93"))
                    }
                    Spacer()

                    // PDF Theme Picker (Kırmızı / Lacivert — Desktop SwissRed / AuditNavy)
                    HStack(spacing: 3) {
                        themeSegmentBtn(isNavy: false, label: "Kırmızı", dotHex: "DC2626")
                        themeSegmentBtn(isNavy: true, label: "Lacivert", dotHex: "2563EB")
                    }
                    .padding(3)
                    .background(Color(hex: "121216"))
                    .cornerRadius(9)
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color.white.opacity(0.1), lineWidth: 1))
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                // Desktop Parity: Seçili Aralık & Aktif Durum Çubuğu
                HStack(spacing: 8) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 12))
                        .foregroundColor(Color(hex: "38BDF8"))
                    Text("Seçili Aralık:")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Color(hex: "94A3B8"))
                    Text(activeRangeSummary)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(Color(hex: "38BDF8"))
                        .lineLimit(1)
                    Spacer()
                    if isOpeningDirectPDF {
                        ProgressView().tint(.white).scaleEffect(0.75)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color(hex: "2563EB").opacity(0.12))
                .cornerRadius(9)
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(Color(hex: "3B82F6").opacity(0.35), lineWidth: 1))
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)

                // 5 Desktop Date Filters + Selected Range Badge
                VStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            periodBtn(id: "All", label: "Tümü")
                            periodBtn(id: "Weekly", label: "Haftalık")
                            periodBtn(id: "Monthly", label: "Aylık")
                            periodBtn(id: "Yearly", label: "Yıllık")
                            periodBtn(id: "Custom", label: "Özel Tarih...")
                        }
                        .padding(.horizontal, 16)
                    }

                    HStack(spacing: 6) {
                        Image(systemName: "calendar.badge.clock")
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: "38BDF8"))
                        Text("Seçili Aralık:")
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: "94A3B8"))
                        Text(activeRangeSummary)
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(Color(hex: "38BDF8"))
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color(hex: "2563EB").opacity(0.12))
                    .cornerRadius(8)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(hex: "3B82F6").opacity(0.3), lineWidth: 1))
                    .padding(.horizontal, 16)

                    if selectedPeriod == "Custom" {
                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Başlangıç")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(Color(hex: "94A3B8"))
                                DatePicker("", selection: $customStartDate, displayedComponents: .date)
                                    .labelsHidden()
                                    .colorScheme(.dark)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bitiş")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(Color(hex: "94A3B8"))
                                DatePicker("", selection: $customEndDate, displayedComponents: .date)
                                    .labelsHidden()
                                    .colorScheme(.dark)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color(hex: "121216"))
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.08), lineWidth: 1))
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 10)

                // Search Bar
                HStack {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(Color(hex: "8E8E93"))
                    TextField("Rapor adı ara...", text: $searchText)
                        .foregroundColor(.white)
                        .font(.system(size: 13))
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(Color(hex: "8E8E93"))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color(hex: "121216"))
                .cornerRadius(12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.08), lineWidth: 1))
                .padding(.horizontal, 16)
                .padding(.bottom, 10)

                // Category Chips
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(categories, id: \.self) { cat in
                            Button {
                                selectedCategory = cat
                                HardwareService.shared.hapticSelection()
                            } label: {
                                Text(cat)
                                    .font(.system(size: 12, weight: selectedCategory == cat ? .bold : .medium))
                                    .foregroundColor(selectedCategory == cat ? .white : Color(hex: "8E8E93"))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 7)
                                    .background(selectedCategory == cat ? Color(hex: "0061FF") : Color(hex: "121216"))
                                    .cornerRadius(20)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 20)
                                            .stroke(selectedCategory == cat ? Color(hex: "0061FF") : Color.white.opacity(0.08), lineWidth: 1)
                                    )
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.bottom, 12)

                // Reports List (Desktop RaporListView Parity: Direct PDF Open + Share/Print + Tablo)
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 10) {
                        ForEach(filteredReports) { rep in
                            reportCardView(rep: rep)
                        }
                        Spacer().frame(height: 100)
                    }
                    .padding(.horizontal, 16)
                }

                // Hidden programmatic link for Cari Hareket Dökümü / Tablo Önizleme
                NavigationLink(
                    destination: Group {
                        if let rep = pendingReport {
                            RaporDetayInteractiveView(
                                report: rep,
                                dateFilter: selectedPeriod,
                                cariName: selectedCariForNav?.unvan,
                                selectedCari: selectedCariForNav,
                                customStartDate: customStartDate,
                                customEndDate: customEndDate
                            ).enableSwipeBack()
                        } else if let tRep = activeTableReport {
                            RaporDetayInteractiveView(
                                report: tRep,
                                dateFilter: selectedPeriod,
                                cariName: nil,
                                selectedCari: nil,
                                customStartDate: customStartDate,
                                customEndDate: customEndDate
                            ).enableSwipeBack()
                        }
                    },
                    isActive: Binding(
                        get: { navigateToCariReport || navigateToTableReport },
                        set: { val in
                            if !val {
                                navigateToCariReport = false
                                navigateToTableReport = false
                            }
                        }
                    )
                ) {
                    EmptyView()
                }
                .hidden()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: dataStore.currentFiscalYear) { _ in
            if selectedPeriod == "Yearly" {
                customStartDate = RaporlarView.defaultFiscalStart()
                customEndDate = RaporlarView.defaultFiscalEnd()
            }
        }
        .sheet(isPresented: $isCariOverlayOpen) {
            renderCariSelectionSheet()
        }
        .sheet(item: $directPdfPreviewItem) { item in
            #if canImport(UIKit)
            PDFViewerModal(
                title: item.title,
                pdfData: item.data,
                fileName: item.fileName
            )
            #endif
        }
    }

    @ViewBuilder
    private func reportCardView(rep: ReportItemInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                triggerReportAction(rep: rep, mode: "pdf")
            } label: {
                reportRowContent(rep: rep)
            }

            HStack(spacing: 8) {
                Button {
                    triggerReportAction(rep: rep, mode: "pdf")
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.text.fill")
                        Text("Görüntüle (PDF)")
                    }
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color(hex: "2563EB"))
                    .cornerRadius(8)
                }

                Button {
                    triggerReportAction(rep: rep, mode: "share")
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "printer.fill")
                        Text("YAZDIR")
                    }
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(hex: "D97706"))
                    .cornerRadius(8)
                }

                Button {
                    triggerReportAction(rep: rep, mode: "table")
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "tablecells")
                        Text("Tablo")
                    }
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(Color(hex: "94A3B8"))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.06))
                    .cornerRadius(8)
                }
            }
        }
        .padding(12)
        .background(Color(hex: "121216"))
        .cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func triggerReportAction(rep: ReportItemInfo, mode: String) {
        if rep.requiresCari {
            pendingReport = rep
            pendingActionMode = mode
            Task { await loadCarilerForSelection() }
            isCariOverlayOpen = true
            return
        }
        if mode == "table" {
            activeTableReport = rep
            navigateToTableReport = true
        } else {
            openDirectReportPDF(rep: rep, cari: nil, shareOnly: mode == "share")
        }
    }

    private func openDirectReportPDF(rep: ReportItemInfo, cari: CariKart?, shareOnly: Bool) {
        #if canImport(UIKit)
        Task { @MainActor in
            isOpeningDirectPDF = true
            let pdfData = await ReportCalculationService.shared.generateDesktopReportPDF(
                for: rep.title,
                filter: selectedPeriod,
                selectedCari: cari,
                customStart: customStartDate,
                customEnd: customEndDate
            )
            isOpeningDirectPDF = false
            let fName = "\(rep.title)_\(selectedPeriod).pdf"
            if shareOnly {
                PDFService.shared.sharePDF(data: pdfData, fileName: fName)
            } else {
                self.directPdfPreviewItem = PDFPreviewItem(title: rep.title, data: pdfData, fileName: fName)
            }
        }
        #endif
    }

    private func themeSegmentBtn(isNavy: Bool, label: String, dotHex: String) -> some View {
        let isActive = (isLacivertTheme == isNavy)
        return Button {
            isLacivertTheme = isNavy
            HardwareService.shared.hapticSelection()
        } label: {
            HStack(spacing: 4) {
                Circle()
                    .fill(Color(hex: dotHex))
                    .frame(width: 7, height: 7)
                Text(label)
                    .font(.system(size: 10.5, weight: isActive ? .bold : .medium))
                    .foregroundColor(isActive ? .white : Color(hex: "94A3B8"))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(isActive ? Color(hex: isNavy ? "1E3A8A" : "7F1D1D") : Color.clear)
            .cornerRadius(6)
        }
    }

    private func loadCarilerForSelection() async {
        let fetched: [CariKart] = (try? await SupabaseService.shared.fetchCariler()) ?? DataStore.shared.cariler
        await MainActor.run {
            self.cariList = fetched.filter { !$0.isDeleted }
        }
    }

    private func periodBtn(id: String, label: String) -> some View {
        let isSel = selectedPeriod == id
        return Button {
            selectedPeriod = id
            HardwareService.shared.hapticSelection()
        } label: {
            Text(label)
                .font(.system(size: 11.5, weight: isSel ? .bold : .medium))
                .foregroundColor(isSel ? .white : Color(hex: "8E8E93"))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(isSel ? Color(hex: "1D4ED8") : Color(hex: "121216"))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(isSel ? Color(hex: "60A5FA") : Color.white.opacity(0.08), lineWidth: 1)
                )
        }
    }

    private func reportRowContent(rep: ReportItemInfo) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(hex: rep.colorHex).opacity(0.15))
                    .frame(width: 44, height: 44)
                Image(systemName: rep.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(Color(hex: rep.colorHex))
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(rep.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    Text(rep.category)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(Color(hex: rep.colorHex))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(hex: rep.colorHex).opacity(0.15))
                        .cornerRadius(4)
                }
                Text(rep.desc)
                    .font(.system(size: 11))
                    .foregroundColor(Color(hex: "8E8E93"))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }

            Image(systemName: "doc.richtext")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(Color(hex: rep.colorHex))
        }
    }

    @ViewBuilder
    private func renderCariSelectionSheet() -> some View {
        let filteredCariler = cariList.filter {
            cariSearch.isEmpty ||
            $0.unvan.localizedCaseInsensitiveContains(cariSearch) ||
            ($0.cariKodu ?? "").localizedCaseInsensitiveContains(cariSearch)
        }

        NavigationStack {
            ZStack {
                Color(hex: "09090B").ignoresSafeArea()
                VStack(spacing: 12) {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(Color(hex: "8E8E93"))
                        TextField("Ünvan veya kod ile ara...", text: $cariSearch)
                            .foregroundColor(.white)
                    }
                    .padding(10)
                    .background(Color(hex: "121216"))
                    .cornerRadius(10)
                    .padding(.horizontal)
                    .padding(.top, 10)

                    List {
                        Button {
                            selectedCariForNav = nil
                            isCariOverlayOpen = false
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                if pendingActionMode == "table" {
                                    navigateToCariReport = true
                                } else if let rep = pendingReport {
                                    openDirectReportPDF(rep: rep, cari: nil, shareOnly: pendingActionMode == "share")
                                }
                            }
                        } label: {
                            HStack {
                                Image(systemName: "person.3.fill")
                                    .foregroundColor(Color(hex: "10B981"))
                                Text("Tüm Cari Hesaplar")
                                    .foregroundColor(.white)
                                    .font(.system(size: 14, weight: .bold))
                                Spacer()
                                Image(systemName: "arrow.right.circle.fill")
                                    .foregroundColor(Color(hex: "10B981"))
                            }
                            .padding(.vertical, 4)
                        }
                        .listRowBackground(Color(hex: "121216"))

                        ForEach(filteredCariler) { c in
                            Button {
                                selectedCariForNav = c
                                isCariOverlayOpen = false
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                                    if pendingActionMode == "table" {
                                        navigateToCariReport = true
                                    } else if let rep = pendingReport {
                                        openDirectReportPDF(rep: rep, cari: c, shareOnly: pendingActionMode == "share")
                                    }
                                }
                            } label: {
                                HStack {
                                    Image(systemName: "building.2.fill")
                                        .foregroundColor(Color(hex: "3B82F6"))
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(c.unvan)
                                            .foregroundColor(.white)
                                            .font(.system(size: 14, weight: .semibold))
                                        Text(AppFormatters.money(c.signedBakiye))
                                            .foregroundColor(Color(hex: "8E8E93"))
                                            .font(.system(size: 11))
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.right.circle.fill")
                                        .foregroundColor(Color(hex: "60A5FA"))
                                }
                                .padding(.vertical, 4)
                            }
                            .listRowBackground(Color(hex: "121216"))
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("Cari Hesap Seçiniz")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { isCariOverlayOpen = false }
                        .foregroundColor(Color(hex: "60A5FA"))
                }
            }
        }
    }
}

// MARK: - Interactive Report Detail View (Masaüstü RaporListViewModel & Swiss Audit PDF Birebir Eşleşme)
public struct RaporDetayInteractiveView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var themeManager = ThemeManager.shared
    @AppStorage("pdf_theme_is_lacivert") private var isLacivertTheme: Bool = false

    public let report: ReportItemInfo
    public let dateFilter: String
    public let cariName: String?
    public let selectedCari: CariKart?

    @State private var currentFilter: String
    @State private var customStart: Date
    @State private var customEnd: Date
    @State private var pdfPreviewItem: PDFPreviewItem? = nil
    @State private var activeHeaders: [String]
    @State private var liveRows: [[String]] = []
    @State private var isLoadingData: Bool = false
    @State private var isGeneratingPDF: Bool = false

    struct DailyFlow: Identifiable {
        let id = UUID()
        let day: String
        let date: String
        let satis: Double
        let alis: Double
        let kasaIn: Double
        let kasaOut: Double
        var net: Double { (satis + kasaIn) - (alis + kasaOut) }
    }

    @State private var days: [DailyFlow] = []
    @State private var selectedDay: DailyFlow? = nil

    public init(
        report: ReportItemInfo,
        dateFilter: String,
        cariName: String?,
        selectedCari: CariKart? = nil,
        customStartDate: Date? = nil,
        customEndDate: Date? = nil
    ) {
        self.report = report
        self.dateFilter = dateFilter
        self.cariName = cariName
        self.selectedCari = selectedCari
        let activeYr = ReportCalculationService.shared.effectiveActiveYear()
        let defStart = Calendar.current.date(from: DateComponents(year: activeYr, month: 1, day: 1)) ?? Date()
        let defEnd = Calendar.current.date(from: DateComponents(year: activeYr, month: 12, day: 31)) ?? Date()
        _currentFilter = State(initialValue: dateFilter)
        _customStart = State(initialValue: customStartDate ?? defStart)
        _customEnd = State(initialValue: customEndDate ?? defEnd)
        _activeHeaders = State(initialValue: report.headers)
    }

    public var activeRows: [[String]] {
        liveRows
    }

    private var filterDisplayLabel: String {
        ReportCalculationService.shared.formatDateRangeSummary(
            filter: currentFilter,
            customStart: customStart,
            customEnd: customEnd
        )
    }

    public var body: some View {
        ZStack {
            LiquidGlassWallpaperView(theme: themeManager.currentTheme)

            VStack(spacing: 0) {
                // Top Navigation Bar
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundColor(.white)
                            .padding(6)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(report.title)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        HStack(spacing: 4) {
                            Text("Dönem: \(filterDisplayLabel)")
                            if let c = cariName {
                                Text("• \(c)")
                            }
                        }
                        .font(.system(size: 11))
                        .foregroundColor(Color(hex: "8E8E93"))
                        .lineLimit(1)
                    }

                    Spacer()

                    if isLoadingData || isGeneratingPDF {
                        ProgressView().tint(.white).padding(.trailing, 4)
                    }

                    Button {
                        openPDF()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.text.fill")
                            Text("PDF")
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(hex: "0061FF"))
                        .cornerRadius(8)
                    }
                    .disabled(isGeneratingPDF)

                    Button {
                        shareReport()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.arrow.up")
                            Text("Paylaş")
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
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                // 5 Date Period Chips + PDF Theme Toggle
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 6) {
                                detailPeriodChip(id: "All", label: "Tümü")
                                detailPeriodChip(id: "Weekly", label: "Haftalık")
                                detailPeriodChip(id: "Monthly", label: "Aylık")
                                detailPeriodChip(id: "Yearly", label: "Yıllık")
                                detailPeriodChip(id: "Custom", label: "Özel Tarih...")
                            }
                        }

                        Button {
                            isLacivertTheme.toggle()
                            HardwareService.shared.hapticSelection()
                        } label: {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(Color(hex: isLacivertTheme ? "2563EB" : "DC2626"))
                                    .frame(width: 7, height: 7)
                                Text(isLacivertTheme ? "Lacivert" : "Kırmızı")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(.white)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(Color(hex: isLacivertTheme ? "1E3A8A" : "7F1D1D"))
                            .cornerRadius(8)
                        }
                    }
                    .padding(.horizontal, 16)

                    if currentFilter == "Custom" {
                        HStack(spacing: 10) {
                            DatePicker("Başlangıç", selection: $customStart, displayedComponents: .date)
                                .font(.system(size: 11))
                                .foregroundColor(Color(hex: "94A3B8"))
                                .colorScheme(.dark)
                            DatePicker("Bitiş", selection: $customEnd, displayedComponents: .date)
                                .font(.system(size: 11))
                                .foregroundColor(Color(hex: "94A3B8"))
                                .colorScheme(.dark)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(hex: "121216"))
                        .cornerRadius(8)
                        .padding(.horizontal, 16)
                    }
                }
                .padding(.bottom, 8)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        if report.isHeatmap {
                            renderHeatmapSection()
                        }

                        renderTableSection()

                        Spacer().frame(height: 50)
                    }
                    .padding(16)
                }
            }
        }
        .navigationBarHidden(true)
        .task {
            await loadLiveReportData()
        }
        .onChange(of: customStart) { _ in
            if currentFilter == "Custom" {
                Task { await loadLiveReportData() }
            }
        }
        .onChange(of: customEnd) { _ in
            if currentFilter == "Custom" {
                Task { await loadLiveReportData() }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .supabaseRealtimeDataChanged)) { _ in
            Task {
                await loadLiveReportData()
            }
        }
        .sheet(item: $pdfPreviewItem) { item in
            #if canImport(UIKit)
            PDFViewerModal(
                title: item.title,
                pdfData: item.data,
                fileName: item.fileName
            )
            #endif
        }
    }

    private func detailPeriodChip(id: String, label: String) -> some View {
        let isSel = currentFilter == id
        return Button {
            currentFilter = id
            Task { await loadLiveReportData() }
        } label: {
            Text(label)
                .font(.system(size: 11, weight: isSel ? .bold : .medium))
                .foregroundColor(isSel ? .white : Color(hex: "8E8E93"))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(isSel ? Color(hex: "1D4ED8") : Color(hex: "121216"))
                .cornerRadius(8)
        }
    }

    private func loadLiveReportData() async {
        await MainActor.run { isLoadingData = true }
        let res = await ReportCalculationService.shared.calculateReportData(
            for: report.title,
            filter: currentFilter,
            selectedCari: selectedCari,
            customStart: customStart,
            customEnd: customEnd
        )

        var computedDays: [DailyFlow] = []
        if report.isHeatmap {
            let faturalar = ((try? await SupabaseService.shared.fetchFaturalar()) ?? DataStore.shared.faturalar).filter { !$0.isDeleted && !$0.iptalMi }
            let kasaHar: [KasaHareket] = (try? await SupabaseService.shared.fetch(from: "kasa_hareketler")) ?? []
            let cal = Calendar.current
            let (startDay, endDay, isAll) = ReportCalculationService.shared.parseDateRange(
                filter: currentFilter,
                customStart: customStart,
                customEnd: customEnd
            )
            let heatEnd = isAll ? cal.startOfDay(for: Date()) : endDay
            let heatStart = isAll ? (cal.date(byAdding: .day, value: -29, to: heatEnd) ?? heatEnd) : startDay
            let totalDays = min(89, max(0, cal.dateComponents([.day], from: heatStart, to: heatEnd).day ?? 29))

            for i in 0...totalDays {
                if let d = cal.date(byAdding: .day, value: i, to: heatStart) {
                    let isoP = AppFormatters.isoDate.string(from: d)
                    let trP = AppFormatters.shortDate.string(from: d)
                    let dayNum = "\(cal.component(.day, from: d))"
                    let s = faturalar.filter { ($0.faturaTuru.localizedCaseInsensitiveContains("satış") || $0.faturaTuru.localizedCaseInsensitiveContains("satis")) && ($0.tarih.hasPrefix(isoP) || $0.tarih.hasPrefix(trP)) }.reduce(0.0) { $0 + $1.genelToplam }
                    let a = faturalar.filter { ($0.faturaTuru.localizedCaseInsensitiveContains("alış") || $0.faturaTuru.localizedCaseInsensitiveContains("alis")) && ($0.tarih.hasPrefix(isoP) || $0.tarih.hasPrefix(trP)) }.reduce(0.0) { $0 + $1.genelToplam }
                    let ki = kasaHar.filter { $0.tarih.hasPrefix(isoP) || $0.tarih.hasPrefix(trP) }.reduce(0.0) { $0 + $1.giren }
                    let ko = kasaHar.filter { $0.tarih.hasPrefix(isoP) || $0.tarih.hasPrefix(trP) }.reduce(0.0) { $0 + $1.cikan }
                    computedDays.append(DailyFlow(day: dayNum, date: trP, satis: s, alis: a, kasaIn: ki, kasaOut: ko))
                }
            }
        }

        await MainActor.run {
            if !res.headers.isEmpty {
                self.activeHeaders = res.headers
            }
            self.liveRows = res.rows
            if report.isHeatmap {
                self.days = computedDays
            }
            self.isLoadingData = false
        }
    }

    @ViewBuilder
    private func renderHeatmapSection() -> some View {
        let posCount = days.filter { $0.net > 0 }.count
        let negCount = days.filter { $0.net < 0 }.count
        let totalNet = days.reduce(0.0) { $0 + $1.net }

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                kpi(title: "Pozitif Günler", val: "\(posCount) Gün", color: Color(hex: "10B981"))
                kpi(title: "Negatif Günler", val: "\(negCount) Gün", color: Color(hex: "EF4444"))
                kpi(title: "Net Nakit Akışı", val: AppFormatters.money(totalNet), color: Color(hex: "3B82F6"))
            }

            Text("Dönem Günlük Aktivite Yoğunluğu")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(.white)

            let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 6)
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(days) { day in
                    Button {
                        selectedDay = day
                        HardwareService.shared.hapticImpact()
                    } label: {
                        VStack(spacing: 2) {
                            Text(day.day)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                            let kVal = Int(abs(day.net) / 1000)
                            Text(day.net == 0 ? "0" : (day.net > 0 ? "+\(kVal)k" : "-\(kVal)k"))
                                .font(.system(size: 8))
                                .foregroundColor(day.net >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444"))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(heatmapCellBg(day: day))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(selectedDay?.id == day.id ? Color.white : Color.clear, lineWidth: 2)
                        )
                    }
                }
            }

            if let sel = selectedDay {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Tarih: \(sel.date)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                        Text("Net: \(AppFormatters.money(sel.net))")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundColor(sel.net >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444"))
                    }
                    Divider().background(Color.white.opacity(0.1))
                    HStack {
                        Text("Satış: \(AppFormatters.money(sel.satis)) • Alış: \(AppFormatters.money(sel.alis))")
                            .font(.system(size: 10))
                            .foregroundColor(Color(hex: "8E8E93"))
                        Spacer()
                        Text("Kasa: \(AppFormatters.money(sel.kasaIn - sel.kasaOut))")
                            .font(.system(size: 10))
                            .foregroundColor(Color(hex: "8E8E93"))
                    }
                }
                .padding(10)
                .background(Color.white.opacity(0.05))
                .cornerRadius(10)
            }
        }
        .padding(14)
        .background(Color(hex: "121216"))
        .cornerRadius(16)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func heatmapCellBg(day: DailyFlow) -> Color {
        if day.net == 0 { return Color.white.opacity(0.04) }
        let ratio = min(abs(day.net) / 30000.0, 1.0)
        let opacity = 0.2 + (ratio * 0.6)
        let baseColor = day.net >= 0 ? Color(hex: "10B981") : Color(hex: "EF4444")
        return baseColor.opacity(opacity)
    }

    @ViewBuilder
    private func renderTableSection() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Detaylı Rapor Tablosu (\(activeRows.count) Kayıt)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text(isLacivertTheme ? "Swiss Audit • Lacivert" : "Swiss Audit • Kırmızı")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(hex: isLacivertTheme ? "60A5FA" : "F87171"))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 0) {
                        ForEach(activeHeaders, id: \.self) { h in
                            Text(h)
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(Color(hex: "8E8E93"))
                                .frame(width: 135, alignment: .leading)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 6)
                        }
                    }
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(6)

                    Divider().background(Color.white.opacity(0.1))

                    if activeRows.isEmpty {
                        Text(isLoadingData ? "Veriler yükleniyor..." : "Seçili dönemde kayıt bulunamadı.")
                            .font(.system(size: 12))
                            .foregroundColor(Color(hex: "8E8E93"))
                            .padding(.vertical, 20)
                            .padding(.horizontal, 8)
                    } else {
                        ForEach(Array(activeRows.enumerated()), id: \.offset) { rowIndex, row in
                            HStack(spacing: 0) {
                                ForEach(Array(row.enumerated()), id: \.offset) { colIndex, cell in
                                    Text(cell)
                                        .font(.system(size: 12, weight: colIndex == 0 ? .semibold : .regular))
                                        .foregroundColor(cellColor(cell: cell, colIndex: colIndex))
                                        .frame(width: 135, alignment: .leading)
                                        .padding(.vertical, 8)
                                        .padding(.horizontal, 6)
                                }
                            }
                            .background(rowIndex % 2 == 0 ? Color.clear : Color.white.opacity(0.02))

                            Divider().background(Color.white.opacity(0.04))
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(Color(hex: "121216"))
        .cornerRadius(18)
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func cellColor(cell: String, colIndex: Int) -> Color {
        if cell.contains("+") || cell.contains("Borçlu") || cell.contains("Kâr") || cell.contains("Yuksek Kar") {
            return Color(hex: "10B981")
        } else if cell.contains("-") || cell.contains("Alacaklı") || cell.contains("ZARAR") || cell.contains("Kritik") || cell.contains("Risk") {
            return Color(hex: "EF4444")
        }
        return .white
    }

    private func kpi(title: String, val: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.system(size: 9, weight: .semibold)).foregroundColor(Color(hex: "8E8E93"))
            Text(val).font(.system(size: 13, weight: .heavy)).foregroundColor(color).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.03))
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(color.opacity(0.4), lineWidth: 1))
    }

    private func openPDF() {
        #if canImport(UIKit)
        Task { @MainActor in
            isGeneratingPDF = true
            let pdfData = await ReportCalculationService.shared.generateDesktopReportPDF(
                for: report.title,
                filter: currentFilter,
                selectedCari: selectedCari,
                customStart: customStart,
                customEnd: customEnd
            )
            isGeneratingPDF = false
            self.pdfPreviewItem = PDFPreviewItem(
                title: report.title,
                data: pdfData,
                fileName: "\(report.title)_\(currentFilter).pdf"
            )
        }
        #endif
    }

    private func shareReport() {
        #if canImport(UIKit)
        Task { @MainActor in
            isGeneratingPDF = true
            let pdfData = await ReportCalculationService.shared.generateDesktopReportPDF(
                for: report.title,
                filter: currentFilter,
                selectedCari: selectedCari,
                customStart: customStart,
                customEnd: customEnd
            )
            isGeneratingPDF = false
            PDFService.shared.sharePDF(
                data: pdfData,
                fileName: "\(report.title)_\(currentFilter).pdf"
            )
        }
        #endif
    }
}
