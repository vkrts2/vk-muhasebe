import Foundation

public struct CariVadeOpenSlice: Identifiable, Hashable {
    public let id = UUID()
    public let evrakNo: String
    public let islemTuru: String
    public let islemTarihi: Date
    public let vadeTarihi: Date
    public let orijinalTutar: Double
    public let kapananTutar: Double
    public let kalanTutar: Double
    public let gecikmeGunu: Int
    public let statusKind: String // "Overdue", "Today", "Upcoming", "Reverse"
    public let durumText: String

    public var kisaOzet: String {
        "\(AppFormatters.shortDate.string(from: vadeTarihi)): \(AppFormatters.money(kalanTutar))"
    }
}

public struct CariVadeSummary: Identifiable {
    public var id: String { cari.id }
    public let cari: CariKart
    public let cariId: Int
    public let cariKod: String
    public let cariAdi: String
    public let grup: String
    public let tur: String
    public let badgeKind: String // "CustomerReceivable", "SupplierDebt", "SupplierPrepayment", "CustomerAdvance"
    public let statusKind: String // "Overdue", "Today", "Upcoming", "Reverse"
    public let isIncoming: Bool
    public let isReverseBalance: Bool
    public let toplamOlusanTutar: Double
    public let toplamKapananTutar: Double
    public let acikBakiye: Double
    public let vadesiGecmisTutar: Double
    public let enEskiAcikVadeTarihi: Date
    public let sonOdemeTahsilatTarihi: Date?
    public let acikKalemSayisi: Int
    public let gecikmeGunu: Int
    public let ortalamaVadeGunu: Int
    public let acikKalemler: [CariVadeOpenSlice]

    public var isOverdue: Bool {
        !isReverseBalance && gecikmeGunu > 0
    }

    public var kirilimOzetText: String {
        guard !acikKalemler.isEmpty else { return "" }
        var preview = acikKalemler.prefix(4).map { $0.kisaOzet }
        if acikKalemler.count > 4 {
            preview.append("+\(acikKalemler.count - 4) kalem")
        }
        return preview.joined(separator: " · ")
    }

    public var sonOdemeText: String {
        guard let son = sonOdemeTahsilatTarihi else { return "—" }
        return AppFormatters.shortDate.string(from: son)
    }

    public var durumText: String {
        if isReverseBalance {
            return gecikmeGunu <= 0 ? "Avans (Bugün)" : "Avans (\(gecikmeGunu) Gün)"
        }
        if gecikmeGunu > 0 {
            return "\(gecikmeGunu) GÜN GERİDE"
        } else if gecikmeGunu == 0 {
            return "VADESİ BUGÜN"
        } else {
            return "\(abs(gecikmeGunu)) Gün Var"
        }
    }

    public var altBilgiText: String {
        if isReverseBalance {
            return "\(acikKalemSayisi) hareket · \(AppFormatters.shortDate.string(from: enEskiAcikVadeTarihi))"
        }
        if vadesiGecmisTutar > 0 && vadesiGecmisTutar < acikBakiye {
            return "Vadesi Geçen: \(AppFormatters.money(vadesiGecmisTutar))"
        }
        if acikKalemSayisi > 1 {
            let ort: String
            if ortalamaVadeGunu > 0 {
                ort = "\(ortalamaVadeGunu)g geride"
            } else if ortalamaVadeGunu == 0 {
                ort = "Bugün"
            } else {
                ort = "\(abs(ortalamaVadeGunu))g var"
            }
            return "\(acikKalemSayisi) açık kalem · Ort: \(ort)"
        }
        return "1 açık kalem"
    }
}

public enum CariVadeAgingService {
    private struct DebtSlice {
        let evrakNo: String
        let islemTuru: String
        let dueDate: Date
        let txDate: Date
        let id: Int
        let originalAmount: Double
    }

    private static let trLocale = Locale(identifier: "tr_TR")

    public static func calculate(
        cariler: [CariKart],
        hareketler: [CariHareket],
        faturalar: [Fatura],
        referenceDate: Date? = nil
    ) -> [CariVadeSummary] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: referenceDate ?? Date())
        var results: [CariVadeSummary] = []

        let activeFaturalar = faturalar.filter { f in
            guard !f.isDeleted, !f.iptalMi else { return false }
            let d = f.durum.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(with: trLocale)
            return d != "IPTAL" && d != "İPTAL"
        }

        var faturaById: [String: Fatura] = [:]
        var faturaByUuid: [String: Fatura] = [:]
        var faturaByNo: [String: Fatura] = [:]

        for f in activeFaturalar {
            let fIdClean = f.id.trimmingCharacters(in: .whitespacesAndNewlines)
            if !fIdClean.isEmpty && faturaById[fIdClean] == nil {
                faturaById[fIdClean] = f
            }
            let fUuidClean = (f.syncGuid ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !fUuidClean.isEmpty && faturaByUuid[fUuidClean] == nil {
                faturaByUuid[fUuidClean] = f
            }
            let fNoClean = f.faturaNo.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !fNoClean.isEmpty && faturaByNo[fNoClean] == nil {
                faturaByNo[fNoClean] = f
            }
        }

        var movesByCariId: [String: [CariHareket]] = [:]
        var movesByCariUuid: [String: [CariHareket]] = [:]

        for h in hareketler where !h.isDeleted {
            let cid = (h.cariId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !cid.isEmpty && cid != "0" {
                movesByCariId[cid, default: []].append(h)
            } else {
                let cuuid = (h.cariUuid ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !cuuid.isEmpty {
                    movesByCariUuid[cuuid, default: []].append(h)
                }
            }
        }

        for c in cariler where !c.isDeleted {
            var moves: [CariHareket] = []
            let cIdClean = c.id.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cIdClean.isEmpty, let idMoves = movesByCariId[cIdClean] {
                moves.append(contentsOf: idMoves)
            }
            let cUuidClean = (c.syncGuid ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !cUuidClean.isEmpty, let uuidMoves = movesByCariUuid[cUuidClean] {
                moves.append(contentsOf: uuidMoves)
            }

            let moveBorc = moves.reduce(0.0) { $0 + $1.borc }
            let moveAlacak = moves.reduce(0.0) { $0 + $1.alacak }
            let hasDevirMove = moves.contains(where: isDevir)

            let rawDevirBorc = c.devirBorc ?? 0.0
            let rawDevirAlacak = c.devirAlacak ?? 0.0
            let devirBorc = (!hasDevirMove && rawDevirBorc > 0) ? rawDevirBorc : 0.0
            let devirAlacak = (!hasDevirMove && rawDevirAlacak > 0) ? rawDevirAlacak : 0.0

            var netBakiye = (moveBorc + devirBorc) - (moveAlacak + devirAlacak)
            var usedSyntheticBalance = false

            if moves.isEmpty && devirBorc == 0.0 && devirAlacak == 0.0 && abs(c.signedBakiye) >= 0.01 {
                netBakiye = c.signedBakiye
                usedSyntheticBalance = true
            }

            if abs(netBakiye) < 0.01 { continue }

            let (turLabel, badgeKind, isIncoming, isReverseBalance) = classifyCari(c, netBakiye: netBakiye)
            let acikBakiye = abs(netBakiye)

            var candidateSlices: [DebtSlice] = []
            var offset: Double = 0.0
            var lastOffsetDate: Date? = nil
            let cariKayitDate = parseValidDate(c.kayitTarihi ?? c.olusturmaTarihi, calendar: cal) ?? today

            if usedSyntheticBalance {
                candidateSlices.append(DebtSlice(
                    evrakNo: "DEVIR",
                    islemTuru: "Açılış / Devir",
                    dueDate: cariKayitDate,
                    txDate: cariKayitDate,
                    id: 0,
                    originalAmount: acikBakiye
                ))
                offset = 0.0
            } else if netBakiye > 0 {
                for m in moves where m.borc > 0 {
                    let txDate = parseValidDate(m.tarih, calendar: cal) ?? today
                    let evrak = !(m.belgeNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? m.belgeNo!.trimmingCharacters(in: .whitespacesAndNewlines)
                        : "H-\(m.id)"
                    let tur = !(m.islemTuru ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? m.islemTuru!.trimmingCharacters(in: .whitespacesAndNewlines)
                        : "Borç"
                    let dueDate = resolveDueDate(
                        m,
                        fallbackToday: today,
                        calendar: cal,
                        faturaById: faturaById,
                        faturaByUuid: faturaByUuid,
                        faturaByNo: faturaByNo
                    )
                    candidateSlices.append(DebtSlice(
                        evrakNo: evrak,
                        islemTuru: tur,
                        dueDate: dueDate,
                        txDate: txDate,
                        id: Int(m.id) ?? 0,
                        originalAmount: m.borc
                    ))
                }
                if devirBorc > 0 {
                    candidateSlices.append(DebtSlice(
                        evrakNo: "DEVIR",
                        islemTuru: "Devir Borç",
                        dueDate: cariKayitDate,
                        txDate: cariKayitDate,
                        id: 0,
                        originalAmount: devirBorc
                    ))
                }
                offset = moveAlacak + devirAlacak
                let lastCredit = moves
                    .compactMap { m -> (Date, Int)? in
                        guard m.alacak > 0, !isDevir(m), let d = parseValidDate(m.tarih, calendar: cal) else { return nil }
                        return (d, Int(m.id) ?? 0)
                    }
                    .sorted { lhs, rhs in
                        if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
                        return lhs.1 > rhs.1
                    }
                    .first
                lastOffsetDate = lastCredit?.0
            } else {
                for m in moves where m.alacak > 0 {
                    let txDate = parseValidDate(m.tarih, calendar: cal) ?? today
                    let evrak = !(m.belgeNo ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? m.belgeNo!.trimmingCharacters(in: .whitespacesAndNewlines)
                        : "H-\(m.id)"
                    let tur = !(m.islemTuru ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? m.islemTuru!.trimmingCharacters(in: .whitespacesAndNewlines)
                        : "Alacak"
                    let dueDate = resolveDueDate(
                        m,
                        fallbackToday: today,
                        calendar: cal,
                        faturaById: faturaById,
                        faturaByUuid: faturaByUuid,
                        faturaByNo: faturaByNo
                    )
                    candidateSlices.append(DebtSlice(
                        evrakNo: evrak,
                        islemTuru: tur,
                        dueDate: dueDate,
                        txDate: txDate,
                        id: Int(m.id) ?? 0,
                        originalAmount: m.alacak
                    ))
                }
                if devirAlacak > 0 {
                    candidateSlices.append(DebtSlice(
                        evrakNo: "DEVIR",
                        islemTuru: "Devir Alacak",
                        dueDate: cariKayitDate,
                        txDate: cariKayitDate,
                        id: 0,
                        originalAmount: devirAlacak
                    ))
                }
                offset = moveBorc + devirBorc
                let lastDebit = moves
                    .compactMap { m -> (Date, Int)? in
                        guard m.borc > 0, !isDevir(m), let d = parseValidDate(m.tarih, calendar: cal) else { return nil }
                        return (d, Int(m.id) ?? 0)
                    }
                    .sorted { lhs, rhs in
                        if lhs.0 != rhs.0 { return lhs.0 > rhs.0 }
                        return lhs.1 > rhs.1
                    }
                    .first
                lastOffsetDate = lastDebit?.0
            }

            let orderedSlices = candidateSlices.sorted { lhs, rhs in
                if lhs.dueDate != rhs.dueDate { return lhs.dueDate < rhs.dueDate }
                if lhs.txDate != rhs.txDate { return lhs.txDate < rhs.txDate }
                return lhs.id < rhs.id
            }

            var openSlices: [CariVadeOpenSlice] = []
            var remainingOffset = offset

            for slice in orderedSlices {
                if remainingOffset >= slice.originalAmount {
                    remainingOffset -= slice.originalAmount
                    continue
                }

                let closedAmount = max(0.0, remainingOffset)
                let openAmount = slice.originalAmount - closedAmount
                remainingOffset = 0.0
                if openAmount > 0.001 {
                    let sliceDelay = cal.dateComponents([.day], from: slice.dueDate, to: today).day ?? 0
                    let sliceStatus: String
                    let sliceDurumText: String
                    if isReverseBalance {
                        sliceStatus = "Reverse"
                        sliceDurumText = sliceDelay <= 0 ? "Avans (Bugün)" : "Avans (\(sliceDelay) Gün)"
                    } else if sliceDelay > 0 {
                        sliceStatus = "Overdue"
                        sliceDurumText = "\(sliceDelay) GÜN GERİDE"
                    } else if sliceDelay == 0 {
                        sliceStatus = "Today"
                        sliceDurumText = "VADESİ BUGÜN"
                    } else {
                        sliceStatus = "Upcoming"
                        sliceDurumText = "\(abs(sliceDelay)) Gün Var"
                    }

                    openSlices.append(CariVadeOpenSlice(
                        evrakNo: slice.evrakNo,
                        islemTuru: slice.islemTuru,
                        islemTarihi: slice.txDate,
                        vadeTarihi: slice.dueDate,
                        orijinalTutar: round2(slice.originalAmount),
                        kapananTutar: round2(closedAmount),
                        kalanTutar: round2(openAmount),
                        gecikmeGunu: sliceDelay,
                        statusKind: sliceStatus,
                        durumText: sliceDurumText
                    ))
                }
            }

            if openSlices.isEmpty {
                openSlices.append(CariVadeOpenSlice(
                    evrakNo: "DEVIR",
                    islemTuru: turLabel,
                    islemTarihi: today,
                    vadeTarihi: today,
                    orijinalTutar: round2(acikBakiye),
                    kapananTutar: 0.0,
                    kalanTutar: round2(acikBakiye),
                    gecikmeGunu: 0,
                    statusKind: isReverseBalance ? "Reverse" : "Today",
                    durumText: isReverseBalance ? "Avans (Bugün)" : "VADESİ BUGÜN"
                ))
            }

            let oldestDueDate = openSlices[0].vadeTarihi
            let gecikmeGunu = cal.dateComponents([.day], from: oldestDueDate, to: today).day ?? 0
            let totalGross = candidateSlices.reduce(0.0) { $0 + $1.originalAmount }
            let totalOpen = openSlices.reduce(0.0) { $0 + $1.kalanTutar }
            let weightedDaySum = openSlices.reduce(0.0) { acc, s in
                let d = cal.dateComponents([.day], from: s.vadeTarihi, to: today).day ?? 0
                return acc + (s.kalanTutar * Double(d))
            }
            let ortalamaVadeGunu = totalOpen > 0 ? Int((weightedDaySum / totalOpen).rounded()) : 0
            let vadesiGecmisTutar = isReverseBalance
                ? 0.0
                : openSlices.filter { $0.vadeTarihi < today }.reduce(0.0) { $0 + $1.kalanTutar }

            let statusKind: String
            if isReverseBalance {
                statusKind = "Reverse"
            } else if gecikmeGunu > 0 {
                statusKind = "Overdue"
            } else if gecikmeGunu == 0 {
                statusKind = "Today"
            } else {
                statusKind = "Upcoming"
            }

            let cleanUnvan = c.unvan.trimmingCharacters(in: .whitespacesAndNewlines)
            results.append(CariVadeSummary(
                cari: c,
                cariId: Int(c.id) ?? 0,
                cariKod: c.cariKodu ?? "",
                cariAdi: cleanUnvan.isEmpty ? "Bilinmeyen Cari" : c.unvan,
                grup: c.grup ?? "",
                tur: turLabel,
                badgeKind: badgeKind,
                statusKind: statusKind,
                isIncoming: isIncoming,
                isReverseBalance: isReverseBalance,
                toplamOlusanTutar: round2(totalGross),
                toplamKapananTutar: round2(offset),
                acikBakiye: round2(acikBakiye),
                vadesiGecmisTutar: round2(vadesiGecmisTutar),
                enEskiAcikVadeTarihi: oldestDueDate,
                sonOdemeTahsilatTarihi: lastOffsetDate,
                acikKalemSayisi: openSlices.count,
                gecikmeGunu: gecikmeGunu,
                ortalamaVadeGunu: ortalamaVadeGunu,
                acikKalemler: openSlices
            ))
        }

        return results.sorted { lhs, rhs in
            let lGroup = lhs.isReverseBalance ? 2 : (lhs.gecikmeGunu > 0 ? 0 : 1)
            let rGroup = rhs.isReverseBalance ? 2 : (rhs.gecikmeGunu > 0 ? 0 : 1)
            if lGroup != rGroup { return lGroup < rGroup }

            if lGroup == 0 && lhs.gecikmeGunu != rhs.gecikmeGunu {
                return lhs.gecikmeGunu > rhs.gecikmeGunu
            }
            if lGroup == 1 && lhs.enEskiAcikVadeTarihi != rhs.enEskiAcikVadeTarihi {
                return lhs.enEskiAcikVadeTarihi < rhs.enEskiAcikVadeTarihi
            }
            if abs(lhs.acikBakiye - rhs.acikBakiye) > 0.0001 {
                return lhs.acikBakiye > rhs.acikBakiye
            }
            return lhs.cariAdi.localizedCaseInsensitiveCompare(rhs.cariAdi) == .orderedAscending
        }
    }

    private static func resolveDueDate(
        _ h: CariHareket,
        fallbackToday: Date,
        calendar: Calendar,
        faturaById: [String: Fatura],
        faturaByUuid: [String: Fatura],
        faturaByNo: [String: Fatura]
    ) -> Date {
        var linked: Fatura? = nil
        if let fId = h.faturaId?.trimmingCharacters(in: .whitespacesAndNewlines), !fId.isEmpty, fId != "0" {
            linked = faturaById[fId]
        }
        if linked == nil, let fUuid = h.faturaUuid?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !fUuid.isEmpty {
            linked = faturaByUuid[fUuid]
        }
        if linked == nil, let bNo = h.belgeNo?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !bNo.isEmpty {
            linked = faturaByNo[bNo]
        }

        if let f = linked {
            if let vDate = parseValidDate(f.vadeTarihi, calendar: calendar) {
                return vDate
            }
            if let fDate = parseValidDate(f.tarih, calendar: calendar) {
                return fDate
            }
        }

        if let hVade = parseValidDate(h.vadeTarihi, calendar: calendar) {
            return hVade
        }
        if let hTarih = parseValidDate(h.tarih, calendar: calendar) {
            return hTarih
        }
        return fallbackToday
    }

    private static func isDevir(_ m: CariHareket) -> Bool {
        let tur = (m.islemTuru ?? "").lowercased(with: trLocale)
        let ref = (m.refId ?? "").lowercased(with: trLocale)
        let evrak = (m.belgeNo ?? "").lowercased(with: trLocale)
        let aciklama = (m.aciklama ?? "").lowercased(with: trLocale)

        return tur.contains("devir") ||
               tur.contains("açılış") ||
               tur.contains("acilis") ||
               ref.hasPrefix("devir") ||
               ref.hasPrefix("acilis") ||
               evrak.hasPrefix("devir") ||
               evrak.hasPrefix("acilis") ||
               evrak.contains("devir") ||
               evrak.contains("açılış") ||
               evrak.contains("acilis") ||
               aciklama.contains("devir") ||
               aciklama.contains("açılış") ||
               aciklama.contains("acilis")
    }

    private static func classifyCari(_ c: CariKart, netBakiye: Double) -> (turLabel: String, badgeKind: String, isIncoming: Bool, isReverseBalance: Bool) {
        let roleText = "\(c.grup ?? "") \(c.cariTuru ?? "")".lowercased(with: trLocale)
        let isSupplier = roleText.contains("tedarik") ||
                         roleText.contains("satıcı") ||
                         roleText.contains("satici")
        let isCustomer = roleText.contains("müşteri") ||
                         roleText.contains("musteri") ||
                         roleText.contains("alıcı") ||
                         roleText.contains("alici")

        if isSupplier && isCustomer {
            return netBakiye > 0
                ? ("Müşteri Alacağı", "CustomerReceivable", true, false)
                : ("Tedarikçi Borcu", "SupplierDebt", false, false)
        }

        if isSupplier {
            return netBakiye < 0
                ? ("Tedarikçi Borcu", "SupplierDebt", false, false)
                : ("Önden Ödeme", "SupplierPrepayment", true, true)
        }

        return netBakiye > 0
            ? ("Müşteri Alacağı", "CustomerReceivable", true, false)
            : ("Müşteri Avansı", "CustomerAdvance", false, true)
    }

    private static func parseValidDate(_ raw: String?, calendar: Calendar) -> Date? {
        guard let str = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !str.isEmpty else { return nil }
        guard let parsed = AppFormatters.parseDate(String(str.prefix(10))) ?? AppFormatters.parseDate(str) else { return nil }
        let year = calendar.component(.year, from: parsed)
        guard year >= 2000 else { return nil }
        return calendar.startOfDay(for: parsed)
    }

    private static func round2(_ value: Double) -> Double {
        (value * 100.0).rounded() / 100.0
    }
}
