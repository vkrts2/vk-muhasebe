// Sources/ErmayMobil/Services/DataStore.swift
import Foundation
import Combine
import SwiftUI

@MainActor
public final class DataStore: ObservableObject {
    public static let shared = DataStore()

    // Published State for SwiftUI Direct Binding (Pure In-Memory, Backed by Direct PostgreSQL)
    @Published public var cariler: [CariKart] = []
    @Published public var stoklar: [StokKart] = []
    @Published public var stokGruplar: [String] = []
    @Published public var faturalar: [Fatura] = []
    @Published public var mtKlasorler: [MusteriTakipKlasor] = []
    @Published public var musteriTakipGorevler: [MusteriTakipGorev] = []

    // Loading Indicators
    @Published public var isLoadingCariler: Bool = false
    @Published public var isLoadingStoklar: Bool = false
    @Published public var isLoadingFaturalar: Bool = false
    @Published public var isSyncingAll: Bool = false

    // Metadata
    @Published public var lastSyncDate: Date? = nil
    @Published public var syncErrorMessage: String? = nil
    private var cancellables = Set<AnyCancellable>()

    public var currentFiscalYear: String {
        let yr = SupabaseService.shared.activeFiscalYear.trimmingCharacters(in: .whitespacesAndNewlines)
        return yr.isEmpty ? String(Calendar.current.component(.year, from: Date())) : yr
    }

    private init() {
        // Doğrudan Supabase bağlantısı: yerel disk önbelleği kullanılmaz (varsa eski önbellek temizlenir)
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            let legacyCacheDir = docs.appendingPathComponent("OfflineCache", isDirectory: true)
            try? FileManager.default.removeItem(at: legacyCacheDir)
        }

        SupabaseService.shared.$activeFiscalYear
            .dropFirst()
            .removeDuplicates()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.loadAll(force: true)
                    NotificationCenter.default.post(name: .supabaseRealtimeDataChanged, object: nil, userInfo: ["table": "mali_yil"])
                }
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .supabaseRealtimeDataChanged)
            .sink { [weak self] notification in
                let table = (notification.userInfo?["table"] as? String)?.lowercased()
                Task { @MainActor [weak self] in
                    await self?.handleRealtimeTableChange(table: table)
                }
            }
            .store(in: &cancellables)
    }

    public func clearMemoryCache() {
        self.cariler = []
        self.stoklar = []
        self.stokGruplar = []
        self.faturalar = []
        self.mtKlasorler = []
        self.musteriTakipGorevler = []
        self.lastSyncDate = nil
        self.syncErrorMessage = nil
    }

    private func handleRealtimeTableChange(table: String?) async {
        guard SupabaseService.shared.isConfigured, AuthService.shared.isAuthenticated else { return }
        switch table {
        case "mali_yil":
            break
        case "cariler", "cari_hareketler":
            await loadCarilerCacheFirst(forceCloudRefresh: true)
        case "stoklar", "stok_hareketler":
            await loadStoklarCacheFirst(forceCloudRefresh: true)
        case "stok_gruplar":
            await loadStokGruplar()
        case "faturalar", "fatura_detaylar":
            await loadFaturalarCacheFirst(forceCloudRefresh: true)
            await loadCarilerCacheFirst(forceCloudRefresh: true)
            await loadStoklarCacheFirst(forceCloudRefresh: true)
        case "kasalar", "bankalar", "kasa_hareketler", "banka_hareketler", "cekler", "senetler", "kredi_karti_islemler", "eft_islemler":
            await loadCarilerCacheFirst(forceCloudRefresh: true)
            await loadFaturalarCacheFirst(forceCloudRefresh: true)
        case "siparisler", "siparis_detaylar", "teklifler", "teklif_detaylar":
            await loadStoklarCacheFirst(forceCloudRefresh: true)
        case "musteri_takip_gorevler", "musteri_takip_klasorler", "musteri_takip_detaylar":
            await loadMusteriTakipGorevler(forceCloudRefresh: true)
        case nil, "":
            await syncAll()
        default:
            break
        }
        NotificationManager.shared.refreshAccountingAlerts(stoklar: self.stoklar, faturalar: self.faturalar)
        await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false)
    }

    // MARK: - Direct PostgreSQL Cariler
    public func loadAll(force: Bool = true) async {
        let shouldForce = force || self.cariler.isEmpty || self.stoklar.isEmpty || self.faturalar.isEmpty
        await OfflineCacheService.shared.flushOutbox()
        await loadCarilerCacheFirst(forceCloudRefresh: shouldForce || true)
        await loadStoklarCacheFirst(forceCloudRefresh: shouldForce || true)
        await loadFaturalarCacheFirst(forceCloudRefresh: shouldForce || true)
        await loadMusteriTakipGorevler(forceCloudRefresh: shouldForce || true)
        NotificationManager.shared.refreshAccountingAlerts(stoklar: self.stoklar, faturalar: self.faturalar)
        await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false)
    }

    public func loadCariler(force: Bool = true) async {
        await loadCarilerCacheFirst(forceCloudRefresh: force)
    }

    public func loadStoklar(force: Bool = true) async {
        await loadStoklarCacheFirst(forceCloudRefresh: force)
    }

    public func loadFaturalar(force: Bool = true) async {
        await loadFaturalarCacheFirst(forceCloudRefresh: force)
    }

    public func loadCarilerCacheFirst(forceCloudRefresh: Bool = true) async {
        guard forceCloudRefresh, SupabaseService.shared.isConfigured else { return }
        isLoadingCariler = self.cariler.isEmpty
        defer { isLoadingCariler = false }

        do {
            let cloudCariler = try await SupabaseService.shared.fetchCariler()
            self.cariler = cloudCariler
            self.lastSyncDate = Date()
            self.syncErrorMessage = nil
        } catch {
            self.syncErrorMessage = error.localizedDescription
            print("[DataStore] Supabase cariler fetch error: \(error)")
        }
    }

    // MARK: - Direct PostgreSQL Stoklar
    public func loadStoklarCacheFirst(forceCloudRefresh: Bool = true) async {
        guard forceCloudRefresh, SupabaseService.shared.isConfigured else { return }
        isLoadingStoklar = self.stoklar.isEmpty
        defer { isLoadingStoklar = false }

        do {
            let cloudStoklar = try await SupabaseService.shared.fetchStoklar()
            self.stoklar = cloudStoklar
            self.lastSyncDate = Date()
            self.syncErrorMessage = nil
            await loadStokGruplar()
        } catch {
            self.syncErrorMessage = error.localizedDescription
            print("[DataStore] Supabase stoklar fetch error: \(error)")
        }
    }

    public func loadStokGruplar() async {
        var remoteGroups: [StokGrup] = []
        if SupabaseService.shared.isConfigured {
            do {
                remoteGroups = try await SupabaseService.shared.fetch(from: "stok_gruplar", orderBy: "grup_adi.asc", limit: 2000)
            } catch {
                print("[DataStore] Supabase stok_gruplar fetch error: \(error)")
            }
        }

        let trLocale = Locale(identifier: "tr_TR")
        var seenLower = Set<String>()
        var merged: [String] = []

        func addIfUnique(_ raw: String?) {
            guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return }
            let key = trimmed.lowercased(with: trLocale)
            if !seenLower.contains(key) {
                seenLower.insert(key)
                merged.append(trimmed)
            }
        }

        for grp in remoteGroups where !grp.isDeleted {
            addIfUnique(grp.grupAdi)
        }
        for stok in self.stoklar where !stok.isDeleted {
            addIfUnique(stok.grupAdi ?? stok.kategori)
        }

        self.stokGruplar = merged.sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    public func saveStokGrupIfNeeded(_ rawName: String) async throws {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let trLocale = Locale(identifier: "tr_TR")
        let targetKey = trimmed.lowercased(with: trLocale)

        let existingRemote: [StokGrup] = try await SupabaseService.shared.fetch(from: "stok_gruplar", orderBy: "grup_adi.asc", limit: 2000)
        if existingRemote.contains(where: { !$0.isDeleted && $0.grupAdi.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(with: trLocale) == targetKey }) {
            await loadStokGruplar()
            return
        }

        let nowIso = ISO8601DateFormatter().string(from: Date())
        let payload: [String: Any] = [
            "uuid": UUID().uuidString.lowercased(),
            "tenant_id": SupabaseService.shared.tenantId,
            "grup_adi": trimmed,
            "is_deleted": false,
            "updated_at": nowIso
        ]
        let data = try JSONSerialization.data(withJSONObject: payload)
        try await SupabaseService.shared.insertRaw(into: "stok_gruplar", data: data)
        await loadStokGruplar()
    }

    // MARK: - Direct PostgreSQL Faturalar
    public func loadFaturalarCacheFirst(forceCloudRefresh: Bool = true) async {
        guard forceCloudRefresh, SupabaseService.shared.isConfigured else { return }
        isLoadingFaturalar = self.faturalar.isEmpty
        defer { isLoadingFaturalar = false }

        do {
            let cloudFaturalar: [Fatura] = try await SupabaseService.shared.fetch(from: "faturalar", orderBy: "tarih.desc", limit: 5000)
            self.faturalar = cloudFaturalar
            self.lastSyncDate = Date()
            self.syncErrorMessage = nil
        } catch {
            self.syncErrorMessage = error.localizedDescription
            print("[DataStore] Supabase faturalar fetch error: \(error)")
        }
    }

    // MARK: - Global Full Refresh
    public func refreshAll(force: Bool = true) async {
        await syncAll()
    }

    public func syncAll() async {
        guard !isSyncingAll else { return }
        isSyncingAll = true
        defer { isSyncingAll = false }

        await OfflineCacheService.shared.flushOutbox()
        await loadCarilerCacheFirst(forceCloudRefresh: true)
        await loadStoklarCacheFirst(forceCloudRefresh: true)
        await loadFaturalarCacheFirst(forceCloudRefresh: true)
        await loadMusteriTakipGorevler(forceCloudRefresh: true)
        NotificationManager.shared.refreshAccountingAlerts(stoklar: self.stoklar, faturalar: self.faturalar)
        await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false)
    }

    // MARK: - Müşteri Takip Klasörler & Tarihli Görevler (Direct Supabase + Offline Outbox)
    public func loadMusteriTakipKlasorler(forceCloudRefresh: Bool = true) async {
        if self.mtKlasorler.isEmpty,
           let cached = OfflineCacheService.shared.load([MusteriTakipKlasor].self, key: "musteri_takip_klasorler") {
            self.mtKlasorler = cached.filter { !($0.isDeleted ?? false) }
        }
        guard forceCloudRefresh, SupabaseService.shared.isConfigured else { return }
        do {
            let fetched: [MusteriTakipKlasor] = try await SupabaseService.shared.fetch(
                from: "musteri_takip_klasorler",
                orderBy: "id.desc",
                limit: 5000
            )
            let active = fetched.filter { !($0.isDeleted ?? false) }
            self.mtKlasorler = active
            OfflineCacheService.shared.save(active, key: "musteri_takip_klasorler")
        } catch {
            print("[DataStore] Supabase musteri_takip_klasorler fetch error: \(error)")
        }
    }

    public func loadMusteriTakipGorevler(forceCloudRefresh: Bool = true) async {
        await loadMusteriTakipKlasorler(forceCloudRefresh: forceCloudRefresh)
        if self.musteriTakipGorevler.isEmpty,
           let cached = OfflineCacheService.shared.load([MusteriTakipGorev].self, key: "musteri_takip_gorevler") {
            self.musteriTakipGorevler = cached.filter { !($0.isDeleted ?? false) }
        }
        guard forceCloudRefresh, SupabaseService.shared.isConfigured else { return }
        do {
            let fetched: [MusteriTakipGorev] = try await SupabaseService.shared.fetch(
                from: "musteri_takip_gorevler",
                orderBy: "gorev_tarihi.asc",
                limit: 5000
            )
            let active = fetched.filter { !($0.isDeleted ?? false) }
            self.musteriTakipGorevler = active
            OfflineCacheService.shared.save(active, key: "musteri_takip_gorevler")
        } catch {
            print("[DataStore] Supabase musteri_takip_gorevler fetch error: \(error)")
        }
    }

    public func saveMusteriTakipGorev(_ gorev: MusteriTakipGorev, isUpdate: Bool = false) async {
        var item = gorev
        let nowIso = AppFormatters.formatUtcIso8601()
        item.updatedAt = nowIso
        if item.createdAt == nil { item.createdAt = nowIso }
        if item.tenantId == nil || item.tenantId?.isEmpty == true {
            item.tenantId = SupabaseService.shared.tenantId
        }

        if let idx = musteriTakipGorevler.firstIndex(where: { $0.id == item.id || $0.uuid == item.uuid }) {
            musteriTakipGorevler[idx] = item
        } else {
            musteriTakipGorevler.append(item)
        }
        musteriTakipGorevler.sort { $0.gorevTarihi < $1.gorevTarihi }
        OfflineCacheService.shared.save(musteriTakipGorevler, key: "musteri_takip_gorevler")

        let encoder = JSONEncoder()
        if let payloadData = try? encoder.encode(item) {
            if OfflineCacheService.shared.isOfflineModeForced || !NetworkMonitor.shared.isOnline || !SupabaseService.shared.isConfigured {
                OfflineCacheService.shared.enqueueOutbox(PendingOutboxOperation(
                    operationType: isUpdate ? "musteri_takip_gorev_update" : "musteri_takip_gorev_insert",
                    payloadJson: payloadData,
                    targetId: String(item.id)
                ))
            } else {
                do {
                    if isUpdate {
                        try await SupabaseService.shared.updateRaw(table: "musteri_takip_gorevler", id: String(item.id), data: payloadData)
                    } else {
                        try await SupabaseService.shared.upsertRaw(into: "musteri_takip_gorevler", data: payloadData, onConflict: "uuid")
                    }
                    await loadMusteriTakipGorevler(forceCloudRefresh: true)
                } catch {
                    OfflineCacheService.shared.enqueueOutbox(PendingOutboxOperation(
                        operationType: isUpdate ? "musteri_takip_gorev_update" : "musteri_takip_gorev_insert",
                        payloadJson: payloadData,
                        targetId: String(item.id)
                    ))
                }
            }
        }
        await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false)
    }

    public func toggleMusteriTakipGorev(_ gorev: MusteriTakipGorev, tamamlandi: Bool) async {
        var updated = gorev
        let nowIso = AppFormatters.formatUtcIso8601()
        updated.tamamlandi = tamamlandi
        updated.tamamlanmaTarihi = tamamlandi ? nowIso : nil
        updated.updatedAt = nowIso
        updated.version = (gorev.version ?? 1) + 1
        await saveMusteriTakipGorev(updated, isUpdate: true)
    }

    public func deleteMusteriTakipGorev(_ gorev: MusteriTakipGorev) async {
        musteriTakipGorevler.removeAll { $0.id == gorev.id || $0.uuid == gorev.uuid }
        OfflineCacheService.shared.save(musteriTakipGorevler, key: "musteri_takip_gorevler")

        if OfflineCacheService.shared.isOfflineModeForced || !NetworkMonitor.shared.isOnline || !SupabaseService.shared.isConfigured {
            OfflineCacheService.shared.enqueueOutbox(PendingOutboxOperation(
                operationType: "musteri_takip_gorev_delete",
                payloadJson: Data(),
                targetId: String(gorev.id)
            ))
        } else {
            do {
                try await SupabaseService.shared.delete(table: "musteri_takip_gorevler", id: String(gorev.id))
            } catch {
                OfflineCacheService.shared.enqueueOutbox(PendingOutboxOperation(
                    operationType: "musteri_takip_gorev_delete",
                    payloadJson: Data(),
                    targetId: String(gorev.id)
                ))
            }
        }
        await NotificationManager.shared.syncLockScreenNotifications(forceRefreshData: false)
    }

    // MARK: - Direct Save Helpers (Doğrudan Supabase)
    public func saveStok(_ item: StokKart, isUpdate: Bool = false) async throws {
        if isUpdate {
            try await SupabaseService.shared.update(table: "stoklar", id: item.id, item: item)
        } else {
            try await SupabaseService.shared.insert(into: "stoklar", item: item)
        }
        await loadStoklarCacheFirst(forceCloudRefresh: true)
        NotificationManager.shared.refreshAccountingAlerts(stoklar: self.stoklar, faturalar: self.faturalar)
    }

    public func saveCari(_ item: CariKart, isUpdate: Bool = false) async throws {
        if isUpdate {
            try await SupabaseService.shared.update(table: "cariler", id: item.id, item: item)
        } else {
            try await SupabaseService.shared.insert(into: "cariler", item: item)
        }
        await loadCarilerCacheFirst(forceCloudRefresh: true)
    }
}
