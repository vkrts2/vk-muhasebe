using System;
using System.Collections.Generic;
using System.Linq;
using ErmayMuhasebe.Models;

namespace ErmayMuhasebe.Services;

public class CariVadeOpenSlice
{
    public string EvrakNo { get; set; } = "";
    public string IslemTuru { get; set; } = "";
    public DateTime IslemTarihi { get; set; }
    public DateTime VadeTarihi { get; set; }
    public decimal OrijinalTutar { get; set; }
    public decimal KapananTutar { get; set; }
    public decimal KalanTutar { get; set; }
    public int GecikmeGunu { get; set; }
    public string StatusKind { get; set; } = "Upcoming";
    public string DurumText { get; set; } = "";
    public string KisaOzet => $"{VadeTarihi:dd.MM.yyyy}: {KalanTutar:N2} ₺";
}

public class CariVadeSummary
{
    public int CariId { get; set; }
    public string CariKod { get; set; } = "";
    public string CariAdi { get; set; } = "";
    public string Grup { get; set; } = "";
    public string Tur { get; set; } = "";
    public string BadgeKind { get; set; } = "CustomerReceivable";
    public string StatusKind { get; set; } = "Upcoming";
    public bool IsIncoming { get; set; }
    public bool IsReverseBalance { get; set; }
    public decimal ToplamOlusanTutar { get; set; }
    public decimal ToplamKapananTutar { get; set; }
    public decimal AcikBakiye { get; set; }
    public decimal VadesiGecmisTutar { get; set; }
    public DateTime EnEskiAcikVadeTarihi { get; set; }
    public DateTime? SonOdemeTahsilatTarihi { get; set; }
    public int AcikKalemSayisi { get; set; }
    public int GecikmeGunu { get; set; }
    public int OrtalamaVadeGunu { get; set; }
    public List<CariVadeOpenSlice> AcikKalemler { get; set; } = new();
    public bool IsOverdue => !IsReverseBalance && GecikmeGunu > 0;

    public string KirilimOzetText
    {
        get
        {
            if (AcikKalemler == null || AcikKalemler.Count == 0) return "";
            var preview = AcikKalemler.Take(4).Select(s => s.KisaOzet).ToList();
            if (AcikKalemler.Count > 4)
                preview.Add($"+{AcikKalemler.Count - 4} kalem");
            return string.Join(" · ", preview);
        }
    }

    public string SonOdemeText => SonOdemeTahsilatTarihi.HasValue
        ? SonOdemeTahsilatTarihi.Value.ToString("dd.MM.yyyy")
        : "—";

    public string DurumText => IsReverseBalance
        ? (GecikmeGunu <= 0 ? "Avans (Bugün)" : $"Avans ({GecikmeGunu} Gün)")
        : (GecikmeGunu > 0
            ? $"{GecikmeGunu} GÜN GERİDE"
            : (GecikmeGunu == 0 ? "VADESİ BUGÜN" : $"{Math.Abs(GecikmeGunu)} Gün Var"));

    public string AltBilgiText
    {
        get
        {
            if (IsReverseBalance)
                return $"{AcikKalemSayisi} hareket · {EnEskiAcikVadeTarihi:dd.MM.yyyy}";
            if (VadesiGecmisTutar > 0 && VadesiGecmisTutar < AcikBakiye)
                return $"Vadesi Geçen: {VadesiGecmisTutar:N2} ₺";
            if (AcikKalemSayisi > 1)
            {
                string ort = OrtalamaVadeGunu > 0
                    ? $"{OrtalamaVadeGunu}g geride"
                    : (OrtalamaVadeGunu == 0 ? "Bugün" : $"{Math.Abs(OrtalamaVadeGunu)}g var");
                return $"{AcikKalemSayisi} açık kalem · Ort: {ort}";
            }
            return "1 açık kalem";
        }
    }
}

public static class CariVadeAgingCalculator
{
    private readonly struct DebtSlice
    {
        public DebtSlice(string evrakNo, string islemTuru, DateTime dueDate, DateTime txDate, int id, decimal originalAmount)
        {
            EvrakNo = evrakNo;
            IslemTuru = islemTuru;
            DueDate = dueDate;
            TxDate = txDate;
            Id = id;
            OriginalAmount = originalAmount;
        }

        public string EvrakNo { get; }
        public string IslemTuru { get; }
        public DateTime DueDate { get; }
        public DateTime TxDate { get; }
        public int Id { get; }
        public decimal OriginalAmount { get; }
    }

    /// <summary>
    /// Carilerin net bakiyesini ve açık kalan kalemlerin fatura vade tarihi bazlı FIFO yaşlandırmasını hesaplar.
    /// Tüm tahsilatlar, ödemeler, alınan/verilen çekler ve ciro/yönlendirme hareketleri cari_hareketler üzerinden dahil edilir.
    /// </summary>
    public static List<CariVadeSummary> Calculate(
        IEnumerable<CariKart> cariler,
        IEnumerable<CariHareket> hareketler,
        IEnumerable<Fatura> faturalar,
        DateTime? referenceDate = null)
    {
        var today = (referenceDate ?? DateTime.Today).Date;
        var results = new List<CariVadeSummary>();

        if (cariler == null) return results;

        var activeFaturalar = (faturalar ?? Enumerable.Empty<Fatura>())
            .Where(f => f != null && !f.IsDeleted && !f.IptalMi)
            .ToList();

        var faturaById = new Dictionary<int, Fatura>();
        var faturaByUuid = new Dictionary<string, Fatura>(StringComparer.OrdinalIgnoreCase);
        var faturaByNo = new Dictionary<string, Fatura>(StringComparer.OrdinalIgnoreCase);

        foreach (var f in activeFaturalar)
        {
            if (f.Id > 0) faturaById.TryAdd(f.Id, f);
            if (!string.IsNullOrWhiteSpace(f.Uuid)) faturaByUuid.TryAdd(f.Uuid.Trim(), f);
            if (!string.IsNullOrWhiteSpace(f.FaturaNo)) faturaByNo.TryAdd(f.FaturaNo.Trim(), f);
        }

        var movesByCariId = new Dictionary<int, List<CariHareket>>();
        var movesByCariUuid = new Dictionary<string, List<CariHareket>>(StringComparer.OrdinalIgnoreCase);

        foreach (var h in (hareketler ?? Enumerable.Empty<CariHareket>()).Where(x => x != null && !x.IsDeleted))
        {
            if (h.CariId > 0)
            {
                if (!movesByCariId.TryGetValue(h.CariId, out var list))
                {
                    list = new List<CariHareket>();
                    movesByCariId[h.CariId] = list;
                }
                list.Add(h);
            }
            else if (!string.IsNullOrWhiteSpace(h.CariUuid))
            {
                string key = h.CariUuid.Trim();
                if (!movesByCariUuid.TryGetValue(key, out var list))
                {
                    list = new List<CariHareket>();
                    movesByCariUuid[key] = list;
                }
                list.Add(h);
            }
        }

        foreach (var c in cariler.Where(x => x != null && !x.IsDeleted))
        {
            var moves = new List<CariHareket>();
            if (c.Id > 0 && movesByCariId.TryGetValue(c.Id, out var idMoves))
                moves.AddRange(idMoves);
            if (!string.IsNullOrWhiteSpace(c.Uuid) && movesByCariUuid.TryGetValue(c.Uuid.Trim(), out var uuidMoves))
                moves.AddRange(uuidMoves);

            decimal moveBorc = moves.Sum(m => m.Borc);
            decimal moveAlacak = moves.Sum(m => m.Alacak);
            bool hasDevirMove = moves.Any(IsDevir);

            decimal devirBorc = (!hasDevirMove && c.DevirBorc > 0) ? c.DevirBorc : 0m;
            decimal devirAlacak = (!hasDevirMove && c.DevirAlacak > 0) ? c.DevirAlacak : 0m;

            decimal netBakiye = (moveBorc + devirBorc) - (moveAlacak + devirAlacak);
            bool usedSyntheticBalance = false;

            if (moves.Count == 0 && devirBorc == 0m && devirAlacak == 0m && Math.Abs(c.Bakiye) >= 0.01m)
            {
                netBakiye = c.Bakiye;
                usedSyntheticBalance = true;
            }

            if (Math.Abs(netBakiye) < 0.01m) continue;

            var (turLabel, badgeKind, isIncoming, isReverseBalance) = ClassifyCari(c, netBakiye);
            decimal acikBakiye = Math.Abs(netBakiye);

            var candidateSlices = new List<DebtSlice>();
            decimal offset;
            DateTime? lastOffsetDate = null;

            if (usedSyntheticBalance)
            {
                DateTime fallbackDate = c.KayitTarihi.Year >= 2000 ? c.KayitTarihi.Date : today;
                candidateSlices.Add(new DebtSlice("DEVIR", "Açılış / Devir", fallbackDate, fallbackDate, 0, acikBakiye));
                offset = 0m;
            }
            else if (netBakiye > 0)
            {
                foreach (var m in moves.Where(x => x.Borc > 0))
                {
                    DateTime txDate = m.Tarih.Year >= 2000 ? m.Tarih.Date : today;
                    string evrak = !string.IsNullOrWhiteSpace(m.EvrakNo) ? m.EvrakNo : $"H-{m.Id}";
                    string tur = !string.IsNullOrWhiteSpace(m.IslemTuru) ? m.IslemTuru : "Borç";
                    candidateSlices.Add(new DebtSlice(evrak, tur, ResolveDueDate(m, today, faturaById, faturaByUuid, faturaByNo), txDate, m.Id, m.Borc));
                }
                if (devirBorc > 0)
                {
                    DateTime devirDate = c.KayitTarihi.Year >= 2000 ? c.KayitTarihi.Date : today;
                    candidateSlices.Add(new DebtSlice("DEVIR", "Devir Borç", devirDate, devirDate, 0, devirBorc));
                }
                offset = moveAlacak + devirAlacak;
                var lastCredit = moves.Where(x => x.Alacak > 0 && !IsDevir(x) && x.Tarih.Year >= 2000).OrderByDescending(x => x.Tarih).ThenByDescending(x => x.Id).FirstOrDefault();
                lastOffsetDate = lastCredit?.Tarih;
            }
            else
            {
                foreach (var m in moves.Where(x => x.Alacak > 0))
                {
                    DateTime txDate = m.Tarih.Year >= 2000 ? m.Tarih.Date : today;
                    string evrak = !string.IsNullOrWhiteSpace(m.EvrakNo) ? m.EvrakNo : $"H-{m.Id}";
                    string tur = !string.IsNullOrWhiteSpace(m.IslemTuru) ? m.IslemTuru : "Alacak";
                    candidateSlices.Add(new DebtSlice(evrak, tur, ResolveDueDate(m, today, faturaById, faturaByUuid, faturaByNo), txDate, m.Id, m.Alacak));
                }
                if (devirAlacak > 0)
                {
                    DateTime devirDate = c.KayitTarihi.Year >= 2000 ? c.KayitTarihi.Date : today;
                    candidateSlices.Add(new DebtSlice("DEVIR", "Devir Alacak", devirDate, devirDate, 0, devirAlacak));
                }
                offset = moveBorc + devirBorc;
                var lastDebit = moves.Where(x => x.Borc > 0 && !IsDevir(x) && x.Tarih.Year >= 2000).OrderByDescending(x => x.Tarih).ThenByDescending(x => x.Id).FirstOrDefault();
                lastOffsetDate = lastDebit?.Tarih;
            }

            var orderedSlices = candidateSlices
                .OrderBy(s => s.DueDate)
                .ThenBy(s => s.TxDate)
                .ThenBy(s => s.Id)
                .ToList();

            var openSlices = new List<CariVadeOpenSlice>();
            decimal remainingOffset = offset;

            foreach (var slice in orderedSlices)
            {
                if (remainingOffset >= slice.OriginalAmount)
                {
                    remainingOffset -= slice.OriginalAmount;
                    continue;
                }

                decimal closedAmount = Math.Max(0m, remainingOffset);
                decimal openAmount = slice.OriginalAmount - closedAmount;
                remainingOffset = 0m;
                if (openAmount > 0.001m)
                {
                    int sliceDelay = (today - slice.DueDate).Days;
                    string sliceStatus = isReverseBalance
                        ? "Reverse"
                        : (sliceDelay > 0 ? "Overdue" : (sliceDelay == 0 ? "Today" : "Upcoming"));
                    string sliceDurumText = isReverseBalance
                        ? (sliceDelay <= 0 ? "Avans (Bugün)" : $"Avans ({sliceDelay} Gün)")
                        : (sliceDelay > 0
                            ? $"{sliceDelay} GÜN GERİDE"
                            : (sliceDelay == 0 ? "VADESİ BUGÜN" : $"{Math.Abs(sliceDelay)} Gün Var"));

                    openSlices.Add(new CariVadeOpenSlice
                    {
                        EvrakNo = slice.EvrakNo,
                        IslemTuru = slice.IslemTuru,
                        IslemTarihi = slice.TxDate,
                        VadeTarihi = slice.DueDate,
                        OrijinalTutar = Math.Round(slice.OriginalAmount, 2, MidpointRounding.AwayFromZero),
                        KapananTutar = Math.Round(closedAmount, 2, MidpointRounding.AwayFromZero),
                        KalanTutar = Math.Round(openAmount, 2, MidpointRounding.AwayFromZero),
                        GecikmeGunu = sliceDelay,
                        StatusKind = sliceStatus,
                        DurumText = sliceDurumText
                    });
                }
            }

            if (openSlices.Count == 0)
            {
                openSlices.Add(new CariVadeOpenSlice
                {
                    EvrakNo = "DEVIR",
                    IslemTuru = turLabel,
                    IslemTarihi = today,
                    VadeTarihi = today,
                    OrijinalTutar = Math.Round(acikBakiye, 2, MidpointRounding.AwayFromZero),
                    KapananTutar = 0m,
                    KalanTutar = Math.Round(acikBakiye, 2, MidpointRounding.AwayFromZero),
                    GecikmeGunu = 0,
                    StatusKind = isReverseBalance ? "Reverse" : "Today",
                    DurumText = isReverseBalance ? "Avans (Bugün)" : "VADESİ BUGÜN"
                });
            }

            DateTime oldestDueDate = openSlices[0].VadeTarihi;
            int gecikmeGunu = (today - oldestDueDate).Days;
            decimal totalGross = candidateSlices.Sum(s => s.OriginalAmount);
            decimal totalOpen = openSlices.Sum(s => s.KalanTutar);
            decimal weightedDaySum = openSlices.Sum(s => s.KalanTutar * (today - s.VadeTarihi).Days);
            int ortalamaVadeGunu = totalOpen > 0
                ? (int)Math.Round(weightedDaySum / totalOpen, MidpointRounding.AwayFromZero)
                : 0;
            decimal vadesiGecmisTutar = isReverseBalance
                ? 0m
                : openSlices.Where(s => s.VadeTarihi < today).Sum(s => s.KalanTutar);

            string statusKind = isReverseBalance
                ? "Reverse"
                : (gecikmeGunu > 0 ? "Overdue" : (gecikmeGunu == 0 ? "Today" : "Upcoming"));

            results.Add(new CariVadeSummary
            {
                CariId = c.Id,
                CariKod = c.CariKod ?? "",
                CariAdi = !string.IsNullOrWhiteSpace(c.Unvan) ? c.Unvan : "Bilinmeyen Cari",
                Grup = c.Grup ?? "",
                Tur = turLabel,
                BadgeKind = badgeKind,
                StatusKind = statusKind,
                IsIncoming = isIncoming,
                IsReverseBalance = isReverseBalance,
                ToplamOlusanTutar = Math.Round(totalGross, 2, MidpointRounding.AwayFromZero),
                ToplamKapananTutar = Math.Round(offset, 2, MidpointRounding.AwayFromZero),
                AcikBakiye = Math.Round(acikBakiye, 2, MidpointRounding.AwayFromZero),
                VadesiGecmisTutar = Math.Round(vadesiGecmisTutar, 2, MidpointRounding.AwayFromZero),
                EnEskiAcikVadeTarihi = oldestDueDate,
                SonOdemeTahsilatTarihi = lastOffsetDate,
                AcikKalemSayisi = openSlices.Count,
                GecikmeGunu = gecikmeGunu,
                OrtalamaVadeGunu = ortalamaVadeGunu,
                AcikKalemler = openSlices
            });
        }

        return results
            .OrderBy(r => r.IsReverseBalance ? 2 : (r.GecikmeGunu > 0 ? 0 : 1))
            .ThenByDescending(r => !r.IsReverseBalance && r.GecikmeGunu > 0 ? r.GecikmeGunu : int.MinValue)
            .ThenBy(r => !r.IsReverseBalance && r.GecikmeGunu <= 0 ? r.EnEskiAcikVadeTarihi : DateTime.MaxValue)
            .ThenByDescending(r => r.AcikBakiye)
            .ThenBy(r => r.CariAdi, StringComparer.OrdinalIgnoreCase)
            .ToList();
    }

    private static DateTime ResolveDueDate(
        CariHareket h,
        DateTime fallbackToday,
        Dictionary<int, Fatura> faturaById,
        Dictionary<string, Fatura> faturaByUuid,
        Dictionary<string, Fatura> faturaByNo)
    {
        Fatura? linked = null;
        if (h.FaturaId.HasValue && h.FaturaId.Value > 0)
            faturaById.TryGetValue(h.FaturaId.Value, out linked);
        if (linked == null && !string.IsNullOrWhiteSpace(h.FaturaUuid))
            faturaByUuid.TryGetValue(h.FaturaUuid.Trim(), out linked);
        if (linked == null && !string.IsNullOrWhiteSpace(h.EvrakNo))
            faturaByNo.TryGetValue(h.EvrakNo.Trim(), out linked);

        if (linked != null)
        {
            if (linked.VadeTarihi != default && linked.VadeTarihi.Year >= 2000)
                return linked.VadeTarihi.Date;
            if (linked.Tarih != default && linked.Tarih.Year >= 2000)
                return linked.Tarih.Date;
        }

        if (h.Vade.HasValue && h.Vade.Value.Year >= 2000)
            return h.Vade.Value.Date;

        return h.Tarih != default && h.Tarih.Year >= 2000 ? h.Tarih.Date : fallbackToday;
    }

    private static bool IsDevir(CariHareket m)
    {
        string tur = m.IslemTuru ?? "";
        string refId = m.RefId ?? "";
        string evrak = m.EvrakNo ?? "";
        return tur.Contains("Devir", StringComparison.OrdinalIgnoreCase) ||
               tur.Contains("Açılış", StringComparison.OrdinalIgnoreCase) ||
               tur.Contains("Acilis", StringComparison.OrdinalIgnoreCase) ||
               refId.StartsWith("DEVIR", StringComparison.OrdinalIgnoreCase) ||
               refId.StartsWith("ACILIS", StringComparison.OrdinalIgnoreCase) ||
               evrak.StartsWith("DEVIR", StringComparison.OrdinalIgnoreCase) ||
               evrak.StartsWith("ACILIS", StringComparison.OrdinalIgnoreCase);
    }

    private static (string TurLabel, string BadgeKind, bool IsIncoming, bool IsReverseBalance) ClassifyCari(CariKart c, decimal netBakiye)
    {
        string roleText = $"{c.Grup} {c.Tur}";
        bool isSupplier = roleText.Contains("Tedarik", StringComparison.OrdinalIgnoreCase) ||
                          roleText.Contains("Satıcı", StringComparison.OrdinalIgnoreCase) ||
                          roleText.Contains("Satici", StringComparison.OrdinalIgnoreCase);
        bool isCustomer = roleText.Contains("Müşteri", StringComparison.OrdinalIgnoreCase) ||
                          roleText.Contains("Musteri", StringComparison.OrdinalIgnoreCase) ||
                          roleText.Contains("Alıcı", StringComparison.OrdinalIgnoreCase) ||
                          roleText.Contains("Alici", StringComparison.OrdinalIgnoreCase);

        if (isSupplier && isCustomer)
        {
            return netBakiye > 0
                ? ("Müşteri Alacağı", "CustomerReceivable", true, false)
                : ("Tedarikçi Borcu", "SupplierDebt", false, false);
        }

        if (isSupplier)
        {
            return netBakiye < 0
                ? ("Tedarikçi Borcu", "SupplierDebt", false, false)
                : ("Önden Ödeme", "SupplierPrepayment", true, true);
        }

        return netBakiye > 0
            ? ("Müşteri Alacağı", "CustomerReceivable", true, false)
            : ("Müşteri Avansı", "CustomerAdvance", false, true);
    }
}
