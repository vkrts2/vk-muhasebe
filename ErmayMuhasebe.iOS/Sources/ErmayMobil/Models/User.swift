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
        cloudPdfApiKey: String? = nil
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
    }

    private static func nonEmptyString(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func decodeSettingsDictionary(from container: KeyedDecodingContainer<CodingKeys>) -> [String: Any]? {
        if let rawStr = try? container.decode(String.self, forKey: .settingsJson),
           let data = rawStr.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return obj
        }
        if let anyVal = try? container.decode(SettingsJSONValue.self, forKey: .settingsJson),
           let dict = anyVal.rawObject as? [String: Any] {
            return dict
        }
        return nil
    }

    private static func extractSettingsString(from dict: [String: Any]?, keys: [String]) -> String? {
        guard let dict else { return nil }
        for key in keys {
            if let str = dict[key] as? String, let clean = nonEmptyString(str) {
                return clean
            }
        }
        let lowerMap = Dictionary(uniqueKeysWithValues: dict.map { ($0.key.lowercased(), $0.value) })
        for key in keys {
            if let str = lowerMap[key.lowercased()] as? String, let clean = nonEmptyString(str) {
                return clean
            }
        }
        return nil
    }

    private static func extractSettingsLogo(from dict: [String: Any]?) -> String? {
        guard let raw = extractSettingsString(
            from: dict,
            keys: ["LogoRaporlar", "logo_base64", "LogoBase64", "logoBase64", "LogoData", "logo_data"]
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

        var rawObject: Any {
            switch self {
            case .object(let dict):
                return dict.mapValues { $0.rawObject }
            case .array(let arr):
                return arr.map { $0.rawObject }
            case .string(let s):
                return s
            case .number(let n):
                return n
            case .bool(let b):
                return b
            case .null:
                return NSNull()
            }
        }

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
