import SwiftUI
#if canImport(UserNotifications)
import UserNotifications
#endif

public struct LocalNotificationCandidate: Sendable, Equatable {
    public let identifier: String
    public let dedupKey: String?
    public let title: String
    public let body: String
    public let fireDate: Date
    public let isImmediate: Bool
    public let userInfo: [String: String]

    public init(
        identifier: String,
        dedupKey: String? = nil,
        title: String,
        body: String,
        fireDate: Date,
        isImmediate: Bool = false,
        userInfo: [String: String]
    ) {
        self.identifier = identifier
        self.dedupKey = dedupKey
        self.title = title
        self.body = body
        self.fireDate = fireDate
        self.isImmediate = isImmediate
        self.userInfo = userInfo
    }
}

public final class NotificationManager: ObservableObject {
    public static let shared = NotificationManager()

    public static let maxPendingRequestsCap = 60
    private static let notificationIdentifierPrefix = "ermay_notif_"
    private static let sentLedgerDefaultsKey = "ermay_sent_notif_ledger"
    private static let breachedCarilerDefaultsKey = "ermay_risk_breached_cariler"
    private static let requestedAuthOnceDefaultsKey = "ermay_notif_auth_requested_once"

    @Published public var bildirimler: [BildirimItem] = []
    @Published public var isNotificationsAuthorized: Bool = false
    @Published public var authorizationStatusDescription: String = "Henüz İstenmedi"

    private let syncLock = NSLock()
    private var isSyncingNotifications = false

    public var unreadCount: Int {
        bildirimler.filter { !$0.okunduMu }.count
    }

    // MARK: - Settings Keys
    public enum SettingKey {
        public static let vadeYaklasan = "notif_vade_yaklasan"
        public static let vadeYaklasmaGun = "notif_vade_yaklasma_gun"
        public static let vadesiGecen = "notif_vadesi_gecen"
        public static let riskLimiti = "notif_risk_limiti"
        public static let siparisTeslimat = "notif_siparis_teslimat"
        public static let teklifGecerlilik = "notif_teklif_gecerlilik"
        public static let kanbanAcil = "notif_kanban_acil"
        public static let gunlukOzet = "notif_gunluk_ozet"
        public static let musteriTakipGorev = "notif_musteri_takip_gorev"
        public static let cekSenet = "notif_cek_senet"
        public static let yaslandirma = "notif_yaslandirma"
        public static let dusukStok = "notif_dusuk_stok"
        public static let negatifStok = "notif_negatif_stok"
        public static let yedekleme = "notif_yedekleme"
        public static let bulutSync = "notif_bulut_sync"
    }

    public func isSettingEnabled(_ key: String, defaultValue: Bool = true) -> Bool {
        if let val = UserDefaults.standard.object(forKey: key) as? Bool {
            return val
        }
        return defaultValue
    }

    private var vadeThresholdDays: Int {
        let raw = UserDefaults.standard.string(forKey: SettingKey.vadeYaklasmaGun) ?? "3"
        let parsed = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 3
        return max(1, min(30, parsed))
    }

    // MARK: - Authorization & Test Notification
    public func refreshAuthorizationStatus() async {
        #if canImport(UserNotifications)
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        await MainActor.run {
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                self.isNotificationsAuthorized = true
                self.authorizationStatusDescription = "Aktif (Kilit Ekranı & Başlıklar)"
            case .denied:
                self.isNotificationsAuthorized = false
                self.authorizationStatusDescription = "Reddedildi (iOS Ayarları'ndan Açın)"
            case .notDetermined:
                self.isNotificationsAuthorized = false
                self.authorizationStatusDescription = "Henüz İstenmedi"
            @unknown default:
                self.isNotificationsAuthorized = false
                self.authorizationStatusDescription = "Bilinmiyor"
            }
        }
        #else
        await MainActor.run {
            self.isNotificationsAuthorized = false
            self.authorizationStatusDescription = "Desteklenmiyor"
        }
        #endif
    }

    @discardableResult
    public func requestLockScreenAuthorizationIfNeeded() async -> Bool {
        #if canImport(UserNotifications)
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        if settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional {
            await refreshAuthorizationStatus()
            return true
        }
        if settings.authorizationStatus == .notDetermined && !UserDefaults.standard.bool(forKey: Self.requestedAuthOnceDefaultsKey) {
            UserDefaults.standard.set(true, forKey: Self.requestedAuthOnceDefaultsKey)
            return await requestLockScreenAuthorization()
        }
        await refreshAuthorizationStatus()
        return false
        #else
        return false
        #endif
    }

    @discardableResult
    public func requestLockScreenAuthorization() async -> Bool {
        #if canImport(UserNotifications)
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            await refreshAuthorizationStatus()
            return granted
        } catch {
            print("[NotificationManager] Auth request error: \(error)")
            await refreshAuthorizationStatus()
            return false
        }
        #else
        return false
        #endif
    }

    @discardableResult
    public func sendTestLockScreenNotification() async -> Bool {
        #if canImport(UserNotifications)
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        if settings.authorizationStatus == .notDetermined {
            let granted = await requestLockScreenAuthorization()
            if !granted { return false }
        } else if settings.authorizationStatus == .denied {
            return false
        }

        let content = UNMutableNotificationContent()
        content.title = "Ermay Muhasebe — Test Bildirimi"
        content.body = "Kilit ekranı bildirimleri ve derin bağlantı yönlendirmesi aktif."
        content.sound = .default
        content.userInfo = [
            "targetType": "finans",
            "subTab": "dashboard"
        ]

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
        let req = UNNotificationRequest(
            identifier: "ermay_test_notification_\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: trigger
        )
        do {
            try await center.add(req)
            return true
        } catch {
            print("[NotificationManager] Test notification error: \(error)")
            return false
        }
        #else
        return false
        #endif
    }

    // MARK: - In-App Notification Management
    public func addNotification(
        baslik: String,
        mesaj: String,
        tur: String = "UYARI",
        targetType: String? = nil,
        targetId: String? = nil,
        subTab: String? = nil
    ) {
        let nowStr = AppFormatters.shortDate.string(from: Date())
        let item = BildirimItem(
            id: UUID().uuidString,
            baslik: baslik,
            mesaj: mesaj,
            zaman: nowStr,
            tur: tur,
            okunduMu: false,
            targetType: targetType,
            targetId: targetId,
            subTab: subTab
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
        var updated = bildirimler.filter { !$0.id.hasPrefix("auto-") }
        let readIds = Set(bildirimler.filter { $0.okunduMu }.map { $0.id })

        if isSettingEnabled(SettingKey.dusukStok) || isSettingEnabled(SettingKey.negatifStok) {
            for s in stoklar where !s.isDeleted {
                let kritik = s.kritikMiktar ?? 0.0
                if (s.mevcutMiktar < 0 && isSettingEnabled(SettingKey.negatifStok)) ||
                   (kritik > 0 && s.mevcutMiktar <= kritik && isSettingEnabled(SettingKey.dusukStok)) {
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
                        okunduMu: readIds.contains(nId),
                        targetType: "stok",
                        targetId: s.id
                    ))
                }
            }
        }

        let today = Calendar.current.startOfDay(for: Date())
        for f in faturalar where !f.isDeleted && !f.iptalMi && !f.isKapaliOrPaid {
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
                        okunduMu: readIds.contains(nId),
                        targetType: "fatura",
                        targetId: f.id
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

    // MARK: - Unified Desktop Parity + Lock Screen Scheduling
    public func refreshDesktopParityNotifications() async {
        await syncLockScreenNotifications(forceRefreshData: true)
    }

    private func tryBeginSync() -> Bool {
        syncLock.lock()
        defer { syncLock.unlock() }
        if isSyncingNotifications { return false }
        isSyncingNotifications = true
        return true
    }

    private func endSync() {
        syncLock.lock()
        isSyncingNotifications = false
        syncLock.unlock()
    }

    public func syncLockScreenNotifications(forceRefreshData: Bool = false) async {
        let ready = await MainActor.run {
            SupabaseService.shared.isConfigured && AuthService.shared.isAuthenticated
        }
        guard ready else { return }
        guard tryBeginSync() else { return }

        defer {
            endSync()
        }

        let fallbackData = await MainActor.run {
            (
                DataStore.shared.cariler,
                DataStore.shared.stoklar,
                DataStore.shared.faturalar,
                DataStore.shared.musteriTakipGorevler,
                DataStore.shared.mtKlasorler
            )
        }

        let cariler: [CariKart]
        let stoklar: [StokKart]
        let faturalar: [Fatura]
        if forceRefreshData || fallbackData.0.isEmpty || fallbackData.2.isEmpty {
            async let carilerTask: [CariKart]? = try? SupabaseService.shared.fetchCariler()
            async let stoklarTask: [StokKart]? = try? SupabaseService.shared.fetchStoklar()
            async let faturalarTask: [Fatura]? = try? SupabaseService.shared.fetchFaturalar()
            cariler = (await carilerTask) ?? fallbackData.0
            stoklar = (await stoklarTask) ?? fallbackData.1
            faturalar = (await faturalarTask) ?? fallbackData.2
        } else {
            cariler = fallbackData.0
            stoklar = fallbackData.1
            faturalar = fallbackData.2
        }

        async let ceklerTask: [Cek]? = try? SupabaseService.shared.fetch(from: "cekler")
        async let senetlerTask: [Senet]? = try? SupabaseService.shared.fetch(from: "senetler")
        async let kasalarTask: [KasaBanka]? = try? SupabaseService.shared.fetch(from: "kasalar")
        async let bankalarTask: [BankaKart]? = try? SupabaseService.shared.fetch(from: "bankalar")
        async let siparislerTask: [Siparis]? = try? SupabaseService.shared.fetchSiparisler()
        async let tekliflerTask: [Teklif]? = try? SupabaseService.shared.fetchTeklifler()
        async let kanbanTask: [KanbanGorev]? = try? SupabaseService.shared.fetch(from: "gorevler", limit: 2000)
        async let mtKlasorTask: [MusteriTakipKlasor]? = try? SupabaseService.shared.fetch(from: "musteri_takip_klasorler", limit: 2000)
        async let mtGorevTask: [MusteriTakipGorev]? = forceRefreshData ? (try? SupabaseService.shared.fetch(from: "musteri_takip_gorevler", orderBy: "gorev_tarihi.asc", limit: 5000)) : nil

        let cekler = (await ceklerTask) ?? []
        let senetler = (await senetlerTask) ?? []
        let kasalar = (await kasalarTask) ?? []
        let bankalar = (await bankalarTask) ?? []
        let siparisler = (await siparislerTask) ?? []
        let teklifler = (await tekliflerTask) ?? []
        let kanbanGorevler = (await kanbanTask) ?? []
        let mtKlasorler = (await mtKlasorTask) ?? fallbackData.4
        let mtGorevler = (await mtGorevTask) ?? fallbackData.3

        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)
        let nowStr = AppFormatters.shortDate.string(from: now)
        let ymdToday = Self.compactYmd(from: today)

        // Update In-App Notification Center items
        await MainActor.run {
            var updated = self.bildirimler.filter { !$0.id.hasPrefix("auto-") }
            let readIds = Set(self.bildirimler.filter { $0.okunduMu }.map { $0.id })

            // 1. Düşük & Negatif Stok
            let aktifStoklar = stoklar.filter { !$0.isDeleted }
            if self.isSettingEnabled(SettingKey.dusukStok) {
                let kritikStoklar = aktifStoklar.filter { ($0.kritikMiktar ?? 0) > 0 && $0.mevcutMiktar <= ($0.kritikMiktar ?? 0) }
                if !kritikStoklar.isEmpty {
                    let nId = "auto-summary-kritik-stok"
                    updated.append(BildirimItem(
                        id: nId,
                        baslik: "Düşük Stok Uyarısı",
                        mesaj: "\(kritikStoklar.count) adet ürünün stoku kritik seviyenin altına düştü!",
                        zaman: nowStr,
                        tur: "UYARI",
                        okunduMu: readIds.contains(nId),
                        targetType: "stok",
                        targetId: kritikStoklar.count == 1 ? kritikStoklar.first?.id : nil
                    ))
                }
            }
            if self.isSettingEnabled(SettingKey.negatifStok) {
                let negatifStoklar = aktifStoklar.filter { $0.mevcutMiktar < 0 }
                if !negatifStoklar.isEmpty {
                    let nId = "auto-summary-negatif-stok"
                    updated.append(BildirimItem(
                        id: nId,
                        baslik: "Negatif Stok Uyarısı",
                        mesaj: "\(negatifStoklar.count) adet ürünün stoku sıfırın altına (eksi bakiye) düştü!",
                        zaman: nowStr,
                        tur: "TEHLIKE",
                        okunduMu: readIds.contains(nId),
                        targetType: "stok",
                        targetId: negatifStoklar.count == 1 ? negatifStoklar.first?.id : nil
                    ))
                }
            }

            // 2. Vadesi Geçen & Yaklaşan Faturalar
            let thresholdDays = self.vadeThresholdDays
            let upcomingLimit = cal.date(byAdding: .day, value: thresholdDays, to: today) ?? today
            let thirtyDaysAgo = cal.date(byAdding: .day, value: -30, to: today) ?? today
            let acikFaturalar = faturalar.filter { !$0.isDeleted && !$0.iptalMi && !$0.isKapaliOrPaid }

            var overdueInvoices: [Fatura] = []
            var upcomingInvoices: [Fatura] = []
            var agedCount = 0
            for f in acikFaturalar {
                let vStr = f.vadeTarihi ?? f.tarih
                if let vd = AppFormatters.parseDate(String(vStr.prefix(10))) ?? AppFormatters.parseDate(vStr) {
                    let vDay = cal.startOfDay(for: vd)
                    if vDay < today { overdueInvoices.append(f) }
                    if vDay >= today && vDay <= upcomingLimit { upcomingInvoices.append(f) }
                    if vDay < thirtyDaysAgo { agedCount += 1 }
                }
            }
            if !overdueInvoices.isEmpty && self.isSettingEnabled(SettingKey.vadesiGecen) {
                let nId = "auto-summary-geciken-alacak"
                let singleCariId = Set(overdueInvoices.compactMap { $0.cariId }).count == 1 ? overdueInvoices.first?.cariId : nil
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Geciken Alacak/Borç Uyarısı",
                    mesaj: "\(overdueInvoices.count) adet açık hesap faturanın ödeme vadesi geçti!",
                    zaman: nowStr,
                    tur: "TEHLIKE",
                    okunduMu: readIds.contains(nId),
                    targetType: overdueInvoices.count == 1 ? "fatura" : (singleCariId != nil ? "cari" : "vade_takip"),
                    targetId: overdueInvoices.count == 1 ? overdueInvoices.first?.id : singleCariId
                ))
            }
            if !upcomingInvoices.isEmpty && self.isSettingEnabled(SettingKey.vadeYaklasan) {
                let nId = "auto-summary-yaklasan-vade"
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Yaklaşan Fatura Vadesi",
                    mesaj: "\(upcomingInvoices.count) adet faturanın vadesine \(thresholdDays) gün veya daha az kaldı!",
                    zaman: nowStr,
                    tur: "UYARI",
                    okunduMu: readIds.contains(nId),
                    targetType: upcomingInvoices.count == 1 ? "fatura" : "vade_takip",
                    targetId: upcomingInvoices.count == 1 ? upcomingInvoices.first?.id : nil
                ))
            }
            if agedCount > 0 && self.isSettingEnabled(SettingKey.yaslandirma) {
                let nId = "auto-summary-yaslandirilmis-borc"
                updated.append(BildirimItem(
                    id: nId,
                    baslik: "Yaşlandırılmış Borç Uyarısı",
                    mesaj: "\(agedCount) adet faturanın ödeme vadesi 30 günden fazla gecikti!",
                    zaman: nowStr,
                    tur: "TEHLIKE",
                    okunduMu: readIds.contains(nId),
                    targetType: "vade_takip"
                ))
            }

            // 3. Cari Risk Limiti Aşımları
            if self.isSettingEnabled(SettingKey.riskLimiti) {
                let limitiAsanlar = cariler.filter { !$0.isDeleted && ($0.riskLimiti ?? 0) > 0 && $0.signedBakiye > ($0.riskLimiti ?? 0) }
                for c in limitiAsanlar {
                    let nId = "auto-risk-\(c.id)"
                    updated.append(BildirimItem(
                        id: nId,
                        baslik: "Risk Limiti Aşımı",
                        mesaj: "\(c.unvan) bakiyesi (\(AppFormatters.money(c.signedBakiye))) risk limitini aştı!",
                        zaman: nowStr,
                        tur: "TEHLIKE",
                        okunduMu: readIds.contains(nId),
                        targetType: "cari",
                        targetId: c.id
                    ))
                }
            }

            // 4. Çek / Senet Vade Hatırlatıcısı (2 gün içinde)
            if self.isSettingEnabled(SettingKey.cekSenet) {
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
                        okunduMu: readIds.contains(nId),
                        targetType: "finans",
                        subTab: "cekler"
                    ))
                }
            }

            // 5. Sipariş Teslimatları
            if self.isSettingEnabled(SettingKey.siparisTeslimat) {
                let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today
                for s in siparisler {
                    let st = s.durum.uppercased(with: Locale(identifier: "tr_TR"))
                    guard st == "BEKLIYOR" || st == "HAZIRLANIYOR" else { continue }
                    guard let tStr = s.teslimTarihi, !tStr.isEmpty,
                          let td = AppFormatters.parseDate(String(tStr.prefix(10))) ?? AppFormatters.parseDate(tStr) else { continue }
                    let tDay = cal.startOfDay(for: td)
                    if tDay <= tomorrow {
                        let nId = "auto-siparis-\(s.id)"
                        let isLate = tDay < today
                        updated.append(BildirimItem(
                            id: nId,
                            baslik: isLate ? "Geciken Sipariş Teslimatı" : "Yaklaşan Sipariş Teslimatı",
                            mesaj: "\(s.siparisNo) • \(s.cariUnvan ?? "Cari") (Teslim: \(String(tStr.prefix(10))))",
                            zaman: String(tStr.prefix(10)),
                            tur: isLate ? "TEHLIKE" : "UYARI",
                            okunduMu: readIds.contains(nId),
                            targetType: "siparis",
                            targetId: s.id
                        ))
                    }
                }
            }

            // 6. Teklif Geçerlilik Süresi
            if self.isSettingEnabled(SettingKey.teklifGecerlilik) {
                let twoDays = cal.date(byAdding: .day, value: 2, to: today) ?? today
                for t in teklifler {
                    let st = t.durum.uppercased(with: Locale(identifier: "tr_TR"))
                    guard st == "TASLAK" || st == "GONDERILDI" || st == "GÖNDERİLDİ" else { continue }
                    guard let gStr = t.gecerlilikTarihi, !gStr.isEmpty,
                          let gd = AppFormatters.parseDate(String(gStr.prefix(10))) ?? AppFormatters.parseDate(gStr) else { continue }
                    let gDay = cal.startOfDay(for: gd)
                    if gDay >= today && gDay <= twoDays {
                        let nId = "auto-teklif-\(t.id)"
                        updated.append(BildirimItem(
                            id: nId,
                            baslik: "Teklif Geçerlilik Süresi",
                            mesaj: "\(t.teklifNo) • \(t.cariUnvan ?? "Cari") geçerlilik tarihi: \(String(gStr.prefix(10)))",
                            zaman: String(gStr.prefix(10)),
                            tur: "UYARI",
                            okunduMu: readIds.contains(nId),
                            targetType: "teklif",
                            targetId: t.id
                        ))
                    }
                }
            }

            // 7. Kanban Acil & Son Tarih Görevleri
            if self.isSettingEnabled(SettingKey.kanbanAcil) {
                let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today
                for g in kanbanGorevler where g.durum != "Bitti" {
                    let isAcil = g.oncelik.localizedCaseInsensitiveContains("acil")
                    let sd = AppFormatters.parseDate(String(g.sonTarih.prefix(10))) ?? AppFormatters.parseDate(g.sonTarih)
                    let isDueSoon = sd.map { cal.startOfDay(for: $0) <= tomorrow } ?? false
                    if isAcil || isDueSoon {
                        let nId = "auto-kanban-\(g.id)"
                        updated.append(BildirimItem(
                            id: nId,
                            baslik: isAcil ? "Acil Görev (Kanban)" : "Görev Son Tarihi Yaklaşıyor",
                            mesaj: "\(g.baslik) • Son Tarih: \(g.sonTarih)",
                            zaman: String(g.sonTarih.prefix(10)),
                            tur: isAcil ? "TEHLIKE" : "UYARI",
                            okunduMu: readIds.contains(nId),
                            targetType: "kanban",
                            targetId: g.id
                        ))
                    }
                }
            }

            // 8. Müşteri Takip Görevleri
            if self.isSettingEnabled(SettingKey.musteriTakipGorev) {
                let resolver = Self.makeKlasorLookup(from: mtKlasorler)
                let tomorrow = cal.date(byAdding: .day, value: 1, to: today) ?? today
                for g in mtGorevler where !g.tamamlandi && !(g.isDeleted ?? false) {
                    guard let gd = AppFormatters.parseDate(g.gorevTarihi) ?? AppFormatters.parseDate(String(g.gorevTarihi.prefix(10))) else { continue }
                    guard let resolved = Self.resolveKlasor(for: g, lookup: resolver) else { continue }
                    let gDay = cal.startOfDay(for: gd)
                    if gDay <= tomorrow {
                        let nId = "auto-mt-gorev-\(g.id)"
                        let isLate = gDay < today
                        updated.append(BildirimItem(
                            id: nId,
                            baslik: isLate ? "Geciken Müşteri Takip Görevi" : "Müşteri Takip Görevi",
                            mesaj: "\(resolved.unvan): \(g.baslik)",
                            zaman: AppFormatters.shortDate.string(from: gd),
                            tur: isLate ? "TEHLIKE" : "UYARI",
                            okunduMu: readIds.contains(nId),
                            targetType: "musteri_takip",
                            targetId: resolved.targetId,
                            subTab: "Gorevler"
                        ))
                    }
                }
            }

            // 9. Günlük Finansal Özet
            let isoToday = AppFormatters.isoDate.string(from: now)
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
                okunduMu: readIds.contains(ozetId),
                targetType: "finans",
                subTab: "dashboard"
            ))

            self.bildirimler = Array(updated.prefix(100))
        }

        // Build & Schedule Lock-Screen Notifications (All 8 User-Approved Categories)
        let candidates = buildLockScreenCandidates(
            now: now,
            ymdToday: ymdToday,
            cariler: cariler,
            faturalar: faturalar,
            kasalar: kasalar,
            bankalar: bankalar,
            siparisler: siparisler,
            teklifler: teklifler,
            kanbanGorevler: kanbanGorevler,
            mtKlasorler: mtKlasorler,
            mtGorevler: mtGorevler
        )

        let currentBreachedCariIds: [String]? = isSettingEnabled(SettingKey.riskLimiti)
            ? cariler
                .filter { !$0.isDeleted && ($0.riskLimiti ?? 0) > 0 && $0.signedBakiye > ($0.riskLimiti ?? 0) }
                .map { $0.id }
            : nil

        await scheduleLockScreenCandidates(
            candidates,
            currentBreachedCariIds: currentBreachedCariIds,
            now: now
        )
    }

    // MARK: - Candidate Builder (Pure, Testable Logic for 8 Categories)
    public func buildLockScreenCandidates(
        now: Date = Date(),
        ymdToday: String? = nil,
        cariler: [CariKart],
        faturalar: [Fatura],
        kasalar: [KasaBanka],
        bankalar: [BankaKart],
        siparisler: [Siparis],
        teklifler: [Teklif],
        kanbanGorevler: [KanbanGorev],
        mtKlasorler: [MusteriTakipKlasor],
        mtGorevler: [MusteriTakipGorev]
    ) -> [LocalNotificationCandidate] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let todayKey = ymdToday ?? Self.compactYmd(from: today)
        let horizon14 = cal.date(byAdding: .day, value: 14, to: today) ?? today

        let sentLedger = loadSentLedger(now: now)
        var candidates: [LocalNotificationCandidate] = []

        func appendImmediateIfUnsent(
            identifier: String,
            dedupKey: String,
            title: String,
            body: String,
            userInfo: [String: String]
        ) {
            guard sentLedger[dedupKey] == nil else { return }
            candidates.append(LocalNotificationCandidate(
                identifier: identifier,
                dedupKey: dedupKey,
                title: title,
                body: body,
                fireDate: now.addingTimeInterval(2),
                isImmediate: true,
                userInfo: userInfo
            ))
        }

        // Category 1: Yaklaşan & Bugün Vadesi Dolan Faturalar
        if isSettingEnabled(SettingKey.vadeYaklasan) {
            let thresholdDays = vadeThresholdDays
            let acikFaturalar = faturalar.filter { !$0.isDeleted && !$0.iptalMi && !$0.isKapaliOrPaid }
            for f in acikFaturalar {
                let vStr = f.vadeTarihi ?? f.tarih
                guard let vd = AppFormatters.parseDate(String(vStr.prefix(10))) ?? AppFormatters.parseDate(vStr) else { continue }
                let dueDay = cal.startOfDay(for: vd)
                guard dueDay >= today && dueDay <= horizon14 else { continue }

                let dueYmd = Self.compactYmd(from: dueDay)
                let dueAt9 = Self.dateAt(day: dueDay, hour: 9, minute: 0, calendar: cal)
                let isSatis = f.faturaTuru.localizedCaseInsensitiveContains("satış") || f.faturaTuru.localizedCaseInsensitiveContains("satis")
                let title = isSatis ? "Fatura Tahsilat Vadesi" : "Fatura Ödeme Vadesi"
                let cariName = f.cariUnvan ?? "Cari"

                if dueDay == today {
                    if dueAt9 > now {
                        candidates.append(LocalNotificationCandidate(
                            identifier: "\(Self.notificationIdentifierPrefix)fatura_due_\(f.id)_\(dueYmd)",
                            title: title,
                            body: "\(cariName) • \(f.faturaNo) (\(AppFormatters.money(f.kalanTutar))) vadesi bugün.",
                            fireDate: dueAt9,
                            userInfo: ["targetType": "fatura", "targetId": f.id]
                        ))
                    } else {
                        appendImmediateIfUnsent(
                            identifier: "\(Self.notificationIdentifierPrefix)fatura_due_now_\(f.id)_\(todayKey)",
                            dedupKey: "fatura_due_today_\(f.id)_\(todayKey)",
                            title: title,
                            body: "\(cariName) • \(f.faturaNo) (\(AppFormatters.money(f.kalanTutar))) vadesi bugün.",
                            userInfo: ["targetType": "fatura", "targetId": f.id]
                        )
                    }
                } else {
                    candidates.append(LocalNotificationCandidate(
                        identifier: "\(Self.notificationIdentifierPrefix)fatura_due_\(f.id)_\(dueYmd)",
                        title: title,
                        body: "\(cariName) • \(f.faturaNo) (\(AppFormatters.money(f.kalanTutar))) vadesi bugün doluyor.",
                        fireDate: dueAt9,
                        userInfo: ["targetType": "fatura", "targetId": f.id]
                    ))

                    if let preDay = cal.date(byAdding: .day, value: -thresholdDays, to: dueDay) {
                        let preAt9 = Self.dateAt(day: preDay, hour: 9, minute: 0, calendar: cal)
                        if preAt9 > now {
                            candidates.append(LocalNotificationCandidate(
                                identifier: "\(Self.notificationIdentifierPrefix)fatura_pre_\(f.id)_\(dueYmd)",
                                title: "Yaklaşan Fatura Vadesi (\(thresholdDays) Gün)",
                                body: "\(cariName) • \(f.faturaNo) (\(AppFormatters.money(f.kalanTutar))) vadesine \(thresholdDays) gün kaldı.",
                                fireDate: preAt9,
                                userInfo: ["targetType": "fatura", "targetId": f.id]
                            ))
                        }
                    }
                }
            }
        }

        // Category 2: Vadesi Geçen Alacak / Borç Günlük Özeti
        if isSettingEnabled(SettingKey.vadesiGecen) {
            let overdueInvoices = faturalar.filter { f in
                guard !f.isDeleted && !f.iptalMi && !f.isKapaliOrPaid && f.kalanTutar > 0.01 else { return false }
                let vStr = f.vadeTarihi ?? f.tarih
                guard let vd = AppFormatters.parseDate(String(vStr.prefix(10))) ?? AppFormatters.parseDate(vStr) else { return false }
                return cal.startOfDay(for: vd) < today
            }
            if !overdueInvoices.isEmpty {
                let totalKalan = overdueInvoices.reduce(0.0) { $0 + $1.kalanTutar }
                let uniqueCaris = Set(overdueInvoices.compactMap { $0.cariId }.filter { !$0.isEmpty })
                let info: [String: String]
                if overdueInvoices.count == 1, let single = overdueInvoices.first {
                    info = ["targetType": "fatura", "targetId": single.id]
                } else if uniqueCaris.count == 1, let cid = uniqueCaris.first {
                    info = ["targetType": "cari", "targetId": cid]
                } else {
                    info = ["targetType": "vade_takip"]
                }
                appendImmediateIfUnsent(
                    identifier: "\(Self.notificationIdentifierPrefix)overdue_digest_\(todayKey)",
                    dedupKey: "overdue_digest_\(todayKey)",
                    title: "Vadesi Geçen Fatura Özeti",
                    body: "\(overdueInvoices.count) adet vadesi geçmiş açık fatura bulunuyor (Toplam: \(AppFormatters.money(totalKalan))).",
                    userInfo: info
                )
            }
        }

        // Category 3: Cari Risk Limiti Aşımı (Transition-Deduplicated; pure read-only check)
        if isSettingEnabled(SettingKey.riskLimiti) {
            let breachedCariler = cariler.filter { !$0.isDeleted && ($0.riskLimiti ?? 0) > 0 && $0.signedBakiye > ($0.riskLimiti ?? 0) }
            let previousBreached = Set(UserDefaults.standard.stringArray(forKey: Self.breachedCarilerDefaultsKey) ?? [])

            for c in breachedCariler where !previousBreached.contains(c.id) {
                appendImmediateIfUnsent(
                    identifier: "\(Self.notificationIdentifierPrefix)risk_\(c.id)_\(todayKey)",
                    dedupKey: "risk_breach_\(c.id)_\(todayKey)",
                    title: "Cari Risk Limiti Aşımı",
                    body: "\(c.unvan) bakiyesi (\(AppFormatters.money(c.signedBakiye))) risk limitini (\(AppFormatters.money(c.riskLimiti ?? 0))) aştı.",
                    userInfo: ["targetType": "cari", "targetId": c.id]
                )
            }
        }

        // Category 4: Sipariş Teslimat Tarihi Yaklaşıyor / Gecikti
        if isSettingEnabled(SettingKey.siparisTeslimat) {
            for s in siparisler {
                let st = s.durum.uppercased(with: Locale(identifier: "tr_TR"))
                guard st == "BEKLIYOR" || st == "HAZIRLANIYOR" else { continue }
                guard let tStr = s.teslimTarihi, !tStr.isEmpty,
                      let td = AppFormatters.parseDate(String(tStr.prefix(10))) ?? AppFormatters.parseDate(tStr) else { continue }
                let dueDay = cal.startOfDay(for: td)
                let dueYmd = Self.compactYmd(from: dueDay)
                let cariName = s.cariUnvan ?? "Cari"
                let info = ["targetType": "siparis", "targetId": s.id]

                if dueDay < today {
                    appendImmediateIfUnsent(
                        identifier: "\(Self.notificationIdentifierPrefix)siparis_late_\(s.id)_\(todayKey)",
                        dedupKey: "siparis_overdue_\(s.id)_\(todayKey)",
                        title: "Sipariş Teslimatı Gecikti",
                        body: "\(s.siparisNo) (\(cariName)) siparişinin teslim tarihi geçti.",
                        userInfo: info
                    )
                } else if dueDay <= horizon14 {
                    let dueAt9 = Self.dateAt(day: dueDay, hour: 9, minute: 0, calendar: cal)
                    if dueDay == today && dueAt9 <= now {
                        appendImmediateIfUnsent(
                            identifier: "\(Self.notificationIdentifierPrefix)siparis_today_\(s.id)_\(todayKey)",
                            dedupKey: "siparis_today_\(s.id)_\(todayKey)",
                            title: "Sipariş Teslimatı Bugün",
                            body: "\(s.siparisNo) (\(cariName)) siparişinin teslimat günü bugün.",
                            userInfo: info
                        )
                    } else if dueAt9 > now {
                        candidates.append(LocalNotificationCandidate(
                            identifier: "\(Self.notificationIdentifierPrefix)siparis_due_\(s.id)_\(dueYmd)",
                            title: "Sipariş Teslimat Günü",
                            body: "\(s.siparisNo) (\(cariName)) siparişinin teslimatı bugün.",
                            fireDate: dueAt9,
                            userInfo: info
                        ))
                    }
                    if let preDay = cal.date(byAdding: .day, value: -1, to: dueDay) {
                        let preAt9 = Self.dateAt(day: preDay, hour: 9, minute: 0, calendar: cal)
                        if preAt9 > now {
                            candidates.append(LocalNotificationCandidate(
                                identifier: "\(Self.notificationIdentifierPrefix)siparis_pre_\(s.id)_\(dueYmd)",
                                title: "Sipariş Teslimatı Yarın",
                                body: "\(s.siparisNo) (\(cariName)) siparişinin teslimatına 1 gün kaldı.",
                                fireDate: preAt9,
                                userInfo: info
                            ))
                        }
                    }
                }
            }
        }

        // Category 5: Teklif Geçerlilik Süresi Doluyor
        if isSettingEnabled(SettingKey.teklifGecerlilik) {
            for t in teklifler {
                let st = t.durum.uppercased(with: Locale(identifier: "tr_TR"))
                guard st == "TASLAK" || st == "GONDERILDI" || st == "GÖNDERİLDİ" else { continue }
                guard let gStr = t.gecerlilikTarihi, !gStr.isEmpty,
                      let gd = AppFormatters.parseDate(String(gStr.prefix(10))) ?? AppFormatters.parseDate(gStr) else { continue }
                let dueDay = cal.startOfDay(for: gd)
                guard dueDay >= today && dueDay <= horizon14 else { continue }
                let dueYmd = Self.compactYmd(from: dueDay)
                let cariName = t.cariUnvan ?? "Cari"
                let info = ["targetType": "teklif", "targetId": t.id]

                for offset in [1, 2] {
                    if let preDay = cal.date(byAdding: .day, value: -offset, to: dueDay) {
                        let preAt930 = Self.dateAt(day: preDay, hour: 9, minute: 30, calendar: cal)
                        if preAt930 > now {
                            candidates.append(LocalNotificationCandidate(
                                identifier: "\(Self.notificationIdentifierPrefix)teklif_pre\(offset)_\(t.id)_\(dueYmd)",
                                title: "Teklif Geçerliliği Doluyor",
                                body: "\(t.teklifNo) (\(cariName)) teklifinin geçerlilik süresine \(offset) gün kaldı.",
                                fireDate: preAt930,
                                userInfo: info
                            ))
                        }
                    }
                }
                let dueAt930 = Self.dateAt(day: dueDay, hour: 9, minute: 30, calendar: cal)
                if dueDay == today && dueAt930 <= now {
                    appendImmediateIfUnsent(
                        identifier: "\(Self.notificationIdentifierPrefix)teklif_today_\(t.id)_\(todayKey)",
                        dedupKey: "teklif_today_\(t.id)_\(todayKey)",
                        title: "Teklif Son Geçerlilik Günü",
                        body: "\(t.teklifNo) (\(cariName)) teklifinin geçerlilik süresi bugün doluyor.",
                        userInfo: info
                    )
                } else if dueAt930 > now {
                    candidates.append(LocalNotificationCandidate(
                        identifier: "\(Self.notificationIdentifierPrefix)teklif_due_\(t.id)_\(dueYmd)",
                        title: "Teklif Son Geçerlilik Günü",
                        body: "\(t.teklifNo) (\(cariName)) teklifinin geçerlilik süresi bugün doluyor.",
                        fireDate: dueAt930,
                        userInfo: info
                    ))
                }
            }
        }

        // Category 6: Görev Panosu (Kanban) Son Tarih & "Acil" Görevler
        if isSettingEnabled(SettingKey.kanbanAcil) {
            for g in kanbanGorevler where g.durum != "Bitti" {
                let info = ["targetType": "kanban", "targetId": g.id]
                let isAcil = g.oncelik.localizedCaseInsensitiveContains("acil")
                if isAcil {
                    appendImmediateIfUnsent(
                        identifier: "\(Self.notificationIdentifierPrefix)kanban_acil_\(g.id)_\(todayKey)",
                        dedupKey: "kanban_acil_\(g.id)_\(todayKey)",
                        title: "Acil Görev (Görev Panosu)",
                        body: "\(g.baslik) • Son Tarih: \(g.sonTarih)",
                        userInfo: info
                    )
                }
                if let sd = AppFormatters.parseDate(String(g.sonTarih.prefix(10))) ?? AppFormatters.parseDate(g.sonTarih) {
                    let dueDay = cal.startOfDay(for: sd)
                    let dueYmd = Self.compactYmd(from: dueDay)
                    if dueDay < today && !isAcil {
                        appendImmediateIfUnsent(
                            identifier: "\(Self.notificationIdentifierPrefix)kanban_late_\(g.id)_\(todayKey)",
                            dedupKey: "kanban_late_\(g.id)_\(todayKey)",
                            title: "Geciken Görev (Kanban)",
                            body: "\(g.baslik) son tarihi (\(g.sonTarih)) geçti.",
                            userInfo: info
                        )
                    } else if dueDay >= today && dueDay <= horizon14 {
                        let dueAt9 = Self.dateAt(day: dueDay, hour: 9, minute: 0, calendar: cal)
                        if dueAt9 > now {
                            candidates.append(LocalNotificationCandidate(
                                identifier: "\(Self.notificationIdentifierPrefix)kanban_due_\(g.id)_\(dueYmd)",
                                title: "Görev Son Tarihi Bugün",
                                body: "\(g.baslik) görevi için son tarih bugün.",
                                fireDate: dueAt9,
                                userInfo: info
                            ))
                        } else if dueDay == today && !isAcil {
                            appendImmediateIfUnsent(
                                identifier: "\(Self.notificationIdentifierPrefix)kanban_today_\(g.id)_\(todayKey)",
                                dedupKey: "kanban_today_\(g.id)_\(todayKey)",
                                title: "Görev Son Tarihi Bugün",
                                body: "\(g.baslik) görevi için son tarih bugün.",
                                userInfo: info
                            )
                        }
                    }
                }
            }
        }

        // Category 7: Günlük Akşam Finansal Özeti (18:30)
        if isSettingEnabled(SettingKey.gunlukOzet) {
            let isoToday = AppFormatters.isoDate.string(from: now)
            let bugunSatis = faturalar.filter {
                !$0.isDeleted && !$0.iptalMi &&
                ($0.faturaTuru.localizedCaseInsensitiveContains("satış") || $0.faturaTuru.localizedCaseInsensitiveContains("satis")) &&
                $0.tarih.hasPrefix(isoToday)
            }.reduce(0.0) { $0 + $1.genelToplam }
            let kasaTop = kasalar.reduce(0.0) { $0 + $1.bakiye }
            let bankaTop = bankalar.reduce(0.0) { $0 + $1.bakiye }
            let syncTimeFmt = DateFormatter()
            syncTimeFmt.locale = Locale(identifier: "tr_TR")
            syncTimeFmt.dateFormat = "HH:mm"
            let syncTimeStr = syncTimeFmt.string(from: now)
            let body = "Son eşitleme itibarıyla (\(syncTimeStr)) — Bugün Satış: \(AppFormatters.money(bugunSatis)) | Kasa/Banka: \(AppFormatters.money(kasaTop + bankaTop))"

            let eveningToday = Self.dateAt(day: today, hour: 18, minute: 30, calendar: cal)
            if eveningToday > now {
                candidates.append(LocalNotificationCandidate(
                    identifier: "\(Self.notificationIdentifierPrefix)daily_summary_\(todayKey)",
                    title: "Günlük Akşam Finansal Özeti",
                    body: body,
                    fireDate: eveningToday,
                    userInfo: ["targetType": "finans", "subTab": "dashboard"]
                ))
            }
            if let tomorrow = cal.date(byAdding: .day, value: 1, to: today) {
                let tomorrowKey = Self.compactYmd(from: tomorrow)
                let eveningTomorrow = Self.dateAt(day: tomorrow, hour: 18, minute: 30, calendar: cal)
                candidates.append(LocalNotificationCandidate(
                    identifier: "\(Self.notificationIdentifierPrefix)daily_summary_\(tomorrowKey)",
                    title: "Günlük Akşam Finansal Özeti",
                    body: body,
                    fireDate: eveningTomorrow,
                    userInfo: ["targetType": "finans", "subTab": "dashboard"]
                ))
            }
        }

        // Category 8: Müşteri Takip Müşteri Detayı Görevleri
        if isSettingEnabled(SettingKey.musteriTakipGorev) {
            let resolver = Self.makeKlasorLookup(from: mtKlasorler)
            for g in mtGorevler where !g.tamamlandi && !(g.isDeleted ?? false) {
                guard let gd = AppFormatters.parseDate(g.gorevTarihi) ?? AppFormatters.parseDate(String(g.gorevTarihi.prefix(10))) else { continue }
                guard let resolved = Self.resolveKlasor(for: g, lookup: resolver) else { continue }
                let dueDay = cal.startOfDay(for: gd)
                let dueYmd = Self.compactYmd(from: dueDay)
                let unvan = resolved.unvan
                let info = [
                    "targetType": "musteri_takip",
                    "targetId": resolved.targetId,
                    "subTab": "Gorevler"
                ]

                if dueDay < today {
                    appendImmediateIfUnsent(
                        identifier: "\(Self.notificationIdentifierPrefix)mt_gorev_late_\(g.id)_\(todayKey)",
                        dedupKey: "mt_gorev_overdue_\(g.id)_\(todayKey)",
                        title: "Geciken Müşteri Takip Görevi",
                        body: "\(unvan): \(g.baslik)",
                        userInfo: info
                    )
                } else if dueDay <= horizon14 {
                    let dueAt9 = Self.dateAt(day: dueDay, hour: 9, minute: 0, calendar: cal)
                    if dueDay == today && dueAt9 <= now {
                        appendImmediateIfUnsent(
                            identifier: "\(Self.notificationIdentifierPrefix)mt_gorev_today_\(g.id)_\(todayKey)",
                            dedupKey: "mt_gorev_today_\(g.id)_\(todayKey)",
                            title: "Müşteri Takip Görevi Bugün",
                            body: "\(unvan): \(g.baslik)",
                            userInfo: info
                        )
                    } else if dueAt9 > now {
                        candidates.append(LocalNotificationCandidate(
                            identifier: "\(Self.notificationIdentifierPrefix)mt_gorev_due_\(g.id)_\(dueYmd)",
                            title: "Müşteri Takip Görevi",
                            body: "\(unvan): \(g.baslik)",
                            fireDate: dueAt9,
                            userInfo: info
                        ))
                    }
                }
            }
        }

        // Enforce deterministic deduplication + 64-pending cap (prioritizing nearest upcoming 14 days)
        return Self.prioritizeAndCapCandidates(candidates, now: now, cap: Self.maxPendingRequestsCap)
    }

    public static func prioritizeAndCapCandidates(
        _ candidates: [LocalNotificationCandidate],
        now: Date = Date(),
        cap: Int = NotificationManager.maxPendingRequestsCap
    ) -> [LocalNotificationCandidate] {
        var seenIds = Set<String>()
        var unique: [LocalNotificationCandidate] = []
        for c in candidates {
            if seenIds.insert(c.identifier).inserted {
                unique.append(c)
            }
        }

        let horizon = Calendar.current.date(byAdding: .day, value: 14, to: now) ?? now.addingTimeInterval(14 * 86400)
        let immediates = unique.filter { $0.isImmediate }
        let future = unique
            .filter { !$0.isImmediate && $0.fireDate > now && $0.fireDate <= horizon }
            .sorted { $0.fireDate < $1.fireDate }

        let combined = Array((immediates + future).prefix(max(1, cap)))
        return combined
    }

    private struct KlasorLookup {
        let activeById: [Int: MusteriTakipKlasor]
        let activeByUuid: [String: MusteriTakipKlasor]
        let hasLoadedKlasorler: Bool
    }

    private static func makeKlasorLookup(from klasorler: [MusteriTakipKlasor]) -> KlasorLookup {
        let active = klasorler.filter { !($0.isDeleted ?? false) }
        let byId = Dictionary(active.filter { $0.id > 0 }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let byUuid = Dictionary(
            active.compactMap { k -> (String, MusteriTakipKlasor)? in
                guard let u = k.uuid?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !u.isEmpty else {
                    return nil
                }
                return (u, k)
            },
            uniquingKeysWith: { first, _ in first }
        )
        return KlasorLookup(activeById: byId, activeByUuid: byUuid, hasLoadedKlasorler: !klasorler.isEmpty)
    }

    private static func resolveKlasor(
        for gorev: MusteriTakipGorev,
        lookup: KlasorLookup
    ) -> (unvan: String, targetId: String)? {
        var matched: MusteriTakipKlasor? = nil
        if let kid = gorev.klasorId, kid > 0 {
            matched = lookup.activeById[kid]
        }
        if matched == nil,
           let kuuid = gorev.klasorUuid?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           !kuuid.isEmpty {
            matched = lookup.activeByUuid[kuuid]
        }

        if let folder = matched {
            let tid: String
            if folder.id > 0 {
                tid = String(folder.id)
            } else if let fuuid = folder.uuid?.trimmingCharacters(in: .whitespacesAndNewlines), !fuuid.isEmpty {
                tid = fuuid
            } else if let guuid = gorev.klasorUuid?.trimmingCharacters(in: .whitespacesAndNewlines), !guuid.isEmpty {
                tid = guuid
            } else {
                return nil
            }
            return (unvan: folder.cariUnvan, targetId: tid)
        }

        // If mtKlasorler is loaded/non-empty, exclude tasks whose folder is deleted or missing
        if lookup.hasLoadedKlasorler {
            return nil
        }

        if let kid = gorev.klasorId, kid > 0 {
            return (unvan: "Müşteri Takip", targetId: String(kid))
        }
        if let kuuid = gorev.klasorUuid?.trimmingCharacters(in: .whitespacesAndNewlines), !kuuid.isEmpty {
            return (unvan: "Müşteri Takip", targetId: kuuid)
        }
        return nil
    }

    private func scheduleLockScreenCandidates(
        _ candidates: [LocalNotificationCandidate],
        currentBreachedCariIds: [String]? = nil,
        now: Date
    ) async {
        #if canImport(UserNotifications)
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else {
            return
        }

        let pending = await center.pendingNotificationRequests()
        let oldIds = pending
            .map { $0.identifier }
            .filter { $0.hasPrefix(Self.notificationIdentifierPrefix) }
        if !oldIds.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: oldIds)
        }

        var sentLedger = loadSentLedger(now: now)
        let cal = Calendar.current

        for candidate in candidates {
            let content = UNMutableNotificationContent()
            content.title = candidate.title
            content.body = candidate.body
            content.sound = .default
            content.userInfo = candidate.userInfo

            let trigger: UNNotificationTrigger
            if candidate.isImmediate {
                trigger = UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)
            } else {
                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: candidate.fireDate)
                trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            }

            let request = UNNotificationRequest(
                identifier: candidate.identifier,
                content: content,
                trigger: trigger
            )
            do {
                try await center.add(request)
                if let dk = candidate.dedupKey {
                    sentLedger[dk] = now.timeIntervalSince1970
                }
            } catch {
                print("[NotificationManager] Schedule error for \(candidate.identifier): \(error)")
            }
        }

        saveSentLedger(sentLedger)
        if let breachedIds = currentBreachedCariIds {
            UserDefaults.standard.set(breachedIds, forKey: Self.breachedCarilerDefaultsKey)
        }
        #endif
    }

    // MARK: - Sent Ledger Helpers (Bounded 30-day retention)
    private func loadSentLedger(now: Date) -> [String: TimeInterval] {
        guard let raw = UserDefaults.standard.dictionary(forKey: Self.sentLedgerDefaultsKey) as? [String: TimeInterval] else {
            return [:]
        }
        let cutoff = now.timeIntervalSince1970 - (30 * 86400)
        return raw.filter { $0.value >= cutoff }
    }

    private func saveSentLedger(_ ledger: [String: TimeInterval]) {
        UserDefaults.standard.set(ledger, forKey: Self.sentLedgerDefaultsKey)
    }

    private static func compactYmd(from date: Date) -> String {
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyyMMdd"
        return df.string(from: date)
    }

    private static func dateAt(day: Date, hour: Int, minute: Int, calendar: Calendar) -> Date {
        var comps = calendar.dateComponents([.year, .month, .day], from: day)
        comps.hour = hour
        comps.minute = minute
        comps.second = 0
        return calendar.date(from: comps) ?? day
    }
}

extension Notification.Name {
    public static let userToastNotification = Notification.Name("com.ermay.muhasebe.userToastNotification")
}
