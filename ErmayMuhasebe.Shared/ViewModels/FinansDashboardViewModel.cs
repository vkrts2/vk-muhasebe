using ErmayMuhasebe.Repositories;
using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using System.Collections.ObjectModel;
using System.Collections.Generic;
using System.Linq;
using System;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Shared.ViewModels;

public partial class FinansDashboardViewModel : DashboardViewModel
{
    protected readonly IFinansService? _finansService;

    [ObservableProperty] private decimal _musteriTahsilat;
    [ObservableProperty] private decimal _tedarikciOdeme;
    [ObservableProperty] private decimal _kasaToplam;
    [ObservableProperty] private decimal _bankaToplam;
    [ObservableProperty] private decimal _cekToplam;
    [ObservableProperty] private decimal _senetToplam;
    [ObservableProperty] private decimal _netBakiye;

    // === Ciro vs Kendi Kasamızda Kalan Analizi ===
    [ObservableProperty] private decimal _kendiNakit;
    [ObservableProperty] private decimal _kendiKK;
    [ObservableProperty] private decimal _kendiEFT;
    [ObservableProperty] private decimal _kendiCek;

    [ObservableProperty] private decimal _yonlendirilenNakit;
    [ObservableProperty] private decimal _yonlendirilenKK;
    [ObservableProperty] private decimal _yonlendirilenEFT;
    [ObservableProperty] private decimal _yonlendirilenCek;

    // === Alış Faturaları Kapatma Durumu ===
    [ObservableProperty] private decimal _alisFaturaToplam;
    [ObservableProperty] private decimal _alisFaturaOdenen;
    [ObservableProperty] private decimal _alisFaturaKalan;
    [ObservableProperty] private double _alisFaturaKapatmaOrani;
    [ObservableProperty] private decimal _alisFaturaGecikmis;
    [ObservableProperty] private decimal _alisFaturaOndenOdenen;

    // === Ortalama Vade Hızları ===
    [ObservableProperty] private double _ortalamaTahsilatGunu;
    [ObservableProperty] private double _ortalamaOdemeGunu;

    // === 30 Günlük Gelecek Projeksiyon Takvimi ===
    [ObservableProperty] private ObservableCollection<VadeItem> _gelecekHareketiListesi = new();

    // === Filtreleme Özellikleri ===
    [ObservableProperty] private string _activePeriodFilter = "Aylık"; // Haftalık, Aylık, 6 Aylık, Yıllık, Özel
    [ObservableProperty] private DateTime? _filterStartDate = DateTime.Today.AddDays(-30);
    [ObservableProperty] private DateTime? _filterEndDate = DateTime.Today;

    [ObservableProperty] private string _selectedPeriod = "Monthly"; // Weekly, Monthly, Yearly
    [ObservableProperty] private ChartDataSet[] _finansalTrendData = Array.Empty<ChartDataSet>();

    // === Quick Transaction Properties ===
    [ObservableProperty] private bool _isQuickTransactionVisible;
    [ObservableProperty] private string _quickTransactionTitle = "";
    [ObservableProperty] private string _quickTransactionType = ""; // "Tahsilat" or "Ödeme"
    [ObservableProperty] private decimal _quickAmount;
    [ObservableProperty] private string _quickDescription = "";
    [ObservableProperty] private DateTime _quickDate = DateTime.Now;
    [ObservableProperty] private string _quickDateStr = DateTime.Now.ToString("dd.MM.yyyy");
    [ObservableProperty] private string _quickPaymentMethod = "Nakit"; // Nakit, Havale / EFT, Kredi Kartı
    [ObservableProperty] private bool _isSaving;

    // Cari Selection
    [ObservableProperty] private bool _isCariSearchVisible;
    [ObservableProperty] private string _cariSearchText = "";
    [ObservableProperty] private ObservableCollection<CariKart> _searchedCariler = new();
    [ObservableProperty] private CariKart? _selectedQuickCari;

    // Kasa/Banka Selection
    [ObservableProperty] private ObservableCollection<BankaKart> _availableAccounts = new();
    [ObservableProperty] private BankaKart? _selectedAccount;

    // Payment method visibility
    [ObservableProperty] private bool _isNakitMethod = true;
    [ObservableProperty] private bool _isHavaleMethod;
    [ObservableProperty] private bool _isKrediKartiMethod;

    private bool _isFilterUpdating = false;

    [RelayCommand]
    public void SetPeriodFilter(string period)
    {
        _isFilterUpdating = true;
        ActivePeriodFilter = period;

        var today = AlignDateToActiveYear(DateTime.Today);
        switch (period)
        {
            case "Haftalık":
                FilterStartDate = today.AddDays(-7);
                FilterEndDate = today;
                break;
            case "Aylık":
                FilterStartDate = today.AddDays(-30);
                FilterEndDate = today;
                break;
            case "6 Aylık":
                FilterStartDate = today.AddMonths(-6);
                FilterEndDate = today;
                break;
            case "Yıllık":
                FilterStartDate = today.AddYears(-1);
                FilterEndDate = today;
                break;
            case "Özel":
                break;
        }
        _isFilterUpdating = false;
        _ = LoadFinansStatsAsync();
    }

    partial void OnFilterStartDateChanged(DateTime? value)
    {
        if (!_isFilterUpdating)
        {
            ActivePeriodFilter = "Özel";
            _ = LoadFinansStatsAsync();
        }
    }

    partial void OnFilterEndDateChanged(DateTime? value)
    {
        if (!_isFilterUpdating)
        {
            ActivePeriodFilter = "Özel";
            _ = LoadFinansStatsAsync();
        }
    }

    public FinansDashboardViewModel(IUnitOfWork uow, IFinansService? finansService = null, IYearContext? yearContext = null) : base(uow, yearContext)
    {
        _finansService = finansService;
        var alignedToday = AlignDateToActiveYear(DateTime.Today);
        var alignedNow = AlignDateToActiveYear(DateTime.Now);
        _isFilterUpdating = true;
        _filterStartDate = alignedToday.AddDays(-30);
        _filterEndDate = alignedToday;
        _quickDate = alignedNow;
        _quickDateStr = alignedNow.ToString("dd.MM.yyyy");
        _isFilterUpdating = false;

        if (_yearContext != null)
        {
            _yearContext.YearChanged += newYear =>
            {
                if (ActivePeriodFilter != "Özel")
                {
                    SetPeriodFilter(ActivePeriodFilter);
                }
                else
                {
                    _ = LoadFinansStatsAsync();
                }
            };
        }
    }

    public override void OnNavigatedTo()
    {
        if (!DisableAutoRefresh)
        {
            base.OnNavigatedTo();
            _ = LoadFinansStatsAsync();
        }
    }

    [RelayCommand]
    public async Task ChangePeriod(string period)
    {
        SelectedPeriod = period;
        await LoadFinansTrendChartAsync();
    }

    public async Task LoadFinansStatsAsync()
    {
        try
        {
            var refToday = AlignDateToActiveYear(DateTime.Today).Date;
            var startDate = (FilterStartDate ?? refToday.AddDays(-30)).Date;
            var endDate = (FilterEndDate ?? refToday).Date;
            if (endDate < startDate)
            {
                (startDate, endDate) = (endDate, startDate);
            }

            var monthStart = new DateTime(refToday.Year, refToday.Month, 1);

            var hareketsTask = _uow.Cariler.GetAllHareketlerAsync();
            var bankalarTask = _uow.Bankalar.GetAllAsync();
            var kasaHareketsTask = _uow.Kasalar.GetAllHareketlerAsync();
            var kkTask = _uow.KrediKartlari.GetAllAsync();
            var eftTask = _uow.EftIslemleri.GetAllAsync();
            var cekTask = _uow.Cekler.GetAllAsync();
            var senetTask = _uow.Senetler.GetAllAsync();
            var faturaTask = _uow.Faturalar.GetAllAsync();

            await Task.WhenAll(hareketsTask, bankalarTask, kasaHareketsTask, kkTask, eftTask, cekTask, senetTask, faturaTask);

            var allHarekets = (hareketsTask.Result ?? new List<CariHareket>()).Where(h => !h.IsDeleted).ToList();
            var bankalar = (bankalarTask.Result ?? new List<BankaKart>()).Where(b => !b.IsDeleted).ToList();
            var kasaHarekets = (kasaHareketsTask.Result ?? new List<KasaHareket>()).Where(k => !k.IsDeleted).ToList();
            var kkIslemler = (kkTask.Result ?? new List<KrediKartiIslem>()).Where(k => !k.IsDeleted).ToList();
            var eftIslemler = (eftTask.Result ?? new List<EftIslem>()).Where(e => !e.IsDeleted).ToList();
            var ceks = (cekTask.Result ?? new List<Cek>()).Where(c => !c.IsDeleted).ToList();
            var senets = (senetTask.Result ?? new List<Senet>()).Where(s => !s.IsDeleted).ToList();
            var faturalar = (faturaTask.Result ?? new List<Fatura>()).Where(f => !f.IsDeleted).ToList();

            var monthHarekets = allHarekets.Where(h => h.Tarih.Date >= monthStart).ToList();
            decimal musteriTahsilat = monthHarekets
                .Where(h => h.IslemTuru != null && h.IslemTuru.Contains("Tahsilat", StringComparison.OrdinalIgnoreCase) && h.Alacak > 0)
                .Sum(h => h.Alacak);
            decimal tedarikciOdeme = monthHarekets
                .Where(h => h.IslemTuru != null && h.IslemTuru.Contains("Ödeme", StringComparison.OrdinalIgnoreCase) && h.Borc > 0)
                .Sum(h => h.Borc);

            // Güncel Hesap Bakiyeleri
            decimal kasaToplam = bankalar.Where(b => string.Equals(b.KartTuru, "Kasa", StringComparison.OrdinalIgnoreCase)).Sum(b => b.GuncelBakiye);
            decimal bankaToplam = bankalar.Where(b => !string.Equals(b.KartTuru, "Kasa", StringComparison.OrdinalIgnoreCase)).Sum(b => b.GuncelBakiye);
            decimal cekToplam = ceks.Where(c =>
                (string.Equals(c.Durum, "Portföyde", StringComparison.OrdinalIgnoreCase) || string.Equals(c.Durum, "Portfoyde", StringComparison.OrdinalIgnoreCase)) &&
                !(c.YonlendirilenCariId.HasValue && c.YonlendirilenCariId.Value > 0) &&
                string.IsNullOrWhiteSpace(c.YonlendirilenCariUnvan)).Sum(c => c.Tutar);
            decimal senetToplam = senets.Where(s =>
                string.Equals(s.Durum, "Portföyde", StringComparison.OrdinalIgnoreCase) || string.Equals(s.Durum, "Portfoyde", StringComparison.OrdinalIgnoreCase)).Sum(s => s.Tutar);
            decimal netBakiye = kasaToplam + bankaToplam;

            // 1. Kendi Kasamızda Kalan Net Paralar vs Tedarikçiye Yönlendirilen Paralar (Ciro)
            static bool IsCancelled(string? durum) =>
                !string.IsNullOrWhiteSpace(durum) &&
                (durum.Equals("İptal", StringComparison.OrdinalIgnoreCase) || durum.Equals("Iptal", StringComparison.OrdinalIgnoreCase));

            static bool IsDevirRow(string? islemTuru, string? refId, string? evrakNo) =>
                (!string.IsNullOrWhiteSpace(islemTuru) && (islemTuru.Contains("Devir", StringComparison.OrdinalIgnoreCase) || islemTuru.Contains("Açılış", StringComparison.OrdinalIgnoreCase) || islemTuru.Contains("Acilis", StringComparison.OrdinalIgnoreCase))) ||
                (!string.IsNullOrWhiteSpace(refId) && refId.StartsWith("YIL_DEVIR_", StringComparison.OrdinalIgnoreCase)) ||
                (!string.IsNullOrWhiteSpace(evrakNo) && evrakNo.StartsWith("YIL-DEVIR-", StringComparison.OrdinalIgnoreCase));

            static bool IsRedirected(int? yonId, string? yonUnvan, string? durum) =>
                (yonId.HasValue && yonId.Value > 0) ||
                !string.IsNullOrWhiteSpace(yonUnvan) ||
                (!string.IsNullOrWhiteSpace(durum) && (
                    durum.Equals("Tedarikçide", StringComparison.OrdinalIgnoreCase) ||
                    durum.Equals("Ciro Edildi", StringComparison.OrdinalIgnoreCase) ||
                    durum.Equals("Tedarikçiye Verildi", StringComparison.OrdinalIgnoreCase) ||
                    durum.Equals("Tedarikçiye Yönlendirildi", StringComparison.OrdinalIgnoreCase) ||
                    durum.Equals("Yönlendirildi", StringComparison.OrdinalIgnoreCase)));

            static string NormalizeBaseKey(string? val)
            {
                if (string.IsNullOrWhiteSpace(val)) return "";
                string t = val.Trim();
                return t.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && t.Length > 4 ? t[..^4] : t;
            }

            var kasaInRange = kasaHarekets
                .Where(k => k.Tarih.Date >= startDate && k.Tarih.Date <= endDate && k.Giren > 0 && !IsDevirRow(k.IslemTuru, k.RefId, k.EvrakNo))
                .ToList();

            decimal kendiNakit = kasaInRange
                .Where(k => !IsRedirected(k.YonlendirilenCariId, k.YonlendirilenCariUnvan, null))
                .Sum(k => k.Giren);
            decimal yonlendirilenNakit = kasaInRange
                .Where(k => IsRedirected(k.YonlendirilenCariId, k.YonlendirilenCariUnvan, null))
                .Sum(k => k.Giren);

            // Eski sürümden (kasa_hareketler'e yazılmayan) yönlendirmeli nakit kayıtları için fallback
            var recordedKasaKeys = new HashSet<string>(
                kasaInRange.SelectMany(k => new[] { NormalizeBaseKey(k.RefId), NormalizeBaseKey(k.EvrakNo) })
                    .Where(s => !string.IsNullOrWhiteSpace(s)),
                StringComparer.OrdinalIgnoreCase);

            foreach (var h in allHarekets.Where(h =>
                h.Tarih.Date >= startDate && h.Tarih.Date <= endDate &&
                h.Alacak > 0 &&
                h.YonlendirilenCariId.HasValue && h.YonlendirilenCariId.Value > 0 &&
                !IsDevirRow(h.IslemTuru, h.RefId, h.EvrakNo)))
            {
                string tur = h.IslemTuru ?? "";
                string odeme = h.OdemeSekli ?? "";
                string aciklama = h.Aciklama ?? "";
                bool isFatura = (h.FaturaId.HasValue && h.FaturaId.Value > 0) || tur.Contains("Fatura", StringComparison.OrdinalIgnoreCase) || tur.Equals("Satış", StringComparison.OrdinalIgnoreCase) || tur.Equals("Alış", StringComparison.OrdinalIgnoreCase);
                bool isCekOrSenet = tur.Contains("Çek", StringComparison.OrdinalIgnoreCase) || tur.Contains("Cek", StringComparison.OrdinalIgnoreCase) || tur.Contains("Senet", StringComparison.OrdinalIgnoreCase) || (h.RefId ?? "").StartsWith("cek-", StringComparison.OrdinalIgnoreCase) || (h.EvrakNo ?? "").StartsWith("CK-", StringComparison.OrdinalIgnoreCase) || (h.EvrakNo ?? "").Contains("CEK-", StringComparison.OrdinalIgnoreCase);
                bool isKk = odeme.Contains("Kredi", StringComparison.OrdinalIgnoreCase) || tur.Contains("Kredi", StringComparison.OrdinalIgnoreCase) || tur.Contains("KK", StringComparison.OrdinalIgnoreCase) || aciklama.Contains("[Kredi Kartı]", StringComparison.OrdinalIgnoreCase) || (h.EvrakNo ?? "").StartsWith("KK-", StringComparison.OrdinalIgnoreCase) || (h.EvrakNo ?? "").Contains("-KK-", StringComparison.OrdinalIgnoreCase);
                bool isEft = odeme.Contains("EFT", StringComparison.OrdinalIgnoreCase) || odeme.Contains("Havale", StringComparison.OrdinalIgnoreCase) || tur.Contains("EFT", StringComparison.OrdinalIgnoreCase) || tur.Contains("Havale", StringComparison.OrdinalIgnoreCase) || aciklama.Contains("[EFT", StringComparison.OrdinalIgnoreCase) || aciklama.Contains("[Havale", StringComparison.OrdinalIgnoreCase) || (h.EvrakNo ?? "").StartsWith("EFT-", StringComparison.OrdinalIgnoreCase) || (h.EvrakNo ?? "").StartsWith("HVL-", StringComparison.OrdinalIgnoreCase) || (h.EvrakNo ?? "").Contains("-HVL-", StringComparison.OrdinalIgnoreCase);

                if (isFatura || isCekOrSenet || isKk || isEft) continue;

                string rKey = NormalizeBaseKey(h.RefId);
                string eKey = NormalizeBaseKey(h.EvrakNo);
                if ((!string.IsNullOrEmpty(rKey) && recordedKasaKeys.Contains(rKey)) ||
                    (!string.IsNullOrEmpty(eKey) && recordedKasaKeys.Contains(eKey)))
                {
                    continue;
                }

                yonlendirilenNakit += h.Alacak;
            }

            var kkInRange = kkIslemler
                .Where(k => k.Tarih.Date >= startDate && k.Tarih.Date <= endDate &&
                            !IsCancelled(k.Durum) &&
                            !(k.IslemTuru ?? "").Contains("Ödeme", StringComparison.OrdinalIgnoreCase))
                .ToList();
            decimal kendiKK = kkInRange.Where(k => !IsRedirected(k.YonlendirilenCariId, k.YonlendirilenCariUnvan, k.Durum)).Sum(k => k.Tutar);
            decimal yonlendirilenKK = kkInRange.Where(k => IsRedirected(k.YonlendirilenCariId, k.YonlendirilenCariUnvan, k.Durum)).Sum(k => k.Tutar);

            var eftInRange = eftIslemler
                .Where(e => e.Tarih.Date >= startDate && e.Tarih.Date <= endDate &&
                            !IsCancelled(e.Durum) &&
                            !(e.IslemTuru ?? "").Contains("Ödeme", StringComparison.OrdinalIgnoreCase))
                .ToList();
            decimal kendiEFT = eftInRange.Where(e => !IsRedirected(e.YonlendirilenCariId, e.YonlendirilenCariUnvan, e.Durum)).Sum(e => e.Tutar);
            decimal yonlendirilenEFT = eftInRange.Where(e => IsRedirected(e.YonlendirilenCariId, e.YonlendirilenCariUnvan, e.Durum)).Sum(e => e.Tutar);

            var ceksInRange = ceks.Where(c =>
            {
                if (string.Equals(c.CekTuru, "Verilen", StringComparison.OrdinalIgnoreCase)) return false;
                if (IsCancelled(c.Durum) || string.Equals(c.Durum, "Kayıp", StringComparison.OrdinalIgnoreCase)) return false;
                var d = (c.IslemTarihi.Year >= 2000 ? c.IslemTarihi : c.VadeTarihi).Date;
                return d >= startDate && d <= endDate;
            }).ToList();

            decimal kendiCek = ceksInRange.Where(c => !IsRedirected(c.YonlendirilenCariId, c.YonlendirilenCariUnvan, c.Durum)).Sum(c => c.Tutar)
                             + senets.Where(s => !string.Equals(s.SenetTuru, "Verilen", StringComparison.OrdinalIgnoreCase) && !IsCancelled(s.Durum) && s.VadeTarihi.Date >= startDate && s.VadeTarihi.Date <= endDate).Sum(s => s.Tutar);
            decimal yonlendirilenCek = ceksInRange.Where(c => IsRedirected(c.YonlendirilenCariId, c.YonlendirilenCariUnvan, c.Durum)).Sum(c => c.Tutar);

            // 2. Alış ve Satış Faturalarında Gerçek Cari Bazlı FIFO Ödeme/Tahsilat Eşleştirme
            static bool IsAlisFatura(Fatura f)
            {
                if (f.IptalMi || f.IsDeleted) return false;
                string tur = f.Tur ?? "";
                if (tur.Contains("İade", StringComparison.OrdinalIgnoreCase) || tur.Contains("Iade", StringComparison.OrdinalIgnoreCase)) return false;
                return tur.Contains("Alış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Alis", StringComparison.OrdinalIgnoreCase);
            }

            static bool IsSatisFatura(Fatura f)
            {
                if (f.IptalMi || f.IsDeleted) return false;
                string tur = f.Tur ?? "";
                if (tur.Contains("İade", StringComparison.OrdinalIgnoreCase) || tur.Contains("Iade", StringComparison.OrdinalIgnoreCase)) return false;
                return tur.Contains("Satış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Satis", StringComparison.OrdinalIgnoreCase) ||
                       tur.Contains("Perakende", StringComparison.OrdinalIgnoreCase) || tur.Contains("İhracat", StringComparison.OrdinalIgnoreCase);
            }

            static bool IsSupplierPaymentMovement(CariHareket h)
            {
                if (h.Borc <= 0 || IsDevirRow(h.IslemTuru, h.RefId, h.EvrakNo)) return false;
                string tur = h.IslemTuru ?? "";
                if (tur.Contains("Satış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Satis", StringComparison.OrdinalIgnoreCase)) return false;
                if (h.FaturaId.HasValue && h.FaturaId.Value > 0 && !tur.Contains("Ödeme", StringComparison.OrdinalIgnoreCase) && !tur.Contains("Odeme", StringComparison.OrdinalIgnoreCase)) return false;
                return true;
            }

            static bool IsCustomerCollectionMovement(CariHareket h)
            {
                if (h.Alacak <= 0 || IsDevirRow(h.IslemTuru, h.RefId, h.EvrakNo)) return false;
                string tur = h.IslemTuru ?? "";
                if (tur.Contains("Alış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Alis", StringComparison.OrdinalIgnoreCase)) return false;
                if (h.FaturaId.HasValue && h.FaturaId.Value > 0 && !tur.Contains("Tahsilat", StringComparison.OrdinalIgnoreCase)) return false;
                return true;
            }

            List<(Fatura Fatura, decimal Odenen, decimal Kalan)> AllocateInvoicesFifo(List<Fatura> invList, Func<CariHareket, bool> paymentSelector)
            {
                var result = new List<(Fatura, decimal, decimal)>();
                foreach (var group in invList.GroupBy(f => f.CariId))
                {
                    var orderedInv = group.OrderBy(f => f.Tarih).ThenBy(f => f.Id).ToList();
                    decimal cariMoveTotal = allHarekets
                        .Where(h => h.CariId == group.Key && paymentSelector(h))
                        .Sum(h => h.Borc > 0 ? h.Borc : h.Alacak);
                    decimal invStoredTotal = orderedInv.Sum(f => Math.Max(0m, f.Odenen));
                    decimal pool = Math.Max(cariMoveTotal, invStoredTotal);

                    foreach (var inv in orderedInv)
                    {
                        decimal total = Math.Max(0m, inv.GenelToplam);
                        decimal paid = Math.Min(total, pool);
                        pool = Math.Max(0m, pool - paid);
                        decimal remaining = Math.Max(0m, total - paid);
                        result.Add((inv, paid, remaining));
                    }
                }
                return result;
            }

            var alisFaturalari = faturalar.Where(IsAlisFatura).ToList();
            var satisFaturalari = faturalar.Where(IsSatisFatura).ToList();

            var alisEvaluated = AllocateInvoicesFifo(alisFaturalari, IsSupplierPaymentMovement);
            var satisEvaluated = AllocateInvoicesFifo(satisFaturalari, IsCustomerCollectionMovement);

            decimal alisFaturaToplam = alisEvaluated.Sum(x => x.Fatura.GenelToplam);
            decimal alisFaturaOdenen = alisEvaluated.Sum(x => x.Odenen);
            decimal alisFaturaKalan = alisEvaluated.Sum(x => x.Kalan);
            double alisFaturaKapatmaOrani = alisFaturaToplam > 0 ? (double)(alisFaturaOdenen / alisFaturaToplam) * 100.0 : 0.0;
            decimal alisFaturaGecikmis = alisEvaluated.Where(x => x.Fatura.VadeTarihi.Date < refToday && x.Kalan > 0).Sum(x => x.Kalan);
            decimal alisFaturaOndenOdenen = alisEvaluated.Where(x => x.Fatura.VadeTarihi.Date >= refToday && x.Odenen > 0).Sum(x => x.Odenen);

            // 3. Ortalama Vade Hızları (CariId bazlı FIFO, .Date sınırlarıyla)
            double ortalamaTahsilatGunu = CalculateAverageDaysByCari(
                satisFaturalari.Where(f => f.Tarih.Date >= startDate && f.Tarih.Date <= endDate).ToList(),
                allHarekets.Where(h => h.Tarih.Date >= startDate && h.Tarih.Date <= endDate && IsCustomerCollectionMovement(h)).ToList());

            double ortalamaOdemeGunu = CalculateAverageDaysByCari(
                alisFaturalari.Where(f => f.Tarih.Date >= startDate && f.Tarih.Date <= endDate).ToList(),
                allHarekets.Where(h => h.Tarih.Date >= startDate && h.Tarih.Date <= endDate && IsSupplierPaymentMovement(h)).ToList());

            // 4. 30 Günlük Gelecek Projeksiyon Takvimi
            var projectionList = new List<VadeItem>();
            var startLimit = refToday;
            var endLimit = refToday.AddDays(30);

            foreach (var item in satisEvaluated.Concat(alisEvaluated))
            {
                var f = item.Fatura;
                if (item.Kalan > 0 && f.VadeTarihi.Date >= startLimit && f.VadeTarihi.Date <= endLimit)
                {
                    bool isIncoming = IsSatisFatura(f);
                    projectionList.Add(new VadeItem
                    {
                        Type = "Fatura",
                        SourceId = f.Id,
                        CariId = f.CariId,
                        Tur = isIncoming ? "Alacak (Fatura)" : "Borç (Fatura)",
                        CariAdi = f.CariUnvan ?? "Bilinmeyen",
                        VadeTarihi = f.VadeTarihi,
                        Tutar = item.Kalan,
                        IsIncoming = isIncoming
                    });
                }
            }

            foreach (var c in ceks.Where(x =>
                (string.Equals(x.Durum, "Portföyde", StringComparison.OrdinalIgnoreCase) || string.Equals(x.Durum, "Portfoyde", StringComparison.OrdinalIgnoreCase)) &&
                !(x.YonlendirilenCariId.HasValue && x.YonlendirilenCariId.Value > 0) &&
                string.IsNullOrWhiteSpace(x.YonlendirilenCariUnvan) &&
                x.VadeTarihi.Date >= startLimit && x.VadeTarihi.Date <= endLimit))
            {
                projectionList.Add(new VadeItem
                {
                    Type = "Cek",
                    SourceId = c.Id,
                    CariId = c.CariId ?? 0,
                    Tur = string.Equals(c.CekTuru, "Verilen", StringComparison.OrdinalIgnoreCase) ? "Borç (Çek)" : "Alacak (Çek)",
                    CariAdi = c.CariUnvan ?? c.AsilBorclu ?? "Bilinmeyen",
                    VadeTarihi = c.VadeTarihi,
                    Tutar = c.Tutar,
                    IsIncoming = !string.Equals(c.CekTuru, "Verilen", StringComparison.OrdinalIgnoreCase)
                });
            }

            foreach (var s in senets.Where(x =>
                (string.Equals(x.Durum, "Portföyde", StringComparison.OrdinalIgnoreCase) || string.Equals(x.Durum, "Portfoyde", StringComparison.OrdinalIgnoreCase)) &&
                x.VadeTarihi.Date >= startLimit && x.VadeTarihi.Date <= endLimit))
            {
                projectionList.Add(new VadeItem
                {
                    Type = "Senet",
                    SourceId = s.Id,
                    CariId = s.CariId ?? 0,
                    Tur = string.Equals(s.SenetTuru, "Verilen", StringComparison.OrdinalIgnoreCase) ? "Borç (Senet)" : "Alacak (Senet)",
                    CariAdi = s.CariUnvan ?? s.AsilBorclu ?? "Bilinmeyen",
                    VadeTarihi = s.VadeTarihi,
                    Tutar = s.Tutar,
                    IsIncoming = !string.Equals(s.SenetTuru, "Verilen", StringComparison.OrdinalIgnoreCase)
                });
            }

            await InvokeOnUIThreadAsync(() =>
            {
                MusteriTahsilat = musteriTahsilat;
                TedarikciOdeme = tedarikciOdeme;
                KasaToplam = kasaToplam;
                BankaToplam = bankaToplam;
                CekToplam = cekToplam;
                SenetToplam = senetToplam;
                NetBakiye = netBakiye;

                KendiNakit = kendiNakit;
                KendiKK = kendiKK;
                KendiEFT = kendiEFT;
                KendiCek = kendiCek;

                YonlendirilenNakit = yonlendirilenNakit;
                YonlendirilenKK = yonlendirilenKK;
                YonlendirilenEFT = yonlendirilenEFT;
                YonlendirilenCek = yonlendirilenCek;

                AlisFaturaToplam = alisFaturaToplam;
                AlisFaturaOdenen = alisFaturaOdenen;
                AlisFaturaKalan = alisFaturaKalan;
                AlisFaturaKapatmaOrani = alisFaturaKapatmaOrani;
                AlisFaturaGecikmis = alisFaturaGecikmis;
                AlisFaturaOndenOdenen = alisFaturaOndenOdenen;

                OrtalamaTahsilatGunu = ortalamaTahsilatGunu;
                OrtalamaOdemeGunu = ortalamaOdemeGunu;

                GelecekHareketiListesi = new ObservableCollection<VadeItem>(projectionList.OrderBy(x => x.VadeTarihi));
            });

            await LoadFinansTrendChartAsync();
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"Finans Dashboard Error: {ex.Message}");
        }
    }

    private double CalculateAverageDaysByCari(List<Fatura> invoices, List<CariHareket> payments)
    {
        if (!invoices.Any() || !payments.Any()) return 0;

        double totalWeightedDays = 0;
        double totalMatchedAmount = 0;

        foreach (var group in invoices.GroupBy(f => f.CariId))
        {
            var sortedInvoices = group.OrderBy(f => f.Tarih).ThenBy(f => f.Id).Select(f => new { f.Tarih, f.GenelToplam }).ToList();
            var sortedPayments = payments.Where(p => p.CariId == group.Key).OrderBy(p => p.Tarih).ThenBy(p => p.Id)
                .Select(p => new { p.Tarih, Amount = p.Alacak > 0 ? p.Alacak : p.Borc }).ToList();

            if (!sortedPayments.Any()) continue;

            int invoiceIndex = 0;
            decimal invoiceRemaining = sortedInvoices[0].GenelToplam;

            foreach (var payment in sortedPayments)
            {
                decimal paymentRemaining = payment.Amount;
                while (paymentRemaining > 0 && invoiceIndex < sortedInvoices.Count)
                {
                    decimal matched = Math.Min(paymentRemaining, invoiceRemaining);
                    double days = (payment.Tarih.Date - sortedInvoices[invoiceIndex].Tarih.Date).TotalDays;
                    if (days < 0) days = 0;

                    totalWeightedDays += days * (double)matched;
                    totalMatchedAmount += (double)matched;

                    paymentRemaining -= matched;
                    invoiceRemaining -= matched;

                    if (invoiceRemaining <= 0)
                    {
                        invoiceIndex++;
                        if (invoiceIndex < sortedInvoices.Count)
                        {
                            invoiceRemaining = sortedInvoices[invoiceIndex].GenelToplam;
                        }
                    }
                }
            }
        }

        return totalMatchedAmount > 0 ? Math.Round(totalWeightedDays / totalMatchedAmount, 1) : 0;
    }

    protected virtual async Task LoadFinansTrendChartAsync()
    {
        var trendData = await _uow.GetFinanceTrendAsync(SelectedPeriod);
        
        var incValues = trendData.Select(x => x.Income).ToArray();
        var redValues = trendData.Select(x => x.Redirected).ToArray();
        var expValues = trendData.Select(x => x.Expense).ToArray();
        var labels = trendData.Select(x => x.Label).ToArray();

        await InvokeOnUIThreadAsync(() => {
            FinansalTrendData = new ChartDataSet[]
            {
                new ChartDataSet 
                { 
                    Name = "Gelen Tahsilatlar",
                    Values = incValues,
                    Labels = labels,
                    Color = "#00FFA3" // Neon Emerald
                },
                new ChartDataSet 
                { 
                    Name = "Yönlendirilen Tahsilatlar",
                    Values = redValues,
                    Labels = labels,
                    Color = "#00D4FF" // Electric Blue
                },
                new ChartDataSet 
                { 
                    Name = "Ödemeler",
                    Values = expValues,
                    Labels = labels,
                    Color = "#FF4D4D" // Hot Red
                }
            };
        });
    }

    // === Quick Transaction Commands ===

    [RelayCommand]
    public void OpenQuickTahsilat()
    {
        ResetQuickTransaction();
        QuickTransactionType = "Tahsilat";
        QuickTransactionTitle = "Hızlı Tahsilat";
        IsQuickTransactionVisible = true;
        _ = LoadCariListAsync();
        _ = LoadAccountsForMethodAsync("Nakit");
    }

    [RelayCommand]
    public void OpenQuickOdeme()
    {
        ResetQuickTransaction();
        QuickTransactionType = "Ödeme";
        QuickTransactionTitle = "Hızlı Ödeme";
        IsQuickTransactionVisible = true;
        _ = LoadCariListAsync();
        _ = LoadAccountsForMethodAsync("Nakit");
    }

    [RelayCommand]
    public void CloseQuickTransaction()
    {
        IsQuickTransactionVisible = false;
        ResetQuickTransaction();
    }

    private void ResetQuickTransaction()
    {
        var alignedNow = AlignDateToActiveYear(DateTime.Now);
        QuickAmount = 0;
        QuickDescription = "";
        QuickDate = alignedNow;
        QuickDateStr = alignedNow.ToString("dd.MM.yyyy");
        QuickPaymentMethod = "Nakit";
        SelectedQuickCari = null;
        SelectedAccount = null;
        CariSearchText = "";
        ErrorMessage = "";
        SuccessMessage = "";
        IsNakitMethod = true;
        IsHavaleMethod = false;
        IsKrediKartiMethod = false;
    }

    partial void OnQuickPaymentMethodChanged(string value)
    {
        IsNakitMethod = value == "Nakit";
        IsHavaleMethod = value == "Havale / EFT";
        IsKrediKartiMethod = value == "Kredi Kartı";
        _ = LoadAccountsForMethodAsync(value);
    }

    private System.Threading.CancellationTokenSource? _cariSearchCts;

    partial void OnCariSearchTextChanged(string value)
    {
        _cariSearchCts?.Cancel();
        _cariSearchCts = new System.Threading.CancellationTokenSource();
        var token = _cariSearchCts.Token;

        Task.Delay(300, token).ContinueWith(t =>
        {
            if (!t.IsCanceled)
            {
                InvokeOnUIThreadAsync(async () => await LoadCariListAsync());
            }
        }, token);
    }

    private async Task LoadCariListAsync()
    {
        try
        {
            var all = await _uow.Cariler.GetAllAsync();
            var filtered = all.Where(c => !c.IsDeleted);

            if (!string.IsNullOrWhiteSpace(CariSearchText))
            {
                filtered = filtered.Where(c =>
                    (c.Unvan ?? "").Contains(CariSearchText, StringComparison.OrdinalIgnoreCase) ||
                    (c.CariKod ?? "").Contains(CariSearchText, StringComparison.OrdinalIgnoreCase));
            }

            await InvokeOnUIThreadAsync(() =>
            {
                SearchedCariler = new ObservableCollection<CariKart>(filtered.Take(50));
            });
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"Cari search error: {ex.Message}");
        }
    }

    [RelayCommand]
    public void SelectQuickCari(CariKart? cari)
    {
        if (cari != null)
        {
            SelectedQuickCari = cari;
            IsCariSearchVisible = false;
        }
    }

    [RelayCommand]
    public void ClearSelectedCari()
    {
        SelectedQuickCari = null;
    }

    private async Task LoadAccountsForMethodAsync(string method)
    {
        try
        {
            var all = await _uow.Bankalar.GetAllAsync();
            List<BankaKart> filtered;

            if (method == "Nakit")
                filtered = all.Where(x => x.KartTuru == "Kasa").ToList();
            else
                filtered = all.Where(x => x.KartTuru != "Kasa").ToList();

            if (!filtered.Any()) filtered = all;

            await InvokeOnUIThreadAsync(() =>
            {
                AvailableAccounts = new ObservableCollection<BankaKart>(filtered);
                SelectedAccount = AvailableAccounts.FirstOrDefault();
            });
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"Account load error: {ex.Message}");
        }
    }

    [RelayCommand]
    public async Task SaveQuickTransactionAsync()
    {
        if (IsSaving) return;

        // Validation
        if (SelectedQuickCari == null)
        {
            ErrorMessage = "Lütfen bir cari seçin!";
            return;
        }
        if (QuickAmount <= 0)
        {
            ErrorMessage = "İşlem tutarı 0'dan büyük olmalıdır!";
            return;
        }
        if (SelectedAccount == null)
        {
            ErrorMessage = "Lütfen bir hesap seçin!";
            return;
        }

        IsSaving = true;
        try
        {
            var tarih = DateTime.TryParseExact(QuickDateStr, "dd.MM.yyyy", null,
                System.Globalization.DateTimeStyles.None, out var dt) ? dt : AlignDateToActiveYear(DateTime.Now);

            IFinansService? finansService = _finansService;
            if (finansService == null && _uow is ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider supaProvider)
            {
                finansService = new SupabaseFinansService(supaProvider.Client, _yearContext ?? supaProvider.YearContext);
            }

            if (finansService != null)
            {
                var request = new FinancialTransactionRequest
                {
                    Cari = SelectedQuickCari,
                    TransactionType = QuickTransactionType,
                    Amount = QuickAmount,
                    Method = QuickPaymentMethod,
                    Description = QuickDescription,
                    Date = tarih,
                    SelectedKasaOrBanka = SelectedAccount,
                    BankaAdi = SelectedAccount.BankaAdi,
                    KartHesapNo = SelectedAccount.HesapNo
                };

                bool saved = await finansService.SaveTransactionAsync(request);
                if (!saved)
                {
                    ErrorMessage = "İşlem kaydedilemedi!";
                    return;
                }
            }
            else
            {
                string methodAbbr = QuickPaymentMethod switch
                {
                    "Kredi Kartı" => "KK",
                    "Havale / EFT" => "HVL",
                    _ => "Nakit"
                };
                string prefix = ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.DevicePrefix + (QuickPaymentMethod switch
                {
                    "Kredi Kartı" => "KK-",
                    "Havale / EFT" => "HVL-",
                    _ => "NKT-"
                });
                var evrakNo = prefix + DateTime.Now.ToString("yyMMddHHmmss");

                // 1. Create CariHareket
                var hareket = new CariHareket
                {
                    CariId = SelectedQuickCari.Id,
                    CariUnvan = SelectedQuickCari.Unvan,
                    Tarih = tarih,
                    Aciklama = $"[{QuickPaymentMethod}] {QuickDescription}".Trim(),
                    IslemTuru = $"{QuickTransactionType} ({methodAbbr})",
                    EvrakNo = evrakNo,
                    Alacak = QuickTransactionType == "Tahsilat" ? QuickAmount : 0,
                    Borc = QuickTransactionType == "Ödeme" ? QuickAmount : 0
                };
                await _uow.Cariler.SaveHareketAsync(hareket);

                // 2. Create Kasa/Banka Hareket (bakiyeyi trigger hesaplar)
                if (QuickPaymentMethod == "Nakit")
                {
                    var kasaHareket = new KasaHareket
                    {
                        KasaId = SelectedAccount.Id,
                        Tarih = tarih,
                        Aciklama = $"{SelectedQuickCari.Unvan} - {QuickTransactionType} ({QuickDescription})",
                        EvrakNo = evrakNo,
                        IslemTuru = $"{QuickTransactionType} ({methodAbbr})",
                        Giren = QuickTransactionType == "Tahsilat" ? QuickAmount : 0,
                        Cikan = QuickTransactionType == "Ödeme" ? QuickAmount : 0,
                        CariUnvan = SelectedQuickCari.Unvan
                    };
                    await _uow.Kasalar.SaveAsync(kasaHareket);
                    SelectedAccount.GuncelBakiye += (kasaHareket.Giren - kasaHareket.Cikan);
                }
                else
                {
                    var bankaHareket = new BankaHareket
                    {
                        BankaId = SelectedAccount.Id,
                        BankaAdi = SelectedAccount.BankaAdi,
                        IBAN = SelectedAccount.IBAN,
                        Tarih = tarih,
                        Aciklama = $"{SelectedQuickCari.Unvan} - {QuickTransactionType} ({QuickDescription})",
                        EvrakNo = evrakNo,
                        IslemTuru = $"{QuickTransactionType} ({methodAbbr})",
                        Giren = QuickTransactionType == "Tahsilat" ? QuickAmount : 0,
                        Cikan = QuickTransactionType == "Ödeme" ? QuickAmount : 0,
                        Tutar = QuickAmount,
                        CariUnvan = SelectedQuickCari.Unvan
                    };
                    await _uow.Bankalar.SaveHareketAsync(bankaHareket);
                    SelectedAccount.GuncelBakiye += (bankaHareket.Giren - bankaHareket.Cikan);
                }

                // 3. Recalculate Cari Balance
                await _uow.Cariler.RecalculateBalanceAsync(SelectedQuickCari.Id);
            }

            // 4. Refresh Dashboard
            IsQuickTransactionVisible = false;
            ResetQuickTransaction();
            await LoadFinansStatsAsync();
            SuccessMessage = "İşlem başarıyla kaydedildi!";
        }
        catch (Exception ex)
        {
            ErrorMessage = $"İşlem kaydedilemedi: {ex.Message}";
        }
        finally
        {
            IsSaving = false;
        }
    }
}

