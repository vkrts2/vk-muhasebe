import SwiftUI

public final class NotificationManager: ObservableObject {
    public static let shared = NotificationManager()
    
    @Published public var bildirimler: [BildirimItem] = []
    
    public var unreadCount: Int {
        bildirimler.filter { !$0.okunduMu }.count
    }
    
    public func addNotification(baslik: String, mesaj: String, tur: String = "UYARI") {
        let nowStr = AppFormatters.shortDate.string(from: Date())
        let item = BildirimItem(
            id: UUID().uuidString,
            baslik: baslik,
            mesaj: mesaj,
            zaman: nowStr,
            tur: tur,
            okunduMu: false
        )
        if !bildirimler.contains(where: { $0.baslik == baslik && $0.mesaj == mesaj }) {
            bildirimler.insert(item, at: 0)
            if bildirimler.count > 100 {
                bildirimler = Array(bildirimler.prefix(100))
            }
        }
    }
    
    public func refreshAccountingAlerts(stoklar: [StokKart], faturalar: [Fatura]) {
        let nowStr = AppFormatters.shortDate.string(from: Date())
        // Preserve manual/system error notifications (where id doesn't start with "auto-")
        var updated = bildirimler.filter { !$0.id.hasPrefix("auto-") }
        let readIds = Set(bildirimler.filter { $0.okunduMu }.map { $0.id })
        
        // 1. Kritik / Eksi Stok Uyarıları
        for s in stoklar where !s.isDeleted {
            let kritik = s.kritikMiktar ?? 0.0
            if s.mevcutMiktar < 0 || (kritik > 0 && s.mevcutMiktar <= kritik) {
                let nId = "auto-stok-\(s.id)"
                let msg = s.mevcutMiktar < 0
                    ? "\(s.stokAdi) stoğu eksiye düştü (\(String(format: "%.2f", s.mevcutMiktar)) \(s.birim ?? "Adet"))."
                    : "\(s.stokAdi) kritik seviyenin altında (\(String(format: "%.2f", s.mevcutMiktar)) / \(String(format: "%.2f", kritik)))."
                updated.append(BildirimItem(
                    id: nId,
                    baslik: s.mevcutMiktar < 0 ? "Eksi Stok Uyarısı" : "Kritik Stok Seviyesi",
                    mesaj: msg,
                    zaman: nowStr,
                    tur: s.mevcutMiktar < 0 ? "TEHLIKE" : "UYARI",
                    okunduMu: readIds.contains(nId)
                ))
            }
        }
        
        // 2. Vadesi Geçmiş Açık Faturalar
        let today = Calendar.current.startOfDay(for: Date())
        for f in faturalar where !f.isDeleted && !f.isKapaliOrPaid {
            let vStr = f.vadeTarihi ?? f.tarih
            if let vd = AppFormatters.parseDate(String(vStr.prefix(10))) ?? AppFormatters.parseDate(vStr) {
                let diff = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: vd), to: today).day ?? 0
                if diff > 0 {
                    let nId = "auto-fatura-\(f.id)"
                    let isSatis = f.faturaTuru.localizedCaseInsensitiveContains("satış") || f.faturaTuru.localizedCaseInsensitiveContains("satis")
                    updated.append(BildirimItem(
                        id: nId,
                        baslik: isSatis ? "Gecikmiş Tahsilat (\(diff) Gün)" : "Gecikmiş Ödeme (\(diff) Gün)",
                        mesaj: "\(f.cariUnvan ?? f.faturaNo) - \(f.faturaNo): \(AppFormatters.money(f.genelToplam))",
                        zaman: String(vStr.prefix(10)),
                        tur: "TEHLIKE",
                        okunduMu: readIds.contains(nId)
                    ))
                }
            }
        }
        
        self.bildirimler = Array(updated.prefix(100))
    }
    
    public func markAsRead(id: String) {
        if let idx = bildirimler.firstIndex(where: { $0.id == id }) {
            bildirimler[idx].okunduMu = true
        }
    }

    public func refreshDesktopParityNotifications() async {
        async let carilerTask: [CariKart]? = try? SupabaseService.shared.fetchCariler()
        async let stoklarTask: [StokKart]? = try? SupabaseService.shared.fetchStoklar()
        async let faturalarTask: [Fatura]? = try? SupabaseService.shared.fetchFaturalar()
        async let ceklerTask: [Cek]? = try? SupabaseService.shared.fetch(from: "cekler")
        async let senetlerTask: [Senet]? = try? SupabaseService.shared.fetch(from: "senetler")
        async let kasalarTask: [KasaBanka]? = try? SupabaseService.shared.fetch(from: "kasalar")
        async let bankalarTask: [BankaKart]? = try? SupabaseService.shared.fetch(from: "bankalar")

        let fallbackData = await MainActor.run {
            (DataStore.shared.cariler, DataStore.shared.stoklar, DataStore.shared.faturalar)
        }
        let cariler = (await carilerTask) ?? fallbackData.0
        let stoklar = (await stoklarTask) ?? fallbackData.1
        let faturalar = (await faturalarTask) ?? fallbackData.2
        let cekler = (await ceklerTask) ?? []
        let senetler = (await senetlerTask) ?? []
        let kasalar = (await kasalarTask) ?? []
        let bankalar = (await bankalarTask) ?? []

        await MainActor.run {
            let nowStr = AppFormatters.shortDate.string(from: Date())
            var updated = self.bildirimler.filter { !$0.id.hasPrefix("auto-") }
            let readIds = Set(self.bildirimler.filter { $0.okunduMu }.map { $0.id })

            // 1. Düşük & Negatif Stok Uyarıları (Masaüstü MainViewModel 1:1)
            let aktifStoklar = stoklar.filter { !$0.isDeleted }
            let kritikStoklar = aktifStoklar.filter { ($0.kritikMiktar ?? 0) > 0 && $0.mevcutMiktar <= ($0.kritikMiktar ?? 0) }
            if !kritikStoklar.isEmpty {
                let nId = "auto-summary-kritik-stok"
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Düşük Stok Uyarısı",
                    mesaj: "\(kritikStoklar.count) adet ürünün stoku kritik seviyenin altına düştü!",
                    zaman: nowStr,
                    tur: "UYARI",
                    okunduMu: readIds.contains(nId)
                ))
            }
            let negatifStoklar = aktifStoklar.filter { $0.mevcutMiktar < 0 }
            if !negatifStoklar.isEmpty {
                let nId = "auto-summary-negatif-stok"
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Negatif Stok Uyarısı",
                    mesaj: "\(negatifStoklar.count) adet ürünün stoku sıfırın altına (eksi bakiye) düştü!",
                    zaman: nowStr,
                    tur: "TEHLIKE",
                    okunduMu: readIds.contains(nId)
                ))
            }

            // 2. Vadesi Geçen & Yaklaşan Faturalar (Masaüstü MainViewModel 1:1)
            let cal = Calendar.current
            let today = cal.startOfDay(for: Date())
            let threeDaysLater = cal.date(byAdding: .day, value: 3, to: today) ?? today
            let thirtyDaysAgo = cal.date(byAdding: .day, value: -30, to: today) ?? today
            let acikFaturalar = faturalar.filter { !$0.isDeleted && !$0.iptalMi && !$0.isKapaliOrPaid }

            var overdueCount = 0
            var upcomingCount = 0
            var agedCount = 0
            for f in acikFaturalar {
                let vStr = f.vadeTarihi ?? f.tarih
                if let vd = AppFormatters.parseDate(String(vStr.prefix(10))) ?? AppFormatters.parseDate(vStr) {
                    let vDay = cal.startOfDay(for: vd)
                    if vDay < today { overdueCount += 1 }
                    if vDay >= today && vDay <= threeDaysLater { upcomingCount += 1 }
                    if vDay < thirtyDaysAgo { agedCount += 1 }
                }
            }
            if overdueCount > 0 {
                let nId = "auto-summary-geciken-alacak"
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Geciken Alacak Uyarısı",
                    mesaj: "\(overdueCount) adet açık hesap faturanın ödeme vadesi geçti!",
                    zaman: nowStr,
                    tur: "TEHLIKE",
                    okunduMu: readIds.contains(nId)
                ))
            }
            if upcomingCount > 0 {
                let nId = "auto-summary-yaklasan-vade"
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Yaklaşan Fatura Vadesi",
                    mesaj: "\(upcomingCount) adet faturanın vadesine 3 günden az kaldı!",
                    zaman: nowStr,
                    tur: "UYARI",
                    okunduMu: readIds.contains(nId)
                ))
            }
            if agedCount > 0 {
                let nId = "auto-summary-yaslandirilmis-borc"
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Yaşlandırılmış Borç Uyarısı",
                    mesaj: "\(agedCount) adet faturanın ödeme vadesi 30 günden fazla gecikti!",
                    zaman: nowStr,
                    tur: "TEHLIKE",
                    okunduMu: readIds.contains(nId)
                ))
            }

            // 3. Cari Risk Limiti Aşımları
            let limitiAsanlar = cariler.filter { !$0.isDeleted && ($0.riskLimiti ?? 0) > 0 && $0.signedBakiye > ($0.riskLimiti ?? 0) }
            if !limitiAsanlar.isEmpty {
                let nId = "auto-summary-risk-limiti"
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Risk Limiti Aşımı",
                    mesaj: "\(limitiAsanlar.count) adet carinin borcu tanımlı risk limitini aştı!",
                    zaman: nowStr,
                    tur: "TEHLIKE",
                    okunduMu: readIds.contains(nId)
                ))
            }

            // 4. Çek / Senet Vade Hatırlatıcısı (2 gün içinde)
            let twoDaysLater = cal.date(byAdding: .day, value: 2, to: today) ?? today
            let yaklasanCek = cekler.filter { c in
                c.durum != "Tahsil Edildi" && c.durum != "Ödendi" &&
                (AppFormatters.parseDate(String(c.vadeTarihi.prefix(10))).map { cal.startOfDay(for: $0) >= today && cal.startOfDay(for: $0) <= twoDaysLater } ?? false)
            }.count
            let yaklasanSenet = senetler.filter { s in
                s.durum != "Tahsil Edildi" && s.durum != "Ödendi" &&
                (AppFormatters.parseDate(String(s.vadeTarihi.prefix(10))).map { cal.startOfDay(for: $0) >= today && cal.startOfDay(for: $0) <= twoDaysLater } ?? false)
            }.count
            if (yaklasanCek + yaklasanSenet) > 0 {
                let nId = "auto-summary-evrak-vade"
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Evrak Vade Hatırlatıcısı",
                    mesaj: "\(yaklasanCek + yaklasanSenet) adet çek/senedin vadesine 2 gün veya daha az kaldı!",
                    zaman: nowStr,
                    tur: "UYARI",
                    okunduMu: readIds.contains(nId)
                ))
            }

            // 5. Günlük Finansal Özet
            let isoToday = AppFormatters.isoDate.string(from: Date())
            let bugunSatis = faturalar.filter {
                !$0.isDeleted && !$0.iptalMi &&
                ($0.faturaTuru.localizedCaseInsensitiveContains("satış") || $0.faturaTuru.localizedCaseInsensitiveContains("satis")) &&
                $0.tarih.hasPrefix(isoToday)
            }.reduce(0.0) { $0 + $1.genelToplam }
            let kasaTop: Double = kasalar.reduce(0.0) { $0 + $1.bakiye }
            let bankaTop: Double = bankalar.reduce(0.0) { $0 + $1.bakiye }
            let toplamKasaBanka = kasaTop + bankaTop
            let ozetId = "auto-summary-gunluk-finans"
            updated.append(BildirimItem(
                id: ozetId,
                baslik: "Günlük Finansal Özet",
                mesaj: "Bugün Satış: \(AppFormatters.money(bugunSatis)) | Kasa/Banka: \(AppFormatters.money(toplamKasaBanka))",
                zaman: nowStr,
                tur: "BILGI",
                okunduMu: readIds.contains(ozetId)
            ))

            self.bildirimler = Array(updated.prefix(100))
        }
    }

    public func markAllAsRead() {
        for idx in bildirimler.indices {
            bildirimler[idx].okunduMu = true
        }
    }
    
    public func deleteAll() {
        bildirimler.removeAll()
    }
    
    public func delete(id: String) {
        bildirimler.removeAll { $0.id == id }
    }
}

extension Notification.Name {
    public static let userToastNotification = Notification.Name("com.ermay.muhasebe.userToastNotification")
}
