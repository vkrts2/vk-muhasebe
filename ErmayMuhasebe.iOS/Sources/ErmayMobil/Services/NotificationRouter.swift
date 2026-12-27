import Foundation
import SwiftUI

public enum NotificationRoute: Equatable, Hashable, Sendable {
    case faturaDetail(id: String)
    case vadeTakip
    case cariDetail(id: String)
    case siparisDetail(id: String)
    case teklifDetail(id: String)
    case kanban(gorevId: String?)
    case finans(tab: String)
    case stokDetail(id: String?)
    case musteriTakipDetay(klasorId: String, initialTab: String?)
}

@MainActor
public final class NotificationRouter: ObservableObject {
    public static let shared = NotificationRouter()

    @Published public var pendingRoute: NotificationRoute? = nil

    private init() {}

    public func handleNotificationUserInfo(_ userInfo: [AnyHashable: Any]) {
        guard let route = Self.parseRoute(userInfo: userInfo) else { return }
        self.pendingRoute = route
    }

    public func open(bildirim: BildirimItem) {
        if let route = Self.parseRoute(
            targetType: bildirim.targetType,
            targetId: bildirim.targetId,
            subTab: bildirim.subTab
        ) {
            self.pendingRoute = route
            return
        }

        // Legacy id-prefix fallback
        if bildirim.id.hasPrefix("auto-fatura-") {
            let fid = String(bildirim.id.dropFirst("auto-fatura-".count))
            if !fid.isEmpty {
                self.pendingRoute = .faturaDetail(id: fid)
                return
            }
        }
        if bildirim.id.hasPrefix("auto-stok-") {
            let sid = String(bildirim.id.dropFirst("auto-stok-".count))
            self.pendingRoute = .stokDetail(id: sid.isEmpty ? nil : sid)
            return
        }
        switch bildirim.id {
        case "auto-summary-kritik-stok", "auto-summary-negatif-stok":
            self.pendingRoute = .stokDetail(id: nil)
        case "auto-summary-geciken-alacak", "auto-summary-yaklasan-vade", "auto-summary-yaslandirilmis-borc", "auto-summary-risk-limiti":
            self.pendingRoute = .vadeTakip
        case "auto-summary-evrak-vade":
            self.pendingRoute = .finans(tab: "cekler")
        case "auto-summary-gunluk-finans":
            self.pendingRoute = .finans(tab: "dashboard")
        default:
            break
        }
    }

    public func clearRoute() {
        pendingRoute = nil
    }

    nonisolated public static func parseRoute(userInfo: [AnyHashable: Any]) -> NotificationRoute? {
        let targetType = (userInfo["targetType"] as? String)
            ?? (userInfo["target_type"] as? String)
            ?? (userInfo["route"] as? String)
        let targetId: String?
        if let str = userInfo["targetId"] as? String {
            targetId = str
        } else if let str = userInfo["target_id"] as? String {
            targetId = str
        } else if let num = userInfo["targetId"] as? NSNumber {
            targetId = num.stringValue
        } else if let num = userInfo["target_id"] as? NSNumber {
            targetId = num.stringValue
        } else {
            targetId = nil
        }
        let subTab = (userInfo["subTab"] as? String)
            ?? (userInfo["sub_tab"] as? String)
            ?? (userInfo["initialTab"] as? String)
        return parseRoute(targetType: targetType, targetId: targetId, subTab: subTab)
    }

    nonisolated public static func parseRoute(
        targetType: String?,
        targetId: String?,
        subTab: String? = nil
    ) -> NotificationRoute? {
        guard let rawType = targetType?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !rawType.isEmpty else {
            return nil
        }
        let cleanId = targetId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSub = subTab?.trimmingCharacters(in: .whitespacesAndNewlines)

        switch rawType {
        case "fatura", "faturadetail":
            if let id = cleanId, !id.isEmpty {
                return .faturaDetail(id: id)
            }
            return .vadeTakip
        case "vadetakip", "vade_takip", "vade":
            return .vadeTakip
        case "cari", "caridetail":
            if let id = cleanId, !id.isEmpty {
                return .cariDetail(id: id)
            }
            return .vadeTakip
        case "siparis", "siparisdetail":
            if let id = cleanId, !id.isEmpty {
                return .siparisDetail(id: id)
            }
            return nil
        case "teklif", "teklifdetail":
            if let id = cleanId, !id.isEmpty {
                return .teklifDetail(id: id)
            }
            return nil
        case "kanban", "gorev", "gorevpanosu":
            return .kanban(gorevId: (cleanId?.isEmpty == false) ? cleanId : nil)
        case "finans":
            let tab = (cleanSub?.isEmpty == false) ? cleanSub! : ((cleanId?.isEmpty == false) ? cleanId! : "dashboard")
            return .finans(tab: tab)
        case "stok", "stokdetail":
            return .stokDetail(id: (cleanId?.isEmpty == false) ? cleanId : nil)
        case "musteritakip", "musteri_takip", "musteri_takip_gorev", "musteritakipdetay":
            if let id = cleanId, !id.isEmpty {
                let tab = (cleanSub?.isEmpty == false) ? cleanSub! : "Gorevler"
                return .musteriTakipDetay(klasorId: id, initialTab: tab)
            }
            return nil
        default:
            return nil
        }
    }
}
