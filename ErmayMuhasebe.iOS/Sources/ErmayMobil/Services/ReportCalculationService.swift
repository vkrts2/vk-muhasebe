import Foundation

public struct SatisHedefRow: Codable {
    public var id: Int?
    public var yil: Int?
    public var ay: Int?
    public var hafta: Int?
    public var haftaNo: Int?
    public var hedefTutar: Double?
    public var hedefTutari: Double?
    public var gerceklesenTutar: Double?

    enum CodingKeys: String, CodingKey {
        case id
        case yil
        case ay
        case hafta
        case haftaNo = "hafta_no"
        case hedefTutar = "hedef_tutar"
        case hedefTutari = "hedef_tutari"
        case gerceklesenTutar = "gerceklesen_tutar"
    }

    public var effectiveHedef: Double {
        if let h1 = hedefTutari, h1 > 0 { return h1 }
        if let h2 = hedefTutar, h2 > 0 { return h2 }
        return hedefTutari ?? hedefTutar ?? 0.0
    }

    public var effectiveHafta: Int {
        hafta ?? haftaNo ?? 1
    }
}

public final class ReportCalculationService {
    public static let shared = ReportCalculationService()

    public static let desktopReportTitles: [String] = [
        "Genel Özet",
        "Aylık Tahsilat ve Ödeme Analizi",
        "Kredi Kartı Detay Raporu",
        "Nakit İşlem Detay Raporu",
        "Çek Detay Raporu",
        "Havale / EFT Detay Raporu",
        "Cari Bakiye Raporu",
        "Cari Hareket Dökümü",
        "Yaşlandırma Raporu",
        "Hareketsiz Cariler",
        "Stok Mevcudu",
        "Stok Hareketleri",
        "Kritik Stok Seviyesi",
        "Ölü Stok Raporu",
        "Stok Devir Hızı",
        "Satış Faturası Dökümü",
        "Ürün Karlılık Raporu",
        "Müşteri Karlılık Analizi",
        "En Çok Satan Ürünler",
        "Gelir Tablosu",
        "Detaylı Gelir ve Maliyet Analizi",
        "Nakit Akış Tablosu",
        "Müşteri ABC Analizi",
        "Kar-Zarar Mukayesesi",
        "Vadesi Geçmiş Alacaklar",
        "Müşteri Kayıp (Churn)",
        "Fiyat Dalgalanma Raporu",
        "Müşteri Sadakat (LTV)",
        "Finansal Isı Haritası",
        "Tahsilat Süresi (DSO)",
        "Bütçe / Hedef Takibi"
    ]

    private let trLocale = Locale(identifier: "tr_TR")

    private init() {}

    public func effectiveActiveYear() -> Int {
        if let yr = Int(SupabaseService.shared.activeFiscalYear.trimmingCharacters(in: .whitespacesAndNewlines)),
           (2000...2100).contains(yr) {
            return yr
        }
        return Calendar.current.component(.year, from: Date())
    }

    public func alignDateToActiveYear(_ source: Date) -> Date {
        let cal = Calendar.current
        let targetYear = effectiveActiveYear()
        var comps = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: source)
        if comps.year == targetYear { return source }
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        let probe = DateComponents(year: targetYear, month: month, day: 1)
        let firstOfMonth = cal.date(from: probe) ?? source
        let maxDay = cal.range(of: .day, in: .month, for: firstOfMonth)?.count ?? 28
        comps.year = targetYear
        comps.day = min(day, maxDay)
        return cal.date(from: comps) ?? source
    }

    public func parseDateRange(
        filter: String,
        customStart: Date? = nil,
        customEnd: Date? = nil
    ) -> (startDay: Date, endDay: Date, isAll: Bool) {
        let cal = Calendar.current
        let alignedToday = cal.startOfDay(for: alignDateToActiveYear(Date()))
        let f = filter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: trLocale)

        if f == "all" || f == "tümü" || f == "tumu" {
            let start = cal.date(from: DateComponents(year: 2000, month: 1, day: 1)) ?? alignedToday
            let end = cal.date(from: DateComponents(year: 2099, month: 12, day: 31)) ?? alignedToday
            return (start, end, true)
        } else if f == "custom" || f == "özel" || f == "ozel" || f == "özel tarih" || f == "özel tarih..." {
            let s = cal.startOfDay(for: customStart ?? alignedToday)
            let e = cal.startOfDay(for: customEnd ?? alignedToday)
            return s <= e ? (s, e, false) : (e, s, false)
        } else if f == "weekly" || f == "haftalık" || f == "haftalik" || f == "bu hafta" {
            // Monday-Sunday week aligned to active fiscal year (RaporListViewModel.cs:147-152)
            let weekday = cal.component(.weekday, from: alignedToday) // Sunday=1, Monday=2...
            let diff = (7 + (weekday - 2)) % 7
            let start = cal.date(byAdding: .day, value: -diff, to: alignedToday) ?? alignedToday
            let end = cal.date(byAdding: .day, value: 6, to: start) ?? alignedToday
            return (start, end, false)
        } else if f == "monthly" || f == "aylık" || f == "aylik" || f == "bu ay" {
            let comps = cal.dateComponents([.year, .month], from: alignedToday)
            let start = cal.date(from: comps) ?? alignedToday
            let end = cal.date(byAdding: DateComponents(month: 1, day: -1), to: start) ?? alignedToday
            return (start, end, false)
        } else {
            // Default: Yearly / Yıllık / Bu Yıl aligned to Active Fiscal Year
            let year = effectiveActiveYear()
            let start = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? alignedToday
            let end = cal.date(from: DateComponents(year: year, month: 12, day: 31)) ?? alignedToday
            return (start, end, false)
        }
    }

    public func formatDateRangeSummary(
        filter: String,
        customStart: Date? = nil,
        customEnd: Date? = nil
    ) -> String {
        let (startDay, endDay, isAll) = parseDateRange(filter: filter, customStart: customStart, customEnd: customEnd)
        let f = filter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: trLocale)
        if isAll { return "Tüm Zamanlar" }
        if f == "yearly" || f == "yıllık" || f == "yillik" || f == "bu yıl" || f == "bu yil" {
            return "\(effectiveActiveYear()) Yılı"
        }
        let sStr = AppFormatters.shortDate.string(from: startDay)
        let eStr = AppFormatters.shortDate.string(from: endDay)
        if f == "weekly" || f == "haftalık" || f == "haftalik" || f == "bu hafta" {
            return "\(sStr) - \(eStr) (Haftalık)"
        }
        if f == "monthly" || f == "aylık" || f == "aylik" || f == "bu ay" {
            let mFmt = DateFormatter()
            mFmt.locale = trLocale
            mFmt.dateFormat = "MMMM yyyy"
            return "\(mFmt.string(from: startDay)) (Aylık)"
        }
        return "\(sStr) - \(eStr)"
    }

    private func isDateInRange(_ dateStr: String?, startDay: Date, endDay: Date, isAll: Bool) -> Bool {
        if isAll { return true }
        guard let dStr = dateStr, !dStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard let d = AppFormatters.parseDate(String(dStr.prefix(10))) ?? AppFormatters.parseDate(dStr) else { return false }
        let day = Calendar.current.startOfDay(for: d)
        return day >= startDay && day <= endDay
    }

    private func parseDate(_ dateStr: String?) -> Date? {
        guard let s = dateStr?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return AppFormatters.parseDate(String(s.prefix(10))) ?? AppFormatters.parseDate(s)
    }

    private func formatDisplayDate(_ dateStr: String?) -> String {
        guard let s = dateStr, !s.isEmpty else { return "-" }
        if let d = parseDate(s) {
            return AppFormatters.shortDate.string(from: d)
        }
        return String(s.prefix(10))
    }

    private func isNakitMovement(_ islemTuru: String?) -> Bool {
        guard let t = islemTuru, !t.isEmpty else { return true }
        let low = t.lowercased(with: trLocale)
        return !low.contains("kk") &&
               !low.contains("eft") &&
               !low.contains("çek") &&
               !low.contains("cek") &&
               !low.contains("k.kart") &&
               !low.contains("kredi kart") &&
               !low.contains("havale") &&
               !low.contains("banka")
    }

    private func isSalesInvoice(_ f: Fatura) -> Bool {
        let t = f.faturaTuru.lowercased(with: trLocale)
        return t.contains("satış") || t.contains("satis")
    }

    private func isPurchaseInvoice(_ f: Fatura) -> Bool {
        let t = f.faturaTuru.lowercased(with: trLocale)
        return t.contains("alış") || t.contains("alis")
    }

    private func isActiveInvoice(_ f: Fatura) -> Bool {
        guard !f.isDeleted, !f.iptalMi else { return false }
        let d = f.durum.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(with: trLocale)
        return d != "IPTAL" && d != "İPTAL"
    }

    public func calculateRows(
        for title: String,
        filter: String = "Yearly",
        selectedCari: CariKart? = nil,
        customStart: Date? = nil,
        customEnd: Date? = nil
    ) async -> [[String]] {
        let res = await calculateReportData(
            for: title,
            filter: filter,
            selectedCari: selectedCari,
            customStart: customStart,
            customEnd: customEnd
        )
        return res.rows
    }

    public func calculateReportData(
        for title: String,
        filter: String = "Yearly",
        selectedCari: CariKart? = nil,
        customStart: Date? = nil,
        customEnd: Date? = nil
    ) async -> (title: String, headers: [String], rows: [[String]]) {
        let (startDay, endDay, isAll) = parseDateRange(filter: filter, customStart: customStart, customEnd: customEnd)
        let dateSuffix = isAll ? "" : " (\(AppFormatters.shortDate.string(from: startDay)) - \(AppFormatters.shortDate.string(from: endDay)))"

        let defaultCariler = await MainActor.run { DataStore.shared.cariler }
        let defaultStoklar = await MainActor.run { DataStore.shared.stoklar }
        let defaultFaturalar = await MainActor.run { DataStore.shared.faturalar }

        let cariler = ((try? await SupabaseService.shared.fetchCariler()) ?? defaultCariler).filter { !$0.isDeleted }
        let stoklar = ((try? await SupabaseService.shared.fetchStoklar()) ?? defaultStoklar).filter { !$0.isDeleted }
        let faturalar = ((try? await SupabaseService.shared.fetchFaturalar()) ?? defaultFaturalar).filter { isActiveInvoice($0) }
        let kasaHareketler: [KasaHareket] = (try? await SupabaseService.shared.fetch(from: "kasa_hareketler")) ?? []
        let cariHareketler: [CariHareket] = ((try? await SupabaseService.shared.fetch(from: "cari_hareketler", orderBy: "tarih.asc", limit: 10000)) ?? []).filter { !$0.isDeleted }
        let bankalar: [BankaKart] = (try? await SupabaseService.shared.fetch(from: "bankalar")) ?? []
        let kasalar: [KasaBanka] = (try? await SupabaseService.shared.fetch(from: "kasalar")) ?? []
        let cekler: [Cek] = (try? await SupabaseService.shared.fetch(from: "cekler")) ?? []

        var reportTitle = title
        var headers: [String] = []
        var rows: [[String]] = []
        let cal = Calendar.current

        switch title {
        case "Genel Özet":
            headers = ["Rapor Kalemi", "Tutar"]
            let stokHareketler: [StokHareket] = (try? await SupabaseService.shared.fetch(from: "stok_hareketler")) ?? []
            let donemStokH = isAll ? stokHareketler : stokHareketler.filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: false) }
            let aktifStokIdler = Set(donemStokH.map { $0.stokId })
            let aktifStoklar = stoklar.filter { aktifStokIdler.contains($0.id) }

            let recv: Double
            let pay: Double
            if isAll {
                recv = cariler.filter { $0.signedBakiye > 0 }.reduce(0.0) { $0 + $1.signedBakiye }
                pay = cariler.filter { $0.signedBakiye < 0 }.reduce(0.0) { $0 + abs($1.signedBakiye) }
            } else {
                let donemCH = cariHareketler.filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: false) }
                recv = donemCH.reduce(0.0) { $0 + $1.borc }
                pay = donemCH.reduce(0.0) { $0 + $1.alacak }
            }
            let totalCash = bankalar.reduce(0.0) { $0 + $1.bakiye } + kasalar.reduce(0.0) { $0 + $1.bakiye }
            let totalStokQty = aktifStoklar.reduce(0.0) { $0 + $1.mevcutMiktar }
            let totalStokVal = aktifStoklar.reduce(0.0) { $0 + ($1.mevcutMiktar * $1.alisFiyati) }

            rows = [
                ["Toplam Alacaklar\(dateSuffix)", formatCurrency(recv)],
                ["Toplam Borçlar\(dateSuffix)", formatCurrency(pay)],
                ["Kasa / Banka Mevcudu", formatCurrency(totalCash)],
                ["Toplam Stok Miktarı", formatNumber2(totalStokQty)],
                ["Stok Maliyet Değeri", formatCurrency(totalStokVal)]
            ]

        case "Aylık Tahsilat ve Ödeme Analizi":
            headers = ["Ay/Yıl", "Nakit (Alınan)", "Nakit (Yönl.)", "K.Kartı (Alınan)", "K.Kartı (Yönl.)", "Havale (Alınan)", "Havale (Yönl.)", "Çek (Alınan)", "Çek (Yönl.)"]
            let kkList: [KrediKartiIslem] = (try? await SupabaseService.shared.fetch(from: "kredi_karti_islemler")) ?? []
            let eftList: [EftIslem] = (try? await SupabaseService.shared.fetch(from: "eft_islemler")) ?? []

            let kkRange = kkList.filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
            let nakitRange = kasaHareketler.filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) && isNakitMovement($0.islemTuru) }
            let eftRange = eftList.filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
            let cekRange = cekler.filter { isDateInRange($0.vadeTarihi, startDay: startDay, endDay: endDay, isAll: isAll) }

            var monthSet = Set<Date>()
            for d in kkRange.compactMap({ parseDate($0.tarih) })
                + nakitRange.compactMap({ parseDate($0.tarih) })
                + eftRange.compactMap({ parseDate($0.tarih) })
                + cekRange.compactMap({ parseDate($0.vadeTarihi) }) {
                if let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: d)) {
                    monthSet.insert(monthStart)
                }
            }
            let sortedMonths = monthSet.sorted(by: >).prefix(24)

            for monthStart in sortedMonths {
                let nextMonth = cal.date(byAdding: .month, value: 1, to: monthStart) ?? monthStart
                let inMonth: (String?) -> Bool = { raw in
                    guard let d = self.parseDate(raw) else { return false }
                    return d >= monthStart && d < nextMonth
                }

                let nGiren = nakitRange.filter { inMonth($0.tarih) }.reduce(0.0) { $0 + $1.giren }
                let nCikan = nakitRange.filter { inMonth($0.tarih) }.reduce(0.0) { $0 + $1.cikan }
                let kkAlinan = kkRange.filter { inMonth($0.tarih) }.reduce(0.0) { $0 + $1.tutar }
                let kkYonl = kkRange.filter { inMonth($0.tarih) && $0.yonlendirilenCariId != nil }.reduce(0.0) { $0 + $1.tutar }
                let eftAlinan = eftRange.filter { inMonth($0.tarih) }.reduce(0.0) { $0 + $1.tutar }
                let eftYonl = eftRange.filter { inMonth($0.tarih) && $0.yonlendirilenCariId != nil }.reduce(0.0) { $0 + $1.tutar }
                let cekAlinan = cekRange.filter { inMonth($0.vadeTarihi) }.reduce(0.0) { $0 + $1.tutar }
                let cekYonl = cekRange.filter {
                    inMonth($0.vadeTarihi) &&
                    ($0.durum.localizedCaseInsensitiveContains("ciro") || $0.durum.localizedCaseInsensitiveContains("tedarikçi") || $0.durum.localizedCaseInsensitiveContains("tedarikci"))
                }.reduce(0.0) { $0 + $1.tutar }

                let ym = String(format: "%02d/%04d", cal.component(.month, from: monthStart), cal.component(.year, from: monthStart))
                rows.append([
                    ym,
                    formatCurrency(nGiren), formatCurrency(nCikan),
                    formatCurrency(kkAlinan), formatCurrency(kkYonl),
                    formatCurrency(eftAlinan), formatCurrency(eftYonl),
                    formatCurrency(cekAlinan), formatCurrency(cekYonl)
                ])
            }

        case "Kredi Kartı Detay Raporu":
            headers = ["Tarih", "Kimden Alındı", "Banka/Kart", "Kime Yönlendirildi", "Tutar", "Durum"]
            let kkList: [KrediKartiIslem] = (try? await SupabaseService.shared.fetch(from: "kredi_karti_islemler")) ?? []
            let filtered = kkList
                .filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
                .sorted { ($0.tarih) > ($1.tarih) }
            for k in filtered {
                rows.append([
                    formatDisplayDate(k.tarih),
                    k.musteriUnvan ?? "-",
                    k.banka ?? "-",
                    k.yonlendirilenCariUnvan ?? "-",
                    formatCurrency(k.tutar),
                    k.durum ?? "Portföyde"
                ])
            }

        case "Nakit İşlem Detay Raporu":
            headers = ["Tarih", "Cari Ünvan", "İşlem", "Açıklama", "Giren", "Çıkan"]
            let filtered = kasaHareketler
                .filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) && isNakitMovement($0.islemTuru) }
                .sorted { $0.tarih > $1.tarih }
            for h in filtered {
                rows.append([
                    formatDisplayDate(h.tarih),
                    h.cariUnvan ?? "-",
                    h.islemTuru,
                    h.aciklama ?? "-",
                    formatCurrency(h.giren),
                    formatCurrency(h.cikan)
                ])
            }

        case "Çek Detay Raporu":
            headers = ["Vade", "Çek No", "Cari Ünvan", "Banka/Şube", "Tutar", "Durum"]
            let filtered = cekler
                .filter { isDateInRange($0.vadeTarihi, startDay: startDay, endDay: endDay, isAll: isAll) }
                .sorted { (parseDate($0.vadeTarihi) ?? .distantFuture) < (parseDate($1.vadeTarihi) ?? .distantFuture) }
            for c in filtered {
                rows.append([
                    formatDisplayDate(c.vadeTarihi),
                    c.cekSenetNo,
                    c.cariUnvan ?? c.borclu ?? "-",
                    "\(c.banka ?? "")/\(c.sube ?? "")",
                    formatCurrency(c.tutar),
                    c.durum
                ])
            }

        case "Havale / EFT Detay Raporu":
            headers = ["Tarih", "Müşteri", "Banka/Hesap", "Dekont No", "Tutar", "Durum"]
            let eftList: [EftIslem] = (try? await SupabaseService.shared.fetch(from: "eft_islemler")) ?? []
            let filtered = eftList
                .filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
                .sorted { $0.tarih > $1.tarih }
            for e in filtered {
                rows.append([
                    formatDisplayDate(e.tarih),
                    e.aliciUnvan,
                    "\(e.banka ?? "")/\(e.hesapNo ?? e.aliciIban)",
                    e.dekontNo ?? "-",
                    formatCurrency(e.tutar),
                    e.durum
                ])
            }

        case "Cari Bakiye Raporu":
            headers = ["Ünvan", "Şehir", "Borç", "Alacak", "Bakiye", "Durum"]
            var groupedCH: [String: (borc: Double, alacak: Double)] = [:]
            if !isAll {
                for h in cariHareketler where isDateInRange(h.tarih, startDay: startDay, endDay: endDay, isAll: false) {
                    if let cid = h.cariId, !cid.isEmpty {
                        let cur = groupedCH[cid] ?? (0.0, 0.0)
                        groupedCH[cid] = (cur.borc + h.borc, cur.alacak + h.alacak)
                    }
                }
            } else {
                for h in cariHareketler {
                    if let cid = h.cariId, !cid.isEmpty {
                        let cur = groupedCH[cid] ?? (0.0, 0.0)
                        groupedCH[cid] = (cur.borc + h.borc, cur.alacak + h.alacak)
                    }
                }
            }

            for c in cariler {
                let borc: Double
                let alacak: Double
                if !isAll {
                    guard let g = groupedCH[c.id] else { continue }
                    borc = g.borc
                    alacak = g.alacak
                } else if let g = groupedCH[c.id], (g.borc > 0 || g.alacak > 0) {
                    borc = g.borc
                    alacak = g.alacak
                } else {
                    let sBal = c.signedBakiye
                    borc = sBal > 0 ? sBal : 0
                    alacak = sBal < 0 ? abs(sBal) : 0
                }
                let bakiye = isAll ? (groupedCH[c.id] != nil ? (borc - alacak) : c.signedBakiye) : (borc - alacak)
                let durum = bakiye > 0.001 ? "Borçlu" : (bakiye < -0.001 ? "Alacaklı" : "Dengede")
                rows.append([c.unvan, c.sehir ?? "", formatCurrency(borc), formatCurrency(alacak), formatCurrency(bakiye), durum])
            }

        case "Cari Hareket Dökümü":
            headers = ["Tarih", "Ünvan", "İşlem", "Borç", "Alacak"]
            var filtered = cariHareketler.filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
            if let sel = selectedCari {
                let selGuid = (sel.syncGuid ?? "").lowercased()
                filtered = filtered.filter { h in
                    h.cariId == sel.id ||
                    (!selGuid.isEmpty && (h.cariUuid ?? "").lowercased() == selGuid) ||
                    h.cariUnvan == sel.unvan
                }
                reportTitle = "\(sel.unvan) - Hareket Dökümü"
            }
            for h in filtered.sorted(by: { (parseDate($0.tarih) ?? .distantPast) > (parseDate($1.tarih) ?? .distantPast) }).prefix(1000) {
                let unvan = h.cariUnvan ?? cariler.first(where: { $0.id == h.cariId })?.unvan ?? "-"
                rows.append([formatDisplayDate(h.tarih), unvan, h.islemTuru ?? "", formatCurrency(h.borc), formatCurrency(h.alacak)])
            }

        case "Yaşlandırma Raporu":
            headers = ["Ünvan", "0-30 Gün", "31-60 Gün", "61-90 Gün", "90+ Gün", "Toplam"]
            let refDate = min(endDay, cal.startOfDay(for: Date()))
            for c in cariler where c.signedBakiye > 0 {
                let cHar = cariHareketler.filter { h in
                    guard h.cariId == c.id, (h.borc - h.alacak) > 0 else { return false }
                    if let d = parseDate(h.tarih) {
                        return cal.startOfDay(for: d) <= endDay
                    }
                    return false
                }
                var d0_30 = 0.0, d31_60 = 0.0, d61_90 = 0.0, d90plus = 0.0
                for h in cHar {
                    let net = h.borc - h.alacak
                    guard let d = parseDate(h.tarih) else { continue }
                    let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: refDate).day ?? 0
                    if days < 0 { continue }
                    if days <= 30 { d0_30 += net }
                    else if days <= 60 { d31_60 += net }
                    else if days <= 90 { d61_90 += net }
                    else { d90plus += net }
                }
                let total = d0_30 + d31_60 + d61_90 + d90plus
                if total > 0 {
                    rows.append([c.unvan, formatCurrency(d0_30), formatCurrency(d31_60), formatCurrency(d61_90), formatCurrency(d90plus), formatCurrency(total)])
                }
            }

        case "Hareketsiz Cariler":
            headers = ["Ünvan", "Grup", "Telefon", "Son İşlem", "Gün"]
            let now = Date()
            for c in cariler {
                let hasMovementInPeriod = cariHareketler.contains {
                    $0.cariId == c.id && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll)
                }
                if !hasMovementInPeriod {
                    let lastTx = cariHareketler
                        .filter { $0.cariId == c.id }
                        .sorted { (parseDate($0.tarih) ?? .distantPast) > (parseDate($1.tarih) ?? .distantPast) }
                        .first
                    let daysSinceStr: String
                    if let lDate = parseDate(lastTx?.tarih) {
                        daysSinceStr = "\(cal.dateComponents([.day], from: lDate, to: now).day ?? 0)"
                    } else if let kDate = parseDate(c.kayitTarihi ?? c.olusturmaTarihi), cal.component(.year, from: kDate) > 2000 {
                        daysSinceStr = "\(cal.dateComponents([.day], from: kDate, to: now).day ?? 0)"
                    } else {
                        daysSinceStr = "İşlem Yok"
                    }
                    rows.append([c.unvan, c.grup ?? "-", c.telefon ?? "-", lastTx != nil ? formatDisplayDate(lastTx?.tarih) : "Hiç", daysSinceStr])
                }
            }

        case "Vadesi Geçmiş Alacaklar":
            headers = ["Müşteri", "Cari Bakiyesi", "Ort. Gecikme Günü", "Fatura / Evrak No", "Fatura Bakiyesi", "Gecikme (Gün)"]
            let summaries = CariVadeAgingService.calculate(cariler: cariler, hareketler: cariHareketler, faturalar: faturalar)
            for s in summaries where s.badgeKind == "CustomerReceivable" && s.vadesiGecmisTutar > 0 {
                let overdueSlices = s.acikKalemler.filter { $0.gecikmeGunu > 0 }
                guard !overdueSlices.isEmpty else { continue }
                let totTutar = overdueSlices.reduce(0.0) { $0 + $1.kalanTutar }
                let weightedDays = overdueSlices.reduce(0.0) { $0 + ($1.kalanTutar * Double($1.gecikmeGunu)) }
                let avgGun = totTutar > 0 ? Int((weightedDays / totTutar).rounded()) : 0
                for (idx, slice) in overdueSlices.enumerated() {
                    rows.append([
                        idx == 0 ? s.cariAdi : "",
                        idx == 0 ? formatCurrency(s.acikBakiye) : "",
                        idx == 0 ? "\(avgGun) Gün" : "",
                        slice.evrakNo,
                        formatCurrency(slice.kalanTutar),
                        "\(slice.gecikmeGunu) Gün"
                    ])
                }
            }

        case "Stok Mevcudu":
            headers = ["Stok Kodu", "Stok Adı", "Kategori", "Miktar", "Ort. Alış F.", "Ort. Satış F.", "Satış F."]
            let stokHareketler: [StokHareket] = (try? await SupabaseService.shared.fetch(from: "stok_hareketler")) ?? []
            let donemH = isAll ? stokHareketler : stokHareketler.filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: false) }
            let aktifIds = Set(donemH.map { $0.stokId })
            let aktifStoklar = stoklar.filter { aktifIds.contains($0.id) }
            for s in aktifStoklar {
                rows.append([
                    s.stokKodu ?? "",
                    s.stokAdi,
                    s.grupAdi ?? "-",
                    formatNumber2(s.mevcutMiktar),
                    formatCurrency(s.alisFiyati),
                    formatCurrency(s.satisFiyati),
                    formatCurrency(s.satisFiyati)
                ])
            }

        case "Stok Hareketleri":
            headers = ["Tarih", "Stok Adı", "İşlem", "Giren", "Çıkan", "Birim Fiyat", "Kalan"]
            let stokHareketler: [StokHareket] = (try? await SupabaseService.shared.fetch(from: "stok_hareketler")) ?? []
            let ordered = stokHareketler.sorted { (parseDate($0.tarih) ?? .distantPast) < (parseDate($1.tarih) ?? .distantPast) }
            var balances: [String: Double] = [:]
            var enriched: [(h: StokHareket, giren: Double, cikan: Double, kalan: Double)] = []
            for h in ordered {
                let isGiris = h.giren > 0 || (h.cikan == 0 && !(h.islemTuru ?? "").localizedCaseInsensitiveContains("çıkış") && !(h.islemTuru ?? "").localizedCaseInsensitiveContains("satış"))
                let g = h.giren > 0 ? h.giren : (isGiris ? h.miktar : 0.0)
                let ck = h.cikan > 0 ? h.cikan : (!isGiris ? h.miktar : 0.0)
                let cur = (balances[h.stokId] ?? 0.0) + (g - ck)
                balances[h.stokId] = cur
                enriched.append((h, g, ck, cur))
            }
            let filtered = enriched.filter { isDateInRange($0.h.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }.reversed().prefix(1000)
            for item in filtered {
                let sAdi = item.h.stokAdi ?? stoklar.first(where: { $0.id == item.h.stokId })?.stokAdi ?? "-"
                rows.append([
                    formatDisplayDate(item.h.tarih),
                    sAdi,
                    item.h.islemTuru ?? "",
                    formatNumber2(item.giren),
                    formatNumber2(item.cikan),
                    formatCurrency(item.h.birimFiyat),
                    formatNumber2(item.kalan)
                ])
            }

        case "Kritik Stok Seviyesi":
            headers = ["Stok Kodu", "Stok Adı", "Mevcut", "Min. Seviye", "Durum", "Satış Fiyatı"]
            for s in stoklar where s.mevcutMiktar < 0 || ((s.kritikMiktar ?? 0) > 0 && s.mevcutMiktar <= (s.kritikMiktar ?? 0)) {
                let durum = s.mevcutMiktar < 0 ? "Eksiye Düşmüş!" : (s.mevcutMiktar == 0 ? "Tükenmiş" : "Kritik")
                rows.append([
                    s.stokKodu ?? "",
                    s.stokAdi,
                    formatNumber2(s.mevcutMiktar),
                    formatNumber2(s.kritikMiktar ?? 0),
                    durum,
                    formatCurrency(s.satisFiyati)
                ])
            }

        case "Ölü Stok Raporu":
            // Exact Desktop parity (RaporListViewModel.cs:881-936): Çakışan stok kartları (Birleştirilmesi Gerekenler)
            headers = ["Stok Adı", "Barkod", "Stok Kodu", "Mevcut Miktar", "Çakışma Nedeni"]
            let nameGroups = Dictionary(grouping: stoklar.filter { !$0.stokAdi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                $0.stokAdi.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: trLocale)
            }.values.filter { $0.count > 1 }

            let barcodeGroups = Dictionary(grouping: stoklar.filter { !($0.barkod ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                ($0.barkod ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: trLocale)
            }.values.filter { $0.count > 1 }

            let codeGroups = Dictionary(grouping: stoklar.filter { !($0.stokKodu ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                ($0.stokKodu ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: trLocale)
            }.values.filter { $0.count > 1 }

            var duplicateIds = Set<String>()
            for grp in nameGroups {
                for s in grp {
                    duplicateIds.insert(s.id)
                    rows.append([s.stokAdi, s.barkod ?? "-", s.stokKodu ?? "-", formatNumber2(s.mevcutMiktar), "Aynı İsim"])
                }
            }
            for grp in barcodeGroups {
                for s in grp where !duplicateIds.contains(s.id) {
                    duplicateIds.insert(s.id)
                    rows.append([s.stokAdi, s.barkod ?? "-", s.stokKodu ?? "-", formatNumber2(s.mevcutMiktar), "Aynı Barkod"])
                }
            }
            for grp in codeGroups {
                for s in grp where !duplicateIds.contains(s.id) {
                    duplicateIds.insert(s.id)
                    rows.append([s.stokAdi, s.barkod ?? "-", s.stokKodu ?? "-", formatNumber2(s.mevcutMiktar), "Aynı Stok Kodu"])
                }
            }
            if rows.isEmpty {
                rows.append(["-", "-", "-", "-", "Çakışan kart bulunamadı"])
            }

        case "Stok Devir Hızı":
            headers = ["Stok Adı", "Mevcut Stok", "Toplam Satış (Çıkan)", "Stok Devir Hızı", "Kategori"]
            let stokHareketler: [StokHareket] = (try? await SupabaseService.shared.fetch(from: "stok_hareketler")) ?? []
            let donemH = isAll ? stokHareketler : stokHareketler.filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: false) }
            let hareketIds = Set(donemH.map { $0.stokId })
            let aktifStoklar = stoklar.filter { hareketIds.contains($0.id) }
            var satisDict: [String: Double] = [:]
            for h in donemH {
                let ck = h.cikan > 0 ? h.cikan : ((h.islemTuru ?? "").localizedCaseInsensitiveContains("satış") || (h.islemTuru ?? "").localizedCaseInsensitiveContains("çıkış") ? h.miktar : 0.0)
                if ck > 0 { satisDict[h.stokId, default: 0.0] += ck }
            }
            for s in aktifStoklar {
                let sold = satisDict[s.id] ?? 0.0
                let speed = s.mevcutMiktar > 0 ? (sold / s.mevcutMiktar) : 0.0
                rows.append([s.stokAdi, formatNumber2(s.mevcutMiktar), formatNumber2(sold), formatNumber2(speed), s.grupAdi ?? "-"])
            }

        case "Satış Faturası Dökümü":
            headers = ["Fatura No", "Tarih", "Müşteri", "Ara Toplam", "KDV", "Genel Toplam"]
            let satisF = faturalar
                .filter { isSalesInvoice($0) && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
                .sorted { (parseDate($0.tarih) ?? .distantPast) > (parseDate($1.tarih) ?? .distantPast) }
            for f in satisF.prefix(500) {
                rows.append([f.faturaNo, formatDisplayDate(f.tarih), f.cariUnvan ?? "-", formatCurrency(f.araToplam), formatCurrency(f.kdvToplami), formatCurrency(f.genelToplam)])
            }

        case "En Çok Satan Ürünler":
            // Exact Desktop parity (RaporListViewModel.cs:1060-1088)
            headers = ["Sıra", "Ürün Adı", "Mevcut Stok", "Satış Fiyatı", "Kategori"]
            let stokHareketler: [StokHareket] = (try? await SupabaseService.shared.fetch(from: "stok_hareketler")) ?? []
            let donemH = isAll ? stokHareketler : stokHareketler.filter { isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: false) }
            let aktifIds = Set(donemH.map { $0.stokId })
            let aktifStoklar = stoklar.filter { aktifIds.contains($0.id) }
            var satisDict: [String: Double] = [:]
            for h in donemH {
                let ck = h.cikan > 0 ? h.cikan : ((h.islemTuru ?? "").localizedCaseInsensitiveContains("satış") || (h.islemTuru ?? "").localizedCaseInsensitiveContains("çıkış") ? h.miktar : 0.0)
                if ck > 0 { satisDict[h.stokId, default: 0.0] += ck }
            }
            let sortedStoklar = aktifStoklar.sorted { lhs, rhs in
                let lq = satisDict[lhs.id] ?? 0.0
                let rq = satisDict[rhs.id] ?? 0.0
                if lq != rq { return lq > rq }
                return lhs.mevcutMiktar > rhs.mevcutMiktar
            }.prefix(50)
            for (idx, s) in sortedStoklar.enumerated() {
                rows.append(["\(idx + 1)", s.stokAdi, formatNumber2(s.mevcutMiktar), formatCurrency(s.satisFiyati), s.grupAdi ?? "-"])
            }

        case "Ürün Karlılık Raporu":
            headers = ["Ürün Adı", "Alış Fiyatı", "Satış Fiyatı", "Kar", "Kar Marjı %"]
            for s in stoklar where s.satisFiyati > 0 {
                let profit = s.satisFiyati - s.alisFiyati
                let margin = s.satisFiyati > 0 ? (profit / s.satisFiyati * 100.0) : 0.0
                rows.append([s.stokAdi, formatCurrency(s.alisFiyati), formatCurrency(s.satisFiyati), formatCurrency(profit), formatNumber2(margin)])
            }

        case "Müşteri Karlılık Analizi":
            headers = ["Müşteri", "Toplam Satış", "Tahmini Maliyet", "Net Kar", "Kar Marjı (%)", "Fatura Sayısı"]
            let detaylar: [FaturaKalem] = (try? await SupabaseService.shared.fetch(from: "fatura_detaylar")) ?? []
            let stokDict = Dictionary(uniqueKeysWithValues: stoklar.map { ($0.id, $0) })
            let satisF = faturalar.filter { isSalesInvoice($0) && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
            let grouped = Dictionary(grouping: satisF, by: { "\($0.cariId ?? "")|\($0.cariUnvan ?? "Bilinmeyen")" })
            let sortedGroups = grouped.sorted {
                $0.value.reduce(0.0, { $0 + $1.genelToplam }) > $1.value.reduce(0.0, { $0 + $1.genelToplam })
            }
            for (_, list) in sortedGroups.prefix(100) {
                let unvan = list.first?.cariUnvan ?? "Bilinmeyen"
                let totalSales = list.reduce(0.0) { $0 + $1.genelToplam }
                var totalCost = 0.0
                for f in list {
                    for d in detaylar where d.faturaId == f.id {
                        let unitCost = (d.stokId != nil ? stokDict[d.stokId!]?.alisFiyati : nil) ?? 0.0
                        totalCost += unitCost * d.miktar
                    }
                }
                let netKar = totalSales - totalCost
                let marj = totalSales > 0 ? (netKar / totalSales * 100.0) : 0.0
                rows.append([unvan, formatCurrency(totalSales), formatCurrency(totalCost), formatCurrency(netKar), String(format: "%.1f%%", marj), "\(list.count)"])
            }

        case "Detaylı Gelir ve Maliyet Analizi":
            reportTitle = isAll ? "Detaylı Gelir ve Maliyet Analizi" : "Detaylı Gelir ve Maliyet Analizi\(dateSuffix)"
            headers = [
                "Tarih", "Ürün Adı", "Müşteri (Kime)", "Miktar", "Satış Fiyatı",
                "Tutar (Net/KDV)", "Tahsilat Yöntemi & Süresi", "En Son Tedarikçi",
                "Alış Fiyatı & Değişim", "Maliyet", "Net Kar & Durum", "Marj", "Ödeme Yöntemi & Süresi"
            ]
            let detaylar: [FaturaKalem] = (try? await SupabaseService.shared.fetch(from: "fatura_detaylar")) ?? []
            let stokDict = Dictionary(uniqueKeysWithValues: stoklar.map { ($0.id, $0) })
            let satisF = faturalar
                .filter { isSalesInvoice($0) && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
                .sorted { (parseDate($0.tarih) ?? .distantPast) < (parseDate($1.tarih) ?? .distantPast) }
            let alisF = faturalar
                .filter { isPurchaseInvoice($0) }
                .sorted { (parseDate($0.tarih) ?? .distantPast) > (parseDate($1.tarih) ?? .distantPast) }
            let alisById = Dictionary(uniqueKeysWithValues: alisF.map { ($0.id, $0) })

            for f in satisF.prefix(300) {
                let fDate = parseDate(f.tarih) ?? Date()
                let cariTahsilat = cariHareketler
                    .filter { $0.cariId == f.cariId && $0.alacak > 0 && (parseDate($0.tarih) ?? .distantPast) >= cal.startOfDay(for: fDate) }
                    .sorted { (parseDate($0.tarih) ?? .distantFuture) < (parseDate($1.tarih) ?? .distantFuture) }
                    .first
                let tahsilatBilgisi: String
                if let ct = cariTahsilat, let ctDate = parseDate(ct.tarih) {
                    let gun = cal.dateComponents([.day], from: cal.startOfDay(for: fDate), to: cal.startOfDay(for: ctDate)).day ?? 0
                    tahsilatBilgisi = "\(ct.islemTuru ?? "EFT/Havale") (\(gun) Gün)"
                } else {
                    tahsilatBilgisi = "Ödenmedi / Açık Hesap"
                }

                let fDetay = detaylar.filter { $0.faturaId == f.id }
                for d in fDetay {
                    let s = d.stokId != nil ? stokDict[d.stokId!] : nil
                    var urunAdi = s?.stokAdi ?? d.stokAdi
                    if urunAdi.isEmpty { urunAdi = "Ürün" }
                    var unitCost = s?.alisFiyati ?? 0.0
                    let baslangicAlis = s?.alisFiyati ?? 0.0
                    var tedarikci = "Stok Tanımlı / Bilinmiyor"
                    var alisOdemeBilgisi = "Ödenmedi"

                    let sonAlis = detaylar
                        .filter { $0.stokId != nil && $0.stokId == d.stokId }
                        .compactMap { det -> (detay: FaturaKalem, fatura: Fatura)? in
                            guard let fId = det.faturaId, let af = alisById[fId] else { return nil }
                            return (det, af)
                        }
                        .sorted { (parseDate($0.fatura.tarih) ?? .distantPast) > (parseDate($1.fatura.tarih) ?? .distantPast) }
                        .first

                    if let sa = sonAlis {
                        let af = sa.fatura
                        let afDate = parseDate(af.tarih) ?? Date()
                        tedarikci = af.cariUnvan ?? "Bilinmiyor"
                        unitCost = sa.detay.birimFiyat
                        let cariOdeme = cariHareketler
                            .filter { $0.cariId == af.cariId && $0.borc > 0 && (parseDate($0.tarih) ?? .distantPast) >= cal.startOfDay(for: afDate) }
                            .sorted { (parseDate($0.tarih) ?? .distantFuture) < (parseDate($1.tarih) ?? .distantFuture) }
                            .first
                        if let co = cariOdeme, let coDate = parseDate(co.tarih) {
                            let gun = cal.dateComponents([.day], from: cal.startOfDay(for: afDate), to: cal.startOfDay(for: coDate)).day ?? 0
                            alisOdemeBilgisi = "\(co.islemTuru ?? "Nakit/Banka") (\(gun) Gün)"
                        }
                    }

                    var fiyatTrendi = ""
                    if baslangicAlis > 0 {
                        let degisim = (unitCost - baslangicAlis) / baslangicAlis * 100.0
                        if degisim > 1 { fiyatTrendi = String(format: " (+%%%.0f Artış)", degisim) }
                        else if degisim < -1 { fiyatTrendi = String(format: " (-%%%.0f Düşüş)", abs(degisim)) }
                    }

                    let satisTutar = d.birimFiyat * d.miktar
                    let kdvTutar = satisTutar * (d.kdvOrani / 100.0)
                    let maliyetTutar = unitCost * d.miktar
                    let netKar = satisTutar - maliyetTutar
                    let marj = satisTutar > 0 ? (netKar / satisTutar * 100.0) : 0.0
                    let riskDurumu = netKar < 0 ? "ZARAR" : (marj < 10 ? "Dusuk Kar" : (marj > 25 ? "Yuksek Kar" : "Normal Kar"))

                    rows.append([
                        formatDisplayDate(f.tarih),
                        urunAdi,
                        f.cariUnvan ?? "Bilinmeyen Müşteri",
                        formatNumber2(d.miktar),
                        formatCurrency(d.birimFiyat),
                        "\(formatCurrency(satisTutar)) (+\(formatCurrency(kdvTutar)) KDV)",
                        tahsilatBilgisi,
                        tedarikci,
                        "\(formatCurrency(unitCost))\(fiyatTrendi)",
                        formatCurrency(maliyetTutar),
                        "\(formatCurrency(netKar)) (\(riskDurumu))",
                        String(format: "%.1f%%", marj),
                        alisOdemeBilgisi
                    ])
                }
            }

        case "Gelir Tablosu":
            reportTitle = isAll ? "Gelir Tablosu (Tüm Zamanlar)" : "Gelir Tablosu\(dateSuffix)"
            headers = ["Kalem", "Tutar"]
            let detaylar: [FaturaKalem] = (try? await SupabaseService.shared.fetch(from: "fatura_detaylar")) ?? []
            let stokDict = Dictionary(uniqueKeysWithValues: stoklar.map { ($0.id, $0) })
            let satisF = faturalar.filter { isSalesInvoice($0) && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
            let alisF = faturalar.filter { isPurchaseInvoice($0) && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
            let totalRevenue = satisF.reduce(0.0) { $0 + $1.genelToplam }
            let totalAlis = alisF.reduce(0.0) { $0 + $1.genelToplam }
            var smmMaliyet = 0.0
            for f in satisF {
                for d in detaylar where d.faturaId == f.id {
                    if let sid = d.stokId, let s = stokDict[sid] {
                        smmMaliyet += s.alisFiyati * d.miktar
                    }
                }
            }
            let grossProfit = totalRevenue - smmMaliyet
            rows = [
                ["Satış Gelirleri (Toplam Satış)", formatCurrency(totalRevenue)],
                ["Satılan Malın Maliyeti (SMM)", formatCurrency(smmMaliyet)],
                ["Brüt Kar (Kazanılan Net Para)", formatCurrency(grossProfit)],
                ["Dönem İçi Toplam Alış (Satın Alma)", formatCurrency(totalAlis)],
                ["Net Dönem Karı", formatCurrency(grossProfit)]
            ]

        case "Nakit Akış Tablosu":
            headers = ["Tarih", "Açıklama", "Giren", "Çıkan", "Bakiye"]
            var running = 0.0
            let filtered = kasaHareketler
                .filter { isNakitMovement($0.islemTuru) && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
                .sorted { (parseDate($0.tarih) ?? .distantPast) < (parseDate($1.tarih) ?? .distantPast) }
            for h in filtered {
                running += (h.giren - h.cikan)
                rows.append([formatDisplayDate(h.tarih), h.aciklama ?? "-", formatCurrency(h.giren), formatCurrency(h.cikan), formatCurrency(running)])
            }

        case "Müşteri ABC Analizi":
            headers = ["Müşteri", "Toplam Satış", "Yüzde", "Sınıf"]
            let satisF = faturalar.filter { isSalesInvoice($0) && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
            let grouped = Dictionary(grouping: satisF, by: { $0.cariUnvan ?? "Bilinmeyen" })
                .map { (musteri: $0.key, total: $0.value.reduce(0.0, { $0 + $1.genelToplam })) }
                .sorted { $0.total > $1.total }
            let grandTotal = grouped.reduce(0.0) { $0 + $1.total }
            var cumulative = 0.0
            for item in grouped {
                cumulative += item.total
                let pct = grandTotal > 0 ? (item.total / grandTotal * 100.0) : 0.0
                let cumPct = grandTotal > 0 ? (cumulative / grandTotal * 100.0) : 0.0
                let cls = cumPct <= 80 ? "A" : (cumPct <= 95 ? "B" : "C")
                rows.append([item.musteri, formatCurrency(item.total), formatNumber2(pct), cls])
            }
            rows.append(["", "", "", ""])
            rows.append(["A Sınıfı: %80 Ciro", "B Sınıfı: %15 Ciro", "C Sınıfı: %5 Ciro", ""])

        case "Kar-Zarar Mukayesesi":
            headers = ["Dönem", "Satış Tutarı", "Alış Tutarı", "Net Kar/Zarar"]
            let activeYr = effectiveActiveYear()
            let availableInts = Set(SupabaseService.shared.availableFiscalYears.compactMap { Int($0) } + [activeYr])
            let programYears = availableInts.sorted()
            rows.append(["--- YILLIK ANALİZ ---", "", "", ""])
            for y in programYears {
                let s = faturalar.filter { isSalesInvoice($0) && (parseDate($0.tarih).map { cal.component(.year, from: $0) == y } ?? false) }.reduce(0.0) { $0 + $1.genelToplam }
                let a = faturalar.filter { isPurchaseInvoice($0) && (parseDate($0.tarih).map { cal.component(.year, from: $0) == y } ?? false) }.reduce(0.0) { $0 + $1.genelToplam }
                rows.append(["\(y)", formatCurrency(s), formatCurrency(a), formatCurrency(s - a)])
            }

            let refNow = alignDateToActiveYear(Date())
            rows.append(["--- AYLIK ANALİZ (SON 6 AY) ---", "", "", ""])
            for i in (0..<6).reversed() {
                if let mDate = cal.date(byAdding: .month, value: -i, to: refNow) {
                    let y = cal.component(.year, from: mDate)
                    let m = cal.component(.month, from: mDate)
                    let s = faturalar.filter {
                        guard isSalesInvoice($0), let d = parseDate($0.tarih) else { return false }
                        return cal.component(.year, from: d) == y && cal.component(.month, from: d) == m
                    }.reduce(0.0) { $0 + $1.genelToplam }
                    let a = faturalar.filter {
                        guard isPurchaseInvoice($0), let d = parseDate($0.tarih) else { return false }
                        return cal.component(.year, from: d) == y && cal.component(.month, from: d) == m
                    }.reduce(0.0) { $0 + $1.genelToplam }
                    rows.append([String(format: "%02d/%04d", m, y), formatCurrency(s), formatCurrency(a), formatCurrency(s - a)])
                }
            }

            rows.append(["--- HAFTALIK ANALİZ (SON 4 HAFTA) ---", "", "", ""])
            let ddMmFmt = DateFormatter()
            ddMmFmt.locale = Locale(identifier: "en_US_POSIX")
            ddMmFmt.dateFormat = "dd.MM"
            for i in (0..<4).reversed() {
                let hStart = cal.date(byAdding: .day, value: -(i * 7 + 7), to: refNow) ?? refNow
                let hEnd = cal.date(byAdding: .day, value: -(i * 7), to: refNow) ?? refNow
                let s = faturalar.filter {
                    guard isSalesInvoice($0), let d = parseDate($0.tarih) else { return false }
                    return d >= hStart && d < hEnd
                }.reduce(0.0) { $0 + $1.genelToplam }
                let a = faturalar.filter {
                    guard isPurchaseInvoice($0), let d = parseDate($0.tarih) else { return false }
                    return d >= hStart && d < hEnd
                }.reduce(0.0) { $0 + $1.genelToplam }
                rows.append(["\(ddMmFmt.string(from: hStart)) - \(ddMmFmt.string(from: hEnd))", formatCurrency(s), formatCurrency(a), formatCurrency(s - a)])
            }

        case "Müşteri Kayıp (Churn)":
            headers = ["Müşteri", "Son İşlem", "Geçen Gün", "Kayıp Riski"]
            let now = Date()
            let cutoffDate = cal.date(byAdding: .day, value: -30, to: now) ?? now
            for c in cariler {
                let roleText = "\(c.grup ?? "") \(c.cariTuru ?? "")".lowercased(with: trLocale)
                if roleText.contains("satıcı") || roleText.contains("satici") || roleText.contains("tedarik") { continue }
                let lastTx = cariHareketler
                    .filter { $0.cariId == c.id }
                    .sorted { (parseDate($0.tarih) ?? .distantPast) > (parseDate($1.tarih) ?? .distantPast) }
                    .first
                let compareDate = parseDate(lastTx?.tarih) ?? parseDate(c.kayitTarihi ?? c.olusturmaTarihi) ?? now
                if compareDate < cutoffDate {
                    let days = cal.dateComponents([.day], from: compareDate, to: now).day ?? 0
                    let risk = days > 180 ? "Kritik Kayıp (180+ Gün)" : (days > 90 ? "Yüksek Risk (90+ Gün)" : (days > 30 ? "Orta Risk (30+ Gün)" : "Düşük Risk"))
                    let lastStr = lastTx != nil ? formatDisplayDate(lastTx?.tarih) : "İşlem Yok (Kayıt: \(formatDisplayDate(c.kayitTarihi ?? c.olusturmaTarihi)))"
                    rows.append([c.unvan, lastStr, "\(days)", risk])
                }
            }

        case "Fiyat Dalgalanma Raporu":
            headers = ["Ürün", "Min Fiyat", "Max Fiyat", "Ort Fiyat", "Fark %"]
            let stokHareketler: [StokHareket] = (try? await SupabaseService.shared.fetch(from: "stok_hareketler")) ?? []
            let pulse = stokHareketler.filter { h in
                guard h.birimFiyat > 0, isDateInRange(h.tarih, startDay: startDay, endDay: endDay, isAll: isAll) else { return false }
                let t = (h.islemTuru ?? "").lowercased(with: trLocale)
                return t == "alış faturası" || t == "alis faturasi" || t == "giriş" || t == "giris" || h.giren > 0
            }
            let grouped = Dictionary(grouping: pulse, by: { h in h.stokAdi ?? stoklar.first(where: { $0.id == h.stokId })?.stokAdi ?? "" })
            for (sAdi, list) in grouped where !sAdi.isEmpty {
                let prices = list.map { $0.birimFiyat }
                let minP = prices.min() ?? 0.0
                let maxP = prices.max() ?? 0.0
                let avgP = prices.reduce(0.0, +) / Double(max(1, prices.count))
                let variance = minP > 0 ? ((maxP - minP) / minP * 100.0) : 0.0
                rows.append([sAdi, formatCurrency(minP), formatCurrency(maxP), formatCurrency(avgP), formatNumber2(variance)])
            }

        case "Müşteri Sadakat (LTV)":
            headers = ["Müşteri", "İlk Alışveriş", "Son Alışveriş", "Toplam Harcama", "Ortalama Sepet"]
            let satisF = faturalar.filter { isSalesInvoice($0) && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
            let grouped = Dictionary(grouping: satisF, by: { $0.cariId ?? $0.cariUnvan ?? "" })
            for (_, list) in grouped.sorted(by: { $0.value.reduce(0.0, { $0 + $1.genelToplam }) > $1.value.reduce(0.0, { $0 + $1.genelToplam }) }).prefix(100) {
                let unvan = list.first?.cariUnvan ?? cariler.first(where: { $0.id == list.first?.cariId })?.unvan ?? "Bilinmeyen"
                let sortedDates = list.compactMap { parseDate($0.tarih) }.sorted()
                let firstD = sortedDates.first.map { AppFormatters.shortDate.string(from: $0) } ?? "-"
                let lastD = sortedDates.last.map { AppFormatters.shortDate.string(from: $0) } ?? "-"
                let tot = list.reduce(0.0) { $0 + $1.genelToplam }
                let avg = list.isEmpty ? 0.0 : (tot / Double(list.count))
                rows.append([unvan, firstD, lastD, formatCurrency(tot), formatCurrency(avg)])
            }

        case "Finansal Isı Haritası":
            headers = ["Tarih", "Satış", "Alış", "Kasa Giren", "Kasa Çıkan", "Net Akış"]
            let heatEnd = isAll ? cal.startOfDay(for: Date()) : endDay
            let heatStart = isAll ? (cal.date(byAdding: .day, value: -30, to: heatEnd) ?? heatEnd) : startDay
            let daysCount = min(90, max(0, cal.dateComponents([.day], from: heatStart, to: heatEnd).day ?? 30))
            for i in 0...daysCount {
                guard let d = cal.date(byAdding: .day, value: i, to: heatStart) else { continue }
                let dayStart = cal.startOfDay(for: d)
                let satis = faturalar.filter { isSalesInvoice($0) && parseDate($0.tarih).map { cal.startOfDay(for: $0) == dayStart } == true }.reduce(0.0) { $0 + $1.genelToplam }
                let alis = faturalar.filter { isPurchaseInvoice($0) && parseDate($0.tarih).map { cal.startOfDay(for: $0) == dayStart } == true }.reduce(0.0) { $0 + $1.genelToplam }
                let kIn = kasaHareketler.filter { parseDate($0.tarih).map { cal.startOfDay(for: $0) == dayStart } == true }.reduce(0.0) { $0 + $1.giren }
                let kOut = kasaHareketler.filter { parseDate($0.tarih).map { cal.startOfDay(for: $0) == dayStart } == true }.reduce(0.0) { $0 + $1.cikan }
                let net = satis - alis + kIn - kOut
                rows.append([AppFormatters.shortDate.string(from: dayStart), formatCurrency(satis), formatCurrency(alis), formatCurrency(kIn), formatCurrency(kOut), formatCurrency(net)])
            }

        case "Tahsilat Süresi (DSO)":
            headers = ["Müşteri", "Ortalama Tahsilat Süresi (Gün)", "Toplam Alacak", "Durum"]
            let satisFaturalari = faturalar.filter { isSalesInvoice($0) && isDateInRange($0.tarih, startDay: startDay, endDay: endDay, isAll: isAll) }
            let periodDays = max(1.0, Double(min(365, (cal.dateComponents([.day], from: startDay, to: endDay).day ?? 365) + 1)))
            for c in cariler where c.signedBakiye > 0 {
                let roleText = "\(c.grup ?? "") \(c.cariTuru ?? "")".lowercased(with: trLocale)
                if roleText.contains("tedarik") && !roleText.contains("müşteri") && !roleText.contains("musteri") { continue }
                let receivable = c.signedBakiye
                let custSales = satisFaturalari
                    .filter { $0.cariId == c.id || $0.cariUnvan == c.unvan }
                    .reduce(0.0) { $0 + $1.genelToplam }
                let cHar = cariHareketler.filter { $0.cariId == c.id }
                let avgDays: Int
                if custSales > 0 {
                    let computed = Int(round((receivable / custSales) * (isAll ? 365.0 : periodDays)))
                    avgDays = max(1, min(365, computed))
                } else {
                    let vadeGaps = cHar.compactMap { h -> Int? in
                        guard let t = parseDate(h.tarih), let v = parseDate(h.vadeTarihi) else { return nil }
                        return cal.dateComponents([.day], from: t, to: v).day
                    }
                    if !vadeGaps.isEmpty {
                        avgDays = max(0, vadeGaps.reduce(0, +) / vadeGaps.count)
                    } else {
                        avgDays = c.vadeGunu ?? 0
                    }
                }
                let status = avgDays > 60 ? "Riskli" : (avgDays > 30 ? "Normal" : "İyi")
                rows.append([c.unvan, "\(avgDays)", formatCurrency(receivable), status])
            }

        case "Bütçe / Hedef Takibi":
            headers = ["Dönem", "Hedef", "Gerçekleşen", "Fark", "%"]
            let hedefler: [SatisHedefRow] = (try? await SupabaseService.shared.fetch(from: "satis_hedefleri")) ?? []
            let satisFaturalari = faturalar.filter { isSalesInvoice($0) }
            let startMonth = cal.date(from: cal.dateComponents([.year, .month], from: startDay)) ?? startDay
            let endMonth = cal.date(from: cal.dateComponents([.year, .month], from: endDay)) ?? endDay
            let curYear = effectiveActiveYear()

            let filteredHedefler = hedefler.filter { h in
                if isAll { return true }
                let y = h.yil ?? curYear
                let m = h.ay ?? 1
                guard let d = cal.date(from: DateComponents(year: y, month: m, day: 1)) else { return false }
                return d >= startMonth && d <= endMonth
            }.sorted {
                if ($0.yil ?? 0) != ($1.yil ?? 0) { return ($0.yil ?? 0) > ($1.yil ?? 0) }
                return ($0.ay ?? 0) > ($1.ay ?? 0)
            }

            if !filteredHedefler.isEmpty {
                for h in filteredHedefler {
                    let yil = h.yil ?? curYear
                    let ay = h.ay ?? 1
                    let actual = satisFaturalari.filter {
                        guard let d = parseDate($0.tarih) else { return false }
                        return cal.component(.year, from: d) == yil && cal.component(.month, from: d) == ay
                    }.reduce(0.0) { $0 + $1.genelToplam }
                    let target = h.effectiveHedef
                    let diff = actual - target
                    let pct = target > 0 ? (actual / target * 100.0) : 0.0
                    rows.append(["\(ay)/\(yil)", formatCurrency(target), formatCurrency(actual), formatCurrency(diff), String(format: "%.1f", pct)])
                }
            } else {
                for ay in 1...12 {
                    let actual = satisFaturalari.filter {
                        guard let d = parseDate($0.tarih) else { return false }
                        return cal.component(.year, from: d) == curYear && cal.component(.month, from: d) == ay
                    }.reduce(0.0) { $0 + $1.genelToplam }
                    if actual > 0 {
                        rows.append(["\(ay)/\(curYear)", formatCurrency(0), formatCurrency(actual), formatCurrency(actual), "0"])
                    }
                }
            }

        default:
            headers = ["Bilgi", "Detay"]
            rows = [[title, "Bu rapor için veriler hazırlanıyor..."]]
        }

        return (reportTitle, headers, rows)
    }

    // MARK: - Masaüstü Swiss Audit Rapor PDF Üretimi (Cloud Run + Local Multi-Section/Budget Fallback)
    public func generateDesktopReportPDF(
        for reportTitle: String,
        filter: String,
        selectedCari: CariKart? = nil,
        customStart: Date? = nil,
        customEnd: Date? = nil
    ) async -> Data {
        #if canImport(UIKit)
        let (startDay, endDay, isAll) = parseDateRange(filter: filter, customStart: customStart, customEnd: customEnd)
        let dateSuffix = isAll ? "" : " (\(AppFormatters.shortDate.string(from: startDay)) - \(AppFormatters.shortDate.string(from: endDay)))"
        let dateSubtitle = isAll ? "Tüm Zamanlar" : "Tarih Aralığı: \(AppFormatters.shortDate.string(from: startDay)) - \(AppFormatters.shortDate.string(from: endDay))"

        if reportTitle == "Genel Özet" && selectedCari == nil {
            let summaryData = await calculateReportData(for: "Genel Özet", filter: filter, customStart: customStart, customEnd: customEnd)
            let summaryMetrics: [[String: Any]] = summaryData.rows.prefix(4).map { r in
                ["Label": r[0], "Actual": parseMoney(r.count > 1 ? r[1] : "0"), "Target": 0.0, "Value": 0.0]
            }
            let summaryChart = summaryMetrics.filter { !(($0["Label"] as? String ?? "").contains("Miktar")) }
            var sections: [[String: Any]] = [
                [
                    "Title": "\(summaryData.title)\(dateSuffix)",
                    "Headers": summaryData.headers,
                    "Rows": summaryData.rows,
                    "KeyMetrics": summaryMetrics,
                    "ChartData": summaryChart,
                    "LeftChartTitle": "VARLIK VE YÜKÜMLÜLÜK DAĞILIMI\(dateSuffix)",
                    "NewPage": false
                ]
            ]

            let budgetRes = await calculateReportData(for: "Bütçe / Hedef Takibi", filter: filter, customStart: customStart, customEnd: customEnd)
            let budgetGraph = await getBudgetChartData()
            let sortedMonthlyTop4 = budgetGraph.monthly.sorted { ($0["Actual"] as? Double ?? 0) > ($1["Actual"] as? Double ?? 0) }
            sections.append([
                "Title": "BÜTÇE VE HEDEF ANALİZİ (AYLIK)",
                "Headers": budgetRes.headers,
                "Rows": budgetRes.rows,
                "ChartData": budgetGraph.monthly,
                "KeyMetrics": Array(sortedMonthlyTop4.prefix(4)),
                "NewPage": true
            ])
            if !budgetGraph.weekly.isEmpty {
                let weeklyLimited = budgetGraph.weekly.filter {
                    ($0["Target"] as? Double ?? 0) > 0 || ($0["Actual"] as? Double ?? 0) > 0
                }.suffix(12)
                if !weeklyLimited.isEmpty {
                    sections.append([
                        "Title": "BÜTÇE VE HEDEF ANALİZİ (HAFTALIK)",
                        "Headers": [String](),
                        "Rows": [[String]](),
                        "ChartData": Array(weeklyLimited),
                        "NewPage": false
                    ])
                }
            }

            let excludedFromSummary = Set([
                "Genel Özet",
                "Bütçe / Hedef Takibi",
                "Cari Hareket Dökümü",
                "Stok Hareketleri",
                "Satış Faturası Dökümü"
            ])

            for rTitle in ReportCalculationService.desktopReportTitles where !excludedFromSummary.contains(rTitle) {
                let (t, h, r) = await calculateReportData(for: rTitle, filter: filter, customStart: customStart, customEnd: customEnd)
                if h.isEmpty { continue }
                var finalRows = r
                if finalRows.isEmpty {
                    var emptyRow = Array(repeating: "", count: h.count)
                    emptyRow[0] = "Kayıt bulunamadı"
                    finalRows = [emptyRow]
                }
                var sec: [String: Any] = [
                    "Title": t,
                    "Headers": h,
                    "Rows": finalRows,
                    "NewPage": true
                ]
                attachChartData(to: &sec, reportTitle: rTitle, rows: finalRows)
                sections.append(sec)
            }

            if let data = await PDFService.shared.fetchRemoteConsolidatedReportPDF(title: "GENEL RAPOR PAKETİ", sections: sections) {
                return data
            }
            return PDFService.shared.generateConsolidatedReportPDF(title: "GENEL RAPOR PAKETİ", sections: sections)
        } else if reportTitle == "Bütçe / Hedef Takibi" {
            let budgetGraph = await getBudgetChartData()
            if let data = await PDFService.shared.fetchRemoteBudgetReportPDF(
                title: "BÜTÇE VE HEDEF ANALİZ RAPORU",
                annual: budgetGraph.annual,
                monthly: budgetGraph.monthly,
                weekly: budgetGraph.weekly
            ) {
                return data
            }
            return PDFService.shared.generateBudgetReportPDF(
                title: "BÜTÇE VE HEDEF ANALİZ RAPORU",
                annual: budgetGraph.annual,
                monthly: budgetGraph.monthly,
                weekly: budgetGraph.weekly
            )
        } else if reportTitle == "Kar-Zarar Mukayesesi" {
            let (t, h, r) = await calculateReportData(for: reportTitle, filter: filter, customStart: customStart, customEnd: customEnd)
            var section: [String: Any] = [
                "Title": t,
                "Headers": h,
                "Rows": r,
                "NewPage": false
            ]
            attachChartData(to: &section, reportTitle: reportTitle, rows: r)

            if let data = await PDFService.shared.fetchRemoteConsolidatedReportPDF(title: "KAR-ZARAR MUKAYESE RAPORU", sections: [section]) {
                return data
            }
            return PDFService.shared.generateConsolidatedReportPDF(title: "KAR-ZARAR MUKAYESE RAPORU", sections: [section])
        }

        let (rTitle, rHeaders, rRows) = await calculateReportData(
            for: reportTitle,
            filter: filter,
            selectedCari: selectedCari,
            customStart: customStart,
            customEnd: customEnd
        )
        var safeRows = rRows
        if safeRows.isEmpty && !rHeaders.isEmpty {
            var emptyRow = Array(repeating: "-", count: rHeaders.count)
            emptyRow[0] = "Kayıt bulunamadı"
            safeRows = [emptyRow]
        }
        var section: [String: Any] = [
            "Title": rTitle,
            "Headers": rHeaders,
            "Rows": safeRows,
            "NewPage": false
        ]
        attachChartData(to: &section, reportTitle: reportTitle, rows: safeRows)
        let hasCharts = !(section["ChartData"] as? [[String: Any]] ?? []).isEmpty
            || !(section["SingleBarData"] as? [[String: Any]] ?? []).isEmpty
            || !(section["HorizontalBarData"] as? [[String: Any]] ?? []).isEmpty
            || !(section["ExtraCharts"] as? [[String: Any]] ?? []).isEmpty

        if hasCharts {
            let cleanTitle = rTitle.uppercased(with: Locale(identifier: "tr_TR"))
            if let remoteConsolidated = await PDFService.shared.fetchRemoteConsolidatedReportPDF(title: cleanTitle, sections: [section]) {
                return remoteConsolidated
            }
            return PDFService.shared.generateConsolidatedReportPDF(title: cleanTitle, sections: [section])
        }

        if let remoteData = await PDFService.shared.fetchRemoteGenericTablePDF(
            title: rTitle,
            headers: rHeaders,
            rows: safeRows,
            subtitle: dateSubtitle
        ) {
            return remoteData
        }
        return PDFService.shared.generateGenericReportPDF(
            title: rTitle,
            subtitle: dateSubtitle,
            headers: rHeaders,
            rows: safeRows
        )
        #else
        return Data()
        #endif
    }

    private func attachChartData(to section: inout [String: Any], reportTitle: String, rows: [[String]]) {
        func trunc(_ s: String, _ maxLen: Int) -> String {
            s.count > maxLen ? String(s.prefix(maxLen - 1)) + "…" : s
        }

        switch reportTitle {
        case "Aylık Tahsilat ve Ödeme Analizi":
            var nAl = 0.0, nYon = 0.0, kkAl = 0.0, kkYon = 0.0, efAl = 0.0, efYon = 0.0, cAl = 0.0, cYon = 0.0
            for row in rows where row.count >= 9 {
                nAl += parseMoney(row[1]); nYon += parseMoney(row[2])
                kkAl += parseMoney(row[3]); kkYon += parseMoney(row[4])
                efAl += parseMoney(row[5]); efYon += parseMoney(row[6])
                cAl += parseMoney(row[7]); cYon += parseMoney(row[8])
            }
            section["ChartData"] = [
                ["Label": "Nakit", "Actual": nAl, "Target": 0.0],
                ["Label": "K.Kartı", "Actual": kkAl, "Target": 0.0],
                ["Label": "Havale", "Actual": efAl, "Target": 0.0],
                ["Label": "Çek", "Actual": cAl, "Target": 0.0]
            ]
            section["ExtraCharts"] = [
                ["Title": "Tahsilat Dağılımı (Alınan)", "SingleData": [["Label": "Nakit", "Value": nAl], ["Label": "K.Kartı", "Value": kkAl], ["Label": "Havale", "Value": efAl], ["Label": "Çek", "Value": cAl]]],
                ["Title": "Ödeme Dağılımı (Alınan)", "SingleData": [["Label": "Nakit", "Value": 0.0], ["Label": "K.Kartı", "Value": 0.0], ["Label": "Havale", "Value": 0.0], ["Label": "Çek", "Value": 0.0]]],
                ["Title": "Tahsilat Dağılımı (Yönlendirilen)", "SingleData": [["Label": "Nakit", "Value": 0.0], ["Label": "K.Kartı", "Value": kkYon], ["Label": "Havale", "Value": efYon], ["Label": "Çek", "Value": cYon]]],
                ["Title": "Ödeme Dağılımı (Yönlendirilen)", "SingleData": [["Label": "Nakit (Çıkan)", "Value": nYon], ["Label": "K.Kartı", "Value": 0.0], ["Label": "Havale", "Value": 0.0], ["Label": "Çek", "Value": 0.0]]]
            ]

        case "Kredi Kartı Detay Raporu":
            var alinan = 0.0, yon = 0.0
            for row in rows where row.count >= 5 {
                let t = parseMoney(row[4])
                alinan += t
                if row[3] != "-" && !row[3].isEmpty { yon += t }
            }
            section["LeftChartTitle"] = "KREDİ KARTI PERFORMANSI"
            section["ActualLabel"] = "Tahsil Edilen"
            section["TargetLabel"] = "Yönlendirilen"
            section["ChartData"] = [["Label": "Kredi Kartı İşlemleri", "Actual": alinan, "Target": yon]]

        case "Nakit İşlem Detay Raporu":
            var giren = 0.0, cikan = 0.0
            for row in rows where row.count >= 6 {
                giren += parseMoney(row[4])
                cikan += parseMoney(row[5])
            }
            section["LeftChartTitle"] = "KASA NAKİT DENGESİ"
            section["ActualLabel"] = "Nakit Girişi"
            section["TargetLabel"] = "Nakit Çıkışı"
            section["ChartData"] = [["Label": "Nakit Hareket", "Actual": giren, "Target": cikan]]

        case "Çek Detay Raporu":
            var alinan = 0.0, ciro = 0.0
            for row in rows where row.count >= 6 {
                let t = parseMoney(row[4])
                alinan += t
                if row[5].localizedCaseInsensitiveContains("ciro") || row[5].localizedCaseInsensitiveContains("tedarik") { ciro += t }
            }
            section["LeftChartTitle"] = "ÇEK PORTFÖY ANALİZİ"
            section["ActualLabel"] = "Alınan Çekler"
            section["TargetLabel"] = "Ciro Edilen"
            section["ChartData"] = [["Label": "Müşteri Çekleri", "Actual": alinan, "Target": ciro]]

        case "Havale / EFT Detay Raporu":
            var alinan = 0.0, yon = 0.0
            for row in rows where row.count >= 6 {
                let t = parseMoney(row[4])
                alinan += t
                if row[5].localizedCaseInsensitiveContains("gönder") || row[5].localizedCaseInsensitiveContains("ödeme") { yon += t }
            }
            section["LeftChartTitle"] = "BANKA EFT/HAVALE ANALİZİ"
            section["ActualLabel"] = "Tahsilat (Gelen)"
            section["TargetLabel"] = "Ödeme (Giden)"
            section["ChartData"] = [["Label": "Banka İşlemleri", "Actual": alinan, "Target": yon]]

        case "Yaşlandırma Raporu":
            var t0 = 0.0, t1 = 0.0, t2 = 0.0, t3 = 0.0
            for row in rows where row.count >= 6 {
                t0 += parseMoney(row[1]); t1 += parseMoney(row[2]); t2 += parseMoney(row[3]); t3 += parseMoney(row[4])
            }
            section["SingleBarData"] = [
                ["Label": "0-30 Gün", "Value": t0],
                ["Label": "31-60 Gün", "Value": t1],
                ["Label": "61-90 Gün", "Value": t2],
                ["Label": "90+ Gün", "Value": t3]
            ]

        case "En Çok Satan Ürünler":
            let items: [[String: Any]] = rows.prefix(10).compactMap { row in
                guard row.count >= 3 else { return nil }
                return ["Label": trunc(row[1], 20), "Value": parseMoney(row[2])]
            }
            if !items.isEmpty { section["HorizontalBarData"] = items }

        case "Müşteri ABC Analizi":
            let aCount = Double(rows.filter { $0.count >= 4 && $0[3] == "A" }.count)
            let bCount = Double(rows.filter { $0.count >= 4 && $0[3] == "B" }.count)
            let cCount = Double(rows.filter { $0.count >= 4 && $0[3] == "C" }.count)
            section["SingleBarData"] = [
                ["Label": "A Sınıfı", "Value": aCount],
                ["Label": "B Sınıfı", "Value": bCount],
                ["Label": "C Sınıfı", "Value": cCount]
            ]
            section["FooterNote"] = "ABC ANALİZİ: 'A' grubu cironuzun %80'ini sağlayan en değerli müşterilerinizi, 'B' grubu sonraki %15'i, 'C' grubu ise kalan %5'lik dilimi temsil eder. Stratejik odaklanma için 'A' grubu müşterilere özel ilgi gösterilmesi önerilir."

        case "Gelir Tablosu":
            let items: [[String: Any]] = rows.prefix(8).compactMap { row in
                guard row.count >= 2 else { return nil }
                let v = abs(parseMoney(row[1]))
                return v != 0 ? ["Label": trunc(row[0], 22), "Value": v] : nil
            }
            if !items.isEmpty { section["SingleBarData"] = items }

        case "Kar-Zarar Mukayesesi":
            var yillik: [[String: Any]] = []
            var aylik: [[String: Any]] = []
            var haftalik: [[String: Any]] = []
            var currentGroup = ""
            for row in rows {
                if row.first?.contains("---") == true { currentGroup = row[0]; continue }
                guard row.count >= 4 else { continue }
                let item: [String: Any] = ["Label": row[0], "Actual": parseMoney(row[1]), "Target": parseMoney(row[2]), "Value": 0.0]
                let up = currentGroup.uppercased(with: Locale(identifier: "en_US_POSIX"))
                if up.contains("YILLIK") { yillik.append(item) }
                else if up.contains("AYLIK") { aylik.append(item) }
                else if up.contains("HAFTALIK") { haftalik.append(item) }
            }
            var extraCharts: [[String: Any]] = []
            if yillik.contains(where: { ($0["Actual"] as? Double ?? 0) > 0 || ($0["Target"] as? Double ?? 0) > 0 }) {
                extraCharts.append(["Title": "YILLIK KAR-ZARAR KIYASLAMASI (SATIŞ VS ALIŞ)", "BarData": yillik, "ActualLabel": "Satış", "TargetLabel": "Alış"])
            }
            if aylik.contains(where: { ($0["Actual"] as? Double ?? 0) > 0 || ($0["Target"] as? Double ?? 0) > 0 }) {
                extraCharts.append(["Title": "AYLIK KAR-ZARAR KIYASLAMASI (SON 6 AY)", "BarData": aylik, "ActualLabel": "Satış", "TargetLabel": "Alış"])
            }
            if haftalik.contains(where: { ($0["Actual"] as? Double ?? 0) > 0 || ($0["Target"] as? Double ?? 0) > 0 }) {
                extraCharts.append(["Title": "HAFTALIK KAR-ZARAR KIYASLAMASI (SON 4 HAFTA)", "BarData": haftalik, "ActualLabel": "Satış", "TargetLabel": "Alış"])
            }
            section["ExtraCharts"] = extraCharts
            let topAylik = aylik.sorted { ($0["Actual"] as? Double ?? 0) > ($1["Actual"] as? Double ?? 0) }.prefix(1)
            let topYillik = yillik.sorted { ($0["Actual"] as? Double ?? 0) > ($1["Actual"] as? Double ?? 0) }.prefix(1)
            section["KeyMetrics"] = Array(topAylik) + Array(topYillik)

        case "Müşteri Karlılık Analizi":
            let items: [[String: Any]] = rows.prefix(10).compactMap { row in
                guard row.count >= 4 else { return nil }
                return ["Label": trunc(row[0], 18), "Value": parseMoney(row[3])]
            }
            if !items.isEmpty { section["HorizontalBarData"] = items }

        case "Ürün Karlılık Raporu":
            let items: [[String: Any]] = rows.prefix(10).compactMap { row in
                guard row.count >= 3 else { return nil }
                return ["Label": trunc(row[0], 18), "Value": parseMoney(row[row.count - 1])]
            }
            if !items.isEmpty { section["HorizontalBarData"] = items }

        case "Stok Mevcudu":
            let items: [[String: Any]] = rows.prefix(10).compactMap { row in
                guard row.count >= 4 else { return nil }
                return ["Label": trunc(row[1], 18), "Value": parseMoney(row[3])]
            }
            if !items.isEmpty { section["HorizontalBarData"] = items }

        case "Vadesi Geçmiş Alacaklar":
            let items: [[String: Any]] = rows.prefix(10).compactMap { row in
                guard row.count >= 3, !row[0].isEmpty else { return nil }
                return ["Label": trunc(row[0], 18), "Value": parseMoney(row[1])]
            }
            if !items.isEmpty { section["HorizontalBarData"] = items }

        default:
            break
        }
    }

    private func getBudgetChartData() async -> (annual: [[String: Any]], monthly: [[String: Any]], weekly: [[String: Any]]) {
        let curYear = effectiveActiveYear()
        let yillikHedefler: [SatisHedefRow] = (try? await SupabaseService.shared.fetch(from: "yillik_satis_hedefleri")) ?? []
        let aylikHedefler: [SatisHedefRow] = (try? await SupabaseService.shared.fetch(from: "satis_hedefleri")) ?? []
        let haftalikHedefler: [SatisHedefRow] = (try? await SupabaseService.shared.fetch(from: "haftalik_satis_hedefleri")) ?? []
        let defaultFaturalar = await MainActor.run { DataStore.shared.faturalar }
        let faturalar = ((try? await SupabaseService.shared.fetchFaturalar()) ?? defaultFaturalar).filter { isActiveInvoice($0) }
        let satisFaturalari = faturalar.filter { isSalesInvoice($0) }
        let cal = Calendar.current

        var annual: [[String: Any]] = []
        let years = Set(yillikHedefler.compactMap { $0.yil } + [curYear]).sorted(by: >)
        for y in years {
            let t = yillikHedefler.first(where: { $0.yil == y })?.effectiveHedef ?? 0.0
            let a = satisFaturalari.filter { parseDate($0.tarih).map { cal.component(.year, from: $0) == y } ?? false }.reduce(0.0) { $0 + $1.genelToplam }
            annual.append(["Label": "\(y)", "Target": t, "Actual": a, "Value": 0.0])
        }

        var monthly: [[String: Any]] = []
        let yearTargets = aylikHedefler.filter { ($0.yil ?? curYear) == curYear }
        for m in 1...12 {
            let t = yearTargets.first(where: { $0.ay == m })?.effectiveHedef ?? 0.0
            let a = satisFaturalari.filter {
                guard let d = parseDate($0.tarih) else { return false }
                return cal.component(.year, from: d) == curYear && cal.component(.month, from: d) == m
            }.reduce(0.0) { $0 + $1.genelToplam }
            monthly.append(["Label": "\(m)", "Target": t, "Actual": a, "Value": 0.0])
        }

        var weekly: [[String: Any]] = []
        let isoCal = Calendar(identifier: .iso8601)
        for w in 1...52 {
            let wt = haftalikHedefler.first(where: { ($0.yil ?? curYear) == curYear && $0.effectiveHafta == w })?.effectiveHedef ?? 0.0
            let wa = satisFaturalari.filter { f in
                guard let d = parseDate(f.tarih) else { return false }
                return isoCal.component(.yearForWeekOfYear, from: d) == curYear && isoCal.component(.weekOfYear, from: d) == w
            }.reduce(0.0) { $0 + $1.genelToplam }
            if wt > 0 || wa > 0 {
                weekly.append(["Label": "\(w)", "Target": wt, "Actual": wa, "Value": 0.0])
            }
        }
        return (annual, monthly, weekly)
    }

    private func parseMoney(_ s: String) -> Double {
        let clean = s
            .replacingOccurrences(of: "₺", with: "")
            .replacingOccurrences(of: "TL", with: "")
            .replacingOccurrences(of: " ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.contains(".") && clean.contains(",") {
            let normalized = clean.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
            return Double(normalized) ?? 0.0
        } else if clean.contains(",") {
            return Double(clean.replacingOccurrences(of: ",", with: ".")) ?? 0.0
        }
        return Double(clean) ?? 0.0
    }

    private func formatCurrency(_ val: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencySymbol = "₺"
        formatter.locale = trLocale
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2
        return formatter.string(from: NSNumber(value: val)) ?? String(format: "₺%.2f", val)
    }

    private func formatNumber2(_ val: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.locale = trLocale
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 2
        return formatter.string(from: NSNumber(value: val)) ?? String(format: "%.2f", val)
    }
}
