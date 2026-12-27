import Foundation

public struct CariKart: Identifiable, Codable, Hashable {
    public var id: String
    public var cariKodu: String?
    public var unvan: String
    public var cariTuru: String? // "MUSTERI", "TEDARIKCI", "DIGER"
    public var yetkili: String?
    public var grup: String?
    public var vergiDairesi: String?
    public var vergiNo: String?
    public var tcKimlikNo: String?
    public var telefon: String?
    public var gsm: String?
    public var email: String?
    public var webSitesi: String?
    public var adres: String?
    public var sehir: String?
    public var ilce: String?
    public var bakiye: Double
    public var bakiyeTuru: String? // "B" (Borçlu) veya "A" (Alacaklı)
    public var riskLimiti: Double?
    public var vadeGunu: Int?
    public var islemTarihi: String?
    public var olusturmaTarihi: String?
    public var aktif: Bool?
    public var syncGuid: String?
    public var tenantId: String?
    public var sevkAdresi: String?
    public var odemePlani: String?
    public var ticaretSicilNo: String?
    public var iban: String?
    public var aciklama: String?
    public var isDeleted: Bool = false
    public var deletedAt: String? = nil
    public var devirBorc: Double?
    public var devirAlacak: Double?
    public var kayitTarihi: String?
    
    /// Signed balance helper: positive = Borçlu ('B'), negative = Alacaklı ('A').
    /// Handles legacy rows where bakiye > 0 and bakiyeTuru == "A".
    public var signedBakiye: Double {
        if bakiye < 0 { return bakiye }
        if bakiye > 0 && bakiyeTuru == "A" { return -bakiye }
        return bakiye
    }
    
    public var isBorclu: Bool {
        signedBakiye > 0.001
    }
    
    public var isAlacakli: Bool {
        signedBakiye < -0.001
    }
    
    public var grupAdi: String? {
        get { grup }
        set { grup = newValue }
    }
    
    public var cariTipi: String {
        cariTuru ?? grup ?? "Müşteri"
    }

    private static func isDefaultMusteriGroup(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let trLower = trimmed.lowercased(with: Locale(identifier: "tr_TR"))
        let enLower = trimmed.lowercased()
        return trLower == "müşteri" || enLower == "musteri" || enLower == "müşteri"
    }

    private var normalizedGroupSearchText: String {
        let raw = "\(grup ?? "") \(cariTuru ?? "")"
        return "\(raw.lowercased(with: Locale(identifier: "tr_TR"))) \(raw.lowercased())"
    }

    public var isTedarikci: Bool {
        let combined = normalizedGroupSearchText
        return combined.contains("tedarik") ||
               combined.contains("satıcı") ||
               combined.contains("satici")
    }

    public var isMusteri: Bool {
        let combined = normalizedGroupSearchText
        return combined.contains("müşteri") ||
               combined.contains("musteri") ||
               combined.contains("alıcı") ||
               combined.contains("alici")
    }

    public var normalizedGroupRank: Int {
        if isMusteri && !isTedarikci { return 0 }
        if isTedarikci && !isMusteri { return 1 }
        return 2
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case cariKodu = "cari_kodu"
        case kod
        case unvan
        case cariTipi = "cari_tipi"
        case tur
        case cariTuru = "cari_turu"
        case yetkiliKisi = "yetkili_kisi"
        case yetkili
        case grup
        case vergiDairesi = "vergi_dairesi"
        case vergiNo = "vergi_no"
        case tcKimlikNo = "tc_kimlik_no"
        case telefon
        case telefon2
        case gsm
        case email
        case eposta
        case webSitesi = "web_sitesi"
        case adres
        case sevkAdresi = "sevk_adresi"
        case sehir
        case il
        case ilce
        case bakiye
        case bakiyeTuru = "bakiye_turu"
        case krediLimiti = "kredi_limiti"
        case riskLimiti = "risk_limiti"
        case vadeGun = "vade_gun"
        case vadeGunu = "vade_gunu"
        case odemePlani = "odeme_plani"
        case ticaretSicilNo = "ticaret_sicil_no"
        case iban
        case aciklama
        case notlar
        case isActive = "is_active"
        case aktif
        case isDeleted = "is_deleted"
        case deletedAt = "deleted_at"
        case syncGuid = "sync_guid"
        case uuid
        case tenantId = "tenant_id"
        case devirBorc = "devir_borc"
        case devirAlacak = "devir_alacak"
        case kayitTarihi = "kayit_tarihi"
        case olusturmaTarihi = "olusturma_tarihi"
    }
    
    public init(
        id: String = UUID().uuidString,
        cariKodu: String? = nil,
        unvan: String,
        cariTuru: String? = "Müşteri",
        yetkili: String? = nil,
        grup: String? = nil,
        vergiDairesi: String? = nil,
        vergiNo: String? = nil,
        tcKimlikNo: String? = nil,
        telefon: String? = nil,
        gsm: String? = nil,
        email: String? = nil,
        webSitesi: String? = nil,
        adres: String? = nil,
        sevkAdresi: String? = nil,
        sehir: String? = nil,
        ilce: String? = nil,
        bakiye: Double = 0.0,
        bakiyeTuru: String? = nil,
        riskLimiti: Double? = nil,
        vadeGunu: Int? = 30,
        odemePlani: String? = nil,
        ticaretSicilNo: String? = nil,
        iban: String? = nil,
        aciklama: String? = nil,
        islemTarihi: String? = nil,
        olusturmaTarihi: String? = nil,
        aktif: Bool? = true,
        syncGuid: String? = UUID().uuidString,
        tenantId: String? = nil,
        isDeleted: Bool = false,
        deletedAt: String? = nil,
        devirBorc: Double? = nil,
        devirAlacak: Double? = nil,
        kayitTarihi: String? = nil
    ) {
        self.id = id
        self.cariKodu = cariKodu
        self.unvan = unvan
        let initCandidates = [cariTuru, grup].compactMap { val -> String? in
            let trimmed = val?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        let resolvedInitGroup = initCandidates.first(where: {
            !Self.isDefaultMusteriGroup($0)
        }) ?? initCandidates.first ?? "Müşteri"
        self.cariTuru = resolvedInitGroup
        self.yetkili = yetkili
        self.grup = resolvedInitGroup
        self.vergiDairesi = vergiDairesi
        self.vergiNo = vergiNo
        self.tcKimlikNo = tcKimlikNo
        self.telefon = telefon
        self.gsm = gsm
        self.email = email
        self.webSitesi = webSitesi
        self.adres = adres
        self.sevkAdresi = sevkAdresi
        self.sehir = sehir
        self.ilce = ilce
        self.bakiye = bakiye
        self.bakiyeTuru = bakiyeTuru ?? (bakiye < 0 ? "A" : "B")
        self.riskLimiti = riskLimiti
        self.vadeGunu = vadeGunu
        self.odemePlani = odemePlani
        self.ticaretSicilNo = ticaretSicilNo
        self.iban = iban
        self.aciklama = aciklama
        self.islemTarihi = islemTarihi
        self.olusturmaTarihi = olusturmaTarihi
        self.aktif = aktif
        self.syncGuid = syncGuid
        self.tenantId = tenantId
        self.isDeleted = isDeleted
        self.deletedAt = deletedAt
        self.devirBorc = devirBorc
        self.devirAlacak = devirAlacak
        self.kayitTarihi = kayitTarihi ?? olusturmaTarihi
    }
    
    // Robust decoding for Supabase Int/String PK and alias tolerance
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        
        // id decoding (Int or String)
        if let intId = try? c.decode(Int.self, forKey: .id) {
            self.id = String(intId)
        } else if let strId = try? c.decode(String.self, forKey: .id) {
            self.id = strId
        } else {
            self.id = UUID().uuidString
        }
        
        // unvan
        self.unvan = (try? c.decode(String.self, forKey: .unvan)) ?? ""
        
        // cari_kodu or kod
        self.cariKodu = (try? c.decode(String.self, forKey: .cariKodu)) ?? (try? c.decode(String.self, forKey: .kod))
        
        let turValue = (try? c.decodeIfPresent(String.self, forKey: .tur))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cariTipiValue = (try? c.decodeIfPresent(String.self, forKey: .cariTipi))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cariTuruValue = (try? c.decodeIfPresent(String.self, forKey: .cariTuru))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let grupValue = (try? c.decodeIfPresent(String.self, forKey: .grup))?.trimmingCharacters(in: .whitespacesAndNewlines)
        let groupCandidates = [turValue, cariTipiValue, cariTuruValue, grupValue].compactMap { val -> String? in
            guard let v = val, !v.isEmpty else { return nil }
            return v
        }
        let resolvedGroup = groupCandidates.first(where: {
            !Self.isDefaultMusteriGroup($0)
        }) ?? groupCandidates.first ?? "Müşteri"
        self.cariTuru = resolvedGroup
        self.yetkili = (try? c.decode(String.self, forKey: .yetkiliKisi)) ?? (try? c.decode(String.self, forKey: .yetkili))
        self.grup = resolvedGroup
        self.vergiDairesi = try? c.decode(String.self, forKey: .vergiDairesi)
        self.vergiNo = try? c.decode(String.self, forKey: .vergiNo)
        self.tcKimlikNo = try? c.decode(String.self, forKey: .tcKimlikNo)
        self.telefon = try? c.decode(String.self, forKey: .telefon)
        self.gsm = (try? c.decode(String.self, forKey: .gsm)) ?? (try? c.decode(String.self, forKey: .telefon2))
        self.email = (try? c.decode(String.self, forKey: .email)) ?? (try? c.decode(String.self, forKey: .eposta))
        self.webSitesi = try? c.decode(String.self, forKey: .webSitesi)
        self.adres = try? c.decode(String.self, forKey: .adres)
        self.sevkAdresi = try? c.decode(String.self, forKey: .sevkAdresi)
        self.sehir = (try? c.decode(String.self, forKey: .sehir)) ?? (try? c.decode(String.self, forKey: .il))
        self.ilce = try? c.decode(String.self, forKey: .ilce)
        
        // bakiye
        if let dVal = try? c.decode(Double.self, forKey: .bakiye) {
            self.bakiye = dVal
        } else if let iVal = try? c.decode(Int.self, forKey: .bakiye) {
            self.bakiye = Double(iVal)
        } else if let sVal = try? c.decode(String.self, forKey: .bakiye), let p = Double(sVal) {
            self.bakiye = p
        } else {
            self.bakiye = 0.0
        }
        
        if let decodedTuru = try? c.decode(String.self, forKey: .bakiyeTuru), !decodedTuru.isEmpty {
            if self.bakiye < 0 {
                self.bakiyeTuru = "A"
            } else {
                self.bakiyeTuru = decodedTuru
            }
        } else {
            self.bakiyeTuru = self.bakiye >= 0 ? "B" : "A"
        }
        
        if let rVal = try? c.decode(Double.self, forKey: .krediLimiti) {
            self.riskLimiti = rVal
        } else if let rVal2 = try? c.decode(Double.self, forKey: .riskLimiti) {
            self.riskLimiti = rVal2
        } else {
            self.riskLimiti = nil
        }
        
        self.vadeGunu = (try? c.decode(Int.self, forKey: .vadeGun)) ?? (try? c.decode(Int.self, forKey: .vadeGunu))
        self.odemePlani = try? c.decode(String.self, forKey: .odemePlani)
        self.ticaretSicilNo = try? c.decode(String.self, forKey: .ticaretSicilNo)
        self.iban = try? c.decode(String.self, forKey: .iban)
        self.aciklama = (try? c.decode(String.self, forKey: .aciklama)) ?? (try? c.decode(String.self, forKey: .notlar))
        self.islemTarihi = nil
        let decodedOlusturma = try? c.decodeIfPresent(String.self, forKey: .olusturmaTarihi)
        let decodedKayit = try? c.decodeIfPresent(String.self, forKey: .kayitTarihi)
        self.olusturmaTarihi = decodedOlusturma
        self.kayitTarihi = decodedKayit ?? decodedOlusturma
        if let dDevirB = try? c.decodeIfPresent(Double.self, forKey: .devirBorc) {
            self.devirBorc = dDevirB
        } else if let iDevirB = try? c.decodeIfPresent(Int.self, forKey: .devirBorc) {
            self.devirBorc = Double(iDevirB)
        } else if let sDevirB = try? c.decodeIfPresent(String.self, forKey: .devirBorc), let p = Double(sDevirB) {
            self.devirBorc = p
        } else {
            self.devirBorc = nil
        }
        if let dDevirA = try? c.decodeIfPresent(Double.self, forKey: .devirAlacak) {
            self.devirAlacak = dDevirA
        } else if let iDevirA = try? c.decodeIfPresent(Int.self, forKey: .devirAlacak) {
            self.devirAlacak = Double(iDevirA)
        } else if let sDevirA = try? c.decodeIfPresent(String.self, forKey: .devirAlacak), let p = Double(sDevirA) {
            self.devirAlacak = p
        } else {
            self.devirAlacak = nil
        }
        self.aktif = (try? c.decode(Bool.self, forKey: .isActive)) ?? (try? c.decode(Bool.self, forKey: .aktif)) ?? true
        self.syncGuid = (try? c.decode(String.self, forKey: .uuid)) ?? (try? c.decode(String.self, forKey: .syncGuid))
        self.tenantId = try? c.decode(String.self, forKey: .tenantId)
        self.isDeleted = (try? c.decode(Bool.self, forKey: .isDeleted)) ?? false
        self.deletedAt = try? c.decode(String.self, forKey: .deletedAt)
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let intId = Int(id), intId > 0 {
            try container.encode(intId, forKey: .id)
        }
        let finalUuid = syncGuid ?? (Int(id) == nil ? id : UUID().uuidString)
        try container.encode(finalUuid, forKey: .uuid)
        try container.encode(tenantId ?? SupabaseService.shared.tenantId, forKey: .tenantId)
        try container.encodeIfPresent(cariKodu, forKey: .cariKodu)
        try container.encodeIfPresent(cariKodu, forKey: .kod)
        try container.encode(unvan, forKey: .unvan)
        let encodeCandidates = [cariTuru, grup].compactMap { val -> String? in
            let trimmed = val?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }
        let canonicalGroup = encodeCandidates.first(where: {
            !Self.isDefaultMusteriGroup($0)
        }) ?? encodeCandidates.first ?? "Müşteri"
        try container.encode(canonicalGroup, forKey: .cariTipi)
        try container.encode(canonicalGroup, forKey: .tur)
        try container.encode(canonicalGroup, forKey: .cariTuru)
        try container.encode(canonicalGroup, forKey: .grup)
        try container.encodeIfPresent(yetkili, forKey: .yetkiliKisi)
        try container.encodeIfPresent(vergiDairesi, forKey: .vergiDairesi)
        try container.encodeIfPresent(vergiNo, forKey: .vergiNo)
        try container.encodeIfPresent(tcKimlikNo, forKey: .tcKimlikNo)
        try container.encodeIfPresent(telefon, forKey: .telefon)
        try container.encodeIfPresent(gsm ?? telefon, forKey: .telefon2)
        try container.encodeIfPresent(gsm ?? telefon, forKey: .gsm)
        try container.encodeIfPresent(email, forKey: .email)
        try container.encodeIfPresent(email, forKey: .eposta)
        try container.encodeIfPresent(webSitesi, forKey: .webSitesi)
        try container.encodeIfPresent(adres, forKey: .adres)
        try container.encodeIfPresent(sevkAdresi, forKey: .sevkAdresi)
        try container.encodeIfPresent(sehir, forKey: .sehir)
        try container.encodeIfPresent(sehir, forKey: .il)
        try container.encodeIfPresent(ilce, forKey: .ilce)
        try container.encode(bakiye, forKey: .bakiye)
        try container.encode(bakiyeTuru ?? (bakiye >= 0 ? "B" : "A"), forKey: .bakiyeTuru)
        if let r = riskLimiti {
            try container.encode(r, forKey: .krediLimiti)
            try container.encode(r, forKey: .riskLimiti)
        }
        if let v = vadeGunu {
            try container.encode(v, forKey: .vadeGun)
            try container.encode(v, forKey: .vadeGunu)
        }
        try container.encodeIfPresent(odemePlani, forKey: .odemePlani)
        try container.encodeIfPresent(ticaretSicilNo, forKey: .ticaretSicilNo)
        try container.encodeIfPresent(iban, forKey: .iban)
        try container.encodeIfPresent(aciklama, forKey: .notlar)
        try container.encode(aktif ?? true, forKey: .isActive)
        try container.encode(aktif ?? true, forKey: .aktif)
        try container.encode(isDeleted, forKey: .isDeleted)
        try container.encodeIfPresent(deletedAt, forKey: .deletedAt)
        try container.encodeIfPresent(devirBorc, forKey: .devirBorc)
        try container.encodeIfPresent(devirAlacak, forKey: .devirAlacak)
        try container.encodeIfPresent(kayitTarihi, forKey: .kayitTarihi)
    }
}

public struct CariBakiyeUpdate: Codable {
    public var bakiye: Double
    public var bakiye_turu: String
    
    public init(bakiye: Double, bakiyeTuru: String) {
        self.bakiye = bakiye
        self.bakiye_turu = bakiyeTuru
    }
}

public struct CariHareket: Identifiable, Codable, Hashable {
    public var id: String
    public var cariId: String?
    public var cariUnvan: String?
    public var tarih: String?
    public var belgeNo: String?
    public var islemTuru: String? // "Fatura", "Tahsilat", "Tediye", "Devir"
    public var aciklama: String?
    public var borc: Double
    public var alacak: Double
    public var bakiye: Double
    public var faturaId: String?
    public var vadeTarihi: String?
    public var syncGuid: String?
    public var cariUuid: String?
    public var faturaUuid: String?
    public var refId: String?
    public var isDeleted: Bool = false

    public var evrakNo: String? { belgeNo }
    
    enum CodingKeys: String, CodingKey {
        case id
        case cariId = "cari_id"
        case cariUuid = "cari_uuid"
        case tarih
        case belgeNo = "belge_no"
        case evrakNo = "evrak_no"
        case islemTuru = "islem_turu"
        case aciklama
        case borc
        case alacak
        case bakiye
        case vadeTarihi = "vade_tarihi"
        case vade
        case faturaId = "fatura_id"
        case faturaUuid = "fatura_uuid"
        case refId = "ref_id"
        case cariUnvan = "cari_unvan"
        case tenantId = "tenant_id"
        case syncGuid = "sync_guid"
        case uuid
        case isDeleted = "is_deleted"
    }
    
    public init(
        id: String = UUID().uuidString,
        cariId: String? = nil,
        tarih: String? = nil,
        belgeNo: String? = nil,
        islemTuru: String? = nil,
        aciklama: String? = nil,
        borc: Double = 0.0,
        alacak: Double = 0.0,
        bakiye: Double = 0.0,
        syncGuid: String? = UUID().uuidString,
        cariUuid: String? = nil,
        faturaUuid: String? = nil,
        refId: String? = nil,
        faturaId: String? = nil,
        vadeTarihi: String? = nil,
        isDeleted: Bool = false
    ) {
        self.id = id
        self.cariId = cariId
        self.tarih = tarih
        self.belgeNo = belgeNo
        self.islemTuru = islemTuru
        self.aciklama = aciklama
        self.borc = borc
        self.alacak = alacak
        self.bakiye = bakiye
        self.syncGuid = syncGuid
        self.cariUuid = cariUuid
        self.faturaUuid = faturaUuid
        self.refId = refId
        self.faturaId = faturaId
        self.vadeTarihi = vadeTarihi
        self.isDeleted = isDeleted
    }
    
    // Robust decoding for Supabase
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        
        if let intId = try? c.decode(Int.self, forKey: .id) {
            self.id = String(intId)
        } else if let strId = try? c.decode(String.self, forKey: .id) {
            self.id = strId
        } else {
            self.id = UUID().uuidString
        }
        
        if let intCariId = try? c.decode(Int.self, forKey: .cariId) {
            self.cariId = String(intCariId)
        } else if let strCariId = try? c.decode(String.self, forKey: .cariId) {
            self.cariId = strCariId
        } else {
            self.cariId = nil
        }
        
        self.tarih = try? c.decode(String.self, forKey: .tarih)
        self.cariUnvan = try? c.decode(String.self, forKey: .cariUnvan)
        self.belgeNo = (try? c.decode(String.self, forKey: .belgeNo)) ?? (try? c.decode(String.self, forKey: .evrakNo))
        self.islemTuru = try? c.decode(String.self, forKey: .islemTuru)
        self.aciklama = try? c.decode(String.self, forKey: .aciklama)
        
        if let dBorc = try? c.decode(Double.self, forKey: .borc) {
            self.borc = dBorc
        } else if let iBorc = try? c.decode(Int.self, forKey: .borc) {
            self.borc = Double(iBorc)
        } else {
            self.borc = 0.0
        }
        
        if let dAlacak = try? c.decode(Double.self, forKey: .alacak) {
            self.alacak = dAlacak
        } else if let iAlacak = try? c.decode(Int.self, forKey: .alacak) {
            self.alacak = Double(iAlacak)
        } else {
            self.alacak = 0.0
        }
        
        if let dBak = try? c.decode(Double.self, forKey: .bakiye) {
            self.bakiye = dBak
        } else if let iBak = try? c.decode(Int.self, forKey: .bakiye) {
            self.bakiye = Double(iBak)
        } else {
            self.bakiye = 0.0
        }
        
        if let intFatId = try? c.decode(Int.self, forKey: .faturaId) {
            self.faturaId = String(intFatId)
        } else {
            self.faturaId = try? c.decode(String.self, forKey: .faturaId)
        }
        self.vadeTarihi = (try? c.decodeIfPresent(String.self, forKey: .vadeTarihi)) ?? (try? c.decodeIfPresent(String.self, forKey: .vade))
        self.cariUuid = try? c.decodeIfPresent(String.self, forKey: .cariUuid)
        self.faturaUuid = try? c.decodeIfPresent(String.self, forKey: .faturaUuid)
        self.refId = try? c.decodeIfPresent(String.self, forKey: .refId)
        self.isDeleted = (try? c.decodeIfPresent(Bool.self, forKey: .isDeleted)) ?? false
        self.syncGuid = (try? c.decode(String.self, forKey: .syncGuid)) ?? (try? c.decode(String.self, forKey: .uuid))
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let intId = Int(id) {
            try container.encode(intId, forKey: .id)
        }
        let finalUuid = syncGuid ?? (Int(id) == nil ? id : UUID().uuidString)
        try container.encode(finalUuid, forKey: .uuid)
        try container.encode(SupabaseService.shared.tenantId, forKey: .tenantId)
        try container.encodeIfPresent(cariUnvan, forKey: .cariUnvan)
        
        if let cid = cariId, let intCid = Int(cid) {
            try container.encode(intCid, forKey: .cariId)
        }
        try container.encodeIfPresent(cariUuid, forKey: .cariUuid)
        try container.encodeIfPresent(faturaUuid, forKey: .faturaUuid)
        try container.encodeIfPresent(refId, forKey: .refId)
        try container.encodeIfPresent(vadeTarihi, forKey: .vadeTarihi)
        try container.encodeIfPresent(tarih, forKey: .tarih)
        try container.encodeIfPresent(belgeNo, forKey: .belgeNo)
        try container.encodeIfPresent(belgeNo, forKey: .evrakNo)
        try container.encodeIfPresent(islemTuru, forKey: .islemTuru)
        try container.encodeIfPresent(aciklama, forKey: .aciklama)
        try container.encode(borc, forKey: .borc)
        try container.encode(alacak, forKey: .alacak)
        try container.encode(bakiye, forKey: .bakiye)
    }
}
