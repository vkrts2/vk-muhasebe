import XCTest
@testable import ErmayMobil

final class ErmayMobilTests: XCTestCase {
    func testCurrencyFormatting() {
        let formatted = AppFormatters.money(1500.50)
        XCTAssertTrue(formatted.contains("1.500,50") || formatted.contains("1500"))
    }
    
    func testFaturaCalculation() {
        var kalem = FaturaKalem(
            stokAdi: "Test Ürün",
            miktar: 2,
            birimFiyat: 100,
            kdvOrani: 20,
            iskontoOrani: 10
        )
        // Brüt: 200, İskonto: 20, Matrah: 180, KDV: 36, Net: 216
        XCTAssertEqual(kalem.iskontoTutari, 20.0)
        XCTAssertEqual(kalem.kdvTutari, 36.0)
        XCTAssertEqual(kalem.netTutar, 216.0)
        
        // Dynamic recalculation on quantity change
        kalem.miktar = 4
        XCTAssertEqual(kalem.iskontoTutari, 40.0)
        XCTAssertEqual(kalem.kdvTutari, 72.0)
        XCTAssertEqual(kalem.netTutar, 432.0)
    }
    
    func testCariModelSerialization() throws {
        let cari = CariKart(
            unvan: "Ermay Ltd.",
            bakiye: -5000.0,
            bakiyeTuru: "A",
            riskLimiti: 100000.0,
            vadeGunu: 45,
            odemePlani: "45 Gün",
            ticaretSicilNo: "123456",
            iban: "TR120006200012345678901234"
        )
        let data = try JSONEncoder().encode(cari)
        let decoded = try JSONDecoder().decode(CariKart.self, from: data)
        XCTAssertEqual(decoded.unvan, "Ermay Ltd.")
        XCTAssertEqual(decoded.bakiye, -5000.0)
        XCTAssertEqual(decoded.signedBakiye, -5000.0)
        XCTAssertTrue(decoded.isAlacakli)
        XCTAssertEqual(decoded.iban, "TR120006200012345678901234")
        XCTAssertEqual(decoded.ticaretSicilNo, "123456")
        XCTAssertEqual(decoded.odemePlani, "45 Gün")
    }
    
    func testCekSenetSerialization() throws {
        let cek = Cek(
            cekNo: "CK-101",
            cariUnvan: "Ermay Bilişim",
            vadeTarihi: "15.11.2026",
            tutar: 35000.0,
            banka: "Garanti BBVA",
            durum: "PORTFOYDE"
        )
        let data = try JSONEncoder().encode(cek)
        let decoded = try JSONDecoder().decode(Cek.self, from: data)
        XCTAssertEqual(decoded.cekNo, "CK-101")
        XCTAssertEqual(decoded.tutar, 35000.0)
        XCTAssertEqual(decoded.durum, "PORTFOYDE")
    }
    
    func testMusteriRiskCalculation() {
        let risk = MusteriRisk(
            unvan: "Kaya Metal A.Ş.",
            riskLimiti: 50000.0,
            guncelBakiye: 65000.0
        )
        XCTAssertEqual(risk.riskSeviyesi, "LİMİT AŞIMI")
        XCTAssertEqual(risk.kalanLimit, 0.0)
    }
    
    @MainActor
    func testNetworkMonitorDefaultState() {
        let monitor = NetworkMonitor.shared
        XCTAssertTrue(monitor.isOnline)
    }
    
    @MainActor
    func testBiometricPinSecurityRejectsEmptyPin() {
        let lockService = BiometricLockService.shared
        lockService.setPin(nil)
        XCTAssertFalse(lockService.verifyPin("1234"), "verifyPin must return false when pinCode is nil")
        
        lockService.setPin("4826")
        XCTAssertEqual(lockService.pinLength, 4)
        XCTAssertFalse(lockService.verifyPin("0000"))
        XCTAssertTrue(lockService.verifyPin("4826"))
        
        // 5 & 6 digit PIN support test
        lockService.setPin("582914")
        XCTAssertEqual(lockService.pinLength, 6)
        XCTAssertFalse(lockService.verifyPin("5829"))
        XCTAssertTrue(lockService.verifyPin("582914"))
        lockService.setPin(nil)
    }
    
    @MainActor
    func testAuthPasswordVerificationRejectsPlaintext() {
        let auth = AuthService.shared
        XCTAssertFalse(auth.verifyPassword(plain: "secret123", storedHash: "secret123", saltBase64: nil))
    }
    
    func testDocumentConversionPipeline() {
        let teklifKalem = TeklifKalem(
            stokAdi: "Endüstriyel Rulman",
            miktar: 5,
            birimFiyat: 200,
            kdvOrani: 20
        )
        let teklif = Teklif(
            teklifNo: "TEK-001",
            cariUnvan: "Ermay Ltd.",
            araToplam: 1000,
            kdvToplami: 200,
            genelToplam: 1200,
            kalemler: [teklifKalem]
        )
        
        // Teklif -> Sipariş dönüşümü doğrulaması
        let sKalemler: [SiparisKalem] = (teklif.kalemler ?? []).map { k in
            SiparisKalem(stokAdi: k.stokAdi, miktar: k.miktar, birimFiyat: k.birimFiyat, kdvOrani: k.kdvOrani)
        }
        let siparis = Siparis(
            siparisNo: "SIP-001",
            cariUnvan: teklif.cariUnvan,
            araToplam: teklif.araToplam,
            kdvToplami: teklif.kdvToplami,
            genelToplam: teklif.genelToplam,
            kalemler: sKalemler
        )
        XCTAssertEqual(siparis.genelToplam, 1200.0)
        XCTAssertEqual(siparis.kalemler?.count, 1)
        XCTAssertEqual(siparis.kalemler?.first?.stokAdi, "Endüstriyel Rulman")
    }

    func testCariKartGroupDecodingPriorityAndFourKeyEncoding() throws {
        // 1. Desktop payload: cari_tipi & tur = Tedarikçi while default cari_turu & grup = Müşteri
        let desktopJson = """
        {
          "id": 101,
          "unvan": "Masaüstü Tedarikçi A.Ş.",
          "cari_tipi": "Tedarikçi",
          "tur": "Tedarikçi",
          "cari_turu": "Müşteri",
          "grup": "Müşteri",
          "bakiye": 0
        }
        """.data(using: .utf8)!
        let desktopDecoded = try JSONDecoder().decode(CariKart.self, from: desktopJson)
        XCTAssertTrue(desktopDecoded.isTedarikci)
        XCTAssertFalse(desktopDecoded.isMusteri)
        XCTAssertEqual(desktopDecoded.normalizedGroupRank, 1)

        // 2. Legacy iOS payload: cari_tipi = Müşteri (SQL default), cari_turu = Tedarikçi
        let legacyIosJson = """
        {
          "id": 1000000005,
          "unvan": "Mobil Tedarikçi Ltd.",
          "cari_tipi": "Müşteri",
          "cari_turu": "Tedarikçi",
          "bakiye": 0
        }
        """.data(using: .utf8)!
        let legacyDecoded = try JSONDecoder().decode(CariKart.self, from: legacyIosJson)
        XCTAssertTrue(legacyDecoded.isTedarikci)
        XCTAssertFalse(legacyDecoded.isMusteri)
        XCTAssertEqual(legacyDecoded.normalizedGroupRank, 1)

        // 3. "Satıcı" / "Alıcı" variants
        let saticiJson = """
        { "id": 102, "unvan": "Satıcı Firma", "tur": "Satıcı", "bakiye": 0 }
        """.data(using: .utf8)!
        let saticiDecoded = try JSONDecoder().decode(CariKart.self, from: saticiJson)
        XCTAssertTrue(saticiDecoded.isTedarikci)
        XCTAssertFalse(saticiDecoded.isMusteri)
        XCTAssertEqual(saticiDecoded.normalizedGroupRank, 1)

        let aliciJson = """
        { "id": 103, "unvan": "Alıcı Firma", "cari_tipi": "Alıcı", "bakiye": 0 }
        """.data(using: .utf8)!
        let aliciDecoded = try JSONDecoder().decode(CariKart.self, from: aliciJson)
        XCTAssertTrue(aliciDecoded.isMusteri)
        XCTAssertFalse(aliciDecoded.isTedarikci)
        XCTAssertEqual(aliciDecoded.normalizedGroupRank, 0)

        // 4. encode(to:) writes all 4 keys (cari_tipi, tur, cari_turu, grup)
        let encodedData = try JSONEncoder().encode(desktopDecoded)
        let jsonObj = try XCTUnwrap(JSONSerialization.jsonObject(with: encodedData) as? [String: Any])
        XCTAssertEqual(jsonObj["cari_tipi"] as? String, "Tedarikçi")
        XCTAssertEqual(jsonObj["tur"] as? String, "Tedarikçi")
        XCTAssertEqual(jsonObj["cari_turu"] as? String, "Tedarikçi")
        XCTAssertEqual(jsonObj["grup"] as? String, "Tedarikçi")
    }

    func testFirmaProfiliDecodesSettingsJsonLogoFlagsAndPageSettings() throws {
        let settingsPayload = """
        {
          "LogoFatura": false,
          "LogoSiparis": true,
          "LogoTeklif": false,
          "LogoEkstre": true,
          "LogoRaporlar": false,
          "LogoTahsilat": false,
          "LogoOdeme": true,
          "LogoAcilisBakiye": false,
          "FaturaSize": "A5",
          "FaturaOrientation": "Yatay",
          "SiparisSize": "A4",
          "SiparisOrientation": "Yatay",
          "TeklifSize": "A5",
          "TeklifOrientation": "Dikey",
          "EkstreSize": "A4",
          "EkstreOrientation": "Yatay",
          "RaporSize": "A4",
          "RaporOrientation": "Yatay",
          "ThemeColor": "AuditNavy"
        }
        """
        let escapedSettings = settingsPayload
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")

        let firmaJson = """
        {
          "id": 1,
          "firma_adi": "ERMAY TEKSTİL",
          "unvan": "ERMAY TEKSTİL LTD. ŞTİ.",
          "settings_json": "\(escapedSettings)"
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(FirmaProfili.self, from: firmaJson)
        XCTAssertFalse(decoded.logoFatura)
        XCTAssertTrue(decoded.logoSiparis)
        XCTAssertFalse(decoded.logoTeklif)
        XCTAssertTrue(decoded.logoEkstre)
        XCTAssertFalse(decoded.logoRaporlar)
        XCTAssertFalse(decoded.logoTahsilat)
        XCTAssertTrue(decoded.logoOdeme)
        XCTAssertFalse(decoded.logoAcilisBakiye)

        XCTAssertEqual(decoded.faturaSize, "A5")
        XCTAssertEqual(decoded.faturaOrientation, "Yatay")
        XCTAssertEqual(decoded.siparisSize, "A4")
        XCTAssertEqual(decoded.siparisOrientation, "Yatay")
        XCTAssertEqual(decoded.teklifSize, "A5")
        XCTAssertEqual(decoded.teklifOrientation, "Dikey")
        XCTAssertEqual(decoded.ekstreSize, "A4")
        XCTAssertEqual(decoded.ekstreOrientation, "Yatay")
        XCTAssertEqual(decoded.raporSize, "A4")
        XCTAssertEqual(decoded.raporOrientation, "Yatay")
        XCTAssertEqual(decoded.themeColor, "AuditNavy")
    }

    func testReportCalculationPeriodMetadataAndInclusiveRangeBoundaries() {
        let service = ReportCalculationService.shared
        let cal = Calendar.current
        let customStart = cal.date(from: DateComponents(year: 2026, month: 3, day: 1))!
        let customEnd = cal.date(from: DateComponents(year: 2026, month: 3, day: 15))!

        for filter in ["Haftalık", "Aylık", "6 Aylık", "Yıllık"] {
            let meta = service.buildPeriodReportMetadata(
                baseTitle: "Aylık Tahsilat ve Ödeme Analizi",
                filter: filter,
                periodLabel: filter
            )
            XCTAssertFalse(meta.isAll)
            XCTAssertTrue(meta.pdfTitle.contains(filter))
            XCTAssertTrue(meta.pdfTitle.contains(meta.rangeText))
            XCTAssertEqual(meta.emptyPlaceholder, "Kayıt yok (\(meta.rangeText))")
            XCTAssertLessThanOrEqual(meta.startDay, meta.endDay)
        }

        let ozelMeta = service.buildPeriodReportMetadata(
            baseTitle: "Nakit İşlem Detay Raporu",
            filter: "Özel",
            customStart: customStart,
            customEnd: customEnd,
            periodLabel: "Özel"
        )
        XCTAssertFalse(ozelMeta.isAll)
        XCTAssertEqual(ozelMeta.rangeText, "01.03.2026 - 15.03.2026")
        XCTAssertEqual(ozelMeta.pdfTitle, "Nakit İşlem Detay Raporu (Özel: 01.03.2026 - 15.03.2026)")
        XCTAssertEqual(ozelMeta.emptyPlaceholder, "Kayıt yok (01.03.2026 - 15.03.2026)")

        let tumuMeta = service.buildPeriodReportMetadata(
            baseTitle: "Çek Detay Raporu",
            filter: "Tümü",
            periodLabel: "Tümü"
        )
        XCTAssertTrue(tumuMeta.isAll)
        XCTAssertEqual(tumuMeta.pdfTitle, "Çek Detay Raporu")
        XCTAssertEqual(tumuMeta.emptyPlaceholder, "Kayıt bulunamadı")

        // Inclusive boundary checks on startDay...endDay
        XCTAssertFalse(service.isDateInRange("2026-02-28T23:59:59", startDay: ozelMeta.startDay, endDay: ozelMeta.endDay, isAll: false))
        XCTAssertTrue(service.isDateInRange("2026-03-01T00:00:00", startDay: ozelMeta.startDay, endDay: ozelMeta.endDay, isAll: false))
        XCTAssertTrue(service.isDateInRange("2026-03-15T23:59:59", startDay: ozelMeta.startDay, endDay: ozelMeta.endDay, isAll: false))
        XCTAssertFalse(service.isDateInRange("2026-03-16T00:00:00", startDay: ozelMeta.startDay, endDay: ozelMeta.endDay, isAll: false))
        XCTAssertTrue(service.isDateInRange("2020-01-01", startDay: ozelMeta.startDay, endDay: ozelMeta.endDay, isAll: true))
    }

    func testMusteriTakipGorevCodableAndMobileIdPool() throws {
        // Mobile ID pool validation
        for _ in 0..<25 {
            let gid = MusteriTakipGorev.nextMobileId()
            XCTAssertTrue((1_000_000_000...1_999_999_999).contains(gid))
        }

        let created = MusteriTakipGorev(
            klasorId: 42,
            klasorUuid: "klasor-uuid-42",
            cariId: 10,
            baslik: "Müşteri randevusu",
            aciklama: "Kartela teslimi",
            gorevTarihi: "2026-12-28T09:00:00",
            tamamlandi: false
        )
        XCTAssertTrue((1_000_000_000...1_999_999_999).contains(created.id))

        let encodedData = try JSONEncoder().encode(created)
        let encodedObj = try XCTUnwrap(JSONSerialization.jsonObject(with: encodedData) as? [String: Any])
        XCTAssertEqual(encodedObj["klasor_id"] as? Int, 42)
        XCTAssertEqual(encodedObj["klasor_uuid"] as? String, "klasor-uuid-42")
        XCTAssertEqual(encodedObj["gorev_tarihi"] as? String, "2026-12-28T09:00:00")
        XCTAssertEqual(encodedObj["tamamlandi"] as? Bool, false)
        XCTAssertEqual(encodedObj["is_deleted"] as? Bool, false)

        // Decoding Supabase/Desktop payload with string/numeric tolerance
        let serverJson = """
        {
          "id": 15,
          "uuid": "srv-gorev-15",
          "klasor_id": "42",
          "klasor_uuid": "klasor-uuid-42",
          "cari_id": 10,
          "baslik": "Fatura mutabakatı",
          "aciklama": "Yıl sonu",
          "gorev_tarihi": "2026-12-27T00:00:00",
          "tamamlandi": true,
          "is_deleted": false
        }
        """.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(MusteriTakipGorev.self, from: serverJson)
        XCTAssertEqual(decoded.id, 15)
        XCTAssertEqual(decoded.klasorId, 42)
        XCTAssertEqual(decoded.klasorUuid, "klasor-uuid-42")
        XCTAssertEqual(decoded.gorevTarihi, "2026-12-27T00:00:00")
        XCTAssertTrue(decoded.tamamlandi)
        XCTAssertEqual(decoded.isDeleted, false)
    }

    func testNotificationRouterParseRouteAllCategories() {
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "fatura", "targetId": "101"]),
            .faturaDetail(id: "101")
        )
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "vade"]),
            .vadeTakip
        )
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "vade_takip"]),
            .vadeTakip
        )
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "cari", "targetId": 55]),
            .cariDetail(id: "55")
        )
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "siparis", "targetId": "202"]),
            .siparisDetail(id: "202")
        )
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "teklif", "targetId": "303"]),
            .teklifDetail(id: "303")
        )
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "kanban", "targetId": "404"]),
            .kanban(gorevId: "404")
        )
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "finans", "subTab": "cekler"]),
            .finans(tab: "cekler")
        )
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "musteri_takip_gorev", "targetId": "77"]),
            .musteriTakipDetay(klasorId: "77", initialTab: "Gorevler")
        )
        XCTAssertEqual(
            NotificationRouter.parseRoute(userInfo: ["targetType": "stok", "targetId": "88"]),
            .stokDetail(id: "88")
        )
        XCTAssertNil(NotificationRouter.parseRoute(userInfo: [:]))
    }

    func testNotificationManagerCandidatesDeduplicationCapAndPreferences() {
        let manager = NotificationManager.shared
        let defaults = UserDefaults.standard
        let toggledKey = NotificationManager.SettingKey.musteriTakipGorev
        let hadPreviousPref = defaults.object(forKey: toggledKey) != nil
        let previousPref = defaults.bool(forKey: toggledKey)
        defer {
            if hadPreviousPref {
                defaults.set(previousPref, forKey: toggledKey)
            } else {
                defaults.removeObject(forKey: toggledKey)
            }
        }

        // Preference toggle off suppresses category
        defaults.set(false, forKey: toggledKey)
        XCTAssertFalse(manager.isSettingEnabled(toggledKey))

        let cal = Calendar.current
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 12, minute: 0))!
        let klasor = MusteriTakipKlasor(id: 77, cariId: 5, cariUnvan: "Test Müşteri A.Ş.")
        let openDueGorev = MusteriTakipGorev(
            id: 901,
            klasorId: 77,
            cariId: 5,
            baslik: "Geciken takip görevi",
            gorevTarihi: "2026-12-26",
            tamamlandi: false,
            isDeleted: false
        )
        let completedGorev = MusteriTakipGorev(
            id: 902,
            klasorId: 77,
            cariId: 5,
            baslik: "Tamamlanmış görev",
            gorevTarihi: "2026-12-25",
            tamamlandi: true,
            isDeleted: false
        )
        let deletedGorev = MusteriTakipGorev(
            id: 903,
            klasorId: 77,
            cariId: 5,
            baslik: "Silinmiş görev",
            gorevTarihi: "2026-12-25",
            tamamlandi: false,
            isDeleted: true
        )

        let suppressedCandidates = manager.buildLockScreenCandidates(
            now: now,
            ymdToday: "20261227",
            cariler: [],
            faturalar: [],
            kasalar: [],
            bankalar: [],
            siparisler: [],
            teklifler: [],
            kanbanGorevler: [],
            mtKlasorler: [klasor],
            mtGorevler: [openDueGorev, completedGorev, deletedGorev]
        )
        XCTAssertFalse(suppressedCandidates.contains(where: { $0.userInfo["targetType"] == "musteri_takip" }))

        // Enable preference -> only openDueGorev produces candidate with subTab = "Gorevler"
        defaults.set(true, forKey: toggledKey)
        XCTAssertTrue(manager.isSettingEnabled(toggledKey))

        let enabledCandidates = manager.buildLockScreenCandidates(
            now: now,
            ymdToday: "20261227",
            cariler: [],
            faturalar: [],
            kasalar: [],
            bankalar: [],
            siparisler: [Siparis(id: "50", siparisNo: "SIP-50", cariId: "5", cariUnvan: "Test Müşteri A.Ş.", teslimTarihi: "2026-12-28", durum: "BEKLIYOR")],
            teklifler: [Teklif(id: "60", teklifNo: "TEK-60", cariId: "5", cariUnvan: "Test Müşteri A.Ş.", gecerlilikTarihi: "2026-12-29", durum: "GONDERILDI")],
            kanbanGorevler: [KanbanGorev(id: "70", baslik: "Acil Sevkiyat", durum: "Yapılacak", oncelik: "Acil", sonTarih: "2026-12-27")],
            mtKlasorler: [klasor],
            mtGorevler: [openDueGorev, completedGorev, deletedGorev]
        )
        let mtCandidates = enabledCandidates.filter { $0.userInfo["targetType"] == "musteri_takip" }
        XCTAssertEqual(mtCandidates.count, 1)
        XCTAssertEqual(mtCandidates.first?.userInfo["targetId"], "77")
        XCTAssertEqual(mtCandidates.first?.userInfo["subTab"], "Gorevler")
        XCTAssertTrue(enabledCandidates.contains(where: { $0.userInfo["targetType"] == "siparis" && $0.userInfo["targetId"] == "50" }))
        XCTAssertTrue(enabledCandidates.contains(where: { $0.userInfo["targetType"] == "teklif" && $0.userInfo["targetId"] == "60" }))
        XCTAssertTrue(enabledCandidates.contains(where: { $0.userInfo["targetType"] == "kanban" && $0.userInfo["targetId"] == "70" }))

        // Deduplication + 60-item cap check
        var synthetic: [LocalNotificationCandidate] = []
        for idx in 1...80 {
            let fire = now.addingTimeInterval(Double(idx) * 3600.0)
            synthetic.append(LocalNotificationCandidate(
                identifier: "dup_or_cap_\(idx)",
                title: "T\(idx)",
                body: "B\(idx)",
                fireDate: fire,
                isImmediate: false,
                userInfo: ["targetType": "vade"]
            ))
        }
        // Add duplicate identifier
        synthetic.append(synthetic[0])
        let capped = NotificationManager.prioritizeAndCapCandidates(synthetic, now: now, cap: NotificationManager.maxPendingRequestsCap)
        XCTAssertEqual(NotificationManager.maxPendingRequestsCap, 60)
        XCTAssertEqual(capped.count, 60)
        XCTAssertEqual(Set(capped.map { $0.identifier }).count, 60)
    }

    func testGate2Regressions_CariTurkishUppercase_ExplicitNullTamamlanma_AndNotificationPurity() throws {
        // 1. CariKart: Turkish uppercase "MÜŞTERİ" in cari_tipi treated as default when cari_turu = "Tedarikçi"
        let trUpperCariJson = """
        {
          "id": 205,
          "unvan": "Türkçe Büyük Harf Test Cari",
          "cari_tipi": "MÜŞTERİ",
          "cari_turu": "Tedarikçi",
          "bakiye": 0
        }
        """.data(using: .utf8)!
        let trDecoded = try JSONDecoder().decode(CariKart.self, from: trUpperCariJson)
        XCTAssertTrue(trDecoded.isTedarikci)
        XCTAssertFalse(trDecoded.isMusteri)
        XCTAssertEqual(trDecoded.normalizedGroupRank, 1)

        // 2. MusteriTakipGorev: tamamlanmaTarihi == nil encodes explicit "tamamlanma_tarihi": null
        let gorev = MusteriTakipGorev(
            id: 1_000_000_111,
            klasorId: 77,
            klasorUuid: "klasor-uuid-77",
            baslik: "Açık görev",
            gorevTarihi: "2026-12-27T09:00:00",
            tamamlandi: false,
            tamamlanmaTarihi: nil
        )
        let gorevData = try JSONEncoder().encode(gorev)
        let gorevObj = try XCTUnwrap(JSONSerialization.jsonObject(with: gorevData) as? [String: Any])
        XCTAssertTrue(gorevObj["tamamlanma_tarihi"] is NSNull)

        // 3. NotificationManager.buildLockScreenCandidates Gate 2 regressions:
        //    a) Portfolio klasorUuid lookup + missing/deleted folder exclusion
        //    b) Full ISO-8601 timestamp parsed before prefix(10)
        //    c) Does not mutate UserDefaults ("ermay_risk_breached_cariler")
        let manager = NotificationManager.shared
        let defaults = UserDefaults.standard
        let breachedKey = "ermay_risk_breached_cariler"
        let sentinelBreached = ["sentinel-cari-1"]
        let hadBreached = defaults.object(forKey: breachedKey) != nil
        let prevBreached = defaults.stringArray(forKey: breachedKey)
        defaults.set(sentinelBreached, forKey: breachedKey)
        defer {
            if hadBreached, let prev = prevBreached {
                defaults.set(prev, forKey: breachedKey)
            } else {
                defaults.removeObject(forKey: breachedKey)
            }
        }

        let cal = Calendar.current
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 12, minute: 0))!
        let portfolioKlasor = MusteriTakipKlasor(
            id: 888,
            uuid: "portfolio-uuid-888",
            cariId: 0,
            cariUnvan: "Portföy Müşteri A.Ş."
        )
        let deletedKlasor = MusteriTakipKlasor(
            id: 999,
            uuid: "deleted-uuid-999",
            cariId: 9,
            cariUnvan: "Silinmiş Klasör",
            isDeleted: true
        )

        // Build an ISO-8601 string whose prefix(10) is "2026-12-26" while in current calendar TZ it falls on 2026-12-27 00:30
        // (and on UTC+3 it corresponds to "2026-12-26T21:00:00Z")
        let targetInstant = cal.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 0, minute: 30))!
        let isoMinus3 = ISO8601DateFormatter()
        isoMinus3.timeZone = TimeZone(secondsFromGMT: -3 * 3600)
        let crossDayIso = isoMinus3.string(from: targetInstant) // "2026-12-26T21:30:00-03:00"
        XCTAssertTrue(crossDayIso.hasPrefix("2026-12-26"))

        let portfolioGorev = MusteriTakipGorev(
            id: 1_000_000_222,
            klasorId: nil,
            klasorUuid: "portfolio-uuid-888",
            baslik: "Portföy araması",
            gorevTarihi: crossDayIso,
            tamamlandi: false,
            isDeleted: false
        )
        let orphanGorev = MusteriTakipGorev(
            id: 1_000_000_333,
            klasorId: 999,
            klasorUuid: "deleted-uuid-999",
            baslik: "Silinmiş klasör görevi",
            gorevTarihi: "2026-12-25T09:00:00",
            tamamlandi: false,
            isDeleted: false
        )
        let riskCari = CariKart(
            id: "501",
            unvan: "Risk Aşan Cari",
            bakiye: 25000,
            bakiyeTuru: "B",
            riskLimiti: 10000
        )

        let candidates = manager.buildLockScreenCandidates(
            now: now,
            ymdToday: "20261227",
            cariler: [riskCari],
            faturalar: [],
            kasalar: [],
            bankalar: [],
            siparisler: [],
            teklifler: [],
            kanbanGorevler: [],
            mtKlasorler: [portfolioKlasor, deletedKlasor],
            mtGorevler: [portfolioGorev, orphanGorev]
        )

        // Orphan/deleted folder task must be excluded
        let mtCandidates = candidates.filter { $0.userInfo["targetType"] == "musteri_takip" }
        XCTAssertEqual(mtCandidates.count, 1)
        let resolvedMt = try XCTUnwrap(mtCandidates.first)
        XCTAssertEqual(resolvedMt.userInfo["targetId"], "888")
        XCTAssertEqual(resolvedMt.userInfo["subTab"], "Gorevler")
        XCTAssertTrue(resolvedMt.body.contains("Portföy Müşteri A.Ş."))
        // Since full ISO parsed to 2026-12-27 (today, NOT overdue 2026-12-26), identifier is today rather than late
        XCTAssertTrue(resolvedMt.identifier.contains("mt_gorev_today_"))

        // Also check UTC+3 timestamp parsing directly ("2026-12-26T21:00:00Z" -> 2026-12-27 00:00 UTC+3)
        let utcZDate = AppFormatters.parseDate("2026-12-26T21:00:00Z")
        XCTAssertNotNil(utcZDate)
        var trCal = Calendar(identifier: .gregorian)
        trCal.timeZone = TimeZone(identifier: "Europe/Istanbul") ?? TimeZone(secondsFromGMT: 3 * 3600)!
        XCTAssertEqual(trCal.component(.day, from: utcZDate!), 27)

        // Purity: UserDefaults breachedCarilerDefaultsKey was not mutated by buildLockScreenCandidates
        XCTAssertEqual(defaults.stringArray(forKey: breachedKey), sentinelBreached)
    }
}
