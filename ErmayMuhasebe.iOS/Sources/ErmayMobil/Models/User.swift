import Foundation

public struct User: Identifiable, Codable {
    public var id: String
    public var email: String?
    public var username: String
    public var fullName: String?
    public var role: String // "Admin", "Muhasebe", "Satis", "Kullanici"
    public var tenantId: String
    public var token: String?
    
    public init(
        id: String = UUID().uuidString,
        email: String? = nil,
        username: String,
        fullName: String? = nil,
        role: String = "Admin",
        tenantId: String = "tenant_ermay_master",
        token: String? = nil
    ) {
        self.id = id
        self.email = email
        self.username = username
        self.fullName = fullName
        self.role = role
        self.tenantId = tenantId
        self.token = token
    }
}

public struct FirmaProfili: Codable {
    public var id: Int? = 1
    public var firmaAdi: String
    public var unvan: String
    public var vergiDairesi: String?
    public var vergiNo: String?
    public var telefon: String?
    public var email: String?
    public var web: String?
    public var adres: String?
    public var sehir: String?
    public var logoData: String? // Base64
    public var cloudPdfApiUrl: String?
    public var cloudPdfApiKey: String?

    // Per-module logo visibility flags (Desktop settings_json parity)
    public var logoFatura: Bool = true
    public var logoTeklif: Bool = true
    public var logoSiparis: Bool = true
    public var logoEkstre: Bool = true
    public var logoRaporlar: Bool = true
    public var logoTahsilat: Bool = true
    public var logoOdeme: Bool = true
    public var logoAcilisBakiye: Bool = true

    // Page size & orientation settings (Desktop settings_json parity)
    public var faturaSize: String = "A4"
    public var faturaOrientation: String = "Dikey"
    public var siparisSize: String = "A5"
    public var siparisOrientation: String = "Dikey"
    public var teklifSize: String = "A4"
    public var teklifOrientation: String = "Dikey"
    public var ekstreSize: String = "A4"
    public var ekstreOrientation: String = "Dikey"
    public var raporSize: String = "A4"
    public var raporOrientation: String = "Dikey"
    public var tahsilatSize: String = "A5"
    public var tahsilatOrientation: String = "Dikey"
    public var odemeSize: String = "A5"
    public var odemeOrientation: String = "Dikey"
    public var acilisBakiyeSize: String = "A5"
    public var acilisBakiyeOrientation: String = "Dikey"
    public var themeColor: String? = nil
    
    enum CodingKeys: String, CodingKey {
        case id
        case firmaAdi = "firma_adi"
        case unvan
        case vergiDairesi = "vergi_dairesi"
        case vergiNo = "vergi_no"
        case telefon
        case email
        case eposta
        case web
        case adres
        case sehir
        case logoData = "logo_base64"
        case logoBase64Upper = "LogoBase64"
        case cloudPdfApiUrl = "cloud_pdf_api_url"
        case cloudPdfApiKey = "cloud_pdf_api_key"
        case settingsJson = "settings_json"
    }
    
    public init(
        id: Int? = 1,
        firmaAdi: String,
        unvan: String,
        vergiDairesi: String? = nil,
        vergiNo: String? = nil,
        telefon: String? = nil,
        email: String? = nil,
        web: String? = nil,
        adres: String? = nil,
        sehir: String? = nil,
        logoData: String? = nil,
        cloudPdfApiUrl: String? = nil,
        cloudPdfApiKey: String? = nil,
        logoFatura: Bool = true,
        logoTeklif: Bool = true,
        logoSiparis: Bool = true,
        logoEkstre: Bool = true,
        logoRaporlar: Bool = true,
        logoTahsilat: Bool = true,
        logoOdeme: Bool = true,
        logoAcilisBakiye: Bool = true,
        faturaSize: String = "A4",
        faturaOrientation: String = "Dikey",
        siparisSize: String = "A5",
        siparisOrientation: String = "Dikey",
        teklifSize: String = "A4",
        teklifOrientation: String = "Dikey",
        ekstreSize: String = "A4",
        ekstreOrientation: String = "Dikey",
        raporSize: String = "A4",
        raporOrientation: String = "Dikey",
        tahsilatSize: String = "A5",
        tahsilatOrientation: String = "Dikey",
        odemeSize: String = "A5",
        odemeOrientation: String = "Dikey",
        acilisBakiyeSize: String = "A5",
        acilisBakiyeOrientation: String = "Dikey",
        themeColor: String? = nil
    ) {
        self.id = id
        self.firmaAdi = firmaAdi
        self.unvan = unvan
        self.vergiDairesi = vergiDairesi
        self.vergiNo = vergiNo
        self.telefon = telefon
        self.email = email
        self.web = web
        self.adres = adres
        self.sehir = sehir
        self.logoData = logoData
        self.cloudPdfApiUrl = cloudPdfApiUrl
        self.cloudPdfApiKey = cloudPdfApiKey
        self.logoFatura = logoFatura
        self.logoTeklif = logoTeklif
        self.logoSiparis = logoSiparis
        self.logoEkstre = logoEkstre
        self.logoRaporlar = logoRaporlar
        self.logoTahsilat = logoTahsilat
        self.logoOdeme = logoOdeme
        self.logoAcilisBakiye = logoAcilisBakiye
        self.faturaSize = faturaSize
        self.faturaOrientation = faturaOrientation
        self.siparisSize = siparisSize
        self.siparisOrientation = siparisOrientation
        self.teklifSize = teklifSize
        self.teklifOrientation = teklifOrientation
        self.ekstreSize = ekstreSize
        self.ekstreOrientation = ekstreOrientation
        self.raporSize = raporSize
        self.raporOrientation = raporOrientation
        self.tahsilatSize = tahsilatSize
        self.tahsilatOrientation = tahsilatOrientation
        self.odemeSize = odemeSize
        self.odemeOrientation = odemeOrientation
        self.acilisBakiyeSize = acilisBakiyeSize
        self.acilisBakiyeOrientation = acilisBakiyeOrientation
        self.themeColor = themeColor
    }
    
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(Int.self, forKey: .id)) ?? 1
        self.firmaAdi = (try? c.decode(String.self, forKey: .firmaAdi)) ?? ""
        self.unvan = (try? c.decode(String.self, forKey: .unvan)) ?? self.firmaAdi
        self.vergiDairesi = try? c.decode(String.self, forKey: .vergiDairesi)
        self.vergiNo = try? c.decode(String.self, forKey: .vergiNo)
        self.telefon = try? c.decode(String.self, forKey: .telefon)
        self.email = (try? c.decode(String.self, forKey: .eposta)) ?? (try? c.decode(String.self, forKey: .email))
        self.web = try? c.decode(String.self, forKey: .web)
        self.adres = try? c.decode(String.self, forKey: .adres)
        self.sehir = try? c.decode(String.self, forKey: .sehir)

        let topLogo = Self.nonEmptyString((try? c.decode(String.self, forKey: .logoData)) ?? (try? c.decode(String.self, forKey: .logoBase64Upper)))
        let topUrl = Self.nonEmptyString(try? c.decode(String.self, forKey: .cloudPdfApiUrl))
        let topKey = Self.nonEmptyString(try? c.decode(String.self, forKey: .cloudPdfApiKey))

        let settingsDict = Self.decodeSettingsDictionary(from: c)

        self.logoData = topLogo ?? Self.extractSettingsLogo(from: settingsDict)
        self.cloudPdfApiUrl = topUrl ?? Self.extractSettingsString(
            from: settingsDict,
            keys: ["CloudPdfApiUrl", "cloud_pdf_api_url", "cloudPdfApiUrl"]
        )
        self.cloudPdfApiKey = topKey ?? Self.extractSettingsString(
            from: settingsDict,
            keys: ["CloudPdfApiKey", "cloud_pdf_api_key", "cloudPdfApiKey"]
        )

        self.logoFatura = Self.extractSettingsBool(from: settingsDict, keys: ["LogoFatura", "logo_fatura", "logoFatura"], defaultValue: true)
        self.logoTeklif = Self.extractSettingsBool(from: settingsDict, keys: ["LogoTeklif", "logo_teklif", "logoTeklif"], defaultValue: true)
        self.logoSiparis = Self.extractSettingsBool(from: settingsDict, keys: ["LogoSiparis", "logo_siparis", "logoSiparis"], defaultValue: true)
        self.logoEkstre = Self.extractSettingsBool(from: settingsDict, keys: ["LogoEkstre", "logo_ekstre", "logoEkstre"], defaultValue: true)
        self.logoRaporlar = Self.extractSettingsBool(from: settingsDict, keys: ["LogoRaporlar", "logo_raporlar", "logoRaporlar"], defaultValue: true)
        self.logoTahsilat = Self.extractSettingsBool(from: settingsDict, keys: ["LogoTahsilat", "logo_tahsilat", "logoTahsilat"], defaultValue: true)
        self.logoOdeme = Self.extractSettingsBool(from: settingsDict, keys: ["LogoOdeme", "logo_odeme", "logoOdeme"], defaultValue: true)
        self.logoAcilisBakiye = Self.extractSettingsBool(from: settingsDict, keys: ["LogoAcilisBakiye", "logo_acilis_bakiye", "logoAcilisBakiye"], defaultValue: true)

        self.faturaSize = Self.extractSettingsString(from: settingsDict, keys: ["FaturaSize", "fatura_size", "faturaSize"]) ?? "A4"
        self.faturaOrientation = Self.extractSettingsString(from: settingsDict, keys: ["FaturaOrientation", "fatura_orientation", "faturaOrientation"]) ?? "Dikey"
        self.siparisSize = Self.extractSettingsString(from: settingsDict, keys: ["SiparisSize", "siparis_size", "siparisSize"]) ?? "A5"
        self.siparisOrientation = Self.extractSettingsString(from: settingsDict, keys: ["SiparisOrientation", "siparis_orientation", "siparisOrientation"]) ?? "Dikey"
        self.teklifSize = Self.extractSettingsString(from: settingsDict, keys: ["TeklifSize", "teklif_size", "teklifSize"]) ?? "A4"
        self.teklifOrientation = Self.extractSettingsString(from: settingsDict, keys: ["TeklifOrientation", "teklif_orientation", "teklifOrientation"]) ?? "Dikey"
        self.ekstreSize = Self.extractSettingsString(from: settingsDict, keys: ["EkstreSize", "ekstre_size", "ekstreSize"]) ?? "A4"
        self.ekstreOrientation = Self.extractSettingsString(from: settingsDict, keys: ["EkstreOrientation", "ekstre_orientation", "ekstreOrientation"]) ?? "Dikey"
        self.raporSize = Self.extractSettingsString(from: settingsDict, keys: ["RaporSize", "rapor_size", "raporSize"]) ?? "A4"
        self.raporOrientation = Self.extractSettingsString(from: settingsDict, keys: ["RaporOrientation", "rapor_orientation", "raporOrientation"]) ?? "Dikey"
        self.tahsilatSize = Self.extractSettingsString(from: settingsDict, keys: ["TahsilatSize", "tahsilat_size", "tahsilatSize"]) ?? "A5"
        self.tahsilatOrientation = Self.extractSettingsString(from: settingsDict, keys: ["TahsilatOrientation", "tahsilat_orientation", "tahsilatOrientation"]) ?? "Dikey"
        self.odemeSize = Self.extractSettingsString(from: settingsDict, keys: ["OdemeSize", "odeme_size", "odemeSize"]) ?? "A5"
        self.odemeOrientation = Self.extractSettingsString(from: settingsDict, keys: ["OdemeOrientation", "odeme_orientation", "odemeOrientation"]) ?? "Dikey"
        self.acilisBakiyeSize = Self.extractSettingsString(from: settingsDict, keys: ["AcilisBakiyeSize", "acilis_bakiye_size", "acilisBakiyeSize"]) ?? "A5"
        self.acilisBakiyeOrientation = Self.extractSettingsString(from: settingsDict, keys: ["AcilisBakiyeOrientation", "acilis_bakiye_orientation", "acilisBakiyeOrientation"]) ?? "Dikey"
        self.themeColor = Self.extractSettingsString(from: settingsDict, keys: ["ThemeColor", "theme_color", "themeColor", "ActiveReportTheme", "active_report_theme"])
    }

    private static func nonEmptyString(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func decodeSettingsDictionary(from container: KeyedDecodingContainer<CodingKeys>) -> [String: SettingsJSONValue]? {
        if let rawStr = try? container.decode(String.self, forKey: .settingsJson),
           let data = rawStr.data(using: .utf8),
           let dict = try? JSONDecoder().decode([String: SettingsJSONValue].self, from: data) {
            return dict
        }
        if let anyVal = try? container.decode(SettingsJSONValue.self, forKey: .settingsJson),
           case .object(let dict) = anyVal {
            return dict
        }
        return nil
    }

    private static func extractSettingsValue(from dict: [String: SettingsJSONValue]?, keys: [String]) -> SettingsJSONValue? {
        guard let dict else { return nil }
        for key in keys {
            if let v = dict[key] { return v }
        }
        let lowerMap = Dictionary(uniqueKeysWithValues: dict.map { ($0.key.lowercased(), $0.value) })
        for key in keys {
            if let v = lowerMap[key.lowercased()] { return v }
        }
        return nil
    }

    private static func extractSettingsString(from dict: [String: SettingsJSONValue]?, keys: [String]) -> String? {
        guard let val = extractSettingsValue(from: dict, keys: keys) else { return nil }
        if case .string(let str) = val {
            return nonEmptyString(str)
        }
        return nil
    }

    private static func extractSettingsBool(from dict: [String: SettingsJSONValue]?, keys: [String], defaultValue: Bool) -> Bool {
        guard let val = extractSettingsValue(from: dict, keys: keys) else { return defaultValue }
        switch val {
        case .bool(let b):
            return b
        case .number(let n):
            return n != 0
        case .string(let s):
            let low = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if low == "true" || low == "1" || low == "evet" { return true }
            if low == "false" || low == "0" || low == "hayır" || low == "hayir" { return false }
            return defaultValue
        default:
            return defaultValue
        }
    }

    private static func extractSettingsLogo(from dict: [String: SettingsJSONValue]?) -> String? {
        guard let raw = extractSettingsString(
            from: dict,
            keys: ["LogoBase64", "logo_base64", "logoBase64", "LogoData", "logo_data"]
        ) else {
            return nil
        }
        let low = raw.lowercased()
        if low == "true" || low == "false" || raw.count < 12 {
            return nil
        }
        if let commaIdx = raw.firstIndex(of: ","), low.contains("base64,") {
            let pure = String(raw[raw.index(after: commaIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return pure.isEmpty ? nil : pure
        }
        return raw
    }

    private enum SettingsJSONValue: Decodable {
        case object([String: SettingsJSONValue])
        case array([SettingsJSONValue])
        case string(String)
        case number(Double)
        case bool(Bool)
        case null

        init(from decoder: Decoder) throws {
            let single = try decoder.singleValueContainer()
            if single.decodeNil() {
                self = .null
            } else if let b = try? single.decode(Bool.self) {
                self = .bool(b)
            } else if let n = try? single.decode(Double.self) {
                self = .number(n)
            } else if let s = try? single.decode(String.self) {
                self = .string(s)
            } else if let arr = try? single.decode([SettingsJSONValue].self) {
                self = .array(arr)
            } else if let dict = try? single.decode([String: SettingsJSONValue].self) {
                self = .object(dict)
            } else {
                self = .null
            }
        }
    }
    
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id ?? 1, forKey: .id)
        try c.encode(firmaAdi, forKey: .firmaAdi)
        try c.encode(unvan, forKey: .unvan)
        try c.encodeIfPresent(vergiDairesi, forKey: .vergiDairesi)
        try c.encodeIfPresent(vergiNo, forKey: .vergiNo)
        try c.encodeIfPresent(telefon, forKey: .telefon)
        try c.encodeIfPresent(email, forKey: .eposta)
        try c.encodeIfPresent(web, forKey: .web)
        try c.encodeIfPresent(adres, forKey: .adres)
        try c.encodeIfPresent(logoData, forKey: .logoData)
        try c.encodeIfPresent(cloudPdfApiUrl, forKey: .cloudPdfApiUrl)
        try c.encodeIfPresent(cloudPdfApiKey, forKey: .cloudPdfApiKey)
    }
    
    public static let varsayilan = FirmaProfili(
        firmaAdi: "",
        unvan: "",
        vergiDairesi: "",
        vergiNo: "",
        telefon: "",
        email: "",
        web: "",
        adres: "ORUCREİS MAH. GİYİMKENT SAN. SİT. 12.SOKAK NO:52 ESENLER/ İSTANBUL",
        sehir: "İSTANBUL"
    )
}
