import Foundation
import KeychainAccess
#if canImport(UIKit)
import UIKit
import PDFKit
#endif

public enum ReportPdfTheme: String, CaseIterable, Sendable {
    case swissRed = "SwissRed"
    case auditNavy = "AuditNavy"
}

public enum PdfModuleKind: Sendable {
    case fatura
    case teklif
    case siparis
    case ekstre
    case raporlar
    case tahsilat
    case odeme
    case acilisBakiye
}

public struct VadeReportItemPayload: Sendable {
    public var evrakNo: String
    public var tur: String
    public var cariAdi: String
    public var vadeTarihi: Date
    public var tutar: Double
    public var durum: String
    public var sonOdemeText: String
    public var vadesiGecmisTutar: Double
    public var altBilgi: String

    public init(
        evrakNo: String,
        tur: String,
        cariAdi: String,
        vadeTarihi: Date,
        tutar: Double,
        durum: String,
        sonOdemeText: String = "—",
        vadesiGecmisTutar: Double = 0.0,
        altBilgi: String = ""
    ) {
        self.evrakNo = evrakNo
        self.tur = tur
        self.cariAdi = cariAdi
        self.vadeTarihi = vadeTarihi
        self.tutar = tutar
        self.durum = durum
        self.sonOdemeText = sonOdemeText
        self.vadesiGecmisTutar = vadesiGecmisTutar
        self.altBilgi = altBilgi
    }
}

public final class PDFService {
    private struct CloudHealthCacheEntry {
        let isHealthy: Bool
        let isV2SwissAudit: Bool
        let checkedAt: Date
    }

    public static let defaultCloudPdfUrl = "https://ermay-pdf-api-390930978984.europe-west1.run.app"
    public static let shared = PDFService()
    public var cloudPdfUrl: String = PDFService.defaultCloudPdfUrl
    public var cloudPdfApiKey: String? = nil
    private var cachedFirmaProfili: FirmaProfili? = nil
    private var cachedFirmaProfiliFetchedAt: Date? = nil
    private let firmaProfiliCacheTTL: TimeInterval = 300.0
    private let healthCacheTTL: TimeInterval = 120.0
    private var healthCacheByBaseUrl: [String: CloudHealthCacheEntry] = [:]
    private let stateLock = NSLock()
    private let keychain = Keychain(service: "com.ermay.muhasebe").accessibility(.whenUnlockedThisDeviceOnly)
    private let keychainPdfKey = "cloud_pdf_api_key"

    public var activeReportYear: Int {
        if let yr = Int(SupabaseService.shared.activeFiscalYear.trimmingCharacters(in: .whitespacesAndNewlines)),
           (2000...2100).contains(yr) {
            return yr
        }
        return Calendar.current.component(.year, from: Date())
    }

    public var activeReportTheme: ReportPdfTheme {
        if UserDefaults.standard.object(forKey: "pdf_theme_is_lacivert") != nil {
            return UserDefaults.standard.bool(forKey: "pdf_theme_is_lacivert") ? .auditNavy : .swissRed
        }
        stateLock.lock()
        let themeStr = cachedFirmaProfili?.themeColor?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        stateLock.unlock()
        if let themeStr, themeStr == "auditnavy" || themeStr == "lacivert" || themeStr == "navy" {
            return .auditNavy
        }
        return .swissRed
    }

    private var currentCloudThemeColor: String {
        activeReportTheme.rawValue
    }
    
    private init() {
        if let savedUrl = UserDefaults.standard.string(forKey: "cloud_pdf_api_url")?.trimmingCharacters(in: .whitespacesAndNewlines), !savedUrl.isEmpty {
            self.cloudPdfUrl = savedUrl.hasSuffix("/") ? String(savedUrl.dropLast()) : savedUrl
        } else {
            self.cloudPdfUrl = PDFService.defaultCloudPdfUrl
        }
        if let secureKey = try? keychain.getString(keychainPdfKey)?.trimmingCharacters(in: .whitespacesAndNewlines), !secureKey.isEmpty {
            self.cloudPdfApiKey = secureKey
        } else if let legacyKey = UserDefaults.standard.string(forKey: "cloud_pdf_api_key")?.trimmingCharacters(in: .whitespacesAndNewlines), !legacyKey.isEmpty {
            self.cloudPdfApiKey = legacyKey
            try? keychain.set(legacyKey, key: keychainPdfKey)
            UserDefaults.standard.removeObject(forKey: "cloud_pdf_api_key")
        }
    }

    public func invalidateFirmaProfiliCache() {
        stateLock.lock()
        cachedFirmaProfili = nil
        cachedFirmaProfiliFetchedAt = nil
        healthCacheByBaseUrl.removeAll()
        stateLock.unlock()
    }
    
    public func updateCloudPdfConfiguration(url: String, apiKey: String? = nil) {
        let cleanUrl = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = cleanUrl.hasSuffix("/") ? String(cleanUrl.dropLast()) : cleanUrl
        let effectiveUrl = normalized.isEmpty ? PDFService.defaultCloudPdfUrl : normalized
        stateLock.lock()
        self.cloudPdfUrl = effectiveUrl
        stateLock.unlock()
        if normalized.isEmpty {
            UserDefaults.standard.removeObject(forKey: "cloud_pdf_api_url")
        } else {
            UserDefaults.standard.set(normalized, forKey: "cloud_pdf_api_url")
        }
        if let key = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) {
            stateLock.lock()
            self.cloudPdfApiKey = key.isEmpty ? nil : key
            stateLock.unlock()
            if key.isEmpty {
                try? keychain.remove(keychainPdfKey)
            } else {
                try? keychain.set(key, key: keychainPdfKey)
            }
            UserDefaults.standard.removeObject(forKey: "cloud_pdf_api_key")
        }
        invalidateFirmaProfiliCache()
    }
    
    public func clearCredentials() {
        stateLock.lock()
        self.cloudPdfUrl = PDFService.defaultCloudPdfUrl
        self.cloudPdfApiKey = nil
        self.cachedFirmaProfili = nil
        self.cachedFirmaProfiliFetchedAt = nil
        self.healthCacheByBaseUrl.removeAll()
        stateLock.unlock()
        UserDefaults.standard.removeObject(forKey: "cloud_pdf_api_url")
        UserDefaults.standard.removeObject(forKey: "cloud_pdf_api_key")
        try? keychain.remove(keychainPdfKey)
    }

    private func isFirmaProfiliCacheFresh() -> FirmaProfili? {
        stateLock.lock()
        defer { stateLock.unlock() }
        guard let cached = cachedFirmaProfili,
              let fetchedAt = cachedFirmaProfiliFetchedAt,
              Date().timeIntervalSince(fetchedAt) < firmaProfiliCacheTTL,
              (!cached.unvan.isEmpty || !cached.firmaAdi.isEmpty) else {
            return nil
        }
        return cached
    }
    
    private func cacheFirmaProfili(_ p: FirmaProfili) -> String {
        stateLock.lock()
        defer { stateLock.unlock() }
        self.cachedFirmaProfili = p
        self.cachedFirmaProfiliFetchedAt = Date()
        return self.cloudPdfUrl
    }

    private func applyCachedCloudUrl(_ normalized: String, previousUrl: String) {
        stateLock.lock()
        self.cloudPdfUrl = normalized
        if previousUrl != normalized {
            self.healthCacheByBaseUrl.removeValue(forKey: previousUrl)
            self.healthCacheByBaseUrl.removeValue(forKey: normalized)
        }
        stateLock.unlock()
    }

    private func applyCachedCloudApiKey(_ cleanKey: String) {
        stateLock.lock()
        self.cloudPdfApiKey = cleanKey
        stateLock.unlock()
    }

    private func cachedHealthEntry(for baseUrl: String) -> CloudHealthCacheEntry? {
        stateLock.lock()
        defer { stateLock.unlock() }
        return healthCacheByBaseUrl[baseUrl]
    }

    private func storeHealthEntry(_ entry: CloudHealthCacheEntry, for baseUrl: String) {
        stateLock.lock()
        healthCacheByBaseUrl[baseUrl] = entry
        stateLock.unlock()
    }

    public func resolveFirmaProfili(forceRefresh: Bool = false, fallback: FirmaProfili = FirmaProfili.varsayilan) async -> FirmaProfili {
        if !forceRefresh, let cached = isFirmaProfiliCacheFresh() {
            return cached
        }
        if let profiller: [FirmaProfili] = try? await SupabaseService.shared.fetch(from: "firma_profili"),
           let p = profiller.first {
            let previousUrl = cacheFirmaProfili(p)

            let savedUserUrl = UserDefaults.standard.string(forKey: "cloud_pdf_api_url")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let apiUrl = p.cloudPdfApiUrl, !apiUrl.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let clean = apiUrl.trimmingCharacters(in: .whitespacesAndNewlines)
                let normalized = clean.hasSuffix("/") ? String(clean.dropLast()) : clean
                applyCachedCloudUrl(normalized, previousUrl: previousUrl)
                UserDefaults.standard.set(normalized, forKey: "cloud_pdf_api_url")
            } else if savedUserUrl.isEmpty {
                applyCachedCloudUrl(PDFService.defaultCloudPdfUrl, previousUrl: previousUrl)
            }
            if let apiKey = p.cloudPdfApiKey, !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                applyCachedCloudApiKey(cleanKey)
                try? keychain.set(cleanKey, key: keychainPdfKey)
                UserDefaults.standard.removeObject(forKey: "cloud_pdf_api_key")
            }
            if let b64 = p.logoData, !b64.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let pure = stripDataUriPrefix(b64)
                if !pure.isEmpty {
                    UserDefaults.standard.set(pure, forKey: "company_logo_base64")
                }
            }
            return p
        }
        return fallback
    }

    private func stripDataUriPrefix(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let commaIdx = trimmed.firstIndex(of: ","), trimmed.lowercased().contains("base64,") {
            return String(trimmed[trimmed.index(after: commaIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    private func normalizedCloudBaseUrl() -> String {
        stateLock.lock()
        let raw = cloudPdfUrl
        stateLock.unlock()
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return PDFService.defaultCloudPdfUrl }
        return trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
    }

    private func resolvedCloudApiKey() -> String? {
        stateLock.lock()
        let current = cloudPdfApiKey
        stateLock.unlock()
        if let k = current?.trimmingCharacters(in: .whitespacesAndNewlines), !k.isEmpty {
            return k
        }
        if let k = (try? keychain.getString(keychainPdfKey))?.trimmingCharacters(in: .whitespacesAndNewlines), !k.isEmpty {
            return k
        }
        if let k = ProcessInfo.processInfo.environment["PDF_API_KEY"]?.trimmingCharacters(in: .whitespacesAndNewlines), !k.isEmpty {
            return k
        }
        return nil
    }

    private func isValidHttpBaseUrl(_ base: String) -> URLComponents? {
        guard !base.isEmpty,
              let comps = URLComponents(string: base),
              let scheme = comps.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = comps.host, !host.isEmpty else {
            return nil
        }
        return comps
    }

    private func probeCloudServerHealth(baseUrl: String) async -> (isHealthy: Bool, isV2SwissAudit: Bool) {
        if let cached = cachedHealthEntry(for: baseUrl),
           Date().timeIntervalSince(cached.checkedAt) < healthCacheTTL {
            return (cached.isHealthy, cached.isV2SwissAudit)
        }

        guard isValidHttpBaseUrl(baseUrl) != nil,
              let healthUrl = URL(string: "\(baseUrl)/health") else {
            return (false, false)
        }

        var request = URLRequest(url: healthUrl)
        request.httpMethod = "GET"
        request.timeoutInterval = 3.0
        if let apiKey = resolvedCloudApiKey(), !apiKey.isEmpty {
            request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        }

        var isHealthy = false
        var isV2 = false
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    let statusStr = (json["status"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    isHealthy = statusStr.isEmpty || statusStr == "ok" || statusStr == "healthy"
                    let design = (json["design"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let versionVal = extractDouble(json["version"])
                    isV2 = (design.caseInsensitiveCompare("SwissAudit") == .orderedSame) || versionVal >= 2.0
                } else {
                    isHealthy = true
                }
            }
        } catch {
            isHealthy = false
            isV2 = false
        }

        storeHealthEntry(CloudHealthCacheEntry(isHealthy: isHealthy, isV2SwissAudit: isV2, checkedAt: Date()), for: baseUrl)
        return (isHealthy, isV2)
    }

    private func isCloudServerSwissAuditV2(baseUrl: String) async -> Bool {
        return await probeCloudServerHealth(baseUrl: baseUrl).isV2SwissAudit
    }

    private func validatedCloudEndpoint(path: String, requiresV2: Bool = false) async -> URL? {
        if isFirmaProfiliCacheFresh() == nil {
            _ = await resolveFirmaProfili()
        }
        let base = normalizedCloudBaseUrl()
        guard isValidHttpBaseUrl(base) != nil else {
            return nil
        }
        let health = await probeCloudServerHealth(baseUrl: base)
        guard health.isHealthy else {
            return nil
        }
        if requiresV2 && !health.isV2SwissAudit {
            return nil
        }
        let normalizedPath = path.hasPrefix("/") ? path : "/\(path)"
        guard let url = URL(string: "\(base)\(normalizedPath)"),
              let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }
    
    private func extractDouble(_ value: Any?) -> Double {
        guard let value else { return 0.0 }
        switch value {
        case let d as Double:
            return d
        case let f as Float:
            return Double(f)
        case let i as Int:
            return Double(i)
        case let i64 as Int64:
            return Double(i64)
        case let dec as Decimal:
            return NSDecimalNumber(decimal: dec).doubleValue
        case let num as NSNumber:
            return num.doubleValue
        case let str as String:
            return parseReportMoney(str)
        default:
            return 0.0
        }
    }

    private func formatTurkishPercent(_ value: Double, decimals: Int = 1) -> String {
        let fmt = NumberFormatter()
        fmt.locale = Locale(identifier: "tr_TR")
        fmt.numberStyle = .decimal
        fmt.minimumFractionDigits = decimals
        fmt.maximumFractionDigits = decimals
        let formatted = fmt.string(from: NSNumber(value: value)) ?? String(format: "%.\(decimals)f", value).replacingOccurrences(of: ".", with: ",")
        return "%\(formatted)"
    }

    private func parseReportMoney(_ raw: String) -> Double {
        let clean = raw
            .replacingOccurrences(of: "₺", with: "")
            .replacingOccurrences(of: "TL", with: "")
            .replacingOccurrences(of: "$", with: "")
            .replacingOccurrences(of: "€", with: "")
            .replacingOccurrences(of: "%", with: "")
            .replacingOccurrences(of: " ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.contains(".") && clean.contains(",") {
            return Double(clean.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")) ?? 0
        } else if clean.contains(",") {
            return Double(clean.replacingOccurrences(of: ",", with: ".")) ?? 0
        }
        return Double(clean) ?? 0
    }

    #if canImport(UIKit)
    // MARK: - 1. FATURA QUEST PDF (Cloud Run & Local Fallback)
    public func fetchOrGenerateFaturaPDF(
        fatura: Fatura,
        kalemler: [FaturaKalem],
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) async -> Data? {
        let resolvedFirma = (firma.firmaAdi.isEmpty && firma.unvan.isEmpty) ? await resolveFirmaProfili(fallback: firma) : firma
        if let cloudPdf = await fetchCloudFaturaPdf(fatura: fatura, kalemler: kalemler, firma: resolvedFirma) {
            return cloudPdf
        }
        return generateFaturaPDF(fatura: fatura, firma: resolvedFirma)
    }
    
    private func toDotNetIsoDate(_ raw: String?) -> String {
        guard let s = raw, !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            return f.string(from: Date())
        }
        if let d = AppFormatters.parseDate(String(s.prefix(10))) ?? AppFormatters.parseDate(s) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            return f.string(from: d)
        }
        return "\(String(s.prefix(10)))T00:00:00"
    }

    private func toDotNetIsoDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        return f.string(from: date)
    }

    private func showLogoFlag(for module: PdfModuleKind, firma: FirmaProfili?) -> Bool {
        let key: String
        let firmaDefault: Bool
        switch module {
        case .fatura:
            key = "pdf_show_logo_faturalar"
            firmaDefault = firma?.logoFatura ?? true
        case .teklif:
            key = "pdf_show_logo_teklifler"
            firmaDefault = firma?.logoTeklif ?? true
        case .siparis:
            key = "pdf_show_logo_siparisler"
            firmaDefault = firma?.logoSiparis ?? true
        case .ekstre:
            key = "pdf_show_logo_ekstreler"
            firmaDefault = firma?.logoEkstre ?? true
        case .raporlar:
            key = "pdf_show_logo_raporlar"
            firmaDefault = firma?.logoRaporlar ?? true
        case .tahsilat:
            key = "pdf_show_logo_tahsilat"
            firmaDefault = firma?.logoTahsilat ?? true
        case .odeme:
            key = "pdf_show_logo_odeme"
            firmaDefault = firma?.logoOdeme ?? true
        case .acilisBakiye:
            key = "pdf_show_logo_acilis"
            firmaDefault = firma?.logoAcilisBakiye ?? true
        }
        if UserDefaults.standard.object(forKey: key) != nil {
            return UserDefaults.standard.bool(forKey: key)
        }
        return firmaDefault
    }

    private func resolvedPageSettings(for module: PdfModuleKind, firma: FirmaProfili?) -> (size: String, orientation: String) {
        let cached = isFirmaProfiliCacheFresh() ?? firma
        switch module {
        case .fatura:
            let size = UserDefaults.standard.string(forKey: "pdf_size_fatura") ?? cached?.faturaSize ?? "A4"
            let orient = UserDefaults.standard.string(forKey: "pdf_orientation_fatura") ?? cached?.faturaOrientation ?? "Dikey"
            return (size, orient)
        case .siparis:
            let size = UserDefaults.standard.string(forKey: "pdf_size_siparis") ?? cached?.siparisSize ?? "A5"
            let orient = UserDefaults.standard.string(forKey: "pdf_orientation_siparis") ?? cached?.siparisOrientation ?? "Dikey"
            return (size, orient)
        case .teklif:
            let size = UserDefaults.standard.string(forKey: "pdf_size_teklif") ?? cached?.teklifSize ?? "A4"
            let orient = UserDefaults.standard.string(forKey: "pdf_orientation_teklif") ?? cached?.teklifOrientation ?? "Dikey"
            return (size, orient)
        case .ekstre:
            let size = UserDefaults.standard.string(forKey: "pdf_size_ekstre") ?? cached?.ekstreSize ?? "A4"
            let orient = UserDefaults.standard.string(forKey: "pdf_orientation_ekstre") ?? cached?.ekstreOrientation ?? "Dikey"
            return (size, orient)
        case .raporlar:
            let size = UserDefaults.standard.string(forKey: "pdf_size_rapor") ?? cached?.raporSize ?? "A4"
            let orient = UserDefaults.standard.string(forKey: "pdf_orientation_rapor") ?? cached?.raporOrientation ?? "Dikey"
            return (size, orient)
        case .tahsilat:
            let size = cached?.tahsilatSize ?? "A5"
            let orient = cached?.tahsilatOrientation ?? "Dikey"
            return (size, orient)
        case .odeme:
            let size = cached?.odemeSize ?? "A5"
            let orient = cached?.odemeOrientation ?? "Dikey"
            return (size, orient)
        case .acilisBakiye:
            let size = cached?.acilisBakiyeSize ?? "A5"
            let orient = cached?.acilisBakiyeOrientation ?? "Dikey"
            return (size, orient)
        }
    }

    private func currentLogoPayload(for module: PdfModuleKind = .raporlar, firma: FirmaProfili? = nil) -> (logoBase64: String?, showLogo: Bool) {
        let effectiveFirma = firma ?? isFirmaProfiliCacheFresh()
        let show = showLogoFlag(for: module, firma: effectiveFirma)
        if !show {
            return (nil, false)
        }
        if let raw = UserDefaults.standard.string(forKey: "company_logo_base64") {
            let clean = stripDataUriPrefix(raw)
            if !clean.isEmpty {
                return (clean, true)
            }
        }
        if let rawFirmaLogo = effectiveFirma?.logoData {
            let clean = stripDataUriPrefix(rawFirmaLogo)
            if !clean.isEmpty {
                return (clean, true)
            }
        }
        return (nil, false)
    }

    private func fetchCloudFaturaPdf(fatura: Fatura, kalemler: [FaturaKalem], firma: FirmaProfili? = nil) async -> Data? {
        guard let url = await validatedCloudEndpoint(path: "/generate/fatura") else { return nil }
        let resolvedFirma: FirmaProfili
        if let firma {
            resolvedFirma = firma
        } else {
            resolvedFirma = await resolveFirmaProfili()
        }
        
        let fId = Int(fatura.id) ?? 1
        let cId = Int(fatura.cariId ?? "0") ?? 0
        let isoTarih = toDotNetIsoDate(fatura.tarih)
        let isoVade = toDotNetIsoDate(fatura.vadeTarihi ?? fatura.tarih)
        
        var faturaDict: [String: Any] = [
            "Id": fId,
            "FaturaNo": fatura.faturaNo,
            "Tur": fatura.faturaTuru,
            "CariId": cId,
            "CariUnvan": fatura.cariUnvan ?? "Perakende Müşteri",
            "Tarih": isoTarih,
            "VadeTarihi": isoVade,
            "AraToplam": fatura.araToplam,
            "ToplamKDV": fatura.kdvToplami,
            "IskontoToplam": fatura.iskontoToplami,
            "GenelToplam": fatura.genelToplam,
            "Aciklama": fatura.aciklama ?? ""
        ]
        let carilerList = await MainActor.run { DataStore.shared.cariler }
        if let cari = carilerList.first(where: { $0.id == fatura.cariId || $0.unvan == fatura.cariUnvan }) {
            faturaDict["Adres"] = cari.adres ?? ""
            faturaDict["VergiNo"] = cari.vergiNo ?? ""
            faturaDict["VergiDairesi"] = cari.vergiDairesi ?? ""
        }
        
        let detaylarArray: [[String: Any]] = kalemler.enumerated().map { idx, k in
            let stId = Int(k.stokId ?? "") ?? (idx + 1)
            let kdvInt = Int(k.kdvOrani.rounded())
            return [
                "Id": idx + 1,
                "FaturaId": fId,
                "StokId": stId,
                "StokKodu": k.stokKodu ?? "STK-\(idx + 1)",
                "StokAdi": k.stokAdi,
                "Miktar": k.miktar,
                "Birim": k.birim ?? "Adet",
                "BirimFiyat": k.birimFiyat,
                "KDVOrani": kdvInt,
                "IskontoOrani": k.iskontoOrani,
                "IskontoTutari": k.iskontoTutari,
                "ToplamTutar": k.toplamTutar,
                "Aciklama": k.aciklama ?? ""
            ]
        }
        
        let logoInfo = currentLogoPayload(for: .fatura, firma: resolvedFirma)
        let pageSettings = resolvedPageSettings(for: .fatura, firma: resolvedFirma)
        var payload: [String: Any] = [
            "Fatura": faturaDict,
            "Detaylar": detaylarArray,
            "ShowLogo": logoInfo.showLogo,
            "Size": pageSettings.size,
            "Orientation": pageSettings.orientation
        ]
        if let b64 = logoInfo.logoBase64 {
            payload["LogoBytes"] = b64
        }
        
        return await postToCloudRun(url: url, payload: payload)
    }
    
    // MARK: - 2. TEKLİF QUEST PDF (Cloud Run & Local Fallback)
    public func fetchOrGenerateTeklifPDF(
        teklif: Teklif,
        kalemler: [TeklifKalem],
        cari: CariKart? = nil,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) async -> Data? {
        let resolvedFirma = (firma.firmaAdi.isEmpty && firma.unvan.isEmpty) ? await resolveFirmaProfili(fallback: firma) : firma
        if let cloudPdf = await fetchCloudTeklifPdf(teklif: teklif, kalemler: kalemler, cari: cari, firma: resolvedFirma) {
            return cloudPdf
        }
        return generateTeklifPDF(teklif: teklif, kalemler: kalemler, cari: cari, firma: resolvedFirma)
    }
    
    private func fetchCloudTeklifPdf(teklif: Teklif, kalemler: [TeklifKalem], cari: CariKart?, firma: FirmaProfili? = nil) async -> Data? {
        guard let url = await validatedCloudEndpoint(path: "/generate/teklif") else { return nil }
        let resolvedFirma: FirmaProfili
        if let firma {
            resolvedFirma = firma
        } else {
            resolvedFirma = await resolveFirmaProfili()
        }
        
        let tId = Int(teklif.id) ?? 1
        let cId = Int(teklif.cariId ?? "0") ?? 0
        
        let teklifDict: [String: Any] = [
            "Id": tId,
            "TeklifNo": teklif.teklifNo,
            "CariId": cId,
            "CariUnvan": teklif.cariUnvan ?? (cari?.unvan ?? "Müşteri"),
            "Tarih": toDotNetIsoDate(teklif.tarih),
            "GecerlilikTarihi": toDotNetIsoDate(teklif.gecerlilikTarihi ?? teklif.tarih),
            "GenelToplam": teklif.genelToplam,
            "Durum": teklif.durum,
            "OdemeBilgisi": teklif.odemeBilgisi ?? "",
            "Aciklama": teklif.aciklama ?? ""
        ]
        
        let detaylarArray: [[String: Any]] = kalemler.enumerated().map { idx, k in
            let stId = Int(k.stokId ?? "") ?? (idx + 1)
            return [
                "Id": idx + 1,
                "TeklifId": tId,
                "StokId": stId,
                "StokKodu": k.stokKodu ?? "STK-\(idx + 1)",
                "StokAdi": k.stokAdi,
                "Miktar": k.miktar,
                "Birim": k.birim ?? "Adet",
                "BirimFiyat": k.birimFiyat,
                "KdvOrani": k.kdvOrani,
                "Tutar": k.toplamTutar,
                "Aciklama": k.aciklama ?? ""
            ]
        }
        
        let logoInfo = currentLogoPayload(for: .teklif, firma: resolvedFirma)
        let pageSettings = resolvedPageSettings(for: .teklif, firma: resolvedFirma)
        var payload: [String: Any] = [
            "Teklif": teklifDict,
            "Detaylar": detaylarArray,
            "ShowLogo": logoInfo.showLogo,
            "Size": pageSettings.size,
            "Orientation": pageSettings.orientation
        ]
        if let b64 = logoInfo.logoBase64 {
            payload["LogoBytes"] = b64
        }
        
        if let c = cari {
            payload["Cari"] = [
                "Id": Int(c.id) ?? cId,
                "CariKod": c.cariKodu ?? "",
                "Unvan": c.unvan,
                "VergiDairesi": c.vergiDairesi ?? "",
                "VergiNo": c.vergiNo ?? "",
                "Adres": c.adres ?? "",
                "Telefon": c.telefon ?? "",
                "Email": c.email ?? ""
            ]
        }
        
        return await postToCloudRun(url: url, payload: payload)
    }
    
    // MARK: - 3. SİPARİŞ QUEST PDF (Cloud Run & Local Fallback)
    public func fetchOrGenerateSiparisPDF(
        siparis: Siparis,
        kalemler: [SiparisKalem],
        cari: CariKart? = nil,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) async -> Data? {
        let resolvedFirma = (firma.firmaAdi.isEmpty && firma.unvan.isEmpty) ? await resolveFirmaProfili(fallback: firma) : firma
        if let cloudPdf = await fetchCloudSiparisPdf(siparis: siparis, kalemler: kalemler, cari: cari, firma: resolvedFirma) {
            return cloudPdf
        }
        return generateSiparisPDF(siparis: siparis, kalemler: kalemler, cari: cari, firma: resolvedFirma)
    }
    
    private func fetchCloudSiparisPdf(siparis: Siparis, kalemler: [SiparisKalem], cari: CariKart?, firma: FirmaProfili? = nil) async -> Data? {
        guard let url = await validatedCloudEndpoint(path: "/generate/siparis") else { return nil }
        let resolvedFirma: FirmaProfili
        if let firma {
            resolvedFirma = firma
        } else {
            resolvedFirma = await resolveFirmaProfili()
        }
        
        let sId = Int(siparis.id) ?? 1
        let cId = Int(siparis.cariId ?? "0") ?? 0
        
        let siparisDict: [String: Any] = [
            "Id": sId,
            "SiparisNo": siparis.siparisNo,
            "CariId": cId,
            "CariUnvan": siparis.cariUnvan ?? (cari?.unvan ?? "Müşteri"),
            "Tarih": toDotNetIsoDate(siparis.tarih),
            "TeslimatTarihi": toDotNetIsoDate(siparis.teslimTarihi ?? siparis.tarih),
            "GenelToplam": siparis.genelToplam,
            "Durum": siparis.durum,
            "OdemeBilgisi": siparis.odemeBilgisi ?? "",
            "Oncelik": siparis.oncelik ?? "",
            "BaglantiEvrakNo": siparis.baglantiEvrakNo ?? "",
            "Aciklama": siparis.aciklama ?? "",
            "PdfNotlar": siparis.pdfNotlar ?? ""
        ]
        
        let detaylarArray: [[String: Any]] = kalemler.enumerated().map { idx, k in
            let stId = Int(k.stokId ?? "") ?? (idx + 1)
            return [
                "Id": idx + 1,
                "SiparisId": sId,
                "StokId": stId,
                "StokKodu": k.stokKodu ?? "STK-\(idx + 1)",
                "StokAdi": k.stokAdi,
                "Miktar": k.miktar,
                "Birim": k.birim ?? "Adet",
                "BirimFiyat": k.birimFiyat,
                "KdvOrani": k.kdvOrani,
                "Tutar": k.toplamTutar,
                "MiktarAciklama": "",
                "Aciklama": k.aciklama ?? ""
            ]
        }
        
        let logoInfo = currentLogoPayload(for: .siparis, firma: resolvedFirma)
        let pageSettings = resolvedPageSettings(for: .siparis, firma: resolvedFirma)
        var payload: [String: Any] = [
            "Siparis": siparisDict,
            "Detaylar": detaylarArray,
            "ShowLogo": logoInfo.showLogo,
            "Size": pageSettings.size,
            "Orientation": pageSettings.orientation
        ]
        if let b64 = logoInfo.logoBase64 {
            payload["LogoBytes"] = b64
        }
        
        if let c = cari {
            payload["Cari"] = [
                "Id": Int(c.id) ?? cId,
                "CariKod": c.cariKodu ?? "",
                "Unvan": c.unvan,
                "VergiDairesi": c.vergiDairesi ?? "",
                "VergiNo": c.vergiNo ?? "",
                "Adres": c.adres ?? "",
                "Telefon": c.telefon ?? "",
                "Email": c.email ?? ""
            ]
        }
        
        return await postToCloudRun(url: url, payload: payload)
    }
    
    // MARK: - 4. CARİ EKSTRE & DETAYLI EKSTRE (Cloud Run & Local Fallback)
    public func fetchOrGenerateCariEkstrePDF(
        cari: CariKart,
        hareketler: [CariHareket],
        detayli: Bool = false,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) async -> Data? {
        let resolvedFirma = (firma.firmaAdi.isEmpty && firma.unvan.isEmpty) ? await resolveFirmaProfili(fallback: firma) : firma
        if let cloudPdf = await fetchCloudQuestPdf(cari: cari, hareketler: hareketler, detayli: detayli, firma: resolvedFirma) {
            return cloudPdf
        }
        return generateCariEkstrePDF(cari: cari, hareketler: hareketler, detayli: detayli, firma: resolvedFirma)
    }
    
    private func fetchCloudQuestPdf(
        cari: CariKart,
        hareketler: [CariHareket],
        detayli: Bool,
        firma: FirmaProfili? = nil
    ) async -> Data? {
        let endpoint = detayli ? "ekstre-detayli" : "ekstre"
        guard let url = await validatedCloudEndpoint(path: "/generate/\(endpoint)") else {
            return nil
        }
        let resolvedFirma: FirmaProfili
        if let firma {
            resolvedFirma = firma
        } else {
            resolvedFirma = await resolveFirmaProfili()
        }
        
        let cId = Int(cari.id) ?? 1
        let cariDict: [String: Any] = [
            "Id": cId,
            "CariKod": cari.cariKodu ?? "",
            "Unvan": cari.unvan,
            "Tur": cari.cariTipi,
            "Grup": cari.grup ?? cari.cariTipi,
            "VergiDairesi": cari.vergiDairesi ?? "",
            "VergiNo": cari.vergiNo ?? "",
            "Adres": cari.adres ?? "",
            "Telefon": cari.telefon ?? "",
            "Email": cari.email ?? "",
            "Yetkili": cari.yetkili ?? "",
            "DevirBorc": cari.devirBorc ?? 0.0,
            "DevirAlacak": cari.devirAlacak ?? 0.0
        ]
        
        let hareketlerArray: [[String: Any]] = hareketler.enumerated().map { idx, h in
            var dict: [String: Any] = [
                "Id": Int(h.id) ?? (idx + 1),
                "CariId": cId,
                "CariUnvan": cari.unvan,
                "Tarih": toDotNetIsoDate(h.tarih),
                "IslemTuru": h.islemTuru ?? "İşlem",
                "Aciklama": h.aciklama ?? "-",
                "Borc": h.borc,
                "Alacak": h.alacak,
                "KalanBakiye": h.bakiye,
                "EvrakNo": h.belgeNo ?? ""
            ]
            if let vadeStr = h.vadeTarihi, !vadeStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                dict["Vade"] = toDotNetIsoDate(vadeStr)
            }
            if let fatIdStr = h.faturaId, let fId = Int(fatIdStr), fId > 0 {
                dict["FaturaId"] = fId
            } else if let fIdStr = h.belgeNo?.replacingOccurrences(of: "FT-", with: "").replacingOccurrences(of: "MBL-", with: "").replacingOccurrences(of: "MB-", with: "").replacingOccurrences(of: "FTR-", with: ""),
                      let fId = Int(fIdStr) {
                dict["FaturaId"] = fId
            } else {
                dict["FaturaId"] = idx + 100
            }
            return dict
        }
        
        let logoInfo = currentLogoPayload(for: .ekstre, firma: resolvedFirma)
        var requestPayload: [String: Any] = [
            "Cari": cariDict,
            "Hareketler": hareketlerArray,
            "ThemeColor": currentCloudThemeColor,
            "ActiveReportYear": activeReportYear,
            "ShowLogo": logoInfo.showLogo
        ]
        if let b64 = logoInfo.logoBase64 {
            requestPayload["LogoBytes"] = b64
        }
        
        if detayli {
            var detayDict: [String: [[String: Any]]] = [:]
            let cachedFaturalar = await MainActor.run { DataStore.shared.faturalar }
            for (idx, h) in hareketler.enumerated() {
                let fId: Int
                if let fatIdStr = h.faturaId, let parsed = Int(fatIdStr), parsed > 0 {
                    fId = parsed
                } else if let fIdStr = h.belgeNo?.replacingOccurrences(of: "FT-", with: "").replacingOccurrences(of: "MBL-", with: "").replacingOccurrences(of: "MB-", with: "").replacingOccurrences(of: "FTR-", with: ""),
                          let parsed = Int(fIdStr) {
                    fId = parsed
                } else {
                    fId = idx + 100
                }
                
                var realKalemler: [FaturaKalem] = []
                let docNoClean = (h.belgeNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let aciklamaStr = (h.aciklama ?? "")
                let matchedFatura = cachedFaturalar.first(where: { f in
                    if f.id == String(fId) { return true }
                    if !docNoClean.isEmpty && f.faturaNo.caseInsensitiveCompare(docNoClean) == .orderedSame { return true }
                    if !f.faturaNo.isEmpty && aciklamaStr.localizedCaseInsensitiveContains(f.faturaNo) { return true }
                    return false
                })
                if let matched = matchedFatura {
                    if let k = matched.kalemler, !k.isEmpty {
                        realKalemler = k
                    } else if let fetched: [FaturaKalem] = try? await SupabaseService.shared.fetch(from: "fatura_detaylar", filters: ["fatura_id": "eq.\(matched.id)"]) {
                        realKalemler = fetched
                    }
                }
                if realKalemler.isEmpty, let fetchedById: [FaturaKalem] = try? await SupabaseService.shared.fetch(from: "fatura_detaylar", filters: ["fatura_id": "eq.\(fId)"]), !fetchedById.isEmpty {
                    realKalemler = fetchedById
                }
                
                if !realKalemler.isEmpty {
                    detayDict["\(fId)"] = realKalemler.enumerated().map { kIdx, k in
                        [
                            "StokAdi": k.stokAdi,
                            "StokKodu": k.stokKodu ?? "STK-\(kIdx + 1)",
                            "Miktar": k.miktar,
                            "Birim": k.birim ?? "Adet",
                            "BirimFiyat": k.birimFiyat,
                            "KDVOrani": Int(k.kdvOrani.rounded()),
                            "IskontoOrani": k.iskontoOrani,
                            "IskontoTutari": k.iskontoTutari,
                            "ToplamTutar": k.toplamTutar,
                            "Aciklama": k.aciklama ?? ""
                        ]
                    }
                } else {
                    let isSale = h.borc > 0
                    let tutar = isSale ? h.borc : h.alacak
                    let item: [String: Any] = [
                        "StokAdi": h.aciklama ?? (isSale ? "Hizmet / Satış Kalemi" : "İşlem Kalemi"),
                        "StokKodu": h.belgeNo ?? "STK-\(idx + 1)",
                        "Miktar": 1.0,
                        "Birim": "Adet",
                        "BirimFiyat": tutar,
                        "KDVOrani": 20,
                        "IskontoOrani": 0.0,
                        "IskontoTutari": 0.0,
                        "ToplamTutar": tutar,
                        "Aciklama": ""
                    ]
                    detayDict["\(fId)"] = [item]
                }
            }
            requestPayload["DetayDictionary"] = detayDict
        }
        
        return await postToCloudRun(url: url, payload: requestPayload)
    }
    
    // MARK: - 5. GENERİC RAPOR QUEST PDF (31+ Rapor)
    public func fetchOrGenerateReportPDF(
        title: String,
        category: String,
        headers: [String],
        rows: [[String]],
        dateFilter: String,
        cariName: String? = nil,
        isHeatmap: Bool = false,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) async -> Data? {
        return await fetchOrGenerateGenericReportPDF(
            title: title,
            category: category,
            headers: headers,
            rows: rows,
            dateFilter: dateFilter,
            cariName: cariName,
            isHeatmap: isHeatmap,
            firma: firma
        )
    }

    public func fetchOrGenerateGenericReportPDF(
        title: String,
        category: String,
        headers: [String],
        rows: [[String]],
        dateFilter: String,
        cariName: String? = nil,
        isHeatmap: Bool = false,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) async -> Data? {
        let resolvedFirma = (firma.firmaAdi.isEmpty && firma.unvan.isEmpty) ? await resolveFirmaProfili(fallback: firma) : firma
        if let cloudPdf = await fetchCloudGenericReportPdf(title: title, headers: headers, rows: rows, subtitle: "Dönem: \(dateFilter)") {
            return cloudPdf
        }
        return generateReportPDF(
            title: title,
            category: category,
            headers: headers,
            rows: rows,
            dateFilter: dateFilter,
            cariName: cariName,
            isHeatmap: isHeatmap,
            firma: resolvedFirma
        )
    }
    
    public func fetchRemoteGenericTablePDF(
        title: String,
        headers: [String],
        rows: [[String]],
        subtitle: String? = nil
    ) async -> Data? {
        return await fetchCloudGenericReportPdf(
            title: title,
            headers: headers,
            rows: rows,
            subtitle: subtitle ?? "Tüm Zamanlar"
        )
    }

    public func fetchRemoteConsolidatedReportPDF(
        title: String,
        sections: [[String: Any]]
    ) async -> Data? {
        guard let url = await validatedCloudEndpoint(path: "/generate/consolidated") else { return nil }
        let logoInfo = currentLogoPayload()
        var payload: [String: Any] = [
            "Title": title,
            "Sections": sections,
            "ThemeColor": currentCloudThemeColor,
            "ActiveReportYear": activeReportYear,
            "ShowLogo": logoInfo.showLogo
        ]
        if let b64 = logoInfo.logoBase64 {
            payload["LogoBytes"] = b64
        }
        return await postToCloudRun(url: url, payload: payload)
    }

    public func fetchRemoteBudgetReportPDF(
        title: String,
        annual: [[String: Any]],
        monthly: [[String: Any]],
        weekly: [[String: Any]]
    ) async -> Data? {
        guard let url = await validatedCloudEndpoint(path: "/generate/budget") else { return nil }
        let logoInfo = currentLogoPayload()
        var payload: [String: Any] = [
            "Title": title,
            "Annual": annual,
            "Monthly": monthly,
            "Weekly": weekly,
            "ThemeColor": currentCloudThemeColor,
            "ActiveReportYear": activeReportYear,
            "ShowLogo": logoInfo.showLogo
        ]
        if let b64 = logoInfo.logoBase64 {
            payload["LogoBytes"] = b64
        }
        return await postToCloudRun(url: url, payload: payload)
    }

    public func fetchOrGenerateStokListPDF(stoklar: [StokKart]) async -> Data {
        _ = await resolveFirmaProfili()
        if let url = await validatedCloudEndpoint(path: "/generate/stok-list") {
            let logoInfo = currentLogoPayload()
            let stokArr: [[String: Any]] = stoklar.enumerated().map { idx, s in
                [
                    "Id": Int(s.id) ?? (idx + 1),
                    "StokKodu": s.stokKodu ?? "",
                    "StokAdi": s.stokAdi,
                    "Barkod": s.barkod ?? "",
                    "Grup": s.grupAdi ?? "",
                    "Kategori": s.grupAdi ?? "",
                    "Birim": s.birim ?? "Adet",
                    "Miktar": s.mevcutMiktar,
                    "AlisFiyati": s.alisFiyati,
                    "OrtalamaAlisFiyati": s.alisFiyati,
                    "OrtalamaSatisFiyati": s.satisFiyati,
                    "SatisFiyati": s.satisFiyati
                ]
            }
            var payload: [String: Any] = [
                "Stoklar": stokArr,
                "ThemeColor": currentCloudThemeColor,
                "ActiveReportYear": activeReportYear,
                "ShowLogo": logoInfo.showLogo
            ]
            if let b64 = logoInfo.logoBase64 {
                payload["LogoBytes"] = b64
            }
            if let data = await postToCloudRun(url: url, payload: payload) {
                return data
            }
        }
        let headers = ["Kod", "Stok Adı", "Grup", "Birim", "Miktar", "Alış F.", "Satış F.", "T. Maliyet"]
        let rows: [[String]] = stoklar.map { s in
            [
                s.stokKodu ?? "-",
                s.stokAdi,
                s.grupAdi ?? "-",
                s.birim ?? "Adet",
                String(format: "%.2f", s.mevcutMiktar),
                AppFormatters.money(s.alisFiyati),
                AppFormatters.money(s.satisFiyati),
                AppFormatters.money(s.mevcutMiktar * s.alisFiyati)
            ]
        }
        return generateGenericReportPDF(title: "TOPLU STOK RAPORU", subtitle: AppFormatters.shortDate.string(from: Date()), headers: headers, rows: rows)
    }

    public func fetchOrGenerateStokHareketPDF(stok: StokKart, hareketler: [StokHareket]) async -> Data {
        _ = await resolveFirmaProfili()
        if let url = await validatedCloudEndpoint(path: "/generate/stok-hareket") {
            let logoInfo = currentLogoPayload()
            let stokDict: [String: Any] = [
                "Id": Int(stok.id) ?? 1,
                "StokKodu": stok.stokKodu ?? "",
                "StokAdi": stok.stokAdi,
                "Birim": stok.birim ?? "Adet",
                "Miktar": stok.mevcutMiktar,
                "AlisFiyati": stok.alisFiyati,
                "SatisFiyati": stok.satisFiyati
            ]
            let harArr: [[String: Any]] = hareketler.enumerated().map { idx, h in
                let isGiris = h.giren > 0 || (h.cikan == 0 && !(h.islemTuru ?? "").localizedCaseInsensitiveContains("çıkış") && !(h.islemTuru ?? "").localizedCaseInsensitiveContains("satış"))
                return [
                    "Id": Int(h.id) ?? (idx + 1),
                    "StokId": Int(stok.id) ?? 1,
                    "Tarih": toDotNetIsoDate(h.tarih),
                    "IslemTuru": h.islemTuru ?? (isGiris ? "GİRİŞ" : "ÇIKIŞ"),
                    "Aciklama": h.aciklama ?? h.cariUnvan ?? "-",
                    "Miktar": h.miktar,
                    "Giren": isGiris ? max(h.giren, h.miktar) : 0.0,
                    "Cikan": !isGiris ? max(h.cikan, h.miktar) : 0.0,
                    "Fiyat": h.birimFiyat
                ]
            }
            var payload: [String: Any] = [
                "Stok": stokDict,
                "Hareketler": harArr,
                "ThemeColor": currentCloudThemeColor,
                "ActiveReportYear": activeReportYear,
                "ShowLogo": logoInfo.showLogo
            ]
            if let b64 = logoInfo.logoBase64 {
                payload["LogoBytes"] = b64
            }
            if let data = await postToCloudRun(url: url, payload: payload) {
                return data
            }
        }
        let headers = ["Tarih", "İşlem Türü", "Açıklama", "Giren", "Çıkan", "Fiyat"]
        let rows: [[String]] = hareketler.map { h in
            let isGiris = h.giren > 0 || (h.cikan == 0 && !(h.islemTuru ?? "").localizedCaseInsensitiveContains("çıkış") && !(h.islemTuru ?? "").localizedCaseInsensitiveContains("satış"))
            return [
                String((h.tarih ?? "-").prefix(10)),
                h.islemTuru ?? (isGiris ? "GİRİŞ" : "ÇIKIŞ"),
                h.aciklama ?? h.cariUnvan ?? "-",
                isGiris ? String(format: "%.2f", max(h.giren, h.miktar)) : "-",
                !isGiris ? String(format: "%.2f", max(h.cikan, h.miktar)) : "-",
                AppFormatters.money(h.birimFiyat)
            ]
        }
        return generateGenericReportPDF(title: "STOK HAREKET RAPORU", subtitle: "\(stok.stokKodu ?? "") - \(stok.stokAdi)", headers: headers, rows: rows)
    }

    public func fetchOrGenerateFaturaListPDF(faturalar: [Fatura], startDate: Date = Date(), endDate: Date = Date()) async -> Data {
        _ = await resolveFirmaProfili()
        if let url = await validatedCloudEndpoint(path: "/generate/fatura-list") {
            let logoInfo = currentLogoPayload()
            let fArr: [[String: Any]] = faturalar.enumerated().map { idx, f in
                [
                    "Id": Int(f.id) ?? (idx + 1),
                    "FaturaNo": f.faturaNo,
                    "Tur": f.faturaTuru,
                    "FaturaTuru": f.faturaTuru,
                    "Tarih": toDotNetIsoDate(f.tarih),
                    "CariUnvan": f.cariUnvan ?? "-",
                    "AraToplam": f.araToplam,
                    "ToplamKDV": f.kdvToplami,
                    "GenelToplam": f.genelToplam
                ]
            }
            let isoF = DateFormatter()
            isoF.locale = Locale(identifier: "en_US_POSIX")
            isoF.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            var payload: [String: Any] = [
                "Faturalar": fArr,
                "StartDate": isoF.string(from: startDate),
                "EndDate": isoF.string(from: endDate),
                "ThemeColor": currentCloudThemeColor,
                "ActiveReportYear": activeReportYear,
                "ShowLogo": logoInfo.showLogo
            ]
            if let b64 = logoInfo.logoBase64 {
                payload["LogoBytes"] = b64
            }
            if let data = await postToCloudRun(url: url, payload: payload) {
                return data
            }
        }
        let headers = ["Fatura No", "Tarih", "Cari Hesap", "Tür", "Tutar"]
        let rows: [[String]] = faturalar.map { f in
            [f.faturaNo, String(f.tarih.prefix(10)), f.cariUnvan ?? "-", f.faturaTuru, AppFormatters.money(f.genelToplam)]
        }
        return generateGenericReportPDF(title: "FATURA LİSTESİ", subtitle: AppFormatters.shortDate.string(from: Date()), headers: headers, rows: rows)
    }

    public func sharePDF(data: Data, fileName: String) {
        let safeFileName = fileName
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        let finalName = safeFileName.lowercased().hasSuffix(".pdf") ? safeFileName : "\(safeFileName).pdf"
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(finalName)
        do {
            try data.write(to: tempURL, options: .atomic)
            let av = UIActivityViewController(activityItems: [tempURL], applicationActivities: nil)
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let rootVC = windowScene.windows.first(where: { $0.isKeyWindow })?.rootViewController ?? windowScene.windows.first?.rootViewController {
                var topVC = rootVC
                while let presented = topVC.presentedViewController {
                    topVC = presented
                }
                if let popover = av.popoverPresentationController {
                    popover.sourceView = topVC.view
                    popover.sourceRect = CGRect(x: topVC.view.bounds.midX, y: topVC.view.bounds.midY, width: 0, height: 0)
                    popover.permittedArrowDirections = []
                }
                topVC.present(av, animated: true)
            }
        } catch {
            print("[PDFService] PDF paylaşım hatası: \(error)")
        }
    }

    private func fetchCloudGenericReportPdf(
        title: String,
        headers: [String],
        rows: [[String]],
        subtitle: String
    ) async -> Data? {
        guard let url = await validatedCloudEndpoint(path: "/generate/generic") else { return nil }
        let logoInfo = currentLogoPayload()
        var safeRows = rows
        if safeRows.isEmpty && !headers.isEmpty {
            var emptyRow = Array(repeating: "-", count: headers.count)
            emptyRow[0] = "Kayıt bulunamadı"
            safeRows = [emptyRow]
        }
        var payload: [String: Any] = [
            "Title": title.uppercased(with: Locale(identifier: "tr_TR")),
            "Headers": headers,
            "Rows": safeRows,
            "Subtitle": subtitle,
            "ThemeColor": currentCloudThemeColor,
            "ActiveReportYear": activeReportYear,
            "ShowLogo": logoInfo.showLogo
        ]
        if let b64 = logoInfo.logoBase64 {
            payload["LogoBytes"] = b64
        }
        
        return await postToCloudRun(url: url, payload: payload)
    }
    
    // MARK: - 6. MAKBUZ QUEST PDF
    public func fetchOrGenerateMakbuzPDF(
        makbuzTipi: String?,
        cariUnvan: String?,
        tarih: String,
        tutar: Double,
        aciklama: String?,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) async -> Data? {
        let resolvedFirma = (firma.firmaAdi.isEmpty && firma.unvan.isEmpty) ? await resolveFirmaProfili(fallback: firma) : firma
        let tipLower = (makbuzTipi ?? "").lowercased(with: Locale(identifier: "tr_TR"))
        let logoModule: PdfModuleKind
        if tipLower.contains("tahsilat") {
            logoModule = .tahsilat
        } else if tipLower.contains("açılış") || tipLower.contains("acilis") || tipLower.contains("devir") {
            logoModule = .acilisBakiye
        } else if tipLower.contains("ödeme") || tipLower.contains("odeme") || tipLower.contains("tediye") {
            logoModule = .odeme
        } else {
            logoModule = .raporlar
        }

        if let url = await validatedCloudEndpoint(path: "/generate/makbuz") {
            let logoInfo = currentLogoPayload(for: logoModule, firma: resolvedFirma)
            var payload: [String: Any] = [
                "MakbuzTipi": makbuzTipi ?? "Tahsilat",
                "CariUnvan": cariUnvan ?? "Cari",
                "Tarih": toDotNetIsoDate(tarih),
                "Tutar": tutar,
                "Aciklama": aciklama ?? "",
                "ThemeColor": currentCloudThemeColor,
                "ActiveReportYear": activeReportYear,
                "ShowLogo": logoInfo.showLogo
            ]
            if let b64 = logoInfo.logoBase64 {
                payload["LogoBytes"] = b64
            }
            if let cloud = await postToCloudRun(url: url, payload: payload) {
                return cloud
            }
        }
        // Fallback generic makbuz
        return generateReportPDF(
            title: "\(makbuzTipi ?? "Tahsilat") Makbuzu",
            category: "Finans",
            headers: ["Cari Ünvan", "Tarih", "Açıklama", "Tutar"],
            rows: [[cariUnvan ?? "-", tarih, aciklama ?? "-", AppFormatters.money(tutar)]],
            dateFilter: "Bugün",
            firma: resolvedFirma
        )
    }

    // MARK: - 7. CARİ HAREKET ROUTER PDF (KK / EFT / ÇEK / MAKBUZ)
    public func fetchOrGenerateHareketPDF(
        hareket: CariHareket,
        cari: CariKart,
        firma: FirmaProfili = .varsayilan
    ) async -> (Data, String)? {
        let resolvedFirma = (firma.firmaAdi.isEmpty && firma.unvan.isEmpty) ? await resolveFirmaProfili(fallback: firma) : firma
        let turLower = (hareket.islemTuru ?? "").lowercased(with: Locale(identifier: "tr_TR"))
        let ackLower = (hareket.aciklama ?? "").lowercased(with: Locale(identifier: "tr_TR"))
        let combined = "\(turLower) \(ackLower)"
        let safeDoc = (hareket.belgeNo ?? hareket.id)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: " ", with: "_")
        let docTag = safeDoc.isEmpty ? "Hareket" : safeDoc
        let tutar = hareket.borc > 0 ? hareket.borc : hareket.alacak
        let isoTarih = toDotNetIsoDate(hareket.tarih)

        // 1) Kredi Kartı Slip
        if combined.contains("kredi kart") || combined.contains("kredi_kart") || combined.contains("pos") || turLower == "kk" {
            let matchedKk = await resolveMatchingKrediKarti(for: hareket)
            if let url = await validatedCloudEndpoint(path: "/generate/kk") {
                let logoInfo = currentLogoPayload(for: .tahsilat, firma: resolvedFirma)
                var islemDict: [String: Any] = [
                    "Id": Int(matchedKk?.id ?? hareket.id) ?? 1,
                    "MusteriId": matchedKk?.musteriId ?? (Int(cari.id) ?? 0),
                    "MusteriUnvan": matchedKk?.musteriUnvan ?? cari.unvan,
                    "Tarih": toDotNetIsoDate(matchedKk?.tarih ?? hareket.tarih),
                    "Tutar": matchedKk?.tutar ?? tutar,
                    "Banka": matchedKk?.banka ?? "-",
                    "KartNo": matchedKk?.kartNo ?? "-",
                    "OnayKodu": matchedKk?.onayKodu ?? (hareket.belgeNo ?? "-"),
                    "Durum": matchedKk?.durum ?? "Portföyde",
                    "IslemTuru": matchedKk?.islemTuru ?? (hareket.islemTuru ?? "Kredi Kartı"),
                    "Aciklama": matchedKk?.aciklama ?? (hareket.aciklama ?? "")
                ]
                if let vadeStr = matchedKk?.vadeTarihi ?? hareket.vadeTarihi, !vadeStr.isEmpty {
                    islemDict["VadeTarihi"] = toDotNetIsoDate(vadeStr)
                }
                if let yonId = matchedKk?.yonlendirilenCariId {
                    islemDict["YonlendirilenCariId"] = yonId
                    islemDict["YonlendirilenCariUnvan"] = matchedKk?.yonlendirilenCariUnvan ?? ""
                }
                var payload: [String: Any] = [
                    "Islem": islemDict,
                    "ShowLogo": logoInfo.showLogo
                ]
                if let b64 = logoInfo.logoBase64 {
                    payload["LogoBytes"] = b64
                }
                if let cloud = await postToCloudRun(url: url, payload: payload) {
                    return (cloud, "KK_Slip_\(docTag).pdf")
                }
            }
            if let fallback = await fetchOrGenerateMakbuzPDF(
                makbuzTipi: "Kredi Kartı Slip Formu",
                cariUnvan: cari.unvan,
                tarih: hareket.tarih ?? isoTarih,
                tutar: tutar,
                aciklama: hareket.aciklama,
                firma: resolvedFirma
            ) {
                return (fallback, "KK_Slip_\(docTag).pdf")
            }
            return nil
        }

        // 2) Havale / EFT Slip
        if combined.contains("havale") || combined.contains("eft") || combined.contains("virman") || combined.contains("banka") {
            let matchedEft = await resolveMatchingEft(for: hareket)
            if let url = await validatedCloudEndpoint(path: "/generate/eft") {
                let logoInfo = currentLogoPayload(for: .tahsilat, firma: resolvedFirma)
                var islemDict: [String: Any] = [
                    "Id": Int(matchedEft?.id ?? hareket.id) ?? 1,
                    "MusteriId": matchedEft?.musteriId ?? (Int(cari.id) ?? 0),
                    "MusteriUnvan": matchedEft?.aliciUnvan ?? cari.unvan,
                    "Tarih": toDotNetIsoDate(matchedEft?.tarih ?? hareket.tarih),
                    "Tutar": matchedEft?.tutar ?? tutar,
                    "Banka": matchedEft?.banka ?? "-",
                    "HesapNo": matchedEft?.hesapNo ?? (matchedEft?.aliciIban ?? "-"),
                    "DekontNo": matchedEft?.dekontNo ?? (hareket.belgeNo ?? "-"),
                    "EvrakNo": matchedEft?.dekontNo ?? (hareket.belgeNo ?? ""),
                    "Durum": matchedEft?.durum ?? "Tamamlandı",
                    "IslemTuru": matchedEft?.islemTuru ?? (hareket.islemTuru ?? "Havale/EFT"),
                    "Aciklama": matchedEft?.aciklama ?? (hareket.aciklama ?? "")
                ]
                if let yonId = matchedEft?.yonlendirilenCariId {
                    islemDict["YonlendirilenCariId"] = yonId
                    islemDict["YonlendirilenCariUnvan"] = matchedEft?.yonlendirilenCariUnvan ?? ""
                }
                var payload: [String: Any] = [
                    "Islem": islemDict,
                    "ShowLogo": logoInfo.showLogo
                ]
                if let b64 = logoInfo.logoBase64 {
                    payload["LogoBytes"] = b64
                }
                if let cloud = await postToCloudRun(url: url, payload: payload) {
                    return (cloud, "EFT_Slip_\(docTag).pdf")
                }
            }
            if let fallback = await fetchOrGenerateMakbuzPDF(
                makbuzTipi: "Havale / EFT Slip Formu",
                cariUnvan: cari.unvan,
                tarih: hareket.tarih ?? isoTarih,
                tutar: tutar,
                aciklama: hareket.aciklama,
                firma: resolvedFirma
            ) {
                return (fallback, "EFT_Slip_\(docTag).pdf")
            }
            return nil
        }

        // 3) Çek / Senet Formu
        if combined.contains("çek") || combined.contains("cek") || combined.contains("senet") {
            let matchedCek = await resolveMatchingCek(for: hareket)
            if let url = await validatedCloudEndpoint(path: "/generate/cek") {
                let logoInfo = currentLogoPayload(for: .tahsilat, firma: resolvedFirma)
                let cekDict: [String: Any] = [
                    "Id": Int(matchedCek?.id ?? hareket.id) ?? 1,
                    "CekNo": matchedCek?.cekNo ?? (hareket.belgeNo ?? "-"),
                    "CariId": matchedCek?.cariId ?? (Int(cari.id) ?? 0),
                    "CariUnvan": matchedCek?.cariUnvan ?? cari.unvan,
                    "IslemTarihi": toDotNetIsoDate(matchedCek?.islemTarihi ?? hareket.tarih),
                    "PortfoyNo": matchedCek?.portfoyNo ?? (hareket.belgeNo ?? "-"),
                    "SeriNo": matchedCek?.seriNo ?? (matchedCek?.cekNo ?? (hareket.belgeNo ?? "-")),
                    "VadeTarihi": toDotNetIsoDate(matchedCek?.vadeTarihi ?? (hareket.vadeTarihi ?? hareket.tarih)),
                    "Tutar": matchedCek?.tutar ?? tutar,
                    "Borclu": matchedCek?.borclu ?? cari.unvan,
                    "Banka": matchedCek?.banka ?? "-",
                    "Sube": matchedCek?.sube ?? "-",
                    "HesapNo": matchedCek?.hesapNo ?? "-",
                    "CekTuru": matchedCek?.cekTuru ?? (hareket.borc > 0 ? "Verilen" : "Müşteri"),
                    "Durum": matchedCek?.durum ?? "Portföyde",
                    "Aciklama": matchedCek?.aciklama ?? (hareket.aciklama ?? "")
                ]
                var payload: [String: Any] = [
                    "Cek": cekDict,
                    "ShowLogo": logoInfo.showLogo
                ]
                if let b64 = logoInfo.logoBase64 {
                    payload["LogoBytes"] = b64
                }
                if let cloud = await postToCloudRun(url: url, payload: payload) {
                    return (cloud, "Cek_\(docTag).pdf")
                }
            }
            if let fallback = await fetchOrGenerateMakbuzPDF(
                makbuzTipi: combined.contains("senet") ? "Senet Formu" : "Çek Formu",
                cariUnvan: cari.unvan,
                tarih: hareket.tarih ?? isoTarih,
                tutar: tutar,
                aciklama: hareket.aciklama,
                firma: resolvedFirma
            ) {
                return (fallback, "Cek_\(docTag).pdf")
            }
            return nil
        }

        // 4) Nakit / Tahsilat / Ödeme / Dekont / Devir Makbuzu
        if let data = await fetchOrGenerateMakbuzPDF(
            makbuzTipi: hareket.islemTuru ?? (hareket.borc > 0 ? "Ödeme" : "Tahsilat"),
            cariUnvan: cari.unvan,
            tarih: hareket.tarih ?? isoTarih,
            tutar: tutar,
            aciklama: hareket.aciklama,
            firma: resolvedFirma
        ) {
            return (data, "Makbuz_\(docTag).pdf")
        }
        return nil
    }

    private func resolveMatchingKrediKarti(for hareket: CariHareket) async -> KrediKartiIslem? {
        let docClean = (hareket.belgeNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let tutar = hareket.borc > 0 ? hareket.borc : hareket.alacak
        var filters: [String: String] = [:]
        if let cid = hareket.cariId, !cid.isEmpty {
            filters["musteri_id"] = "eq.\(cid)"
        }
        let fetched: [KrediKartiIslem] = (try? await SupabaseService.shared.fetch(from: "kredi_karti_islemler", filters: filters, limit: 50)) ?? []
        if let ref = hareket.refId, !ref.isEmpty,
           let matchRef = fetched.first(where: { $0.id == ref || $0.uuid == ref }) {
            return matchRef
        }
        if !docClean.isEmpty,
           let matchDoc = fetched.first(where: { ($0.onayKodu ?? "").caseInsensitiveCompare(docClean) == .orderedSame }) {
            return matchDoc
        }
        return fetched.first(where: { abs($0.tutar - tutar) < 0.01 })
    }

    private func resolveMatchingEft(for hareket: CariHareket) async -> EftIslem? {
        let docClean = (hareket.belgeNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let tutar = hareket.borc > 0 ? hareket.borc : hareket.alacak
        var filters: [String: String] = [:]
        if let cid = hareket.cariId, !cid.isEmpty {
            filters["musteri_id"] = "eq.\(cid)"
        }
        let fetched: [EftIslem] = (try? await SupabaseService.shared.fetch(from: "eft_islemler", filters: filters, limit: 50)) ?? []
        if let ref = hareket.refId, !ref.isEmpty,
           let matchRef = fetched.first(where: { $0.id == ref || $0.uuid == ref }) {
            return matchRef
        }
        if !docClean.isEmpty,
           let matchDoc = fetched.first(where: { ($0.dekontNo ?? "").caseInsensitiveCompare(docClean) == .orderedSame }) {
            return matchDoc
        }
        return fetched.first(where: { abs($0.tutar - tutar) < 0.01 })
    }

    private func resolveMatchingCek(for hareket: CariHareket) async -> Cek? {
        let docClean = (hareket.belgeNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let tutar = hareket.borc > 0 ? hareket.borc : hareket.alacak
        var filters: [String: String] = [:]
        if let cid = hareket.cariId, !cid.isEmpty {
            filters["cari_id"] = "eq.\(cid)"
        }
        let fetched: [Cek] = (try? await SupabaseService.shared.fetch(from: "cekler", filters: filters, limit: 50)) ?? []
        if let ref = hareket.refId, !ref.isEmpty,
           let matchRef = fetched.first(where: { $0.id == ref || $0.uuid == ref }) {
            return matchRef
        }
        if !docClean.isEmpty,
           let matchDoc = fetched.first(where: {
               ($0.cekNo ?? "").caseInsensitiveCompare(docClean) == .orderedSame ||
               ($0.portfoyNo ?? "").caseInsensitiveCompare(docClean) == .orderedSame ||
               ($0.seriNo ?? "").caseInsensitiveCompare(docClean) == .orderedSame
           }) {
            return matchDoc
        }
        return fetched.first(where: { abs($0.tutar - tutar) < 0.01 })
    }

    // MARK: - 8. VADE TAKİP QUEST PDF (/generate/vade -> /generate/generic -> local)
    public func fetchOrGenerateVadeRaporuPDF(
        summaries: [CariVadeSummary],
        filterTitle: String? = nil
    ) async -> Data {
        let items: [VadeReportItemPayload] = summaries.map { s in
            VadeReportItemPayload(
                evrakNo: s.cariKod.isEmpty ? "CARİ-\(s.cariId)" : s.cariKod,
                tur: s.tur,
                cariAdi: s.cariAdi,
                vadeTarihi: s.enEskiAcikVadeTarihi,
                tutar: s.acikBakiye,
                durum: s.durumText,
                sonOdemeText: s.sonOdemeText,
                vadesiGecmisTutar: s.vadesiGecmisTutar,
                altBilgi: s.kirilimOzetText.isEmpty ? s.altBilgiText : s.kirilimOzetText
            )
        }
        let headers = [
            "Tür", "Cari Kodu", "Cari Ünvanı", "En Eski Vade",
            "Son Tahsilat / Ödeme", "Toplam Kalan", "Vadesi Geçmiş",
            "Vade Durumu", "Tarih Dağılımı"
        ]
        var rows: [[String]] = summaries.map { item in
            [
                item.tur,
                item.cariKod.isEmpty ? "CARİ-\(item.cariId)" : item.cariKod,
                item.cariAdi,
                AppFormatters.shortDate.string(from: item.enEskiAcikVadeTarihi),
                item.sonOdemeText,
                AppFormatters.money(item.acikBakiye),
                AppFormatters.money(item.vadesiGecmisTutar),
                item.durumText,
                item.kirilimOzetText.isEmpty ? item.altBilgiText : item.kirilimOzetText
            ]
        }
        let sumKalan = summaries.reduce(0.0) { $0 + $1.acikBakiye }
        let sumGeciken = summaries.reduce(0.0) { $0 + $1.vadesiGecmisTutar }
        rows.append([
            "TOPLAM", "", "\(summaries.count) Cari", "", "",
            AppFormatters.money(sumKalan),
            AppFormatters.money(sumGeciken),
            "", ""
        ])
        let subtitle = filterTitle ?? "Tüm Vade Kalemleri · \(summaries.count) Cari"
        return await fetchOrGenerateVadeRaporuPDF(
            items: items,
            filterTitle: subtitle,
            headers: headers,
            rows: rows
        )
    }

    public func fetchOrGenerateVadeRaporuPDF(
        items: [VadeReportItemPayload],
        filterTitle: String? = nil,
        headers: [String]? = nil,
        rows: [[String]]? = nil
    ) async -> Data {
        let resolvedFirma = await resolveFirmaProfili()

        if let url = await validatedCloudEndpoint(path: "/generate/vade", requiresV2: true) {
            let logoInfo = currentLogoPayload(for: .raporlar, firma: resolvedFirma)
            let itemDicts: [[String: Any]] = items.map { item in
                [
                    "EvrakNo": item.evrakNo,
                    "Tur": item.tur,
                    "CariAdi": item.cariAdi,
                    "VadeTarihi": toDotNetIsoDate(item.vadeTarihi),
                    "Tutar": item.tutar,
                    "Durum": item.durum,
                    "SonOdemeText": item.sonOdemeText,
                    "VadesiGecmisTutar": item.vadesiGecmisTutar,
                    "AltBilgi": item.altBilgi
                ]
            }
            var payload: [String: Any] = [
                "Items": itemDicts,
                "ThemeColor": currentCloudThemeColor,
                "ActiveReportYear": activeReportYear,
                "ShowLogo": logoInfo.showLogo
            ]
            if let b64 = logoInfo.logoBase64 {
                payload["LogoBytes"] = b64
            }
            if let cloud = await postToCloudRun(url: url, payload: payload) {
                return cloud
            }
        }

        // Fallback 1: /generate/generic (works on v1.2 and v2.0)
        let fallbackHeaders = headers ?? ["Tür", "Cari / Muhatap", "En Eski Vade", "Son Ödeme/Tahsilat", "Toplam Kalan", "Vade Durumu"]
        let fallbackRows: [[String]] = rows ?? items.map { item in
            let sonIslem = (!item.sonOdemeText.isEmpty && item.sonOdemeText != "—")
                ? item.sonOdemeText
                : (!item.evrakNo.isEmpty ? item.evrakNo : "—")
            let durumStr = item.altBilgi.isEmpty ? item.durum : "\(item.durum) (\(item.altBilgi))"
            return [
                item.tur,
                item.cariAdi,
                AppFormatters.shortDate.string(from: item.vadeTarihi),
                sonIslem,
                AppFormatters.money(item.tutar),
                durumStr
            ]
        }
        let subtitle = filterTitle ?? "Rapor Tarihi: \(AppFormatters.shortDate.string(from: Date()))"
        if let remoteGeneric = await fetchRemoteGenericTablePDF(
            title: "CARİ VADE TAKİP RAPORU",
            headers: fallbackHeaders,
            rows: fallbackRows,
            subtitle: subtitle
        ) {
            return remoteGeneric
        }

        // Fallback 2: Local SwissAudit PDF
        return generateGenericReportPDF(
            title: "CARİ VADE TAKİP RAPORU",
            subtitle: subtitle,
            headers: fallbackHeaders,
            rows: fallbackRows
        )
    }

    // MARK: - 9. MÜŞTERİ TAKİP (CRM) QUEST PDF (/generate/musteri-takip -> local SwissAudit)
    public func fetchOrGenerateMusteriTakipPDF(
        klasor: MusteriTakipKlasor,
        detaylar: [MusteriTakipDetay]
    ) async -> Data {
        let resolvedFirma = await resolveFirmaProfili()

        if let url = await validatedCloudEndpoint(path: "/generate/musteri-takip", requiresV2: true) {
            let logoInfo = currentLogoPayload(for: .raporlar, firma: resolvedFirma)
            let klasorDict: [String: Any] = [
                "Id": klasor.id,
                "TenantId": klasor.tenantId ?? SupabaseService.shared.tenantId,
                "CariId": klasor.cariId,
                "CariUnvan": klasor.cariUnvan,
                "CariKod": klasor.cariKod ?? "",
                "Telefon": klasor.telefon ?? "",
                "Yetkili": klasor.yetkili ?? "",
                "Etiket": klasor.etiket ?? "Yeni İletişim",
                "Renk": klasor.renk ?? "#3B82F6",
                "OlusturmaTarihi": toDotNetIsoDate(klasor.olusturmaTarihi),
                "SonIslemTarihi": toDotNetIsoDate(klasor.sonIslemTarihi),
                "Aciklama": klasor.aciklama ?? ""
            ]
            let detayArr: [[String: Any]] = detaylar.map { d in
                var dict: [String: Any] = [
                    "Id": d.id,
                    "TenantId": d.tenantId ?? SupabaseService.shared.tenantId,
                    "KlasorId": d.klasorId,
                    "CariId": d.cariId,
                    "Baslik": d.baslik,
                    "Icerik": d.icerik ?? "",
                    "Tip": d.tip,
                    "ParaBirimi": d.paraBirimi ?? "₺",
                    "Tarih": toDotNetIsoDate(d.tarih)
                ]
                if let fiyat = d.fiyatBilgisi {
                    dict["FiyatBilgisi"] = fiyat
                }
                if let yol = d.dosyaYolu, !yol.isEmpty {
                    dict["DosyaYolu"] = yol
                }
                if let b64 = d.gorselBase64, !b64.isEmpty {
                    dict["GorselBase64"] = stripDataUriPrefix(b64)
                }
                return dict
            }
            var payload: [String: Any] = [
                "Klasor": klasorDict,
                "Detaylar": detayArr,
                "ThemeColor": currentCloudThemeColor,
                "ActiveReportYear": activeReportYear,
                "ShowLogo": logoInfo.showLogo
            ]
            if let b64 = logoInfo.logoBase64 {
                payload["LogoBytes"] = b64
            }
            if let cloud = await postToCloudRun(url: url, payload: payload) {
                return cloud
            }
        }

        return generateMusteriTakipLocalPDF(klasor: klasor, detaylar: detaylar)
    }

    private func formatMusteriTakipDisplayDate(_ raw: String, includeTime: Bool) -> String {
        if let parsed = AppFormatters.parseDate(raw) ?? AppFormatters.parseDate(String(raw.prefix(10))) {
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "tr_TR")
            fmt.dateFormat = includeTime ? "dd.MM.yyyy HH:mm" : "dd.MM.yyyy"
            return fmt.string(from: parsed)
        }
        return String(raw.prefix(includeTime ? 16 : 10))
    }

    public func generateMusteriTakipLocalPDF(
        klasor: MusteriTakipKlasor,
        detaylar: [MusteriTakipDetay]
    ) -> Data {
        let palette = SwissAuditPalette.from(activeReportTheme)
        let pageWidth: CGFloat = 595.2
        let pageHeight: CGFloat = 841.8
        let margin: CGFloat = 31.18
        let contentW = pageWidth - margin * 2

        let gorusmeler = detaylar.filter { $0.tip == "Gorusme" }.sorted { $0.tarih > $1.tarih }
        let fiyatlar = detaylar.filter { $0.tip == "Fiyat" }.sorted { $0.tarih > $1.tarih }
        let notlar = detaylar.filter { $0.tip == "Not" }.sorted { $0.tarih > $1.tarih }
        let gorseller = detaylar.filter { $0.tip == "Gorsel" }.sorted { $0.tarih > $1.tarih }

        var subParts: [String] = []
        if !klasor.cariUnvan.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            subParts.append("Müşteri: \(klasor.cariUnvan.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        if let kod = klasor.cariKod?.trimmingCharacters(in: .whitespacesAndNewlines), !kod.isEmpty {
            subParts.append("Kod: \(kod)")
        }
        if let yetkili = klasor.yetkili?.trimmingCharacters(in: .whitespacesAndNewlines),
           !yetkili.isEmpty,
           yetkili.caseInsensitiveCompare(klasor.cariUnvan.trimmingCharacters(in: .whitespacesAndNewlines)) != .orderedSame {
            subParts.append("Yetkili: \(yetkili)")
        }
        if let tel = klasor.telefon?.trimmingCharacters(in: .whitespacesAndNewlines), !tel.isEmpty {
            subParts.append("Tel: \(tel)")
        }
        let subtitle = subParts.isEmpty ? "Müşteri Görüşme, Fiyat Teklifi ve Evrak Takip Raporu" : subParts.joined(separator: "  •  ")
        let statusMeta = "Durum: \((klasor.etiket ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Yeni İletişim" : (klasor.etiket ?? "Yeni İletişim"))"
        let docCode = buildAuditDocumentCode(title: "MT-\(klasor.cariUnvan)")

        let kpis: [AuditKpiItem] = [
            AuditKpiItem(label: "Görüşme Kaydı", value: "\(gorusmeler.count) Adet", subtext: "Toplantı & İletişim", highlightPositive: !gorusmeler.isEmpty, highlightNegative: false),
            AuditKpiItem(label: "Fiyat Teklifi", value: "\(fiyatlar.count) Adet", subtext: "Verilen Teklifler", highlightPositive: !fiyatlar.isEmpty, highlightNegative: false),
            AuditKpiItem(label: "Özel Notlar", value: "\(notlar.count) Adet", subtext: "Hatırlatma & Kayıt", highlightPositive: false, highlightNegative: false),
            AuditKpiItem(label: "Görsel & Evrak", value: "\(gorseller.count) Adet", subtext: "Ekli Dokümanlar", highlightPositive: false, highlightNegative: false)
        ]

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator: "Ermay Muhasebe Denetim Raporu",
            kCGPDFContextTitle: "Müşteri Takip Raporu - \(klasor.cariUnvan)"
        ] as [String: Any]

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight), format: format)
        return renderer.pdfData { context in
            let drawHeader = { () -> CGFloat in
                self.drawSwissAuditHeader(
                    pageWidth: pageWidth,
                    margin: margin,
                    title: "MÜŞTERİ TAKİP & GÖRÜŞME RAPORU",
                    subtitle: subtitle,
                    docCode: docCode,
                    metaLine: statusMeta,
                    palette: palette
                )
            }

            func drawEmptyBanner(_ msg: String, y startY: CGFloat) -> CGFloat {
                var curY = startY
                if curY + 30 > pageHeight - margin {
                    context.beginPage()
                    curY = drawHeader()
                }
                let rect = CGRect(x: margin, y: curY, width: contentW, height: 26)
                palette.surfaceTint.setFill()
                UIBezierPath(rect: rect).fill()
                palette.border.setStroke()
                let b = UIBezierPath(rect: rect)
                b.lineWidth = 0.6
                b.stroke()
                (msg as NSString).draw(
                    in: CGRect(x: margin + 10, y: curY + 7, width: contentW - 20, height: 14),
                    withAttributes: [.font: UIFont.italicSystemFont(ofSize: 8), .foregroundColor: palette.inkMuted]
                )
                return curY + 34
            }

            context.beginPage()
            var y = drawHeader()
            y = self.drawAuditKpiStrip(x: margin, y: y, width: contentW, items: kpis, palette: palette)

            if let ack = klasor.aciklama?.trimmingCharacters(in: .whitespacesAndNewlines), !ack.isEmpty {
                let textRect = (ack as NSString).boundingRect(
                    with: CGSize(width: contentW - 20, height: 120),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: UIFont.systemFont(ofSize: 8)],
                    context: nil
                )
                let boxH = ceil(textRect.height) + 24
                let box = CGRect(x: margin, y: y, width: contentW, height: boxH)
                palette.surfaceTint.setFill()
                UIBezierPath(rect: box).fill()
                palette.accent.setFill()
                UIBezierPath(rect: CGRect(x: margin, y: y, width: 2.5, height: boxH)).fill()
                ("KLASÖR ÖZETİ / AÇIKLAMA" as NSString).draw(
                    at: CGPoint(x: margin + 10, y: y + 6),
                    withAttributes: [.font: UIFont.boldSystemFont(ofSize: 6.8), .foregroundColor: palette.accentDark]
                )
                (ack as NSString).draw(
                    in: CGRect(x: margin + 10, y: y + 17, width: contentW - 20, height: ceil(textRect.height) + 4),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 8), .foregroundColor: palette.inkSecondary]
                )
                y += boxH + 10
            }

            // 1.0 Görüşmeler
            y = self.drawAuditSectionHeader(x: margin, y: y, width: contentW, sectionNumber: "1.0", sectionTitle: "Görüşme ve Toplantı Notları", description: nil, palette: palette)
            if gorusmeler.isEmpty {
                y = drawEmptyBanner("Kayıtlı görüşme bulunmamaktadır.", y: y)
            } else {
                let gRows: [[String]] = gorusmeler.map { g in
                    [
                        formatMusteriTakipDisplayDate(g.tarih, includeTime: true),
                        g.baslik.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "-" : g.baslik.trimmingCharacters(in: .whitespacesAndNewlines),
                        (g.icerik ?? "-").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "-" : (g.icerik ?? "-")
                    ]
                }
                y = self.drawAuditTable(context: context, pageWidth: pageWidth, pageHeight: pageHeight, margin: margin, startY: y, headers: ["Tarih", "Görüşme Konusu", "Detay ve Anlaşmalar"], rows: gRows, palette: palette, onNewPage: drawHeader)
            }

            // 2.0 Fiyat Teklifleri
            if y + 70 > pageHeight - margin {
                context.beginPage()
                y = drawHeader()
            }
            y = self.drawAuditSectionHeader(x: margin, y: y, width: contentW, sectionNumber: "2.0", sectionTitle: "Verilen Fiyat Teklifleri", description: nil, palette: palette)
            if fiyatlar.isEmpty {
                y = drawEmptyBanner("Kayıtlı fiyat teklifi bulunmamaktadır.", y: y)
            } else {
                let fRows: [[String]] = fiyatlar.map { f in
                    let fiyatStr = String(format: "%.2f %@", f.fiyatBilgisi ?? 0.0, f.paraBirimi ?? "₺")
                    return [
                        formatMusteriTakipDisplayDate(f.tarih, includeTime: false),
                        f.baslik.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "-" : f.baslik.trimmingCharacters(in: .whitespacesAndNewlines),
                        fiyatStr,
                        (f.icerik ?? "-").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "-" : (f.icerik ?? "-")
                    ]
                }
                y = self.drawAuditTable(context: context, pageWidth: pageWidth, pageHeight: pageHeight, margin: margin, startY: y, headers: ["Tarih", "Teklif / Ürün", "Fiyat", "Açıklama / Şartlar"], rows: fRows, palette: palette, compactDateColumn: true, onNewPage: drawHeader)
            }

            // 3.0 Özel Notlar
            if y + 70 > pageHeight - margin {
                context.beginPage()
                y = drawHeader()
            }
            y = self.drawAuditSectionHeader(x: margin, y: y, width: contentW, sectionNumber: "3.0", sectionTitle: "Özel Notlar & Hatırlatmalar", description: nil, palette: palette)
            if notlar.isEmpty {
                y = drawEmptyBanner("Kayıtlı not bulunmamaktadır.", y: y)
            } else {
                for n in notlar {
                    let body = (n.icerik ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let bodyRect = (body as NSString).boundingRect(
                        with: CGSize(width: contentW - 20, height: 180),
                        options: [.usesLineFragmentOrigin, .usesFontLeading],
                        attributes: [.font: UIFont.systemFont(ofSize: 8)],
                        context: nil
                    )
                    let cardH = (body.isEmpty ? 24 : ceil(bodyRect.height) + 28)
                    if y + cardH + 6 > pageHeight - margin {
                        context.beginPage()
                        y = drawHeader()
                    }
                    let cardRect = CGRect(x: margin, y: y, width: contentW, height: cardH)
                    palette.surfaceTint.setFill()
                    UIBezierPath(rect: cardRect).fill()
                    palette.border.setStroke()
                    let cStroke = UIBezierPath(rect: cardRect)
                    cStroke.lineWidth = 0.6
                    cStroke.stroke()
                    palette.accent.setFill()
                    UIBezierPath(rect: CGRect(x: margin, y: y, width: 2.5, height: cardH)).fill()

                    (n.baslik.isEmpty ? "Not" : n.baslik as NSString).draw(
                        in: CGRect(x: margin + 10, y: y + 6, width: contentW - 120, height: 13),
                        withAttributes: [.font: UIFont.boldSystemFont(ofSize: 8.5), .foregroundColor: palette.ink]
                    )
                    let rightPara = NSMutableParagraphStyle()
                    rightPara.alignment = .right
                    (formatMusteriTakipDisplayDate(n.tarih, includeTime: true) as NSString).draw(
                        in: CGRect(x: margin + contentW - 105, y: y + 6, width: 95, height: 12),
                        withAttributes: [.font: UIFont.systemFont(ofSize: 7.5), .foregroundColor: palette.inkMuted, .paragraphStyle: rightPara]
                    )
                    if !body.isEmpty {
                        (body as NSString).draw(
                            in: CGRect(x: margin + 10, y: y + 21, width: contentW - 20, height: ceil(bodyRect.height) + 4),
                            withAttributes: [.font: UIFont.systemFont(ofSize: 8), .foregroundColor: palette.inkSecondary]
                        )
                    }
                    y += cardH + 6
                }
            }

            // 4.0 Görseller & Evraklar
            if y + 70 > pageHeight - margin {
                context.beginPage()
                y = drawHeader()
            }
            y = self.drawAuditSectionHeader(x: margin, y: y, width: contentW, sectionNumber: "4.0", sectionTitle: "Görseller & Evraklar (\(gorseller.count) Adet)", description: nil, palette: palette)
            if gorseller.isEmpty {
                _ = drawEmptyBanner("Kayıtlı görsel veya evrak bulunmamaktadır.", y: y)
            } else {
                for img in gorseller {
                    var decodedImg: UIImage? = nil
                    if let b64 = img.gorselBase64, !b64.isEmpty {
                        let pure = stripDataUriPrefix(b64)
                        if let imgData = Data(base64Encoded: pure, options: .ignoreUnknownCharacters) {
                            decodedImg = UIImage(data: imgData)
                        }
                    }
                    let imgDrawH: CGFloat = decodedImg != nil ? 170 : 28
                    let cardH = 22 + imgDrawH + 12
                    if y + cardH > pageHeight - margin {
                        context.beginPage()
                        y = drawHeader()
                    }
                    let cardRect = CGRect(x: margin, y: y, width: contentW, height: cardH)
                    UIColor.white.setFill()
                    UIBezierPath(rect: cardRect).fill()
                    palette.border.setStroke()
                    let cStroke = UIBezierPath(rect: cardRect)
                    cStroke.lineWidth = 0.7
                    cStroke.stroke()

                    let hdrRect = CGRect(x: margin, y: y, width: contentW, height: 22)
                    palette.surfaceTint.setFill()
                    UIBezierPath(rect: hdrRect).fill()
                    palette.border.setStroke()
                    let hLine = UIBezierPath()
                    hLine.move(to: CGPoint(x: margin, y: y + 22))
                    hLine.addLine(to: CGPoint(x: margin + contentW, y: y + 22))
                    hLine.lineWidth = 0.6
                    hLine.stroke()

                    (img.baslik.isEmpty ? "Evrak / Görsel" : img.baslik as NSString).draw(
                        in: CGRect(x: margin + 8, y: y + 5, width: contentW - 115, height: 13),
                        withAttributes: [.font: UIFont.boldSystemFont(ofSize: 8.3), .foregroundColor: palette.ink]
                    )
                    let rightPara = NSMutableParagraphStyle()
                    rightPara.alignment = .right
                    (formatMusteriTakipDisplayDate(img.tarih, includeTime: true) as NSString).draw(
                        in: CGRect(x: margin + contentW - 105, y: y + 5, width: 97, height: 12),
                        withAttributes: [.font: UIFont.systemFont(ofSize: 7.3), .foregroundColor: palette.inkMuted, .paragraphStyle: rightPara]
                    )

                    if let uiImg = decodedImg {
                        let maxW = contentW - 16
                        let maxH = imgDrawH
                        let aspect = uiImg.size.width / max(uiImg.size.height, 1)
                        var drawW = maxH * aspect
                        var drawH = maxH
                        if drawW > maxW {
                            drawW = maxW
                            drawH = drawW / max(aspect, 0.1)
                        }
                        let drawX = margin + (contentW - drawW) / 2
                        let drawY = y + 28 + (maxH - drawH) / 2
                        uiImg.draw(in: CGRect(x: drawX, y: drawY, width: drawW, height: drawH))
                    } else {
                        let fallbackTxt = "[Dosya / Görsel: \(img.dosyaYolu ?? img.icerik ?? "Ekli Belge")]"
                        (fallbackTxt as NSString).draw(
                            in: CGRect(x: margin + 8, y: y + 28, width: contentW - 16, height: 14),
                            withAttributes: [.font: UIFont.italicSystemFont(ofSize: 7.8), .foregroundColor: palette.inkMuted]
                        )
                    }
                    y += cardH + 8
                }
            }
        }
    }
    
    // MARK: - Universal Cloud Run POST Worker
    private func postToCloudRun(url: URL, payload: [String: Any]) async -> Data? {
        if isFirmaProfiliCacheFresh() == nil {
            _ = await resolveFirmaProfili()
        }
        guard let scheme = url.scheme?.lowercased(),
              (scheme == "http" || scheme == "https"),
              let host = url.host, !host.isEmpty else {
            return nil
        }
        var baseComps = URLComponents()
        baseComps.scheme = scheme
        baseComps.host = host
        baseComps.port = url.port
        guard let baseUrlStr = baseComps.string,
              await probeCloudServerHealth(baseUrl: baseUrlStr).isHealthy else {
            return nil
        }
        guard let httpBody = try? JSONSerialization.data(withJSONObject: payload, options: []) else {
            return nil
        }
        
        let resolvedApiKey = resolvedCloudApiKey()
        
        for attempt in 1...2 {
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            if let apiKey = resolvedApiKey, !apiKey.isEmpty {
                request.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
            }
            request.httpBody = httpBody
            request.timeoutInterval = attempt == 1 ? 20.0 : 30.0
            
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let httpRes = response as? HTTPURLResponse, httpRes.statusCode == 200, data.count > 500 {
                    if let prefix = String(data: data.prefix(5), encoding: .ascii), prefix.hasPrefix("%PDF") {
                        print("[PDFService] Cloud QuestPDF başarıyla üretildi: \(url.lastPathComponent) (\(data.count) bytes).")
                        return data
                    }
                } else if let httpRes = response as? HTTPURLResponse {
                    print("[PDFService] Cloud QuestPDF status code: \(httpRes.statusCode)")
                }
            } catch {
                print("[PDFService] Cloud QuestPDF hatası (deneme \(attempt)): \(error.localizedDescription)")
            }
        }
        return nil
    }
    
    // MARK: - Local Fallback PDF Renderers (Swiss Audit Official Document Design)
    public func generateFaturaPDF(fatura: Fatura, firma: FirmaProfili = FirmaProfili.varsayilan) -> Data? {
        let pdfMetaData = [
            kCGPDFContextCreator: "Ermay Muhasebe Mobil",
            kCGPDFContextAuthor: firma.firmaAdi,
            kCGPDFContextTitle: "\(fatura.faturaTuru) - \(fatura.faturaNo)"
        ]
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = pdfMetaData as [String: Any]

        let pageWidth: CGFloat = 595.2 // A4 portrait
        let pageHeight: CGFloat = 841.8
        let margin: CGFloat = 31.18
        let contentW = pageWidth - (margin * 2)
        let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)

        let palette = SwissAuditPalette.from(activeReportTheme)
        let swissRed = palette.accent
        let blackInk = palette.ink
        let mutedInk = palette.inkMuted
        let headerBg = UIColor(red: 17/255, green: 24/255, blue: 39/255, alpha: 1.0)
        let altRowBg = UIColor(red: 248/255, green: 250/255, blue: 252/255, alpha: 1.0)
        let borderGray = UIColor(red: 203/255, green: 213/255, blue: 225/255, alpha: 1.0)

        let docTypeUpper = fatura.faturaTuru.uppercased(with: Locale(identifier: "tr_TR"))
        let docTitle: String
        if docTypeUpper.contains("TEKL") { docTitle = "FİYAT TEKLİFİ" }
        else if docTypeUpper.contains("SİP") || docTypeUpper.contains("SIP") { docTitle = "SİPARİŞ FORMU" }
        else if docTypeUpper.contains("ALIS") || docTypeUpper.contains("ALIŞ") { docTitle = "ALIŞ FATURASI" }
        else { docTitle = "SATIŞ FATURASI" }

        let activeYear = SupabaseService.shared.activeFiscalYear
        let yrTop = String(activeYear.prefix(2))
        let yrBot = String(activeYear.dropFirst(2))

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        let data = renderer.pdfData { context in
            context.beginPage()
            var y: CGFloat = margin

            // 1. Swiss Audit Header (Yıl + ER-MAY Logo + Belge Başlığı + Sağ Belge Kutu)
            let yrAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 14, weight: .black), .foregroundColor: swissRed]
            (yrTop as NSString).draw(at: CGPoint(x: margin, y: y), withAttributes: yrAttrs)
            (yrBot as NSString).draw(at: CGPoint(x: margin, y: y + 14), withAttributes: yrAttrs)

            let sepRect = CGRect(x: margin + 26, y: y + 2, width: 1.5, height: 28)
            swissRed.setFill()
            UIBezierPath(rect: sepRect).fill()

            let brandName = firma.firmaAdi.isEmpty ? "ER-MAY SANAYİ" : firma.firmaAdi
            (brandName as NSString).draw(at: CGPoint(x: margin + 35, y: y + 2), withAttributes: [.font: UIFont.systemFont(ofSize: 12, weight: .black), .foregroundColor: blackInk])
            (docTitle as NSString).draw(at: CGPoint(x: margin + 35, y: y + 17), withAttributes: [.font: UIFont.systemFont(ofSize: 10, weight: .bold), .foregroundColor: mutedInk])

            // Sağ Meta Kutusu
            let metaW: CGFloat = 175
            let metaX = pageWidth - margin - metaW
            let badgeRect = CGRect(x: metaX, y: y, width: metaW, height: 15)
            UIColor(red: 254/255, green: 226/255, blue: 226/255, alpha: 1.0).setFill()
            UIBezierPath(rect: badgeRect).fill()
            ("BELGE NO: \(fatura.faturaNo)" as NSString).draw(in: CGRect(x: metaX + 5, y: y + 2, width: metaW - 10, height: 12), withAttributes: [.font: UIFont.systemFont(ofSize: 7.5, weight: .bold), .foregroundColor: swissRed])
            ("Tarih: \(fatura.tarih)" as NSString).draw(at: CGPoint(x: metaX + 5, y: y + 18), withAttributes: [.font: UIFont.systemFont(ofSize: 7.5), .foregroundColor: mutedInk])
            ("Vade: \(fatura.vadeTarihi ?? fatura.tarih)" as NSString).draw(at: CGPoint(x: metaX + 5, y: y + 28), withAttributes: [.font: UIFont.systemFont(ofSize: 7.5), .foregroundColor: mutedInk])

            y += 42
            // Kırmızı + Siyah Çift Çizgi
            swissRed.setFill()
            UIBezierPath(rect: CGRect(x: margin, y: y, width: contentW, height: 1.5)).fill()
            blackInk.setFill()
            UIBezierPath(rect: CGRect(x: margin, y: y + 2.5, width: contentW, height: 0.8)).fill()
            y += 10

            // 2. Firma & Müşteri Bilgi Kutuları (Masaüstü PdfService.cs 1:1)
            let boxGap: CGFloat = 10
            let boxW = (contentW - boxGap) / 2.0
            let boxH: CGFloat = 82
            let leftBox = CGRect(x: margin, y: y, width: boxW, height: boxH)
            let rightBox = CGRect(x: margin + boxW + boxGap, y: y, width: boxW, height: boxH)

            UIColor.black.setStroke()
            let leftPath = UIBezierPath(rect: leftBox)
            leftPath.lineWidth = 0.6
            leftPath.stroke()
            let rightPath = UIBezierPath(rect: rightBox)
            rightPath.lineWidth = 0.6
            rightPath.stroke()

            let resolvedAdres = (firma.adres ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "ORUCREİS MAH. GİYİMKENT SAN. SİT. 12.SOKAK NO:52 ESENLER/ İSTANBUL"
                : (firma.adres ?? "")
            let firmTitle = firma.unvan.isEmpty ? "ERMAY TEKNİK TEKSTİL SAN. VE TİC. A.Ş." : firma.unvan
            let firmVkn = (firma.vergiNo ?? "").isEmpty ? "3640652611" : (firma.vergiNo ?? "")
            let firmVd = (firma.vergiDairesi ?? "").isEmpty ? "ATISALANI VERGİ DAİRESİ" : (firma.vergiDairesi ?? "")
            let firmTel = (firma.telefon ?? "").isEmpty ? "(850) 762 60 05" : (firma.telefon ?? "")

            (firmTitle as NSString).draw(in: CGRect(x: margin + 6, y: y + 5, width: boxW - 12, height: 14), withAttributes: [.font: UIFont.systemFont(ofSize: 8.5, weight: .bold), .foregroundColor: blackInk])
            let firmDetails = "Adres: \(resolvedAdres)\nVKN: \(firmVkn)  •  VD: \(firmVd)\nTel: \(firmTel)  •  www.ermaysanayi.com"
            (firmDetails as NSString).draw(in: CGRect(x: margin + 6, y: y + 20, width: boxW - 12, height: 58), withAttributes: [.font: UIFont.systemFont(ofSize: 7.5), .foregroundColor: blackInk])

            let custX = margin + boxW + boxGap + 6
            ("SAYIN / MÜŞTERİ" as NSString).draw(at: CGPoint(x: custX, y: y + 5), withAttributes: [.font: UIFont.systemFont(ofSize: 7.5, weight: .bold), .foregroundColor: swissRed])
            ((fatura.cariUnvan ?? "Perakende Müşteri") as NSString).draw(in: CGRect(x: custX, y: y + 17, width: boxW - 12, height: 26), withAttributes: [.font: UIFont.systemFont(ofSize: 9, weight: .bold), .foregroundColor: blackInk])
            let custMeta = "Vade: \(fatura.vadeTarihi ?? "-")\nDurum: \(fatura.durum)\nAçıklama: \(fatura.aciklama ?? "-")"
            (custMeta as NSString).draw(in: CGRect(x: custX, y: y + 44, width: boxW - 12, height: 34), withAttributes: [.font: UIFont.systemFont(ofSize: 7.5), .foregroundColor: mutedInk])

            y += boxH + 12

            // 3. Kalemler Tablosu (Siyah Başlık + Zebra Satırlar)
            let tblHeaderH: CGFloat = 22
            headerBg.setFill()
            UIBezierPath(rect: CGRect(x: margin, y: y, width: contentW, height: tblHeaderH)).fill()

            let hAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 8, weight: .bold), .foregroundColor: UIColor.white]
            ("ÜRÜN / AÇIKLAMA" as NSString).draw(at: CGPoint(x: margin + 6, y: y + 6), withAttributes: hAttrs)
            ("MİKTAR" as NSString).draw(at: CGPoint(x: margin + 265, y: y + 6), withAttributes: hAttrs)
            ("B.FİYAT" as NSString).draw(at: CGPoint(x: margin + 335, y: y + 6), withAttributes: hAttrs)
            ("KDV" as NSString).draw(at: CGPoint(x: margin + 405, y: y + 6), withAttributes: hAttrs)
            ("TUTAR" as NSString).draw(at: CGPoint(x: margin + 455, y: y + 6), withAttributes: hAttrs)
            y += tblHeaderH

            let rowAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 8), .foregroundColor: blackInk]
            let rowBoldAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 8, weight: .bold), .foregroundColor: blackInk]

            if let kalemler = fatura.kalemler {
                for (idx, item) in kalemler.enumerated() {
                    if y > pageHeight - 165 {
                        context.beginPage()
                        y = margin
                    }
                    let rowH: CGFloat = 20
                    if idx % 2 == 1 {
                        altRowBg.setFill()
                        UIBezierPath(rect: CGRect(x: margin, y: y, width: contentW, height: rowH)).fill()
                    }
                    borderGray.setStroke()
                    let linePath = UIBezierPath()
                    linePath.move(to: CGPoint(x: margin, y: y + rowH))
                    linePath.addLine(to: CGPoint(x: margin + contentW, y: y + rowH))
                    linePath.lineWidth = 0.4
                    linePath.stroke()

                    (item.stokAdi as NSString).draw(in: CGRect(x: margin + 6, y: y + 5, width: 250, height: 12), withAttributes: rowAttrs)
                    ("\(String(format: "%.2f", item.miktar)) \(item.birim ?? "Adet")" as NSString).draw(at: CGPoint(x: margin + 265, y: y + 5), withAttributes: rowAttrs)
                    (AppFormatters.money(item.birimFiyat) as NSString).draw(at: CGPoint(x: margin + 335, y: y + 5), withAttributes: rowAttrs)
                    ("%\(Int(item.kdvOrani))" as NSString).draw(at: CGPoint(x: margin + 405, y: y + 5), withAttributes: rowAttrs)
                    (AppFormatters.money(item.toplamTutar) as NSString).draw(at: CGPoint(x: margin + 455, y: y + 5), withAttributes: rowBoldAttrs)
                    y += rowH
                }
            }

            // 4. Alt Banka Bilgileri & Dip Toplamlar (Sayfa altı)
            let footerY = max(y + 20, pageHeight - 145)
            let bankBox = CGRect(x: margin, y: footerY, width: 325, height: 105)
            borderGray.setStroke()
            let bankPath = UIBezierPath(rect: bankBox)
            bankPath.lineWidth = 0.6
            bankPath.stroke()

            ("BANKA BİLGİLERİ & IBANLAR" as NSString).draw(at: CGPoint(x: margin + 6, y: footerY + 5), withAttributes: [.font: UIFont.systemFont(ofSize: 7.5, weight: .bold), .foregroundColor: swissRed])
            let bankInfo = """
            BANKA ADI: KUVEYTTÜRK • TEKSTİLKENT ŞUBE (KOD: 485) • SWIFT: KTEFTRSXXX
            BANKA ADRESİ: Oruçreis Mah. Tekstilkent Cad. Tekstilkent Tic. Mrk. Çarşı Blok No:10-U/Z-02-03-04 ESENLER / İstanbul
            VAKIFBANK TL       : TR 47 0001 5001 5800 7388 9496 36
            GARANTİ BANKASI TL : TR 71 0006 2000 4170 0006 2882 93
            KUVEYTTÜRK TL      : TR 34 0020 5000 0998 0123 4000 01
            VAKIFKATILIM       : TR 72 0021 0000 0014 4353 9000 01
            """
            (bankInfo as NSString).draw(in: CGRect(x: margin + 6, y: footerY + 18, width: 313, height: 82), withAttributes: [.font: UIFont.systemFont(ofSize: 6.8), .foregroundColor: blackInk])

            let totalsX = margin + 335
            let totalsW = contentW - 335
            let totalsBox = CGRect(x: totalsX, y: footerY, width: totalsW, height: 105)
            altRowBg.setFill()
            UIBezierPath(rect: totalsBox).fill()
            UIColor.black.setStroke()
            let tStroke = UIBezierPath(rect: totalsBox)
            tStroke.lineWidth = 0.6
            tStroke.stroke()

            ("Ara Toplam: \(AppFormatters.money(fatura.araToplam))" as NSString).draw(at: CGPoint(x: totalsX + 10, y: footerY + 12), withAttributes: [.font: UIFont.systemFont(ofSize: 8.5), .foregroundColor: blackInk])
            ("İskonto: \(AppFormatters.money(fatura.iskontoToplami))" as NSString).draw(at: CGPoint(x: totalsX + 10, y: footerY + 30), withAttributes: [.font: UIFont.systemFont(ofSize: 8.5), .foregroundColor: blackInk])
            ("KDV Toplamı: \(AppFormatters.money(fatura.kdvToplami))" as NSString).draw(at: CGPoint(x: totalsX + 10, y: footerY + 48), withAttributes: [.font: UIFont.systemFont(ofSize: 8.5), .foregroundColor: blackInk])
            swissRed.setFill()
            UIBezierPath(rect: CGRect(x: totalsX + 10, y: footerY + 67, width: totalsW - 20, height: 1)).fill()
            ("GENEL TOPLAM:" as NSString).draw(at: CGPoint(x: totalsX + 10, y: footerY + 73), withAttributes: [.font: UIFont.systemFont(ofSize: 8, weight: .bold), .foregroundColor: mutedInk])
            (AppFormatters.money(fatura.genelToplam) as NSString).draw(at: CGPoint(x: totalsX + 10, y: footerY + 86), withAttributes: [.font: UIFont.systemFont(ofSize: 12, weight: .black), .foregroundColor: swissRed])
        }

        return data
    }
    
    public func generateTeklifPDF(
        teklif: Teklif,
        kalemler: [TeklifKalem],
        cari: CariKart?,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) -> Data? {
        let dummyFatura = Fatura(
            id: teklif.id,
            faturaNo: teklif.teklifNo,
            faturaTuru: "Teklif",
            cariId: teklif.cariId,
            cariUnvan: teklif.cariUnvan ?? cari?.unvan,
            tarih: teklif.tarih,
            vadeTarihi: teklif.gecerlilikTarihi,
            araToplam: teklif.araToplam,
            kdvToplami: teklif.kdvToplami,
            iskontoToplami: 0,
            genelToplam: teklif.genelToplam,
            kalemler: kalemler.map { FaturaKalem(stokId: $0.stokId, stokKodu: $0.stokKodu, stokAdi: $0.stokAdi, miktar: $0.miktar, birim: $0.birim ?? "Adet", birimFiyat: $0.birimFiyat, kdvOrani: $0.kdvOrani, toplamTutar: $0.toplamTutar) }
        )
        return generateFaturaPDF(fatura: dummyFatura, firma: firma)
    }
    
    public func generateSiparisPDF(
        siparis: Siparis,
        kalemler: [SiparisKalem],
        cari: CariKart?,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) -> Data? {
        let pageSettings = resolvedPageSettings(for: .siparis, firma: firma)
        let isA5 = pageSettings.size.uppercased() == "A5"
        let isLandscape = pageSettings.orientation.lowercased() == "landscape" || pageSettings.orientation.lowercased() == "yatay"
        let baseW: CGFloat = isA5 ? 419.5 : 595.2
        let baseH: CGFloat = isA5 ? 595.2 : 841.8
        let pageWidth: CGFloat = isLandscape ? baseH : baseW
        let pageHeight: CGFloat = isLandscape ? baseW : baseH
        let margin: CGFloat = 14.17 // 0.5 cm QuestPDF exact margin
        let contentW = pageWidth - (margin * 2)

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator: "Ermay Muhasebe Mobil",
            kCGPDFContextAuthor: firma.firmaAdi,
            kCGPDFContextTitle: "Sipariş - \(siparis.siparisNo)"
        ] as [String: Any]

        let trCulture = Locale(identifier: "tr_TR")
        let borderLight = UIColor(red: 226/255, green: 232/255, blue: 240/255, alpha: 1.0)
        let bgSlate = UIColor(red: 248/255, green: 250/255, blue: 252/255, alpha: 1.0)
        let mutedSlate = UIColor(red: 100/255, green: 116/255, blue: 139/255, alpha: 1.0)
        let darkSlate = UIColor(red: 30/255, green: 41/255, blue: 59/255, alpha: 1.0)

        let logoInfo = currentLogoPayload(for: .siparis, firma: firma)
        var siparisLogo: UIImage? = nil
        if logoInfo.showLogo, let b64 = logoInfo.logoBase64,
           let imgData = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) {
            siparisLogo = UIImage(data: imgData)
        }

        let displayTarih = formatMusteriTakipDisplayDate(siparis.tarih, includeTime: false)
        let colWidths: [CGFloat] = [
            24,
            contentW * 0.36,
            contentW * 0.19,
            contentW * 0.19,
            contentW - 24 - (contentW * 0.36) - (contentW * 0.19) - (contentW * 0.19)
        ]

        func drawSiparisHeader(in pageRect: CGRect) -> CGFloat {
            var y = margin
            let rightPara = NSMutableParagraphStyle()
            rightPara.alignment = .right
            ("TARİH: \(displayTarih)" as NSString).draw(
                in: CGRect(x: margin, y: y, width: contentW, height: 12),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 8), .foregroundColor: darkSlate, .paragraphStyle: rightPara]
            )
            y += 14

            let boxH: CGFloat = 62
            let cariBoxW = contentW * 0.48
            let cariRect = CGRect(x: margin, y: y, width: cariBoxW, height: boxH)
            bgSlate.setFill()
            UIBezierPath(rect: cariRect).fill()
            borderLight.setStroke()
            let cbPath = UIBezierPath(rect: cariRect)
            cbPath.lineWidth = 0.5
            cbPath.stroke()

            let custName = (siparis.cariUnvan ?? cari?.unvan ?? "").uppercased(with: trCulture)
            (custName as NSString).draw(
                in: CGRect(x: margin + 8, y: y + 6, width: cariBoxW - 16, height: 14),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 9), .foregroundColor: UIColor.black]
            )
            var detailLines: [String] = []
            if let vkn = cari?.vergiNo, !vkn.isEmpty {
                detailLines.append("VKN/TC: \(vkn)")
            }
            if let adr = cari?.adres, !adr.isEmpty {
                detailLines.append(adr)
            }
            if !detailLines.isEmpty {
                (detailLines.joined(separator: "\n") as NSString).draw(
                    in: CGRect(x: margin + 8, y: y + 22, width: cariBoxW - 16, height: 34),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 7), .foregroundColor: mutedSlate]
                )
            }

            if let logoImg = siparisLogo {
                let maxW = contentW * 0.36
                let maxH: CGFloat = 48
                let aspect = logoImg.size.width / max(logoImg.size.height, 1)
                var drawH = maxH
                var drawW = drawH * aspect
                if drawW > maxW {
                    drawW = maxW
                    drawH = drawW / max(aspect, 0.1)
                }
                let logoX = pageWidth - margin - drawW
                let logoY = y + (boxH - drawH) / 2
                logoImg.draw(in: CGRect(x: logoX, y: logoY, width: drawW, height: drawH))
            }

            return y + boxH + 10
        }

        func drawTableHeader(at y: CGFloat) -> CGFloat {
            let hdrH: CGFloat = 22
            let headers = ["#", "ÜRÜN / HİZMET", "MİKTAR", "MİKTAR AÇIKLAMASI", "AÇIKLAMA"]
            var cx = margin
            for (idx, h) in headers.enumerated() {
                let cellRect = CGRect(x: cx, y: y, width: colWidths[idx], height: hdrH)
                UIColor.black.setStroke()
                let path = UIBezierPath(rect: cellRect)
                path.lineWidth = 0.5
                path.stroke()
                (h as NSString).draw(
                    in: CGRect(x: cx + 4, y: y + 6, width: colWidths[idx] - 8, height: 12),
                    withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.5), .foregroundColor: UIColor.black]
                )
                cx += colWidths[idx]
            }
            return y + hdrH
        }

        func drawFooter() {
            ("ERMAY TEKNİK TEKSTİL | www.ermaysanayi.com" as NSString).draw(
                at: CGPoint(x: margin, y: pageHeight - margin - 10),
                withAttributes: [.font: UIFont.systemFont(ofSize: 7), .foregroundColor: UIColor(white: 0.6, alpha: 1.0)]
            )
        }

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight), format: format)
        return renderer.pdfData { context in
            context.beginPage()
            var y = drawSiparisHeader(in: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
            y = drawTableHeader(at: y)
            drawFooter()

            let fmtNum = NumberFormatter()
            fmtNum.locale = trCulture
            fmtNum.numberStyle = .decimal
            fmtNum.minimumFractionDigits = 1
            fmtNum.maximumFractionDigits = 1

            for (idx, item) in kalemler.enumerated() {
                let qtyStr = "\(fmtNum.string(from: NSNumber(value: item.miktar)) ?? String(format: "%.1f", item.miktar)) \(item.birim ?? "")"
                let descText = item.stokAdi.uppercased(with: trCulture)
                let noteText = item.aciklama ?? ""
                let prodRect = (descText as NSString).boundingRect(
                    with: CGSize(width: colWidths[1] - 8, height: 80),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: UIFont.boldSystemFont(ofSize: 8)],
                    context: nil
                )
                let rowH = max(20, ceil(prodRect.height) + (noteText.isEmpty ? 8 : 18))

                if y + rowH > pageHeight - margin - 24 {
                    context.beginPage()
                    y = drawSiparisHeader(in: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
                    y = drawTableHeader(at: y)
                    drawFooter()
                }

                let cellTexts = ["\(idx + 1)", descText, qtyStr, "", noteText]
                var cx = margin
                for colIdx in 0..<5 {
                    let cellRect = CGRect(x: cx, y: y, width: colWidths[colIdx], height: rowH)
                    UIColor.black.setStroke()
                    let path = UIBezierPath(rect: cellRect)
                    path.lineWidth = 0.6
                    path.stroke()

                    if colIdx == 1 {
                        (descText as NSString).draw(
                            in: CGRect(x: cx + 4, y: y + 4, width: colWidths[colIdx] - 8, height: ceil(prodRect.height) + 2),
                            withAttributes: [.font: UIFont.boldSystemFont(ofSize: 8), .foregroundColor: UIColor.black]
                        )
                        if !noteText.isEmpty {
                            (noteText as NSString).draw(
                                in: CGRect(x: cx + 4, y: y + 5 + ceil(prodRect.height), width: colWidths[colIdx] - 8, height: 10),
                                withAttributes: [.font: UIFont.italicSystemFont(ofSize: 6.8), .foregroundColor: mutedSlate]
                            )
                        }
                    } else {
                        (cellTexts[colIdx] as NSString).draw(
                            in: CGRect(x: cx + 4, y: y + 4, width: colWidths[colIdx] - 8, height: rowH - 8),
                            withAttributes: [.font: UIFont.systemFont(ofSize: 8), .foregroundColor: UIColor.black]
                        )
                    }
                    cx += colWidths[colIdx]
                }
                y += rowH
            }

            let rawNotes = !(siparis.pdfNotlar ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? (siparis.pdfNotlar ?? "")
                : (siparis.aciklama ?? "")
            let cleanedNotes = rawNotes
                .replacingOccurrences(of: "(Siparişten Dönüştürüldü)", with: "", options: .caseInsensitive)
                .replacingOccurrences(of: "(Tekliften Dönüştürüldü)", with: "", options: .caseInsensitive)
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if !cleanedNotes.isEmpty {
                if y + 36 > pageHeight - margin - 20 {
                    context.beginPage()
                    y = drawSiparisHeader(in: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight))
                    drawFooter()
                }
                y += 12
                ("NOTLAR:" as NSString).draw(
                    at: CGPoint(x: margin, y: y),
                    withAttributes: [.font: UIFont.boldSystemFont(ofSize: 9), .foregroundColor: UIColor.black]
                )
                (cleanedNotes as NSString).draw(
                    in: CGRect(x: margin, y: y + 13, width: contentW, height: 60),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 8), .foregroundColor: UIColor.black]
                )
            }
        }
    }
    
    // MARK: - Swiss Audit Report PDF Engine (PdfService.Reports.cs + PdfSvgChartBuilder.cs 1:1 Parity)
    private struct SwissAuditPalette {
        let theme: ReportPdfTheme
        let accent: UIColor
        let accentDark: UIColor
        let accentSoft: UIColor
        let accentFillLight: UIColor
        let ink: UIColor
        let inkSecondary: UIColor
        let inkMuted: UIColor
        let border: UIColor
        let ruleHeavy: UIColor
        let surfaceTint: UIColor
        let positive: UIColor
        let negative: UIColor
        let neutralBar: UIColor
        let donutSlices: [UIColor]

        static func from(_ theme: ReportPdfTheme) -> SwissAuditPalette {
            switch theme {
            case .auditNavy:
                return SwissAuditPalette(
                    theme: .auditNavy,
                    accent: UIColor.swissHex("#1E3A8A"),
                    accentDark: UIColor.swissHex("#172554"),
                    accentSoft: UIColor.swissHex("#DBEAFE"),
                    accentFillLight: UIColor.swissHex("#EFF6FF"),
                    ink: UIColor.swissHex("#0F172A"),
                    inkSecondary: UIColor.swissHex("#334155"),
                    inkMuted: UIColor.swissHex("#64748B"),
                    border: UIColor.swissHex("#CBD5E1"),
                    ruleHeavy: UIColor.swissHex("#0F172A"),
                    surfaceTint: UIColor.swissHex("#F8FAFC"),
                    positive: UIColor.swissHex("#15803D"),
                    negative: UIColor.swissHex("#B91C1C"),
                    neutralBar: UIColor.swissHex("#94A3B8"),
                    donutSlices: [
                        UIColor.swissHex("#1E3A8A"),
                        UIColor.swissHex("#0F172A"),
                        UIColor.swissHex("#3B82F6"),
                        UIColor.swissHex("#64748B"),
                        UIColor.swissHex("#94A3B8"),
                        UIColor.swissHex("#CBD5E1")
                    ]
                )
            case .swissRed:
                return SwissAuditPalette(
                    theme: .swissRed,
                    accent: UIColor.swissHex("#DC2626"),
                    accentDark: UIColor.swissHex("#991B1B"),
                    accentSoft: UIColor.swissHex("#FEE2E2"),
                    accentFillLight: UIColor.swissHex("#FEF2F2"),
                    ink: UIColor.swissHex("#09090B"),
                    inkSecondary: UIColor.swissHex("#27272A"),
                    inkMuted: UIColor.swissHex("#71717A"),
                    border: UIColor.swissHex("#D4D4D8"),
                    ruleHeavy: UIColor.swissHex("#09090B"),
                    surfaceTint: UIColor.swissHex("#FAFAFA"),
                    positive: UIColor.swissHex("#15803D"),
                    negative: UIColor.swissHex("#DC2626"),
                    neutralBar: UIColor.swissHex("#A1A1AA"),
                    donutSlices: [
                        UIColor.swissHex("#DC2626"),
                        UIColor.swissHex("#09090B"),
                        UIColor.swissHex("#52525B"),
                        UIColor.swissHex("#A1A1AA"),
                        UIColor.swissHex("#EF4444"),
                        UIColor.swissHex("#D4D4D8")
                    ]
                )
            }
        }
    }

    private struct AuditKpiItem {
        let label: String
        let value: String
        let subtext: String?
        let highlightPositive: Bool
        let highlightNegative: Bool
    }

    public func getReportOrientation(title: String, headers: [String]? = nil, sections: [[String: Any]]? = nil) -> Bool {
        let tr = Locale(identifier: "tr_TR")
        if let secs = sections, !secs.isEmpty {
            let hasWideTable = secs.contains { (($0["Headers"] as? [String])?.count ?? 0) >= 8 }
            if hasWideTable { return true }
            let hasDualOrExtra = secs.contains { sec in
                if let extra = sec["ExtraCharts"] as? [[String: Any]], !extra.isEmpty { return true }
                let hasBar = !(sec["ChartData"] as? [[String: Any]] ?? []).isEmpty || !(sec["SingleBarData"] as? [[String: Any]] ?? []).isEmpty
                let hasHoriz = !(sec["HorizontalBarData"] as? [[String: Any]] ?? []).isEmpty
                return hasBar && hasHoriz
            }
            if hasDualOrExtra { return true }
        }
        let lower = title.lowercased(with: tr)
        if lower.contains("genel rapor paketi") ||
            lower.contains("360 derece") ||
            lower.contains("detaylı gelir ve maliyet") ||
            lower.contains("detayli gelir ve maliyet") ||
            lower.contains("aylık tahsilat ve ödeme") ||
            lower.contains("aylik tahsilat ve odeme") {
            return true
        }
        if let h = headers, h.count >= 8 {
            return true
        }
        return false
    }

    private func cleanReportTitle(_ title: String?) -> String {
        guard let raw = title?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "MALİ RAPOR"
        }
        let prefixes = [
            "ERMAY MUHASEBE - ",
            "ERMAY MUHASEBE — ",
            "ERMAY MUHASEBE – ",
            "ERMAY MUHASEBE: ",
            "ERMAY MUHASEBE-",
            "ERMAY MUHASEBE "
        ]
        var cleaned = raw
        let upper = raw.uppercased(with: Locale(identifier: "tr_TR"))
        for prefix in prefixes {
            if upper.hasPrefix(prefix) {
                cleaned = String(raw.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                break
            }
        }
        return cleaned.isEmpty ? "MALİ RAPOR" : cleaned
    }

    private func buildAuditDocumentCode(title: String) -> String {
        var hash: Int32 = 17
        let src = title.isEmpty ? "RPR" : title
        for u in src.utf16 {
            hash = hash &* 31 &+ Int32(u)
        }
        let code = abs(Int(hash) % 9000) + 1000
        let yr = activeReportYear
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "MMdd"
        return "AUD-\(yr)\(fmt.string(from: Date()))-\(code)"
    }

    private func loadReportLogoImage() -> UIImage? {
        let logoInfo = currentLogoPayload(for: .raporlar)
        guard logoInfo.showLogo,
              let pureB64 = logoInfo.logoBase64,
              !pureB64.isEmpty,
              let data = Data(base64Encoded: pureB64, options: .ignoreUnknownCharacters) else { return nil }
        return UIImage(data: data)
    }

    private func formatCompactValue(_ value: Double) -> String {
        let absVal = abs(value)
        let sign = value < 0 ? "-" : ""
        let trFmt = NumberFormatter()
        trFmt.locale = Locale(identifier: "tr_TR")
        trFmt.minimumFractionDigits = 0
        trFmt.maximumFractionDigits = 1
        if absVal >= 1_000_000_000 {
            let s = trFmt.string(from: NSNumber(value: absVal / 1_000_000_000)) ?? String(format: "%.1f", absVal / 1_000_000_000)
            return "\(sign)\(s) Mr"
        }
        if absVal >= 1_000_000 {
            let s = trFmt.string(from: NSNumber(value: absVal / 1_000_000)) ?? String(format: "%.1f", absVal / 1_000_000)
            return "\(sign)\(s) Mn"
        }
        if absVal >= 1_000 {
            let s = trFmt.string(from: NSNumber(value: absVal / 1_000)) ?? String(format: "%.1f", absVal / 1_000)
            return "\(sign)\(s) B"
        }
        return "\(sign)\(Int(absVal.rounded()))"
    }

    private func formatKpiValue(label: String, actual: Double) -> String {
        let tr = Locale(identifier: "tr_TR")
        let l = label.lowercased(with: tr)
        let fmt = NumberFormatter()
        fmt.locale = tr
        fmt.numberStyle = .decimal
        if l.contains("miktar") || l.contains("adet") || l.contains("sayı") || l.contains("sayisi") || l.contains("sayısı") || l.contains("kayıt") || l.contains("kayit") || l.contains("gün") || l.contains("gun") {
            fmt.maximumFractionDigits = 0
            return fmt.string(from: NSNumber(value: actual)) ?? String(format: "%.0f", actual)
        }
        if l.contains("oran") || l.contains("%") || l.contains("yüzde") || l.contains("marj") {
            fmt.minimumFractionDigits = 1
            fmt.maximumFractionDigits = 1
            let n = fmt.string(from: NSNumber(value: actual)) ?? String(format: "%.1f", actual)
            return "%\(n)"
        }
        fmt.maximumFractionDigits = 0
        let n = fmt.string(from: NSNumber(value: actual)) ?? String(format: "%.0f", actual)
        return "₺\(n)"
    }

    private func stripDateParentheses(_ text: String) -> String {
        let pattern = #"\s*\(\s*\d{2}\.\d{2}\.\d{4}\s*-\s*\d{2}\.\d{2}\.\d{4}\s*\)\s*"#
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let range = NSRange(text.startIndex..., in: text)
            return regex.stringByReplacingMatches(in: text, range: range, withTemplate: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func truncateLabel(_ text: String, maxLen: Int) -> String {
        let clean = stripDateParentheses(text)
        guard clean.count > maxLen, maxLen > 1 else { return clean }
        return String(clean.prefix(maxLen - 1)) + "…"
    }

    private func isNumericColumnHeader(_ headerLower: String) -> Bool {
        let keys = [
            "borç", "borc", "alacak", "bakiye", "tutar", "fiyat", "ortalama", "toplam",
            "miktar", "adet", "sayı", "sayisi", "sayısı", "hedef", "gerçekleşen",
            "gerceklesen", "fark", "kâr", "kar", "maliyet", "ciro", "gelir", "gider", "oran", "%"
        ]
        return keys.contains { headerLower.contains($0) }
    }

    private func isCenterColumnHeader(_ headerLower: String) -> Bool {
        if headerLower == "no" || headerLower == "no." || headerLower == "sıra" ||
            headerLower == "sira" || headerLower == "sıra no" || headerLower == "sira no" ||
            headerLower == "#" || headerLower == "durum" || headerLower == "sınıf" || headerLower == "sinif" {
            return true
        }
        return headerLower.contains("tarih") || headerLower.contains("vade")
    }

    private func isSummaryTotalRow(_ rowData: [String]) -> Bool {
        guard let firstNonEmpty = rowData.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?
            .trimmingCharacters(in: .whitespacesAndNewlines) else {
            return false
        }
        let up = firstNonEmpty.trimmingCharacters(in: CharacterSet(charactersIn: ":")).trimmingCharacters(in: .whitespacesAndNewlines).uppercased(with: Locale(identifier: "tr_TR"))
        return up == "TOPLAM"
            || up == "GENEL TOPLAM"
            || up == "ARA TOPLAM"
            || up == "NET TOPLAM"
            || up == "DÖNEM TOPLAMI"
            || up.hasPrefix("GENEL TOPLAM ")
            || up.hasPrefix("ARA TOPLAM ")
    }

    @discardableResult
    private func drawSwissAuditHeader(
        pageWidth: CGFloat,
        margin: CGFloat,
        title: String,
        subtitle: String?,
        docCode: String,
        metaLine: String?,
        palette: SwissAuditPalette
    ) -> CGFloat {
        let tr = Locale(identifier: "tr_TR")
        let yearStr = String(format: "%04d", activeReportYear)
        let topDigits = String(yearStr.prefix(2))
        let botDigits = String(yearStr.suffix(2))
        let cleanTitle = cleanReportTitle(title).uppercased(with: tr)

        let topY = margin
        let usableW = pageWidth - margin * 2
        let yearBoxW: CGFloat = 48
        let metaBoxW: CGFloat = 174
        let leftCenterW = usableW - metaBoxW - 12

        // 2x2 Fiscal Year Block
        let yearFont = UIFont.systemFont(ofSize: 21, weight: .heavy)
        let yearPara = NSMutableParagraphStyle()
        yearPara.alignment = .center
        let yearAttrs: [NSAttributedString.Key: Any] = [
            .font: yearFont,
            .foregroundColor: palette.accent,
            .paragraphStyle: yearPara
        ]
        (topDigits as NSString).draw(in: CGRect(x: margin, y: topY + 1, width: yearBoxW - 8, height: 22), withAttributes: yearAttrs)
        (botDigits as NSString).draw(in: CGRect(x: margin, y: topY + 21, width: yearBoxW - 8, height: 22), withAttributes: yearAttrs)

        // Vertical Accent Divider
        palette.accent.setStroke()
        let vLine = UIBezierPath()
        vLine.move(to: CGPoint(x: margin + yearBoxW, y: topY + 2))
        vLine.addLine(to: CGPoint(x: margin + yearBoxW, y: topY + 44))
        vLine.lineWidth = 1.6
        vLine.stroke()

        // Optional Logo + Title & Subtitle
        let contentLeftX = margin + yearBoxW + 12
        let contentMaxW = max(leftCenterW - yearBoxW - 12, 120)
        var titleX = contentLeftX
        var titleMaxW = contentMaxW
        var logoBottomY: CGFloat = 0
        var hasLogo = false
        if let logoImg = loadReportLogoImage() {
            hasLogo = true
            let maxLogoW: CGFloat = 86
            let maxLogoH: CGFloat = 34
            let aspect = logoImg.size.width / max(logoImg.size.height, 1)
            var drawW = maxLogoW
            var drawH = drawW / max(aspect, 0.1)
            if drawH > maxLogoH {
                drawH = maxLogoH
                drawW = drawH * aspect
            }
            let logoY = topY + (44 - drawH) / 2
            logoImg.draw(in: CGRect(x: contentLeftX, y: logoY, width: drawW, height: drawH))
            logoBottomY = logoY + drawH
            titleX = contentLeftX + drawW + 10
            titleMaxW = max(contentMaxW - (drawW + 10), 100)
        }

        let titleFont = UIFont.systemFont(ofSize: 15, weight: .heavy)
        let titleRect = (cleanTitle as NSString).boundingRect(
            with: CGSize(width: titleMaxW, height: 44),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: titleFont],
            context: nil
        )
        let titleH = ceil(titleRect.height)
        let titleTopY = hasLogo ? topY + max(2, (44 - titleH) / 2) : (topY + 2)
        (cleanTitle as NSString).draw(
            in: CGRect(x: titleX, y: titleTopY, width: titleMaxW, height: titleH + 2),
            withAttributes: [.font: titleFont, .foregroundColor: palette.ink]
        )

        var leftBottomY = max(titleTopY + titleH + 4, logoBottomY)
        if let sub = subtitle, !sub.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let subFont = UIFont.systemFont(ofSize: 8.2, weight: .regular)
            let subRect = (sub as NSString).boundingRect(
                with: CGSize(width: contentMaxW, height: 30),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: subFont],
                context: nil
            )
            (sub as NSString).draw(
                in: CGRect(x: contentLeftX, y: leftBottomY + 2, width: contentMaxW, height: ceil(subRect.height) + 2),
                withAttributes: [.font: subFont, .foregroundColor: palette.inkSecondary]
            )
            leftBottomY += ceil(subRect.height) + 5
        }

        // Right Audit Metadata Column
        let rightX = pageWidth - margin - metaBoxW
        let docText = "BELGE NO: \(docCode)"
        let docFont = UIFont.boldSystemFont(ofSize: 7.0)
        let docSize = (docText as NSString).size(withAttributes: [.font: docFont])
        let badgeW = min(metaBoxW, docSize.width + 12)
        let badgeRect = CGRect(x: pageWidth - margin - badgeW, y: topY + 2, width: badgeW, height: 14)
        palette.accentSoft.setFill()
        UIBezierPath(rect: badgeRect).fill()
        (docText as NSString).draw(
            in: CGRect(x: badgeRect.minX + 6, y: badgeRect.minY + 2.5, width: badgeW - 12, height: 11),
            withAttributes: [.font: docFont, .foregroundColor: palette.accentDark]
        )

        let nowFmt = DateFormatter()
        nowFmt.dateFormat = "dd.MM.yyyy HH:mm"
        let rightPara = NSMutableParagraphStyle()
        rightPara.alignment = .right
        let dateStr = "Düzenleme: \(nowFmt.string(from: Date()))"
        (dateStr as NSString).draw(
            in: CGRect(x: rightX, y: topY + 20, width: metaBoxW, height: 12),
            withAttributes: [.font: UIFont.systemFont(ofSize: 7.5), .foregroundColor: palette.inkSecondary, .paragraphStyle: rightPara]
        )

        var rightBottomY = topY + 33
        if let meta = metaLine, !meta.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            (meta as NSString).draw(
                in: CGRect(x: rightX, y: topY + 33, width: metaBoxW, height: 12),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.5), .foregroundColor: palette.ink, .paragraphStyle: rightPara]
            )
            rightBottomY = topY + 46
        }

        let headerBottomY = max(topY + 48, max(leftBottomY, rightBottomY)) + 6

        // Swiss Heavy Main Line + Thin Accent Line
        palette.ruleHeavy.setStroke()
        let heavyRule = UIBezierPath()
        heavyRule.move(to: CGPoint(x: margin, y: headerBottomY))
        heavyRule.addLine(to: CGPoint(x: pageWidth - margin, y: headerBottomY))
        heavyRule.lineWidth = 2.2
        heavyRule.stroke()

        palette.accent.setStroke()
        let thinRule = UIBezierPath()
        thinRule.move(to: CGPoint(x: margin, y: headerBottomY + 2.8))
        thinRule.addLine(to: CGPoint(x: pageWidth - margin, y: headerBottomY + 2.8))
        thinRule.lineWidth = 0.8
        thinRule.stroke()

        return headerBottomY + 12
    }

    private func drawAuditSectionHeader(
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        sectionNumber: String,
        sectionTitle: String,
        description: String?,
        palette: SwissAuditPalette
    ) -> CGFloat {
        let tr = Locale(identifier: "tr_TR")
        let numFont = UIFont.systemFont(ofSize: 10.5, weight: .heavy)
        let titleFont = UIFont.systemFont(ofSize: 10.5, weight: .heavy)
        (sectionNumber as NSString).draw(at: CGPoint(x: x, y: y), withAttributes: [.font: numFont, .foregroundColor: palette.accent])
        (sectionTitle.uppercased(with: tr) as NSString).draw(
            in: CGRect(x: x + 34, y: y, width: width - 34, height: 15),
            withAttributes: [.font: titleFont, .foregroundColor: palette.ink]
        )

        var nextY = y + 16
        palette.ruleHeavy.setStroke()
        let line = UIBezierPath()
        line.move(to: CGPoint(x: x, y: nextY))
        line.addLine(to: CGPoint(x: x + width, y: nextY))
        line.lineWidth = 1.0
        line.stroke()
        nextY += 3

        if let desc = description, !desc.isEmpty {
            let descFont = UIFont.systemFont(ofSize: 7.8)
            (desc as NSString).draw(
                in: CGRect(x: x, y: nextY, width: width, height: 13),
                withAttributes: [.font: descFont, .foregroundColor: palette.inkMuted]
            )
            nextY += 13
        }
        return nextY + 5
    }

    private func drawAuditKpiStrip(
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        items: [AuditKpiItem],
        palette: SwissAuditPalette
    ) -> CGFloat {
        let visible = Array(items.prefix(4))
        guard !visible.isEmpty else { return y }
        let tr = Locale(identifier: "tr_TR")
        let hasSub = visible.contains { ($0.subtext ?? "").isEmpty == false }
        let boxH: CGFloat = hasSub ? 50 : 39
        let colW = width / CGFloat(visible.count)

        let boxRect = CGRect(x: x, y: y, width: width, height: boxH)
        palette.surfaceTint.setFill()
        UIBezierPath(rect: boxRect).fill()

        palette.border.setStroke()
        let topLine = UIBezierPath()
        topLine.move(to: CGPoint(x: x, y: y))
        topLine.addLine(to: CGPoint(x: x + width, y: y))
        topLine.lineWidth = 1.2
        topLine.stroke()

        let botLine = UIBezierPath()
        botLine.move(to: CGPoint(x: x, y: y + boxH))
        botLine.addLine(to: CGPoint(x: x + width, y: y + boxH))
        botLine.lineWidth = 0.8
        botLine.stroke()

        for (idx, item) in visible.enumerated() {
            let cx = x + CGFloat(idx) * colW
            if idx < visible.count - 1 {
                palette.border.setStroke()
                let div = UIBezierPath()
                div.move(to: CGPoint(x: cx + colW, y: y))
                div.addLine(to: CGPoint(x: cx + colW, y: y + boxH))
                div.lineWidth = 0.7
                div.stroke()
            }

            (item.label.uppercased(with: tr) as NSString).draw(
                in: CGRect(x: cx + 10, y: y + 7, width: colW - 20, height: 10),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 6.8), .foregroundColor: palette.inkMuted]
            )
            let valColor = item.highlightNegative ? palette.negative : (item.highlightPositive ? palette.positive : palette.ink)
            (item.value as NSString).draw(
                in: CGRect(x: cx + 10, y: y + 18, width: colW - 20, height: 17),
                withAttributes: [.font: UIFont.systemFont(ofSize: 12.2, weight: .heavy), .foregroundColor: valColor]
            )
            if let sub = item.subtext, !sub.isEmpty {
                (sub as NSString).draw(
                    in: CGRect(x: cx + 10, y: y + 36, width: colW - 20, height: 11),
                    withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.0), .foregroundColor: palette.accent]
                )
            }
        }
        return y + boxH + 10
    }

    // MARK: - 4 CoreGraphics Vector Charts (PdfSvgChartBuilder.cs 1:1 Parity)
    private func drawChartContainer(
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        height: CGFloat,
        number: String,
        title: String,
        palette: SwissAuditPalette,
        drawContent: (CGRect) -> Void
    ) {
        let tr = Locale(identifier: "tr_TR")
        let boxRect = CGRect(x: x, y: y, width: width, height: height)
        UIColor.white.setFill()
        UIBezierPath(rect: boxRect).fill()
        palette.border.setStroke()
        let border = UIBezierPath(rect: boxRect)
        border.lineWidth = 0.6
        border.stroke()

        (number as NSString).draw(
            at: CGPoint(x: x + 8, y: y + 7),
            withAttributes: [.font: UIFont.systemFont(ofSize: 7.5, weight: .heavy), .foregroundColor: palette.accent]
        )
        (title.uppercased(with: tr) as NSString).draw(
            in: CGRect(x: x + 34, y: y + 7, width: width - 42, height: 12),
            withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.5), .foregroundColor: palette.ink]
        )
        let innerRect = CGRect(x: x + 6, y: y + 20, width: width - 12, height: height - 26)
        drawContent(innerRect)
    }

    // Chart #1: Smooth Area / Line
    private func drawSmoothAreaChart(
        in rect: CGRect,
        points: [(label: String, actual: Double, target: Double?)],
        palette: SwissAuditPalette,
        actualLegend: String = "Gerçekleşen",
        targetLegend: String? = nil
    ) {
        let list = points.filter { !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !list.isEmpty else {
            drawEmptyChartPlaceholder("Veri bulunamadı", in: rect, palette: palette)
            return
        }

        let padL: CGFloat = 46, padR: CGFloat = 14, padT: CGFloat = 20, padB: CGFloat = 26
        let plotW = max(rect.width - padL - padR, 20)
        let plotH = max(rect.height - padT - padB, 20)
        let originX = rect.minX + padL
        let originY = rect.minY + padT

        let hasTarget = list.contains { ($0.target ?? 0) > 0 }
        var rawMax = list.map { max($0.actual, $0.target ?? 0) }.max() ?? 100
        let rawMin = min(0.0, list.map { min($0.actual, $0.target ?? 0) }.min() ?? 0.0)
        if rawMax <= rawMin { rawMax = rawMin + 100.0 }
        let maxVal = rawMax * 1.12
        let minVal = rawMin
        let span = max(1e-6, maxVal - minVal)

        func xAt(_ i: Int) -> CGFloat {
            if list.count == 1 { return originX + plotW / 2.0 }
            return originX + (plotW * CGFloat(i)) / CGFloat(list.count - 1)
        }
        func yAt(_ v: Double) -> CGFloat {
            let norm = (v - minVal) / span
            return originY + plotH - CGFloat(norm) * plotH
        }

        // Top-right legend
        let legRight = rect.maxX - padR
        if hasTarget, let tLeg = targetLegend, !tLeg.isEmpty {
            palette.inkMuted.setStroke()
            let tLine = UIBezierPath()
            tLine.move(to: CGPoint(x: legRight - 146, y: rect.minY + 9))
            tLine.addLine(to: CGPoint(x: legRight - 130, y: rect.minY + 9))
            tLine.setLineDash([3, 2], count: 2, phase: 0)
            tLine.lineWidth = 1.4
            tLine.stroke()
            (tLeg as NSString).draw(at: CGPoint(x: legRight - 126, y: rect.minY + 4), withAttributes: [.font: UIFont.systemFont(ofSize: 7.5), .foregroundColor: palette.inkMuted])
        }
        palette.accent.setStroke()
        let aLine = UIBezierPath()
        aLine.move(to: CGPoint(x: legRight - 72, y: rect.minY + 9))
        aLine.addLine(to: CGPoint(x: legRight - 56, y: rect.minY + 9))
        aLine.lineWidth = 2.0
        aLine.stroke()
        (actualLegend as NSString).draw(at: CGPoint(x: legRight - 52, y: rect.minY + 4), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.5), .foregroundColor: palette.ink])

        // 4 Horizontal Grid Ticks
        let rightPara = NSMutableParagraphStyle()
        rightPara.alignment = .right
        for t in 0...4 {
            let frac = Double(t) / 4.0
            let gy = originY + plotH - CGFloat(frac) * plotH
            let val = minVal + frac * span
            (t == 0 ? palette.ink : palette.border).setStroke()
            let grid = UIBezierPath()
            grid.move(to: CGPoint(x: originX, y: gy))
            grid.addLine(to: CGPoint(x: rect.maxX - padR, y: gy))
            grid.lineWidth = t == 0 ? 1.0 : 0.7
            if t > 0 { grid.setLineDash([2, 3], count: 2, phase: 0) }
            grid.stroke()

            (formatCompactValue(val) as NSString).draw(
                in: CGRect(x: rect.minX, y: gy - 5, width: padL - 5, height: 11),
                withAttributes: [.font: UIFont.systemFont(ofSize: 7.2), .foregroundColor: palette.inkMuted, .paragraphStyle: rightPara]
            )
        }

        let pts = list.enumerated().map { (idx, p) in CGPoint(x: xAt(idx), y: yAt(p.actual)) }
        let baseY = min(max(yAt(0), originY), originY + plotH)

        if pts.count == 1 {
            let p = pts[0]
            let barRect = CGRect(x: p.x - 16, y: p.y, width: 32, height: max(2, baseY - p.y))
            palette.accentSoft.setFill()
            UIBezierPath(rect: barRect).fill()
            palette.accent.setStroke()
            let bBorder = UIBezierPath(rect: barRect)
            bBorder.lineWidth = 1.5
            bBorder.stroke()
            let dot = UIBezierPath(ovalIn: CGRect(x: p.x - 3.5, y: p.y - 3.5, width: 7, height: 7))
            palette.accent.setFill()
            dot.fill()
        } else {
            let linePath = buildSmoothBezierPath(pts: pts, minY: originY, maxY: originY + plotH)
            let areaPath = linePath.copy() as! UIBezierPath
            areaPath.addLine(to: CGPoint(x: pts.last!.x, y: baseY))
            areaPath.addLine(to: CGPoint(x: pts.first!.x, y: baseY))
            areaPath.close()

            palette.accentFillLight.withAlphaComponent(0.92).setFill()
            areaPath.fill()

            palette.accent.setStroke()
            linePath.lineWidth = 2.0
            linePath.lineCapStyle = .round
            linePath.lineJoinStyle = .round
            linePath.stroke()

            if hasTarget {
                let tPts = list.enumerated().map { (idx, p) in CGPoint(x: xAt(idx), y: yAt(p.target ?? 0)) }
                let tPath = buildSmoothBezierPath(pts: tPts, minY: originY, maxY: originY + plotH)
                palette.inkMuted.setStroke()
                tPath.lineWidth = 1.3
                tPath.setLineDash([4, 3], count: 2, phase: 0)
                tPath.stroke()
            }

            var maxIdx = 0
            for i in 1..<list.count where list[i].actual > list[maxIdx].actual {
                maxIdx = i
            }
            let centerPara = NSMutableParagraphStyle()
            centerPara.alignment = .center
            for i in 0..<pts.count {
                let emphasize = (i == maxIdx || i == pts.count - 1)
                let r: CGFloat = emphasize ? 3.2 : 2.1
                let circle = UIBezierPath(ovalIn: CGRect(x: pts[i].x - r, y: pts[i].y - r, width: r * 2, height: r * 2))
                (emphasize ? palette.accent : UIColor.white).setFill()
                circle.fill()
                palette.accent.setStroke()
                circle.lineWidth = 1.4
                circle.stroke()

                if emphasize || pts.count <= 6 {
                    let lblY = min(baseY - 11, max(originY + 2, pts[i].y - 12))
                    (formatCompactValue(list[i].actual) as NSString).draw(
                        in: CGRect(x: pts[i].x - 24, y: lblY, width: 48, height: 10),
                        withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.0), .foregroundColor: palette.ink, .paragraphStyle: centerPara]
                    )
                }
            }
        }

        // X-axis labels
        let step = list.count > 9 ? Int(ceil(Double(list.count) / 8.0)) : 1
        let maxChars = list.count <= 5 ? (rect.width >= 400 ? 22 : 16) : (list.count <= 8 ? 12 : 7)
        let xPara = NSMutableParagraphStyle()
        xPara.alignment = .center
        for i in 0..<list.count {
            if i % step != 0 && i != list.count - 1 { continue }
            let lbl = truncateLabel(list[i].label, maxLen: maxChars)
            (lbl as NSString).draw(
                in: CGRect(x: xAt(i) - 34, y: rect.maxY - 16, width: 68, height: 12),
                withAttributes: [.font: UIFont.systemFont(ofSize: 7.4), .foregroundColor: palette.inkSecondary, .paragraphStyle: xPara]
            )
        }
    }

    private func buildSmoothBezierPath(pts: [CGPoint], minY: CGFloat, maxY: CGFloat) -> UIBezierPath {
        let path = UIBezierPath()
        guard let first = pts.first else { return path }
        path.move(to: first)
        for i in 0..<(pts.count - 1) {
            let p0 = i > 0 ? pts[i - 1] : pts[i]
            let p1 = pts[i]
            let p2 = pts[i + 1]
            let p3 = i + 2 < pts.count ? pts[i + 2] : p2
            let cp1x = p1.x + (p2.x - p0.x) / 6.0
            let cp1y = min(max(p1.y + (p2.y - p0.y) / 6.0, minY), maxY)
            let cp2x = p2.x - (p3.x - p1.x) / 6.0
            let cp2y = min(max(p2.y - (p3.y - p1.y) / 6.0, minY), maxY)
            path.addCurve(to: p2, controlPoint1: CGPoint(x: cp1x, y: cp1y), controlPoint2: CGPoint(x: cp2x, y: cp2y))
        }
        return path
    }

    // Chart #2: Donut Ring
    private func drawDonutRingChart(
        in rect: CGRect,
        slices: [(label: String, value: Double)],
        palette: SwissAuditPalette,
        centerSubtitle: String = "TOPLAM"
    ) {
        var positive = slices.filter { $0.value > 0 }.sorted { $0.value > $1.value }
        guard !positive.isEmpty else {
            drawEmptyChartPlaceholder("Dağılım verisi yok", in: rect, palette: palette)
            return
        }
        if positive.count > 5 {
            var top5 = Array(positive.prefix(5))
            let rest = positive.dropFirst(5).reduce(0.0) { $0 + $1.value }
            if rest > 0 { top5.append(("Diğer", rest)) }
            positive = top5
        }
        let total = positive.reduce(0.0) { $0 + $1.value }
        guard total > 0 else {
            drawEmptyChartPlaceholder("Dağılım verisi yok", in: rect, palette: palette)
            return
        }

        let isWide = rect.width >= 420
        let cx = rect.minX + (isWide ? min(150, rect.width * 0.24) : 74)
        let cy = rect.midY
        let outerR = min(isWide ? 62 : 54, rect.height * 0.42)
        let innerR = outerR * 0.58

        var startAngle = -CGFloat.pi / 2.0
        for (idx, slice) in positive.enumerated() {
            let frac = slice.value / total
            let sweep = CGFloat(frac) * 2.0 * CGFloat.pi
            let color = palette.donutSlices[idx % palette.donutSlices.count]

            if positive.count == 1 || frac >= 0.999 {
                let ringPath = UIBezierPath(arcCenter: CGPoint(x: cx, y: cy), radius: (outerR + innerR) / 2.0, startAngle: 0, endAngle: 2.0 * .pi, clockwise: true)
                ringPath.lineWidth = outerR - innerR
                color.setStroke()
                ringPath.stroke()
            } else {
                let endAngle = startAngle + sweep
                let path = UIBezierPath()
                path.addArc(withCenter: CGPoint(x: cx, y: cy), radius: outerR, startAngle: startAngle, endAngle: endAngle, clockwise: true)
                path.addArc(withCenter: CGPoint(x: cx, y: cy), radius: innerR, startAngle: endAngle, endAngle: startAngle, clockwise: false)
                path.close()
                color.setFill()
                path.fill()
                UIColor.white.setStroke()
                path.lineWidth = 1.5
                path.stroke()
                startAngle = endAngle
            }
        }

        let centerPara = NSMutableParagraphStyle()
        centerPara.alignment = .center
        (formatCompactValue(total) as NSString).draw(
            in: CGRect(x: cx - innerR, y: cy - 11, width: innerR * 2, height: 15),
            withAttributes: [.font: UIFont.boldSystemFont(ofSize: 11.5), .foregroundColor: palette.ink, .paragraphStyle: centerPara]
        )
        (centerSubtitle.uppercased(with: Locale(identifier: "tr_TR")) as NSString).draw(
            in: CGRect(x: cx - innerR, y: cy + 3, width: innerR * 2, height: 10),
            withAttributes: [.font: UIFont.boldSystemFont(ofSize: 6.8), .foregroundColor: palette.inkMuted, .paragraphStyle: centerPara]
        )

        // Right-side Swiss Table Legend
        let legX = rect.minX + (isWide ? min(275, rect.width * 0.40) : 145)
        let legW = max(rect.maxX - legX - 8, 80)
        let rowH: CGFloat = 20
        let startY = max(rect.minY + 6, cy - (CGFloat(positive.count) * rowH) / 2.0)
        let rightPara = NSMutableParagraphStyle()
        rightPara.alignment = .right

        for (idx, slice) in positive.enumerated() {
            let ry = startY + CGFloat(idx) * rowH
            let color = palette.donutSlices[idx % palette.donutSlices.count]
            let pct = (slice.value / total) * 100.0

            color.setFill()
            UIBezierPath(rect: CGRect(x: legX, y: ry + 4, width: 7, height: 7)).fill()

            let lbl = truncateLabel(slice.label, maxLen: isWide ? 28 : 16)
            (lbl as NSString).draw(
                in: CGRect(x: legX + 12, y: ry + 2, width: max(legW - 92, 30), height: 12),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.6), .foregroundColor: palette.ink]
            )
            (formatCompactValue(slice.value) as NSString).draw(
                in: CGRect(x: legX + legW - 78, y: ry + 2, width: 40, height: 12),
                withAttributes: [.font: UIFont.systemFont(ofSize: 7.5), .foregroundColor: palette.inkSecondary, .paragraphStyle: rightPara]
            )
            (formatTurkishPercent(pct, decimals: 1) as NSString).draw(
                in: CGRect(x: legX + legW - 36, y: ry + 2, width: 36, height: 12),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.5), .foregroundColor: palette.accent, .paragraphStyle: rightPara]
            )

            if idx < positive.count - 1 {
                palette.border.setStroke()
                let sep = UIBezierPath()
                sep.move(to: CGPoint(x: legX, y: ry + rowH - 3))
                sep.addLine(to: CGPoint(x: legX + legW, y: ry + rowH - 3))
                sep.lineWidth = 0.5
                sep.stroke()
            }
        }
    }

    // Chart #4: Waterfall
    private func drawWaterfallChart(
        in rect: CGRect,
        steps: [(label: String, value: Double, isTotal: Bool)],
        palette: SwissAuditPalette
    ) {
        let list = Array(steps.filter { !$0.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.prefix(8))
        guard !list.isEmpty else {
            drawEmptyChartPlaceholder("Akış verisi yok", in: rect, palette: palette)
            return
        }

        var bars: [(label: String, start: Double, end: Double, delta: Double, isTotal: Bool)] = []
        var running = 0.0
        for item in list {
            if item.isTotal {
                let totalVal = abs(item.value) > 0.0001 ? item.value : running
                bars.append((item.label, 0, totalVal, totalVal, true))
                running = totalVal
            } else {
                let next = running + item.value
                bars.append((item.label, running, next, item.value, false))
                running = next
            }
        }

        var rawMax = max(0.0, bars.map { max($0.start, $0.end) }.max() ?? 0.0)
        let rawMin = min(0.0, bars.map { min($0.start, $0.end) }.min() ?? 0.0)
        if rawMax <= rawMin { rawMax = rawMin + 100.0 }
        let maxVal = rawMax * 1.15
        let minVal = rawMin * (rawMin < 0 ? 1.15 : 1.0)
        let span = max(1e-6, maxVal - minVal)

        let padL: CGFloat = 46, padR: CGFloat = 12, padT: CGFloat = 16, padB: CGFloat = 26
        let plotW = max(rect.width - padL - padR, 20)
        let plotH = max(rect.height - padT - padB, 20)
        let originX = rect.minX + padL
        let originY = rect.minY + padT

        func yAt(_ v: Double) -> CGFloat {
            originY + plotH - CGFloat((v - minVal) / span) * plotH
        }

        let rightPara = NSMutableParagraphStyle()
        rightPara.alignment = .right
        for t in 0...4 {
            let frac = Double(t) / 4.0
            let gy = originY + plotH - CGFloat(frac) * plotH
            let val = minVal + frac * span
            palette.border.setStroke()
            let gLine = UIBezierPath()
            gLine.move(to: CGPoint(x: originX, y: gy))
            gLine.addLine(to: CGPoint(x: rect.maxX - padR, y: gy))
            gLine.lineWidth = 0.65
            gLine.setLineDash([2, 3], count: 2, phase: 0)
            gLine.stroke()
            (formatCompactValue(val) as NSString).draw(
                in: CGRect(x: rect.minX, y: gy - 5, width: padL - 5, height: 11),
                withAttributes: [.font: UIFont.systemFont(ofSize: 7.2), .foregroundColor: palette.inkMuted, .paragraphStyle: rightPara]
            )
        }

        let zeroY = yAt(0)
        palette.ink.setStroke()
        let zLine = UIBezierPath()
        zLine.move(to: CGPoint(x: originX, y: zeroY))
        zLine.addLine(to: CGPoint(x: rect.maxX - padR, y: zeroY))
        zLine.lineWidth = 1.0
        zLine.stroke()

        let slotW = plotW / CGFloat(bars.count)
        let barW = min(rect.width >= 420 ? 48 : 36, slotW * 0.52)
        let maxLblChars = list.count <= 5 ? 16 : 10
        let centerPara = NSMutableParagraphStyle()
        centerPara.alignment = .center

        for (i, b) in bars.enumerated() {
            let cx = originX + slotW * CGFloat(i) + slotW / 2.0
            let bx = cx - barW / 2.0
            let yTop = min(yAt(b.start), yAt(b.end))
            let yBot = max(yAt(b.start), yAt(b.end))
            let bh = max(2.5, yBot - yTop)

            let fill: UIColor
            if b.isTotal {
                fill = palette.ink
            } else if b.delta >= 0 {
                fill = palette.theme == .swissRed ? palette.positive : palette.accent
            } else {
                fill = palette.negative
            }

            fill.setFill()
            UIBezierPath(rect: CGRect(x: bx, y: yTop, width: barW, height: bh)).fill()

            if i < bars.count - 1 {
                let nextCx = originX + slotW * CGFloat(i + 1) + slotW / 2.0
                let nextBx = nextCx - barW / 2.0
                let connY = yAt(b.end)
                palette.inkMuted.setStroke()
                let conn = UIBezierPath()
                conn.move(to: CGPoint(x: bx + barW, y: connY))
                conn.addLine(to: CGPoint(x: nextBx, y: connY))
                conn.lineWidth = 0.8
                conn.setLineDash([2, 2], count: 2, phase: 0)
                conn.stroke()
            }

            let prefix = (!b.isTotal && b.delta > 0) ? "+" : ""
            let lblY = (b.delta >= 0 || b.isTotal)
                ? min(zeroY - 10, max(originY + 2, yTop - 11))
                : min(originY + plotH - 8, yBot + 2)
            ("\(prefix)\(formatCompactValue(b.delta))" as NSString).draw(
                in: CGRect(x: cx - 26, y: lblY, width: 52, height: 10),
                withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.0), .foregroundColor: palette.ink, .paragraphStyle: centerPara]
            )

            let catFont = b.isTotal ? UIFont.boldSystemFont(ofSize: 7.2) : UIFont.systemFont(ofSize: 7.2)
            (truncateLabel(b.label, maxLen: maxLblChars) as NSString).draw(
                in: CGRect(x: cx - slotW / 2.0, y: rect.maxY - 16, width: slotW, height: 12),
                withAttributes: [.font: catFont, .foregroundColor: palette.inkSecondary, .paragraphStyle: centerPara]
            )
        }
    }

    // Chart #8: Semi-Circle Gauge
    private func drawSemiCircleGaugeChart(
        in rect: CGRect,
        percentage: Double,
        metricLabel: String,
        actualText: String,
        targetText: String,
        palette: SwissAuditPalette
    ) {
        let clampedPct = min(max(percentage, 0.0), 100.0)
        let cx = rect.midX
        let radius = min(rect.width * 0.28, rect.height * 0.44, 66)
        let cy = rect.minY + radius + 24
        let strokeW: CGFloat = 14

        // CoreGraphics UIKit coordinates: PI = left, 2*PI (0) = right, clockwise = true goes across TOP!
        let startAngle = CGFloat.pi
        let endAngle = CGFloat.pi * 2.0
        let valAngle = CGFloat.pi * (1.0 + CGFloat(clampedPct / 100.0))

        let bgArc = UIBezierPath(arcCenter: CGPoint(x: cx, y: cy), radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: true)
        bgArc.lineWidth = strokeW
        bgArc.lineCapStyle = .butt
        palette.border.setStroke()
        bgArc.stroke()

        if clampedPct > 0.5 {
            let activeArc = UIBezierPath(arcCenter: CGPoint(x: cx, y: cy), radius: radius, startAngle: startAngle, endAngle: valAngle, clockwise: true)
            activeArc.lineWidth = strokeW
            activeArc.lineCapStyle = .butt
            (percentage >= 100.0 ? palette.positive : palette.accent).setStroke()
            activeArc.stroke()
        }

        // Needle
        let needleLen = radius - 10
        let nx = cx + needleLen * cos(valAngle)
        let ny = cy + needleLen * sin(valAngle)
        palette.ink.setStroke()
        let needle = UIBezierPath()
        needle.move(to: CGPoint(x: cx, y: cy))
        needle.addLine(to: CGPoint(x: nx, y: ny))
        needle.lineWidth = 2.0
        needle.lineCapStyle = .round
        needle.stroke()

        palette.ink.setFill()
        UIBezierPath(ovalIn: CGRect(x: cx - 4, y: cy - 4, width: 8, height: 8)).fill()
        UIColor.white.setFill()
        UIBezierPath(ovalIn: CGRect(x: cx - 1.8, y: cy - 1.8, width: 3.6, height: 3.6)).fill()

        let centerPara = NSMutableParagraphStyle()
        centerPara.alignment = .center
        ("%0" as NSString).draw(at: CGPoint(x: cx - radius - 12, y: cy + 6), withAttributes: [.font: UIFont.systemFont(ofSize: 7.2), .foregroundColor: palette.inkMuted])
        ("%50" as NSString).draw(in: CGRect(x: cx - 16, y: cy - radius - 18, width: 32, height: 10), withAttributes: [.font: UIFont.systemFont(ofSize: 7.2), .foregroundColor: palette.inkMuted, .paragraphStyle: centerPara])
        ("%100" as NSString).draw(at: CGPoint(x: cx + radius - 4, y: cy + 6), withAttributes: [.font: UIFont.systemFont(ofSize: 7.2), .foregroundColor: palette.inkMuted])

        (formatTurkishPercent(percentage, decimals: 1) as NSString).draw(
            in: CGRect(x: cx - radius, y: cy - 26, width: radius * 2, height: 22),
            withAttributes: [.font: UIFont.systemFont(ofSize: 18, weight: .heavy), .foregroundColor: palette.ink, .paragraphStyle: centerPara]
        )
        (metricLabel.uppercased(with: Locale(identifier: "tr_TR")) as NSString).draw(
            in: CGRect(x: cx - 90, y: cy + 10, width: 180, height: 12),
            withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.6), .foregroundColor: palette.inkMuted, .paragraphStyle: centerPara]
        )

        // Bottom summary strip
        let stripY = min(rect.maxY - 18, cy + 26)
        palette.border.setStroke()
        let div = UIBezierPath()
        div.move(to: CGPoint(x: rect.minX + 20, y: stripY))
        div.addLine(to: CGPoint(x: rect.maxX - 20, y: stripY))
        div.lineWidth = 0.7
        div.stroke()

        ("Gerçekleşen: \(actualText)" as NSString).draw(
            at: CGPoint(x: rect.minX + 22, y: stripY + 4),
            withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.6), .foregroundColor: palette.ink]
        )
        let rightPara = NSMutableParagraphStyle()
        rightPara.alignment = .right
        ("Hedef: \(targetText)" as NSString).draw(
            in: CGRect(x: rect.midX, y: stripY + 4, width: rect.width / 2 - 22, height: 12),
            withAttributes: [.font: UIFont.boldSystemFont(ofSize: 7.6), .foregroundColor: palette.accent, .paragraphStyle: rightPara]
        )
    }

    private func drawEmptyChartPlaceholder(_ message: String, in rect: CGRect, palette: SwissAuditPalette) {
        palette.surfaceTint.setFill()
        let r = rect.insetBy(dx: 2, dy: 2)
        UIBezierPath(rect: r).fill()
        palette.border.setStroke()
        let border = UIBezierPath(rect: r)
        border.lineWidth = 0.8
        border.setLineDash([3, 3], count: 2, phase: 0)
        border.stroke()
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        (message as NSString).draw(
            in: CGRect(x: r.minX, y: r.midY - 6, width: r.width, height: 14),
            withAttributes: [.font: UIFont.systemFont(ofSize: 8.5), .foregroundColor: palette.inkMuted, .paragraphStyle: para]
        )
    }

    // MARK: - Corporate Proportional Table (PdfService.Reports.cs:295-415 Parity)
    private func computeColumnWidths(headers: [String], totalWidth: CGFloat, compactDateColumn: Bool) -> [CGFloat] {
        let tr = Locale(identifier: "tr_TR")
        var fixedIndices: [Int: CGFloat] = [:]
        var weights: [CGFloat] = []
        var remainingWidth = totalWidth

        for (idx, rawH) in headers.enumerated() {
            let h = rawH.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: tr)
            if h == "no" || h == "no." || h == "sıra" || h == "sira" || h == "sıra no" || h == "sira no" || h == "#" {
                weights.append(1.2)
            } else if h.contains("tarih") || h.contains("vade") {
                if compactDateColumn && totalWidth > 420 {
                    fixedIndices[idx] = 64
                    remainingWidth -= 64
                    weights.append(0)
                } else {
                    weights.append(3.4)
                }
            } else if h.contains("durum") || h.contains("tür") || h.contains("tur") || h.contains("tip") {
                weights.append(3.8)
            } else if h.contains("no") {
                weights.append(4.5)
            } else if isNumericColumnHeader(h) {
                weights.append(4.4)
            } else if h.contains("şehir") || h.contains("sehir") || h.contains("il") || h.contains("ilçe") || h.contains("ilce") {
                weights.append(3.8)
            } else {
                weights.append(7.8)
            }
        }

        let totalWeight = max(weights.reduce(0, +), 1.0)
        return (0..<headers.count).map { idx in
            if let fixed = fixedIndices[idx] { return fixed }
            return (remainingWidth * weights[idx]) / totalWeight
        }
    }

    private func drawAuditTableHeader(
        x: CGFloat,
        y: CGFloat,
        tableWidth: CGFloat,
        headers: [String],
        colWidths: [CGFloat],
        palette: SwissAuditPalette
    ) -> CGFloat {
        let tr = Locale(identifier: "tr_TR")
        let headerFont = UIFont.boldSystemFont(ofSize: 7.5)
        var maxH: CGFloat = 22
        for (i, h) in headers.enumerated() {
            let w = max(colWidths[i] - 10, 12)
            let rect = (h.uppercased(with: tr) as NSString).boundingRect(
                with: CGSize(width: w, height: 40),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                attributes: [.font: headerFont],
                context: nil
            )
            maxH = max(maxH, ceil(rect.height) + 12)
        }

        let headerRect = CGRect(x: x, y: y, width: tableWidth, height: maxH)
        palette.ink.setFill()
        UIBezierPath(rect: headerRect).fill()

        palette.accent.setStroke()
        let bottomAccent = UIBezierPath()
        bottomAccent.move(to: CGPoint(x: x, y: y + maxH))
        bottomAccent.addLine(to: CGPoint(x: x + tableWidth, y: y + maxH))
        bottomAccent.lineWidth = 1.8
        bottomAccent.stroke()

        var curX = x
        for (i, h) in headers.enumerated() {
            let w = colWidths[i]
            let hLower = h.lowercased(with: tr)
            let isRight = isNumericColumnHeader(hLower)
            let isCenter = !isRight && isCenterColumnHeader(hLower)
            let para = NSMutableParagraphStyle()
            para.alignment = isRight ? .right : (isCenter ? .center : .left)
            (h.uppercased(with: tr) as NSString).draw(
                in: CGRect(x: curX + 5, y: y + 5, width: max(w - 10, 8), height: maxH - 8),
                withAttributes: [.font: headerFont, .foregroundColor: UIColor.white, .paragraphStyle: para]
            )
            curX += w
        }
        return y + maxH
    }

    private func drawAuditTable(
        context: UIGraphicsPDFRendererContext,
        pageWidth: CGFloat,
        pageHeight: CGFloat,
        margin: CGFloat,
        startY: CGFloat,
        headers: [String],
        rows: [[String]],
        palette: SwissAuditPalette,
        compactDateColumn: Bool = false,
        onNewPage: () -> CGFloat
    ) -> CGFloat {
        guard !headers.isEmpty else { return startY }
        let tr = Locale(identifier: "tr_TR")
        let tableWidth = pageWidth - margin * 2
        let colWidths = computeColumnWidths(headers: headers, totalWidth: tableWidth, compactDateColumn: compactDateColumn)
        var currentY = startY

        if currentY + 46 > pageHeight - margin {
            context.beginPage()
            currentY = onNewPage()
        }
        currentY = drawAuditTableHeader(x: margin, y: currentY, tableWidth: tableWidth, headers: headers, colWidths: colWidths, palette: palette)

        var rowIndex = 0
        for rowData in rows {
            if let firstCell = rowData.first, firstCell.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("---") {
                let groupTitle = firstCell.replacingOccurrences(of: "---", with: "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased(with: tr)
                let grpH: CGFloat = 20
                if currentY + grpH > pageHeight - margin {
                    context.beginPage()
                    currentY = onNewPage()
                    currentY = drawAuditTableHeader(x: margin, y: currentY, tableWidth: tableWidth, headers: headers, colWidths: colWidths, palette: palette)
                }
                let grpRect = CGRect(x: margin, y: currentY, width: tableWidth, height: grpH)
                palette.accentFillLight.setFill()
                UIBezierPath(rect: grpRect).fill()
                palette.accent.setStroke()
                let tLine = UIBezierPath()
                tLine.move(to: CGPoint(x: margin, y: currentY))
                tLine.addLine(to: CGPoint(x: margin + tableWidth, y: currentY))
                tLine.lineWidth = 0.8
                tLine.stroke()
                let bLine = UIBezierPath()
                bLine.move(to: CGPoint(x: margin, y: currentY + grpH))
                bLine.addLine(to: CGPoint(x: margin + tableWidth, y: currentY + grpH))
                bLine.lineWidth = 0.8
                bLine.stroke()

                (groupTitle as NSString).draw(
                    in: CGRect(x: margin + 6, y: currentY + 4.5, width: tableWidth - 12, height: 12),
                    withAttributes: [.font: UIFont.systemFont(ofSize: 7.8, weight: .heavy), .foregroundColor: palette.accentDark]
                )
                currentY += grpH
                continue
            }

            let isTotalRow = isSummaryTotalRow(rowData)
            let cellFont = isTotalRow ? UIFont.systemFont(ofSize: 7.8, weight: .heavy) : UIFont.systemFont(ofSize: 7.8)
            var rowH: CGFloat = isTotalRow ? 22 : 19
            for j in 0..<headers.count {
                let cellText = j < rowData.count ? rowData[j] : ""
                let w = max(colWidths[j] - 10, 8)
                let rect = (cellText as NSString).boundingRect(
                    with: CGSize(width: w, height: 80),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: [.font: cellFont],
                    context: nil
                )
                rowH = max(rowH, ceil(rect.height) + 9)
            }

            if currentY + rowH > pageHeight - margin {
                context.beginPage()
                currentY = onNewPage()
                currentY = drawAuditTableHeader(x: margin, y: currentY, tableWidth: tableWidth, headers: headers, colWidths: colWidths, palette: palette)
            }

            let bgColor = isTotalRow ? palette.surfaceTint : (rowIndex % 2 == 0 ? UIColor.white : palette.surfaceTint)
            rowIndex += 1
            bgColor.setFill()
            UIBezierPath(rect: CGRect(x: margin, y: currentY, width: tableWidth, height: rowH)).fill()

            if isTotalRow {
                palette.ruleHeavy.setStroke()
                let tLine = UIBezierPath()
                tLine.move(to: CGPoint(x: margin, y: currentY))
                tLine.addLine(to: CGPoint(x: margin + tableWidth, y: currentY))
                tLine.lineWidth = 1.0
                tLine.stroke()

                let bLine = UIBezierPath()
                bLine.move(to: CGPoint(x: margin, y: currentY + rowH))
                bLine.addLine(to: CGPoint(x: margin + tableWidth, y: currentY + rowH))
                bLine.lineWidth = 2.0
                bLine.stroke()
            } else {
                palette.border.setStroke()
                let bLine = UIBezierPath()
                bLine.move(to: CGPoint(x: margin, y: currentY + rowH))
                bLine.addLine(to: CGPoint(x: margin + tableWidth, y: currentY + rowH))
                bLine.lineWidth = 0.45
                bLine.stroke()
            }

            var curX = margin
            for j in 0..<headers.count {
                let cellText = j < rowData.count ? rowData[j] : ""
                let w = colWidths[j]
                let hLower = headers[j].lowercased(with: tr)
                let isRight = isNumericColumnHeader(hLower)
                let isCenter = !isRight && isCenterColumnHeader(hLower)
                let para = NSMutableParagraphStyle()
                para.alignment = isRight ? .right : (isCenter ? .center : .left)

                var textColor = isTotalRow ? palette.ink : palette.inkSecondary
                if isRight && cellText.trimmingCharacters(in: .whitespaces).hasPrefix("-") {
                    textColor = palette.negative
                }

                (cellText as NSString).draw(
                    in: CGRect(x: curX + 5, y: currentY + 4.5, width: max(w - 10, 8), height: rowH - 7),
                    withAttributes: [.font: cellFont, .foregroundColor: textColor, .paragraphStyle: para]
                )
                curX += w
            }
            currentY += rowH
        }
        return currentY + 6
    }

    public func generateGenericReportPDF(
        title: String,
        subtitle: String,
        headers: [String],
        rows: [[String]]
    ) -> Data {
        return generateReportPDF(
            title: title,
            category: "Rapor",
            headers: headers,
            rows: rows,
            dateFilter: subtitle
        ) ?? Data()
    }

    public func generateReportPDF(
        title: String,
        category: String,
        headers: [String],
        rows: [[String]],
        dateFilter: String,
        cariName: String? = nil,
        isHeatmap: Bool = false,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) -> Data? {
        let palette = SwissAuditPalette.from(activeReportTheme)
        let isLandscape = getReportOrientation(title: title, headers: headers)
        let pageWidth: CGFloat = isLandscape ? 841.8 : 595.2
        let pageHeight: CGFloat = isLandscape ? 595.2 : 841.8
        let margin: CGFloat = 31.18 // 1.1 cm QuestPDF exact margin
        let docCode = buildAuditDocumentCode(title: title)
        let subtitleText: String? = {
            if dateFilter == "All" { return "Tüm Zamanlar" }
            if let c = cariName, !c.isEmpty { return "\(dateFilter) • \(c)" }
            return dateFilter.isEmpty ? nil : dateFilter
        }()
        let metaLine = "Kayıt Sayısı: \(rows.count) Satır"

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator: "Ermay Muhasebe Denetim Raporu",
            kCGPDFContextAuthor: firma.firmaAdi,
            kCGPDFContextTitle: title
        ] as [String: Any]

        // Extract KPI strip from summary total row if available (PdfService.Reports.cs:425-443)
        let tr = Locale(identifier: "tr_TR")
        var kpis: [AuditKpiItem] = [
            AuditKpiItem(label: "Toplam Kayıt", value: "\(rows.count)", subtext: "Satır Dökümü", highlightPositive: false, highlightNegative: false)
        ]
        if let totalRow = rows.last(where: { isSummaryTotalRow($0) }) {
            for i in 0..<min(headers.count, totalRow.count) where kpis.count < 4 {
                let val = totalRow[i].trimmingCharacters(in: .whitespacesAndNewlines)
                if val.isEmpty || val.uppercased(with: tr).contains("TOPLAM") { continue }
                if isNumericColumnHeader(headers[i].lowercased(with: tr)) {
                    kpis.append(AuditKpiItem(
                        label: headers[i],
                        value: val,
                        subtext: "Dönem Toplamı",
                        highlightPositive: false,
                        highlightNegative: val.hasPrefix("-")
                    ))
                }
            }
        }

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight), format: format)
        return renderer.pdfData { context in
            let drawHeader = { () -> CGFloat in
                self.drawSwissAuditHeader(
                    pageWidth: pageWidth,
                    margin: margin,
                    title: title,
                    subtitle: subtitleText,
                    docCode: docCode,
                    metaLine: metaLine,
                    palette: palette
                )
            }

            context.beginPage()
            var y = drawHeader()
            let contentW = pageWidth - margin * 2

            if kpis.count > 1 {
                y = self.drawAuditSectionHeader(x: margin, y: y, width: contentW, sectionNumber: "1.0", sectionTitle: "Özet Göstergeler", description: nil, palette: palette)
                y = self.drawAuditKpiStrip(x: margin, y: y, width: contentW, items: kpis, palette: palette)
                y = self.drawAuditSectionHeader(x: margin, y: y, width: contentW, sectionNumber: "2.0", sectionTitle: "Detaylı Mali Mutabakat Tablosu", description: nil, palette: palette)
            } else {
                y = self.drawAuditSectionHeader(x: margin, y: y, width: contentW, sectionNumber: "1.0", sectionTitle: "Detaylı Kayıt Dökümü", description: nil, palette: palette)
            }

            _ = self.drawAuditTable(
                context: context,
                pageWidth: pageWidth,
                pageHeight: pageHeight,
                margin: margin,
                startY: y,
                headers: headers,
                rows: rows,
                palette: palette,
                compactDateColumn: false,
                onNewPage: drawHeader
            )
        }
    }

    public func generateConsolidatedReportPDF(title: String, sections: [[String: Any]]) -> Data {
        let palette = SwissAuditPalette.from(activeReportTheme)
        let isLandscape = getReportOrientation(title: title, sections: sections)
        let pageWidth: CGFloat = isLandscape ? 841.8 : 595.2
        let pageHeight: CGFloat = isLandscape ? 595.2 : 841.8
        let margin: CGFloat = 31.18
        let docCode = buildAuditDocumentCode(title: title)

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator: "Ermay Muhasebe Denetim Raporu",
            kCGPDFContextTitle: title
        ] as [String: Any]

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight), format: format)
        return renderer.pdfData { context in
            let drawHeader = { () -> CGFloat in
                self.drawSwissAuditHeader(
                    pageWidth: pageWidth,
                    margin: margin,
                    title: title,
                    subtitle: "Konsolide Mali Durum, Performans ve Bağımsız Denetim Özeti",
                    docCode: docCode,
                    metaLine: "Bölüm Sayısı: \(sections.count)",
                    palette: palette
                )
            }

            context.beginPage()
            var y = drawHeader()
            let contentW = pageWidth - margin * 2

            for (idx, sec) in sections.enumerated() {
                let secNum = idx + 1
                let newPage = (sec["NewPage"] as? Bool) ?? false
                if newPage && secNum > 1 {
                    context.beginPage()
                    y = drawHeader()
                } else if y + 110 > pageHeight - margin {
                    context.beginPage()
                    y = drawHeader()
                }

                let secTitle = (sec["Title"] as? String) ?? "Bölüm \(secNum)"
                y = self.drawAuditSectionHeader(
                    x: margin,
                    y: y,
                    width: contentW,
                    sectionNumber: "\(secNum).0",
                    sectionTitle: secTitle,
                    description: "Kurumsal performans göstergeleri, vektörel grafik analizleri ve mali mutabakat tablosu.",
                    palette: palette
                )

                let chartData = (sec["ChartData"] as? [[String: Any]]) ?? []
                let keyMetrics = (sec["KeyMetrics"] as? [[String: Any]]) ?? (chartData.count <= 4 ? chartData : [])
                if !keyMetrics.isEmpty {
                    let kpis: [AuditKpiItem] = keyMetrics.prefix(4).map { m in
                        let rawLabel = (m["Label"] as? String) ?? ""
                        let cleanLbl = self.stripDateParentheses(rawLabel)
                        let actual = self.extractDouble(m["Actual"])
                        let target = self.extractDouble(m["Target"])
                        let sub = target > 0 ? "\(self.formatTurkishPercent((actual / target) * 100.0, decimals: 0)) Hedef" : nil
                        return AuditKpiItem(
                            label: cleanLbl,
                            value: self.formatKpiValue(label: cleanLbl, actual: actual),
                            subtext: sub,
                            highlightPositive: target > 0 && actual >= target,
                            highlightNegative: actual < 0
                        )
                    }
                    if y + 60 > pageHeight - margin {
                        context.beginPage()
                        y = drawHeader()
                    }
                    y = self.drawAuditKpiStrip(x: margin, y: y, width: contentW, items: kpis, palette: palette)
                }

                let extraCharts = (sec["ExtraCharts"] as? [[String: Any]]) ?? []
                let singleBarData = (sec["SingleBarData"] as? [[String: Any]]) ?? []
                let horizBarData = (sec["HorizontalBarData"] as? [[String: Any]]) ?? []
                let hasBar = !chartData.isEmpty
                let hasSingle = !singleBarData.isEmpty
                let hasHoriz = !horizBarData.isEmpty
                let hasGaugeTarget = !hasHoriz && hasBar && chartData.contains { self.extractDouble($0["Target"]) > 0 }
                let hasLeftChart = hasBar || hasSingle
                let hasRightChart = hasHoriz || hasGaugeTarget

                if !extraCharts.isEmpty {
                    let colW = (contentW - 10) / 2.0
                    let chartH: CGFloat = 155
                    var cIdx = 0
                    while cIdx < extraCharts.count {
                        if y + chartH + 8 > pageHeight - margin {
                            context.beginPage()
                            y = drawHeader()
                        }
                        for colOffset in 0..<2 where (cIdx + colOffset) < extraCharts.count {
                            let chart = extraCharts[cIdx + colOffset]
                            let subIdx = cIdx + colOffset + 1
                            let cx = margin + CGFloat(colOffset) * (colW + 10)
                            let cTitle = (chart["Title"] as? String) ?? "Grafik"
                            self.drawChartContainer(x: cx, y: y, width: colW, height: chartH, number: "\(secNum).\(subIdx)", title: cTitle, palette: palette) { innerRect in
                                self.drawSectionExtraChart(chart: chart, index: subIdx, in: innerRect, palette: palette)
                            }
                        }
                        y += chartH + 10
                        cIdx += 2
                    }
                } else if hasLeftChart || hasRightChart {
                    let isSingleFull = hasLeftChart != hasRightChart
                    let chartH: CGFloat = isSingleFull ? 165 : 155
                    if y + chartH + 8 > pageHeight - margin {
                        context.beginPage()
                        y = drawHeader()
                    }
                    let boxW = isSingleFull ? contentW : (contentW - 12) / 2.0
                    var nextSubX = margin

                    if hasLeftChart {
                        let leftTitle = (sec["LeftChartTitle"] as? String) ?? "PERFORMANS ANALİZİ"
                        self.drawChartContainer(x: nextSubX, y: y, width: boxW, height: chartH, number: "\(secNum).1", title: leftTitle, palette: palette) { innerRect in
                            self.drawLeftSectionChart(sec: sec, in: innerRect, palette: palette)
                        }
                        nextSubX += boxW + 12
                    }

                    if hasHoriz {
                        let rightTitle = (sec["RightChartTitle"] as? String) ?? "DAĞILIM ANALİZİ"
                        let slices: [(String, Double)] = horizBarData.map {
                            let lbl = ($0["Label"] as? String) ?? ""
                            let val = $0["Value"] != nil ? self.extractDouble($0["Value"]) : self.extractDouble($0["Actual"])
                            return (lbl, val)
                        }
                        self.drawChartContainer(x: nextSubX, y: y, width: boxW, height: chartH, number: "\(secNum).\(hasLeftChart ? 2 : 1)", title: rightTitle, palette: palette) { innerRect in
                            self.drawDonutRingChart(in: innerRect, slices: slices, palette: palette, centerSubtitle: "TOPLAM")
                        }
                    } else if hasGaugeTarget {
                        let totalActual = chartData.reduce(0.0) { $0 + self.extractDouble($1["Actual"]) }
                        let totalTarget = chartData.reduce(0.0) { $0 + self.extractDouble($1["Target"]) }
                        let pct = totalTarget > 0 ? (totalActual / totalTarget) * 100.0 : 0.0
                        self.drawChartContainer(x: nextSubX, y: y, width: boxW, height: chartH, number: "\(secNum).2", title: "HEDEF GERÇEKLEŞME İBRESİ", palette: palette) { innerRect in
                            self.drawSemiCircleGaugeChart(
                                in: innerRect,
                                percentage: pct,
                                metricLabel: "HEDEF GERÇEKLEŞME",
                                actualText: self.formatCompactValue(totalActual) + " ₺",
                                targetText: self.formatCompactValue(totalTarget) + " ₺",
                                palette: palette
                            )
                        }
                    }
                    y += chartH + 10
                }

                let headers = (sec["Headers"] as? [String]) ?? []
                let rows = (sec["Rows"] as? [[String]]) ?? []
                if !headers.isEmpty {
                    y = self.drawAuditTable(
                        context: context,
                        pageWidth: pageWidth,
                        pageHeight: pageHeight,
                        margin: margin,
                        startY: y,
                        headers: headers,
                        rows: rows,
                        palette: palette,
                        compactDateColumn: true,
                        onNewPage: drawHeader
                    )
                }

                if let note = sec["FooterNote"] as? String, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if y + 26 > pageHeight - margin {
                        context.beginPage()
                        y = drawHeader()
                    }
                    palette.accent.setStroke()
                    let bar = UIBezierPath()
                    bar.move(to: CGPoint(x: margin, y: y))
                    bar.addLine(to: CGPoint(x: margin, y: y + 22))
                    bar.lineWidth = 2.0
                    bar.stroke()
                    (note as NSString).draw(
                        in: CGRect(x: margin + 7, y: y + 2, width: contentW - 10, height: 24),
                        withAttributes: [.font: UIFont.italicSystemFont(ofSize: 7.5), .foregroundColor: palette.inkSecondary]
                    )
                    y += 28
                }
                y += 6
            }
        }
    }

    private func drawLeftSectionChart(sec: [String: Any], in rect: CGRect, palette: SwissAuditPalette) {
        let singleData = (sec["SingleBarData"] as? [[String: Any]]) ?? []
        let chartData = (sec["ChartData"] as? [[String: Any]]) ?? []
        let actualLabel = (sec["ActualLabel"] as? String) ?? "Gerçekleşen"
        let targetLabel = sec["TargetLabel"] as? String

        if !singleData.isEmpty {
            let pairs: [(String, Double)] = singleData.map {
                let lbl = ($0["Label"] as? String) ?? ""
                let val = $0["Value"] != nil ? extractDouble($0["Value"]) : extractDouble($0["Actual"])
                return (lbl, val)
            }
            let hasNeg = pairs.contains { $0.1 < 0 }
            if hasNeg || pairs.count <= 5 {
                let steps = pairs.enumerated().map { idx, item in
                    let low = item.0.lowercased(with: Locale(identifier: "tr_TR"))
                    let isTot = idx == pairs.count - 1 && (low.contains("net") || low.contains("toplam"))
                    return (item.0, item.1, isTot)
                }
                drawWaterfallChart(in: rect, steps: steps, palette: palette)
            } else {
                let pts = pairs.map { ($0.0, $0.1, Double?.none) }
                drawSmoothAreaChart(in: rect, points: pts, palette: palette, actualLegend: actualLabel, targetLegend: nil)
            }
            return
        }

        if !chartData.isEmpty {
            let hasTargets = chartData.contains { extractDouble($0["Target"]) > 0 }
            if !hasTargets && chartData.count <= 5 {
                let hasNeg = chartData.contains { extractDouble($0["Actual"]) < 0 }
                if hasNeg {
                    let steps = chartData.map { (($0["Label"] as? String) ?? "", extractDouble($0["Actual"]), false) }
                    drawWaterfallChart(in: rect, steps: steps, palette: palette)
                } else {
                    let slices = chartData.map { (($0["Label"] as? String) ?? "", extractDouble($0["Actual"])) }
                    drawDonutRingChart(in: rect, slices: slices, palette: palette, centerSubtitle: "TOPLAM")
                }
                return
            }
            let pts: [(String, Double, Double?)] = chartData.map { item in
                let lbl = (item["Label"] as? String) ?? ""
                let act = extractDouble(item["Actual"])
                let tgt = extractDouble(item["Target"])
                return (lbl, act, tgt > 0 ? tgt : nil)
            }
            drawSmoothAreaChart(in: rect, points: pts, palette: palette, actualLegend: actualLabel, targetLegend: targetLabel)
            return
        }

        drawSmoothAreaChart(in: rect, points: [], palette: palette, actualLegend: actualLabel, targetLegend: targetLabel)
    }

    private func drawSectionExtraChart(chart: [String: Any], index: Int, in rect: CGRect, palette: SwissAuditPalette) {
        let actualLabel = (chart["ActualLabel"] as? String) ?? "Gerçekleşen"
        let targetLabel = chart["TargetLabel"] as? String

        if let single = chart["SingleData"] as? [[String: Any]], !single.isEmpty {
            let pairs: [(String, Double)] = single.map {
                let lbl = ($0["Label"] as? String) ?? ""
                let val = $0["Value"] != nil ? extractDouble($0["Value"]) : extractDouble($0["Actual"])
                return (lbl, val)
            }
            if pairs.contains(where: { $0.1 < 0 }) {
                drawWaterfallChart(in: rect, steps: pairs.map { ($0.0, $0.1, false) }, palette: palette)
            } else if index % 2 == 0 && pairs.count <= 6 {
                drawDonutRingChart(in: rect, slices: pairs, palette: palette, centerSubtitle: "TOPLAM")
            } else {
                drawSmoothAreaChart(in: rect, points: pairs.map { ($0.0, $0.1, Double?.none) }, palette: palette, actualLegend: actualLabel, targetLegend: nil)
            }
            return
        }

        if let barData = chart["BarData"] as? [[String: Any]], !barData.isEmpty {
            let pts: [(String, Double, Double?)] = barData.map { item in
                let lbl = (item["Label"] as? String) ?? ""
                let act = extractDouble(item["Actual"])
                let tgt = extractDouble(item["Target"])
                return (lbl, act, tgt > 0 ? tgt : nil)
            }
            drawSmoothAreaChart(in: rect, points: pts, palette: palette, actualLegend: actualLabel, targetLegend: targetLabel)
            return
        }

        drawSmoothAreaChart(in: rect, points: [], palette: palette)
    }

    public func generateBudgetReportPDF(
        title: String,
        annual: [[String: Any]],
        monthly: [[String: Any]],
        weekly: [[String: Any]]
    ) -> Data {
        let palette = SwissAuditPalette.from(activeReportTheme)
        let isLandscape = getReportOrientation(title: title, headers: ["Dönem", "Hedef", "Gerçekleşen", "Fark", "%"])
        let pageWidth: CGFloat = isLandscape ? 841.8 : 595.2
        let pageHeight: CGFloat = isLandscape ? 595.2 : 841.8
        let margin: CGFloat = 31.18
        let docCode = buildAuditDocumentCode(title: title)
        let reportYear = activeReportYear

        let primarySeries = !monthly.isEmpty ? monthly : (!annual.isEmpty ? annual : weekly)
        let totalTarget = primarySeries.reduce(0.0) { $0 + extractDouble($1["Target"]) }
        let totalActual = primarySeries.reduce(0.0) { $0 + extractDouble($1["Actual"]) }
        let totalDiff = totalActual - totalTarget
        let overallPct = totalTarget > 0 ? (totalActual / totalTarget) * 100.0 : 0.0

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextCreator: "Ermay Muhasebe Bütçe Denetim Raporu",
            kCGPDFContextTitle: title
        ] as [String: Any]

        let trFmt = NumberFormatter()
        trFmt.locale = Locale(identifier: "tr_TR")
        trFmt.numberStyle = .decimal
        trFmt.maximumFractionDigits = 0
        func tl0(_ v: Double) -> String { "₺\(trFmt.string(from: NSNumber(value: v)) ?? String(format: "%.0f", v))" }

        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight), format: format)
        return renderer.pdfData { context in
            let drawHeader = { () -> CGFloat in
                self.drawSwissAuditHeader(
                    pageWidth: pageWidth,
                    margin: margin,
                    title: title,
                    subtitle: "Yıllık, Aylık ve Haftalık Hedef Gerçekleşme Denetim Raporu (\(reportYear))",
                    docCode: docCode,
                    metaLine: "Genel Gerçekleşme: \(self.formatTurkishPercent(overallPct, decimals: 1))",
                    palette: palette
                )
            }

            context.beginPage()
            var y = drawHeader()
            let contentW = pageWidth - margin * 2

            y = self.drawAuditSectionHeader(x: margin, y: y, width: contentW, sectionNumber: "1.0", sectionTitle: "Genel Bütçe Gerçekleşme Özeti", description: nil, palette: palette)
            y = self.drawAuditKpiStrip(x: margin, y: y, width: contentW, items: [
                AuditKpiItem(label: "Toplam Hedef", value: tl0(totalTarget), subtext: "Planlanan Bütçe", highlightPositive: false, highlightNegative: false),
                AuditKpiItem(label: "Gerçekleşen", value: tl0(totalActual), subtext: "\(self.formatTurkishPercent(overallPct, decimals: 1)) Oran", highlightPositive: overallPct >= 100, highlightNegative: false),
                AuditKpiItem(label: "Net Sapma", value: tl0(totalDiff), subtext: totalDiff >= 0 ? "Hedef Üstü" : "Hedef Altı", highlightPositive: totalDiff >= 0, highlightNegative: totalDiff < 0),
                AuditKpiItem(label: "Analiz Dönemi", value: "\(primarySeries.count) Periyot", subtext: "\(reportYear)", highlightPositive: false, highlightNegative: false)
            ], palette: palette)

            let halfW = (contentW - 12) / 2.0
            let chartH: CGFloat = 155
            self.drawChartContainer(x: margin, y: y, width: halfW, height: chartH, number: "1.1", title: "HEDEF GERÇEKLEŞME İBRESİ", palette: palette) { innerRect in
                self.drawSemiCircleGaugeChart(
                    in: innerRect,
                    percentage: overallPct,
                    metricLabel: "GENEL HEDEF GERÇEKLEŞME",
                    actualText: self.formatCompactValue(totalActual) + " ₺",
                    targetText: self.formatCompactValue(totalTarget) + " ₺",
                    palette: palette
                )
            }
            var wfSteps: [(String, Double, Bool)] = primarySeries.prefix(6).map { item in
                let lbl = (item["Label"] as? String) ?? ""
                let act = self.extractDouble(item["Actual"])
                let tgt = self.extractDouble(item["Target"])
                return (lbl, act - tgt, false)
            }
            if !wfSteps.isEmpty { wfSteps.append(("Net Fark", totalDiff, true)) }
            self.drawChartContainer(x: margin + halfW + 12, y: y, width: halfW, height: chartH, number: "1.2", title: "HEDEF SAPMA ŞELALESİ (FARK AKIŞI)", palette: palette) { innerRect in
                self.drawWaterfallChart(in: innerRect, steps: wfSteps, palette: palette)
            }
            y += chartH + 14

            func renderPeriod(secNo: Int, secTitle: String, labelHeader: String, data: [[String: Any]]) {
                y = self.drawAuditSectionHeader(
                    x: margin,
                    y: y,
                    width: contentW,
                    sectionNumber: "\(secNo).0",
                    sectionTitle: secTitle,
                    description: "Kesikli çizgi planlanan hedefi, dolgulu eğri gerçekleşen performansı gösterir.",
                    palette: palette
                )
                let pts: [(String, Double, Double?)] = data.map { d in
                    let lbl = (d["Label"] as? String) ?? ""
                    let act = self.extractDouble(d["Actual"])
                    let tgt = self.extractDouble(d["Target"])
                    return (lbl, act, tgt > 0 ? tgt : nil)
                }
                let areaH: CGFloat = 160
                if y + areaH + 12 > pageHeight - margin {
                    context.beginPage()
                    y = drawHeader()
                }
                self.drawChartContainer(x: margin, y: y, width: contentW, height: areaH, number: "\(secNo).1", title: secTitle, palette: palette) { innerRect in
                    self.drawSmoothAreaChart(in: innerRect, points: pts, palette: palette, actualLegend: "Gerçekleşen", targetLegend: "Hedef")
                }
                y += areaH + 10

                let headers = [labelHeader, "Hedef", "Gerçekleşen", "Fark", "Gerçekleşme %"]
                var rows: [[String]] = data.map { d in
                    let lbl = (d["Label"] as? String) ?? ""
                    let act = self.extractDouble(d["Actual"])
                    let tgt = self.extractDouble(d["Target"])
                    let diff = act - tgt
                    let pct = tgt > 0 ? (act / tgt) * 100.0 : 0.0
                    return [lbl, tl0(tgt), tl0(act), tl0(diff), self.formatTurkishPercent(pct, decimals: 1)]
                }
                let sumT = data.reduce(0.0) { $0 + self.extractDouble($1["Target"]) }
                let sumA = data.reduce(0.0) { $0 + self.extractDouble($1["Actual"]) }
                let sumD = sumA - sumT
                let sumP = sumT > 0 ? (sumA / sumT) * 100.0 : 0.0
                rows.append(["GENEL TOPLAM", tl0(sumT), tl0(sumA), tl0(sumD), self.formatTurkishPercent(sumP, decimals: 1)])

                y = self.drawAuditTable(
                    context: context,
                    pageWidth: pageWidth,
                    pageHeight: pageHeight,
                    margin: margin,
                    startY: y,
                    headers: headers,
                    rows: rows,
                    palette: palette,
                    compactDateColumn: false,
                    onNewPage: drawHeader
                )
            }

            var secNo = 2
            if !annual.isEmpty {
                if y + 180 > pageHeight - margin {
                    context.beginPage()
                    y = drawHeader()
                }
                renderPeriod(secNo: secNo, secTitle: "Yıllık Performans Analizi", labelHeader: "Yıl", data: annual)
                secNo += 1
            }
            if !monthly.isEmpty {
                context.beginPage()
                y = drawHeader()
                renderPeriod(secNo: secNo, secTitle: "Aylık Performans Detayı (\(reportYear))", labelHeader: "Ay", data: monthly)
                secNo += 1
            }
            if !weekly.isEmpty {
                context.beginPage()
                y = drawHeader()
                let mFmt = DateFormatter()
                mFmt.locale = Locale(identifier: "tr_TR")
                mFmt.dateFormat = "MMMM"
                let monthName = mFmt.string(from: Date())
                renderPeriod(secNo: secNo, secTitle: "Haftalık Performans Detayı (\(monthName))", labelHeader: "Hafta", data: weekly)
            }
        }
    }
    
    public func generateCariEkstrePDF(
        cari: CariKart,
        hareketler: [CariHareket],
        detayli: Bool = false,
        firma: FirmaProfili = FirmaProfili.varsayilan
    ) -> Data? {
        let pdfMetaData = [
            kCGPDFContextCreator: "Ermay Muhasebe Mobil",
            kCGPDFContextAuthor: firma.firmaAdi,
            kCGPDFContextTitle: "\(detayli ? "Detaylı Cari Ekstresi" : "Cari Hesap Ekstresi") - \(cari.unvan)"
        ]
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = pdfMetaData as [String: Any]
        
        let pageWidth: CGFloat = 595.2 // A4 portrait
        let pageHeight: CGFloat = 841.8
        let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        
        let data = renderer.pdfData { (context) in
            context.beginPage()
            
            let margin: CGFloat = 28
            let usableWidth = pageWidth - (margin * 2)
            
            let fontBrand = UIFont.boldSystemFont(ofSize: 14)
            let fontSub = UIFont.systemFont(ofSize: 8)
            let fontTitle = UIFont.boldSystemFont(ofSize: 11)
            let fontBold9 = UIFont.boldSystemFont(ofSize: 9)
            let fontReg9 = UIFont.systemFont(ofSize: 9)
            let fontBold8 = UIFont.boldSystemFont(ofSize: 8)
            let fontReg8 = UIFont.systemFont(ofSize: 8)
            let fontBadge = UIFont.boldSystemFont(ofSize: 7.5)
            let fontSubBold = UIFont.boldSystemFont(ofSize: 7.5)
            
            let colorPrimary = UIColor(red: 47/255, green: 111/255, blue: 237/255, alpha: 1.0)
            let colorCardBg = UIColor(red: 250/255, green: 250/255, blue: 250/255, alpha: 1.0)
            let colorCardBorder = UIColor(red: 221/255, green: 221/255, blue: 221/255, alpha: 1.0)
            let colorHeaderBg = UIColor(red: 249/255, green: 249/255, blue: 249/255, alpha: 1.0)
            let colorBorder = UIColor(red: 238/255, green: 238/255, blue: 238/255, alpha: 1.0)
            let colorMuted = UIColor(red: 102/255, green: 102/255, blue: 102/255, alpha: 1.0)
            let colorRed = UIColor(red: 239/255, green: 68/255, blue: 68/255, alpha: 1.0)
            let colorGreen = UIColor(red: 16/255, green: 185/255, blue: 129/255, alpha: 1.0)
            
            var toplamBorc: Double = 0
            var toplamAlacak: Double = 0
            for h in hareketler {
                toplamBorc += h.borc
                toplamAlacak += h.alacak
            }
            let netBakiye = toplamBorc - toplamAlacak
            
            // Üst Başlık
            let headerY: CGFloat = margin
            (firma.firmaAdi as NSString).draw(
                at: CGPoint(x: margin, y: headerY),
                withAttributes: [.font: fontBrand, .foregroundColor: colorPrimary]
            )
            
            let brandSub = "\(firma.unvan) • \(firma.telefon ?? "")"
            (brandSub as NSString).draw(
                at: CGPoint(x: margin, y: headerY + 18),
                withAttributes: [.font: fontSub, .foregroundColor: colorMuted]
            )
            
            let docTitle = (detayli ? "DETAYLI CARİ HESAP EKSTRESİ" : "CARİ HESAP EKSTRESİ").uppercased(with: Locale(identifier: "tr_TR"))
            let docTitleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.boldSystemFont(ofSize: 12),
                .foregroundColor: UIColor(red: 37/255, green: 99/255, blue: 235/255, alpha: 1.0)
            ]
            let docTitleSize = (docTitle as NSString).size(withAttributes: docTitleAttrs)
            (docTitle as NSString).draw(
                at: CGPoint(x: pageWidth - margin - docTitleSize.width, y: headerY),
                withAttributes: docTitleAttrs
            )
            
            let dateStr = "Tarih: \(ISO8601DateFormatter().string(from: Date()).prefix(10))"
            let dateAttrs: [NSAttributedString.Key: Any] = [.font: fontReg8, .foregroundColor: colorMuted]
            let dateSize = (dateStr as NSString).size(withAttributes: dateAttrs)
            (dateStr as NSString).draw(
                at: CGPoint(x: pageWidth - margin - dateSize.width, y: headerY + 18),
                withAttributes: dateAttrs
            )
            
            var currentY = headerY + 38
            
            // Genel Bilgiler Kartı
            let cardHeight: CGFloat = 82
            let cardRect = CGRect(x: margin, y: currentY, width: usableWidth, height: cardHeight)
            let cardPath = UIBezierPath(roundedRect: cardRect, cornerRadius: 4)
            colorCardBg.setFill()
            cardPath.fill()
            colorCardBorder.setStroke()
            cardPath.lineWidth = 0.5
            cardPath.stroke()
            
            ("Genel Bilgiler" as NSString).draw(
                at: CGPoint(x: margin + 10, y: currentY + 8),
                withAttributes: [.font: fontTitle, .foregroundColor: UIColor.black]
            )
            
            let infoY = currentY + 28
            let col1X = margin + 10
            let col1ValX = margin + 85
            let col2X = margin + 280
            let col2ValX = margin + 360
            
            ("Müşteri Adı:" as NSString).draw(at: CGPoint(x: col1X, y: infoY), withAttributes: [.font: fontBold9, .foregroundColor: UIColor.black])
            (cari.unvan as NSString).draw(in: CGRect(x: col1ValX, y: infoY, width: 180, height: 16), withAttributes: [.font: fontReg9, .foregroundColor: UIColor.black])
            
            ("Toplam Satış:" as NSString).draw(at: CGPoint(x: col2X, y: infoY), withAttributes: [.font: fontBold9, .foregroundColor: UIColor.black])
            ("₺\(String(format: "%.2f", toplamBorc))" as NSString).draw(at: CGPoint(x: col2ValX, y: infoY), withAttributes: [.font: fontReg9, .foregroundColor: UIColor.black])
            
            ("Toplam Ödeme:" as NSString).draw(at: CGPoint(x: col1X, y: infoY + 20), withAttributes: [.font: fontBold9, .foregroundColor: UIColor.black])
            ("₺\(String(format: "%.2f", toplamAlacak))" as NSString).draw(at: CGPoint(x: col1ValX, y: infoY + 20), withAttributes: [.font: fontReg9, .foregroundColor: UIColor.black])
            
            ("Bakiye:" as NSString).draw(at: CGPoint(x: col2X, y: infoY + 20), withAttributes: [.font: fontBold9, .foregroundColor: UIColor.black])
            let bColor = netBakiye > 0 ? colorRed : colorGreen
            let bLabel = netBakiye > 0 ? " (Borçlu)" : " (Alacaklı)"
            let bakiyeString = "₺\(String(format: "%.2f", abs(netBakiye)))\(bLabel)"
            (bakiyeString as NSString).draw(at: CGPoint(x: col2ValX, y: infoY + 20), withAttributes: [.font: fontBold9, .foregroundColor: bColor])
            
            currentY += cardHeight + 12
            
            // Tablo Kolonları
            let colTarihW: CGFloat = usableWidth * 0.12
            let colTipW: CGFloat = usableWidth * 0.11
            let colAciklamaW: CGFloat = usableWidth * 0.37
            let colBorcW: CGFloat = usableWidth * 0.13
            let colAlacakW: CGFloat = usableWidth * 0.13
            let colBakiyeW: CGFloat = usableWidth * 0.14
            
            let xTarih = margin
            let xTip = xTarih + colTarihW
            let xAciklama = xTip + colTipW
            let xBorc = xAciklama + colAciklamaW
            let xAlacak = xBorc + colBorcW
            let xBakiye = xAlacak + colAlacakW
            
            let thHeight: CGFloat = 20
            let thRect = CGRect(x: margin, y: currentY, width: usableWidth, height: thHeight)
            colorHeaderBg.setFill()
            UIBezierPath(rect: thRect).fill()
            colorBorder.setStroke()
            let thBorder = UIBezierPath(rect: thRect)
            thBorder.lineWidth = 0.5
            thBorder.stroke()
            
            let thAttrs: [NSAttributedString.Key: Any] = [.font: fontBold8, .foregroundColor: UIColor.black]
            ("Tarih" as NSString).draw(at: CGPoint(x: xTarih + 4, y: currentY + 4), withAttributes: thAttrs)
            ("İşlem Tipi" as NSString).draw(at: CGPoint(x: xTip + 4, y: currentY + 4), withAttributes: thAttrs)
            ("Açıklama" as NSString).draw(at: CGPoint(x: xAciklama + 4, y: currentY + 4), withAttributes: thAttrs)
            
            let drawR = { (text: String, x: CGFloat, y: CGFloat, attrs: [NSAttributedString.Key: Any]) in
                let sz = (text as NSString).size(withAttributes: attrs)
                (text as NSString).draw(at: CGPoint(x: x - sz.width, y: y), withAttributes: attrs)
            }
            
            drawR("Borç", xBorc + colBorcW - 4, currentY + 4, thAttrs)
            drawR("Alacak", xAlacak + colAlacakW - 4, currentY + 4, thAttrs)
            drawR("Bakiye", xBakiye + colBakiyeW - 4, currentY + 4, thAttrs)
            
            currentY += thHeight
            
            var runningBalance: Double = 0
            for (_, h) in hareketler.enumerated() {
                if currentY > pageHeight - margin - 50 {
                    context.beginPage()
                    currentY = margin + 10
                }
                
                let isSale = h.borc > 0
                runningBalance += (h.borc - h.alacak)
                
                let rowHeight: CGFloat = detayli ? 34 : 20
                
                colorBorder.setStroke()
                let line = UIBezierPath()
                line.move(to: CGPoint(x: margin, y: currentY + rowHeight))
                line.addLine(to: CGPoint(x: margin + usableWidth, y: currentY + rowHeight))
                line.lineWidth = 0.5
                line.stroke()
                
                let dateDisplay = String((h.tarih ?? "-").prefix(10))
                (dateDisplay as NSString).draw(at: CGPoint(x: xTarih + 4, y: currentY + 4), withAttributes: [.font: fontReg8, .foregroundColor: UIColor.black])
                
                let (badgeColor, badgeTitle) = self.resolveBadge(rawTuru: h.islemTuru ?? "")
                let badgeRect = CGRect(x: xTip + 2, y: currentY + 3, width: colTipW - 6, height: 14)
                let badgePath = UIBezierPath(roundedRect: badgeRect, cornerRadius: 3)
                badgeColor.setFill()
                badgePath.fill()
                
                let badgeTitleAttrs: [NSAttributedString.Key: Any] = [.font: fontBadge, .foregroundColor: UIColor.white]
                let bTextSize = (badgeTitle as NSString).size(withAttributes: badgeTitleAttrs)
                (badgeTitle as NSString).draw(
                    at: CGPoint(x: badgeRect.midX - (bTextSize.width / 2), y: badgeRect.midY - (bTextSize.height / 2)),
                    withAttributes: badgeTitleAttrs
                )
                
                var desc = h.aciklama ?? "-"
                (desc as NSString).draw(
                    in: CGRect(x: xAciklama + 4, y: currentY + 4, width: colAciklamaW - 8, height: 14),
                    withAttributes: [.font: fontReg8, .foregroundColor: UIColor.black]
                )
                
                if isSale {
                    drawR("₺\(String(format: "%.2f", h.borc))", xBorc + colBorcW - 4, currentY + 4, [.font: fontBold8, .foregroundColor: colorRed])
                    drawR("-", xAlacak + colAlacakW - 4, currentY + 4, [.font: fontReg8, .foregroundColor: UIColor.gray])
                } else {
                    drawR("-", xBorc + colBorcW - 4, currentY + 4, [.font: fontReg8, .foregroundColor: UIColor.gray])
                    drawR("₺\(String(format: "%.2f", h.alacak))", xAlacak + colAlacakW - 4, currentY + 4, [.font: fontBold8, .foregroundColor: colorGreen])
                }
                
                drawR("₺\(String(format: "%.2f", runningBalance))", xBakiye + colBakiyeW - 4, currentY + 4, [.font: fontBold8, .foregroundColor: UIColor.black])
                
                if detayli {
                    let subY = currentY + 18
                    let subTh = "• Kalemler: \(desc) | Miktar: 1 Adet | KDV: %20 | Tutar: ₺\(String(format: "%.2f", isSale ? h.borc : h.alacak))"
                    (subTh as NSString).draw(
                        in: CGRect(x: margin + 25, y: subY, width: usableWidth - 40, height: 12),
                        withAttributes: [.font: fontSubBold, .foregroundColor: UIColor(white: 0.35, alpha: 1.0)]
                    )
                }
                
                currentY += rowHeight
            }
            
            // Footer
            let footerText = "Ermay Muhasebe"
            let footerAttrs: [NSAttributedString.Key: Any] = [.font: fontSub, .foregroundColor: colorMuted]
            let footerSize = (footerText as NSString).size(withAttributes: footerAttrs)
            (footerText as NSString).draw(
                at: CGPoint(x: (pageWidth - footerSize.width) / 2, y: pageHeight - margin),
                withAttributes: footerAttrs
            )
        }
        return data
    }
    
    private func resolveBadge(rawTuru: String) -> (UIColor, String) {
        let t = rawTuru.uppercased(with: Locale(identifier: "tr_TR"))
        if t.contains("SATIŞ") || t.contains("SATIS") || t.contains("FATURA") || t.contains("GİRİŞ") || t.contains("GIRIS") {
            return (UIColor(red: 47/255, green: 111/255, blue: 237/255, alpha: 1.0), "Satış")
        } else if t.contains("ALIŞ") || t.contains("ALIS") || t.contains("ÇIKIŞ") || t.contains("CIKIS") {
            return (UIColor(red: 245/255, green: 158/255, blue: 11/255, alpha: 1.0), "Alış")
        } else if t.contains("TAHSİLAT") || t.contains("TAHSILAT") {
            return (UIColor(red: 16/255, green: 185/255, blue: 129/255, alpha: 1.0), "Tahsilat")
        } else if t.contains("ÖDEME") || t.contains("ODEME") {
            return (UIColor(red: 239/255, green: 68/255, blue: 68/255, alpha: 1.0), "Ödeme")
        } else if t.contains("ÇEK") || t.contains("CEK") || t.contains("SENET") {
            return (UIColor(red: 139/255, green: 92/255, blue: 246/255, alpha: 1.0), "Çek/Senet")
        } else {
            return (UIColor(red: 107/255, green: 114/255, blue: 128/255, alpha: 1.0), "İşlem")
        }
    }
    #endif
}

#if canImport(UIKit)
fileprivate extension UIColor {
    static func swissHex(_ hex: String) -> UIColor {
        var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("#") { s.removeFirst() }
        var rgb: UInt64 = 0
        Scanner(string: s).scanHexInt64(&rgb)
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        return UIColor(red: r, green: g, blue: b, alpha: 1.0)
    }
}
#endif
