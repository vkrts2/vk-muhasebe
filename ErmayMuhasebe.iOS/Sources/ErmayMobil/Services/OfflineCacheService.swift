import Foundation

public struct PendingOutboxOperation: Codable, Identifiable, Sendable {
    public let id: String
    public let operationType: String // "invoice" | "financial" | "cari_insert" | "cari_update" | "stok_insert" | "stok_update"
    public let payloadJson: Data
    public let createdAt: String
    public let targetId: String?

    public init(
        id: String = UUID().uuidString,
        operationType: String,
        payloadJson: Data,
        createdAt: String = ISO8601DateFormatter().string(from: Date()),
        targetId: String? = nil
    ) {
        self.id = id
        self.operationType = operationType
        self.payloadJson = payloadJson
        self.createdAt = createdAt
        self.targetId = targetId
    }
}

public final class OfflineCacheService: @unchecked Sendable {
    public static let shared = OfflineCacheService()
    private let fileManager = FileManager.default
    private let queue = DispatchQueue(label: "com.ermay.offlinecache", attributes: .concurrent)
    private let outboxFileName = "__pending_outbox_queue.json"
    private var isFlushing = false

    public var isOfflineModeForced: Bool {
        UserDefaults.standard.bool(forKey: "ermay_ios_offline_mode")
    }

    private var cacheDirectory: URL {
        let base = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first ?? fileManager.temporaryDirectory
        let dir = base.appendingPathComponent("ErmayOfflineCache", isDirectory: true)
        if !fileManager.fileExists(atPath: dir.path) {
            try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    private init() {}

    public func save<T: Encodable>(_ items: [T], key: String) {
        let url = cacheDirectory.appendingPathComponent("\(key).json")
        guard let data = try? JSONEncoder().encode(items) else { return }
        queue.async(flags: .barrier) {
            try? data.write(to: url, options: .atomic)
        }
    }

    public func load<T: Decodable>(_ type: [T].Type, key: String) -> [T]? {
        let url = cacheDirectory.appendingPathComponent("\(key).json")
        var result: [T]? = nil
        queue.sync {
            guard let data = try? Data(contentsOf: url) else { return }
            result = try? JSONDecoder().decode([T].self, from: data)
        }
        return result
    }

    // MARK: - Persistent Outbox Queue (Masaüstü SQLite Outbox Eşdeğeri)
    public func enqueueOutbox(_ op: PendingOutboxOperation) {
        queue.async(flags: .barrier) {
            var current = self.loadOutboxUnlocked()
            current.append(op)
            self.saveOutboxUnlocked(current)
        }
    }

    public func pendingOutboxCount() -> Int {
        var count = 0
        queue.sync {
            count = self.loadOutboxUnlocked().count
        }
        return count
    }

    private func loadOutboxUnlocked() -> [PendingOutboxOperation] {
        let url = cacheDirectory.appendingPathComponent(outboxFileName)
        guard let data = try? Data(contentsOf: url),
              let items = try? JSONDecoder().decode([PendingOutboxOperation].self, from: data) else {
            return []
        }
        return items
    }

    private func saveOutboxUnlocked(_ items: [PendingOutboxOperation]) {
        let url = cacheDirectory.appendingPathComponent(outboxFileName)
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: url, options: .atomic)
    }

    public func flushOutbox() async {
        guard !isOfflineModeForced else { return }
        var snapshot: [PendingOutboxOperation] = []
        queue.sync {
            guard !self.isFlushing else { return }
            snapshot = self.loadOutboxUnlocked()
            if !snapshot.isEmpty { self.isFlushing = true }
        }
        guard !snapshot.isEmpty else { return }
        defer {
            queue.async(flags: .barrier) { self.isFlushing = false }
        }

        var remaining: [PendingOutboxOperation] = []
        var stopOnNetwork = false

        for op in snapshot {
            if stopOnNetwork {
                remaining.append(op)
                continue
            }
            do {
                switch op.operationType {
                case "invoice":
                    if let obj = try JSONSerialization.jsonObject(with: op.payloadJson) as? [String: Any] {
                        let res = try await SupabaseService.shared.rpcRaw(function: "save_invoice_atomic", params: ["p_payload": obj])
                        if let ok = res["success"] as? Bool, !ok {
                            remaining.append(op)
                        }
                    }
                case "financial":
                    if let obj = try JSONSerialization.jsonObject(with: op.payloadJson) as? [String: Any] {
                        let res = try await SupabaseService.shared.rpcRaw(function: "api_save_financial_transaction", params: ["payload": obj])
                        if let ok = res["success"] as? Bool, !ok {
                            remaining.append(op)
                        }
                    }
                case "cari_insert":
                    try await SupabaseService.shared.insertRaw(into: "cariler", data: op.payloadJson)
                case "cari_update":
                    if let tid = op.targetId {
                        try await SupabaseService.shared.updateRaw(table: "cariler", id: tid, data: op.payloadJson)
                    }
                case "stok_insert":
                    try await SupabaseService.shared.insertRaw(into: "stoklar", data: op.payloadJson)
                case "stok_update":
                    if let tid = op.targetId {
                        try await SupabaseService.shared.updateRaw(table: "stoklar", id: tid, data: op.payloadJson)
                    }
                case "musteri_takip_gorev_insert":
                    try await SupabaseService.shared.upsertRaw(into: "musteri_takip_gorevler", data: op.payloadJson, onConflict: "uuid")
                case "musteri_takip_gorev_update":
                    if let tid = op.targetId {
                        try await SupabaseService.shared.updateRaw(table: "musteri_takip_gorevler", id: tid, data: op.payloadJson)
                    }
                case "musteri_takip_gorev_delete":
                    if let tid = op.targetId {
                        try await SupabaseService.shared.delete(table: "musteri_takip_gorevler", id: tid)
                    }
                default:
                    break
                }
            } catch {
                let ns = error as NSError
                if ns.domain == NSURLErrorDomain {
                    stopOnNetwork = true
                }
                remaining.append(op)
            }
        }

        queue.async(flags: .barrier) {
            self.saveOutboxUnlocked(remaining)
        }
    }

    public func clearAll() {
        queue.async(flags: .barrier) {
            try? self.fileManager.removeItem(at: self.cacheDirectory)
        }
    }
}
