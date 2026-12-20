import Foundation
import SwiftUI
import CryptoKit
#if canImport(UIKit)
import UIKit
#endif

public struct AppReleaseInfo: Codable, Identifiable, Sendable {
    public let id: Int
    public let version: String
    public let channel: String
    public let platform: String
    public let packageType: String
    public let storageBucket: String?
    public let storagePath: String?
    public let downloadUrl: String?
    public let sha256: String
    public let fileSizeBytes: Int64
    public let releaseNotes: String
    public let isMandatory: Bool
    public let minSupportedVersion: String
    public let minSchemaVersion: Int
    public let publishedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case version
        case channel
        case platform
        case packageType = "package_type"
        case storageBucket = "storage_bucket"
        case storagePath = "storage_path"
        case downloadUrl = "download_url"
        case sha256
        case fileSizeBytes = "file_size_bytes"
        case releaseNotes = "release_notes"
        case isMandatory = "is_mandatory"
        case minSupportedVersion = "min_supported_version"
        case minSchemaVersion = "min_schema_version"
        case publishedAt = "published_at"
    }

    public var formattedSize: String {
        guard fileSizeBytes > 0 else { return "Paket" }
        let mb = Double(fileSizeBytes) / (1024.0 * 1024.0)
        return String(format: "%.1f MB", mb)
    }
}

@MainActor
public final class AppUpdateService: ObservableObject {
    public static let shared = AppUpdateService()

    @Published public var availableRelease: AppReleaseInfo? = nil
    @Published public var isChecking: Bool = false
    @Published public var isDownloading: Bool = false
    @Published public var statusMessage: String = ""
    @Published public var showUpdateModal: Bool = false
    @Published public var downloadedIpaURL: URL? = nil

    public var currentVersion: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.4"
        return short.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private init() {}

    public func checkForUpdates(manual: Bool = false) async {
        guard SupabaseService.shared.isConfigured else {
            if manual { statusMessage = "Bulut bağlantısı yapılandırılmadığı için güncelleme kontrol edilemedi." }
            return
        }
        guard !isChecking else { return }
        isChecking = true
        if manual { statusMessage = "Güncellemeler denetleniyor..." }
        defer { isChecking = false }

        do {
            let releases: [AppReleaseInfo] = try await SupabaseService.shared.fetch(
                from: "app_releases",
                filters: [
                    "platform": "eq.ios",
                    "channel": "eq.stable",
                    "is_active": "eq.true"
                ],
                orderBy: "published_at.desc,id.desc",
                limit: 10,
                applyTenantFilter: false
            )

            guard let latest = releases.sorted(by: { compareVersions($0.version, $1.version) > 0 }).first else {
                self.availableRelease = nil
                if manual { statusMessage = "Uygulamanız güncel (v\(currentVersion))." }
                return
            }

            if compareVersions(latest.version, currentVersion) > 0 {
                self.availableRelease = latest
                self.statusMessage = "Yeni sürüm mevcut: v\(latest.version) (\(latest.formattedSize))"
                self.showUpdateModal = true
            } else {
                self.availableRelease = nil
                if manual { statusMessage = "Uygulamanız en güncel sürümde (v\(currentVersion))." }
            }
        } catch {
            if manual {
                statusMessage = "Güncelleme sunucusuna ulaşılamıyor."
            }
        }
    }

    public func resolveSecureDownloadURL(for release: AppReleaseInfo) -> URL? {
        var raw = (release.downloadUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty, let path = release.storagePath, !path.isEmpty {
            let bucket = (release.storageBucket?.isEmpty == false) ? release.storageBucket! : "app-updates"
            let base = SupabaseService.shared.baseUrl.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            raw = "\(base)/storage/v1/object/public/\(bucket)/\(path)"
        }
        guard let url = URL(string: raw), url.scheme?.lowercased() == "https" else {
            return nil
        }
        return url
    }

    public func startOTAInstall(for release: AppReleaseInfo) async {
        guard let downloadURL = resolveSecureDownloadURL(for: release) else {
            statusMessage = "Geçerli ve güvenli (HTTPS) indirme adresi bulunamadı."
            return
        }

        #if canImport(UIKit)
        let encoded = downloadURL.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? downloadURL.absoluteString

        // 1. Apple Developer Ad-Hoc / Enterprise itms-services manifest desteği
        if release.packageType.lowercased() == "ota_manifest" || downloadURL.pathExtension.lowercased() == "plist" {
            if let otaURL = URL(string: "itms-services://?action=download-manifest&url=\(encoded)") {
                await UIApplication.shared.open(otaURL)
                return
            }
        }

        // 2. SideStore kablosuz tek tıkla kurulum
        if let sideStoreCheck = URL(string: "sidestore://"), UIApplication.shared.canOpenURL(sideStoreCheck),
           let installURL = URL(string: "sidestore://install?url=\(encoded)") {
            await UIApplication.shared.open(installURL)
            return
        }

        // 3. AltStore kablosuz tek tıkla kurulum
        if let altStoreCheck = URL(string: "altstore://"), UIApplication.shared.canOpenURL(altStoreCheck),
           let installURL = URL(string: "altstore://install?url=\(encoded)") {
            await UIApplication.shared.open(installURL)
            return
        }

        // 4. Doğrudan IPA indir + SHA-256 doğrula + Paylaşım (ESign / TrollStore / Dosyalar)
        await downloadAndVerifyIPA(release: release, url: downloadURL)
        #endif
    }

    public func downloadAndVerifyIPA(release: AppReleaseInfo, url: URL) async {
        isDownloading = true
        statusMessage = "v\(release.version) indiriliyor ve SHA-256 doğrulanıyor..."
        defer { isDownloading = false }

        do {
            let (tempFileURL, response) = try await URLSession.shared.download(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                statusMessage = "Güncelleme paketi indirilemedi."
                return
            }

            let data = try Data(contentsOf: tempFileURL)
            let expectedSha = release.sha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if expectedSha.count == 64 {
                let digest = SHA256.hash(data: data)
                let actualSha = digest.map { String(format: "%02x", $0) }.joined()
                guard actualSha == expectedSha else {
                    try? FileManager.default.removeItem(at: tempFileURL)
                    statusMessage = "Güvenlik hatası: SHA-256 doğrulaması başarısız!"
                    return
                }
            }

            let safeVer = release.version.replacingOccurrences(of: "/", with: "_")
            let targetURL = FileManager.default.temporaryDirectory.appendingPathComponent("VK_v\(safeVer).ipa")
            try? FileManager.default.removeItem(at: targetURL)
            try FileManager.default.moveItem(at: tempFileURL, to: targetURL)
            self.downloadedIpaURL = targetURL
            self.statusMessage = "v\(release.version) doğrulandı. Kurulum için paylaşım açılıyor..."

            #if canImport(UIKit)
            shareFile(url: targetURL)
            #endif
        } catch {
            statusMessage = "İndirme hatası: \(error.localizedDescription)"
        }
    }

    #if canImport(UIKit)
    private func shareFile(url: URL) {
        let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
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
    }
    #endif

    public func compareVersions(_ lhs: String, _ rhs: String) -> Int {
        let cleanL = lhs.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: "-").first.map(String.init) ?? lhs
        let cleanR = rhs.trimmingCharacters(in: CharacterSet(charactersIn: "vV ")).split(separator: "-").first.map(String.init) ?? rhs
        let partsL = cleanL.split(separator: ".").compactMap { Int($0) }
        let partsR = cleanR.split(separator: ".").compactMap { Int($0) }
        let maxLen = max(partsL.count, partsR.count)
        for i in 0..<maxLen {
            let l = i < partsL.count ? partsL[i] : 0
            let r = i < partsR.count ? partsR[i] : 0
            if l != r { return l > r ? 1 : -1 }
        }
        return 0
    }
}
