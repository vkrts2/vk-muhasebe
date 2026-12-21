import SwiftUI

public struct CariYaslandirmaDilim: Identifiable {
    public let id: String
    public let title: String
    public let rangeText: String
    public let amount: Double
    public let ratio: Double
    public let color: Color
    public let invoiceCount: Int
    public let maxDelayDays: Int
}

public struct CariYaslandirmaModalView: View {
    public let cari: CariKart
    public let preloadedHareketler: [CariHareket]?
    public let preloadedFaturalar: [Fatura]?

    @Environment(\.dismiss) private var dismiss
    @State private var agingResult: CariDetailAgingResult? = nil
    @State private var dilimler: [CariYaslandirmaDilim] = []
    @State private var isLoading: Bool = true

    public init(
        cari: CariKart,
        preloadedHareketler: [CariHareket]? = nil,
        preloadedFaturalar: [Fatura]? = nil
    ) {
        self.cari = cari
        self.preloadedHareketler = preloadedHareketler
        self.preloadedFaturalar = preloadedFaturalar
    }

    private var gecikenToplam: Double {
        agingResult?.gecikenToplam ?? 0.0
    }

    private var netBakiye: Double {
        agingResult?.netBakiye ?? cari.signedBakiye
    }

    private var maxDelayDays: Int {
        agingResult?.maksimumGecikmeGunu ?? 0
    }

    public var body: some View {
        NavigationStack {
            ZStack {
                AppTheme.background.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 16) {
                        GlassCard(cornerRadius: 18, padding: 18) {
                            VStack(spacing: 8) {
                                Text(cari.unvan)
                                    .font(.system(size: 16, weight: .bold))
                                    .foregroundColor(AppTheme.textPrimary)
                                    .multilineTextAlignment(.center)

                                Text("FIFO GECİKEN TOPLAM / AÇIK BAKİYE")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(AppTheme.textMuted)

                                Text(AppFormatters.money(gecikenToplam))
                                    .font(.system(size: 26, weight: .heavy))
                                    .foregroundColor(gecikenToplam > 0 ? AppTheme.danger : AppTheme.success)

                                HStack(spacing: 12) {
                                    Text("Net Bakiye: \(AppFormatters.money(netBakiye))")
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(AppTheme.textSecondary)
                                    if maxDelayDays > 0 {
                                        Text("En Yüksek Gecikme: \(maxDelayDays) Gün")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundColor(AppTheme.warning)
                                    }
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .padding(.horizontal)

                        if isLoading {
                            ProgressView("FIFO yaşlandırma hesaplanıyor...")
                                .tint(AppTheme.primary)
                                .padding(.vertical, 24)
                        } else if gecikenToplam <= 0.01 {
                            GlassCard(cornerRadius: 16, padding: 18) {
                                HStack(spacing: 12) {
                                    Image(systemName: "checkmark.seal.fill")
                                        .font(.system(size: 28))
                                        .foregroundColor(AppTheme.success)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text("Vadesi Geçen Borç/Alacak Yok")
                                            .font(.system(size: 14, weight: .bold))
                                            .foregroundColor(AppTheme.success)
                                        Text("FIFO kurallarına göre vadesi geçmiş açık bakiye bulunmamaktadır.")
                                            .font(.system(size: 11))
                                            .foregroundColor(AppTheme.textSecondary)
                                    }
                                    Spacer()
                                }
                            }
                            .padding(.horizontal)
                        } else {
                            // 3-Bucket Stacked Bar Chart (0-30, 31-60, 60+)
                            GlassCard(cornerRadius: 16, padding: 16) {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Vade Yaşlandırma Dağılımı (FIFO)")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(AppTheme.textPrimary)

                                    GeometryReader { geo in
                                        let activeDilimler = dilimler.filter { $0.amount > 0 }
                                        let totalWidth = max(1, geo.size.width - CGFloat(max(0, activeDilimler.count - 1)) * 3)
                                        HStack(spacing: 3) {
                                            ForEach(activeDilimler) { d in
                                                RoundedRectangle(cornerRadius: 4)
                                                    .fill(d.color)
                                                    .frame(width: max(12, totalWidth * CGFloat(d.ratio)), height: 18)
                                            }
                                        }
                                    }
                                    .frame(height: 18)

                                    HStack(spacing: 12) {
                                        ForEach(dilimler) { d in
                                            HStack(spacing: 4) {
                                                Circle()
                                                    .fill(d.color)
                                                    .frame(width: 8, height: 8)
                                                Text(d.title)
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .foregroundColor(AppTheme.textSecondary)
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal)

                            // 3 Desktop Bucket Cards
                            VStack(spacing: 10) {
                                ForEach(dilimler) { d in
                                    GlassCard(cornerRadius: 14, padding: 14) {
                                        HStack {
                                            VStack(alignment: .leading, spacing: 4) {
                                                HStack(spacing: 6) {
                                                    Circle()
                                                        .fill(d.color)
                                                        .frame(width: 10, height: 10)
                                                    Text(d.maxDelayDays > 0 ? "\(d.title) (\(d.maxDelayDays) gün)" : d.title)
                                                        .font(.system(size: 14, weight: .bold))
                                                        .foregroundColor(AppTheme.textPrimary)
                                                }
                                                Text("\(d.rangeText) • \(d.invoiceCount) Açık Kalem")
                                                    .font(.system(size: 11))
                                                    .foregroundColor(AppTheme.textMuted)
                                            }

                                            Spacer()

                                            VStack(alignment: .trailing, spacing: 2) {
                                                Text(AppFormatters.money(d.amount))
                                                    .font(.system(size: 15, weight: .heavy))
                                                    .foregroundColor(d.color)
                                                Text("%\(Int((d.ratio * 100).rounded()))")
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundColor(AppTheme.textSecondary)
                                            }
                                        }
                                    }
                                }
                            }
                            .padding(.horizontal)

                            if let slices = agingResult?.openSlices.filter({ $0.gecikmeGunu > 0 }), !slices.isEmpty {
                                GlassCard(cornerRadius: 16, padding: 14) {
                                    VStack(alignment: .leading, spacing: 10) {
                                        Text("Geciken FIFO Açık Kalemler (\(slices.count))")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundColor(AppTheme.textPrimary)

                                        ForEach(slices) { slice in
                                            HStack {
                                                VStack(alignment: .leading, spacing: 2) {
                                                    Text("\(slice.evrakNo) • \(slice.islemTuru)")
                                                        .font(.system(size: 12, weight: .semibold))
                                                        .foregroundColor(AppTheme.textPrimary)
                                                    Text("Vade: \(AppFormatters.shortDate.string(from: slice.vadeTarihi)) · \(slice.durumText)")
                                                        .font(.system(size: 10))
                                                        .foregroundColor(AppTheme.danger)
                                                }
                                                Spacer()
                                                Text(AppFormatters.money(slice.kalanTutar))
                                                    .font(.system(size: 13, weight: .bold))
                                                    .foregroundColor(AppTheme.textPrimary)
                                            }
                                            Divider().background(Color.white.opacity(0.06))
                                        }
                                    }
                                }
                                .padding(.horizontal)
                            }
                        }
                    }
                    .padding(.vertical, 12)
                }
            }
            .navigationTitle("Cari Yaşlandırma Analizi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Kapat") { dismiss() }
                        .foregroundColor(AppTheme.textSecondary)
                }
            }
            .task {
                await calculateLiveAging()
            }
        }
    }

    private func calculateLiveAging() async {
        if let hList = preloadedHareketler, let fList = preloadedFaturalar {
            let result = CariVadeAgingService.calculateDetailAging(
                cari: cari,
                hareketler: hList,
                faturalar: fList
            )
            await applyResult(result)
            return
        }

        async let hareketTask: [CariHareket]? = {
            if Int(cari.id) != nil {
                return try? await SupabaseService.shared.fetchCariHareketler(cariId: cari.id)
            }
            return try? await SupabaseService.shared.fetch(
                from: "cari_hareketler",
                filters: ["cari_uuid": "eq.\(cari.id)"],
                orderBy: "tarih.desc",
                limit: 2000
            )
        }()
        async let faturaTask: [Fatura]? = {
            let filterKey = Int(cari.id) != nil ? "cari_id" : "cari_uuid"
            return try? await SupabaseService.shared.fetch(
                from: "faturalar",
                filters: [filterKey: "eq.\(cari.id)"],
                orderBy: "tarih.desc",
                limit: 2000
            )
        }()

        let hareketler = (await hareketTask) ?? []
        let fetchedFaturalar = await faturaTask
        let fallbackFaturalar = await MainActor.run {
            DataStore.shared.faturalar.filter { f in
                guard !f.isDeleted else { return false }
                if let cid = f.cariId, !cid.isEmpty { return cid == cari.id }
                return f.cariUnvan == cari.unvan
            }
        }
        let faturalar = fetchedFaturalar ?? fallbackFaturalar

        let result = CariVadeAgingService.calculateDetailAging(
            cari: cari,
            hareketler: hareketler,
            faturalar: faturalar
        )
        await MainActor.run {
            applyResult(result)
        }
    }

    @MainActor
    private func applyResult(_ result: CariDetailAgingResult) {
        self.agingResult = result
        self.dilimler = result.overdueBuckets.map { bucket in
            CariYaslandirmaDilim(
                id: bucket.id,
                title: bucket.title,
                rangeText: bucket.rangeText,
                amount: bucket.amount,
                ratio: bucket.ratio,
                color: Color(hex: bucket.colorHex),
                invoiceCount: bucket.itemCount,
                maxDelayDays: bucket.maxDelayDays
            )
        }
        self.isLoading = false
    }
}
