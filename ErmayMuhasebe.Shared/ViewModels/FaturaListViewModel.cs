using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using ErmayMuhasebe.Helpers;
using ErmayMuhasebe.Shared.Helpers;

namespace ErmayMuhasebe.Shared.ViewModels;

public abstract partial class FaturaListViewModel : ViewModelBase
{
    protected readonly IUnitOfWork _uow;
    protected readonly IExcelService _excelService;
    protected readonly IPdfService _pdfService;
    protected readonly IYearContext? _yearContext;
    private CancellationTokenSource? _searchDebounceCts;
    private int _loadVersion;
    private int _lastAppliedYear;
    private bool _hasUserModifiedDateFilter;

    protected int ActiveYear => (_yearContext?.CurrentYear is >= 2000 and <= 2100) ? _yearContext.CurrentYear : DateTime.Now.Year;

    [ObservableProperty]
    private ObservableCollection<Fatura> _faturalar = new();

    [ObservableProperty]
    private Fatura? _selectedFatura;

    [ObservableProperty]
    private string _searchString = "";

    [ObservableProperty] private string _startDateStr = new DateTime(DateTime.Now.Year, 1, 1).ToString("dd.MM.yyyy");
    [ObservableProperty] private string _endDateStr = new DateTime(DateTime.Now.Year, 12, 31).ToString("dd.MM.yyyy");

    // DateTime properties for CalendarDatePicker binding
    [ObservableProperty] private DateTime? _startDate = new DateTime(DateTime.Now.Year, 1, 1);
    [ObservableProperty] private DateTime? _endDate = new DateTime(DateTime.Now.Year, 12, 31);

    private bool _isSyncingDates;

    partial void OnStartDateChanged(DateTime? value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _isSyncingDates = true;
        if (value.HasValue) StartDateStr = value.Value.ToString("dd.MM.yyyy");
        _isSyncingDates = false;
        _ = LoadFaturalarAsync();
    }

    partial void OnEndDateChanged(DateTime? value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _isSyncingDates = true;
        if (value.HasValue) EndDateStr = value.Value.ToString("dd.MM.yyyy");
        _isSyncingDates = false;
        _ = LoadFaturalarAsync();
    }

    partial void OnStartDateStrChanged(string value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _isSyncingDates = true;
        if (DateTime.TryParseExact(value, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
            StartDate = dt;
        _isSyncingDates = false;
        _ = LoadFaturalarAsync();
    }

    partial void OnEndDateStrChanged(string value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _isSyncingDates = true;
        if (DateTime.TryParseExact(value, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
            EndDate = dt;
        _isSyncingDates = false;
        _ = LoadFaturalarAsync();
    }
    partial void OnSearchStringChanged(string value)
    {
        _searchDebounceCts?.Cancel();
        _searchDebounceCts?.Dispose();
        var cts = new CancellationTokenSource();
        _searchDebounceCts = cts;
        var token = cts.Token;

        _ = Task.Run(async () =>
        {
            try
            {
                await Task.Delay(200, token).ConfigureAwait(false);
                if (!token.IsCancellationRequested)
                {
                    await LoadFaturalarAsync().ConfigureAwait(false);
                }
            }
            catch (OperationCanceledException) { }
        }, token);
    }

    // Create Invoice Props
    [ObservableProperty] private bool _isCreateVisible;
    [ObservableProperty] private Fatura _newFatura = new();
    [ObservableProperty] private ObservableCollection<FaturaDetay> _newFaturaDetaylar = new();
    
    // Line Item Entry
    [ObservableProperty] private string _lineStokKodu = "";
    [ObservableProperty] private string _lineStokAdi = "";
    [ObservableProperty] private decimal _lineMiktar = 1;
    [ObservableProperty] private decimal _lineFiyat;
    [ObservableProperty] private StokKart? _selectedStockForLine;
    [ObservableProperty] private CariKart? _selectedCariForInvoice;
    [ObservableProperty] private string _cariSearchTerm = "";
    [ObservableProperty] private ObservableCollection<CariKart> _cariSearchResults = new();

    public FaturaListViewModel(IUnitOfWork uow, IExcelService excelService, IPdfService pdfService, IYearContext? yearContext = null)
    {
        _uow = uow;
        _excelService = excelService;
        _pdfService = pdfService;
        _yearContext = yearContext ?? (uow as ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider)?.YearContext;

        ApplyDefaultDateRangeForActiveYear();
        if (_yearContext != null)
        {
            _yearContext.YearChanged += newYear =>
            {
                if (!_hasUserModifiedDateFilter)
                {
                    ApplyDefaultDateRangeForActiveYear();
                    _ = LoadFaturalarAsync();
                }
            };
        }

        _ = LoadFaturalarAsync();
    }

    private void ApplyDefaultDateRangeForActiveYear()
    {
        int activeYear = ActiveYear;
        int nowYear = DateTime.Now.Year;
        int minYear = Math.Min(nowYear, activeYear);
        int maxYear = Math.Max(nowYear, activeYear);
        var start = new DateTime(minYear, 1, 1);
        var end = new DateTime(maxYear, 12, 31);

        _lastAppliedYear = activeYear;
        _isSyncingDates = true;
        StartDate = start;
        EndDate = end;
        StartDateStr = start.ToString("dd.MM.yyyy");
        EndDateStr = end.ToString("dd.MM.yyyy");
        _isSyncingDates = false;
    }

    public override void OnNavigatedTo()
    {
        _ = LoadFaturalarAsync();
        _ = Task.Run(async () =>
        {
            try
            {
                await _uow.SyncFromCloudAsync();
                await LoadFaturalarAsync();
            }
            catch { }
        });
    }

    [RelayCommand]
    public async Task RefreshAsync()
    {
        await LoadFaturalarAsync();
        _ = Task.Run(async () =>
        {
            try
            {
                await _uow.SyncFromCloudAsync();
                await LoadFaturalarAsync();
            }
            catch { }
        });
    }

    public override void OnNavigatedFrom()
    {
        _searchDebounceCts?.Cancel();
        _searchDebounceCts?.Dispose();
        _searchDebounceCts = null;
        base.OnNavigatedFrom();
    }

    [RelayCommand]
    public async Task LoadFaturalarAsync()
    {
        if (!_hasUserModifiedDateFilter && _lastAppliedYear != ActiveYear)
        {
            ApplyDefaultDateRangeForActiveYear();
        }

        int currentVersion = Interlocked.Increment(ref _loadVersion);
        string searchSnapshot = SearchString;
        DateTime sDate = ParseDate(StartDateStr);
        DateTime eDate = ParseDate(EndDateStr, true);

        var list = await _uow.Faturalar.GetAllAsync();
        if (currentVersion != Volatile.Read(ref _loadVersion))
            return;

        var filtered = list
            .Where(f => !f.IsDeleted)
            .Where(f => f.Tarih.Date >= sDate.Date && f.Tarih.Date <= eDate.Date)
            .Where(f => string.IsNullOrEmpty(searchSnapshot) || 
                        TurkishSearchHelper.MatchSearch(f.FaturaNo, searchSnapshot) ||
                        TurkishSearchHelper.MatchSearch(f.CariUnvan, searchSnapshot) ||
                        TurkishSearchHelper.MatchSearch(f.Tur, searchSnapshot) ||
                        (f.Tarih.ToString("dd.MM.yyyy").Contains(searchSnapshot)))
            .OrderByDescending(f => f.Tarih)
            .ToList();

        if (currentVersion != Volatile.Read(ref _loadVersion))
            return;

        await InvokeOnUIThreadAsync(() => 
        {
            if (currentVersion != Volatile.Read(ref _loadVersion))
                return;
            var selectedId = SelectedFatura?.Id;
            Faturalar.SyncWith(filtered, f => f.Id, (target, src) =>
            {
                if (target.FaturaNo != src.FaturaNo) target.FaturaNo = src.FaturaNo;
                if (target.CariUnvan != src.CariUnvan) target.CariUnvan = src.CariUnvan;
                if (target.CariId != src.CariId) target.CariId = src.CariId;
                if (target.Tur != src.Tur) target.Tur = src.Tur;
                if (target.Tarih != src.Tarih) target.Tarih = src.Tarih;
                if (target.MaliYil != src.MaliYil) target.MaliYil = src.MaliYil;
                if (target.VadeTarihi != src.VadeTarihi) target.VadeTarihi = src.VadeTarihi;
                if (target.GenelToplam != src.GenelToplam) target.GenelToplam = src.GenelToplam;
                if (target.AraToplam != src.AraToplam) target.AraToplam = src.AraToplam;
                if (target.KdvToplam != src.KdvToplam) target.KdvToplam = src.KdvToplam;
                if (target.Odenen != src.Odenen) target.Odenen = src.Odenen;
                if (target.Aciklama != src.Aciklama) target.Aciklama = src.Aciklama;
                if (target.Adres != src.Adres) target.Adres = src.Adres;
                if (target.VergiNo != src.VergiNo) target.VergiNo = src.VergiNo;
                if (target.VergiDairesi != src.VergiDairesi) target.VergiDairesi = src.VergiDairesi;
                if (target.CariUuid != src.CariUuid) target.CariUuid = src.CariUuid;
                if (target.Uuid != src.Uuid) target.Uuid = src.Uuid;
            });

            if (selectedId.HasValue)
            {
                var reselected = Faturalar.FirstOrDefault(f => f.Id == selectedId.Value);
                if (reselected != null && SelectedFatura != reselected)
                {
                    SelectedFatura = reselected;
                }
            }
        });
    }

    [RelayCommand]
    public void DeleteFaturaConfirm(Fatura? fatura)
    {
        if (fatura == null) return;
        ShowConfirm("Faturayı Sil", $"{fatura.FaturaNo} numaralı faturayı silmek istediğinize emin misiniz? Bu işlem stok ve cari bakiyelerini de etkileyecektir.", () => DeleteFaturaAsync(fatura));
    }

    public async Task DeleteFaturaAsync(Fatura? fatura)
    {
        if (fatura == null) return;
        
        await _uow.Faturalar.DeleteAsync(fatura.Id);
        NotifyFinancialDataChanged();
        await LoadFaturalarAsync();
    }

    protected abstract void NotifyFinancialDataChanged();

    [RelayCommand]
    public virtual async Task EditFaturaAsync(Fatura? fatura)
    {
        if (fatura == null) return;
        await Task.CompletedTask;
        // Platform specific implementation
    }

    [RelayCommand]
    public virtual async Task ViewFaturaPdfAsync(Fatura? fatura)
    {
        if (fatura == null) return;
        try 
        {
            var freshFatura = await _uow.Faturalar.GetByIdAsync(fatura.Id) ?? fatura;
            var detaylar = await _uow.Faturalar.GetDetaylarAsync(freshFatura.Id);
            var pdfBytes = await _pdfService.GenerateFaturaPdfBytesAsync(freshFatura, detaylar);
            await HandleFileOpenAsync(pdfBytes, $"Fatura_{fatura.FaturaNo}.pdf");
        }
        catch (Exception ex) 
        {
            System.Diagnostics.Debug.WriteLine($"PDF Error: {ex}");
            ErrorMessage = "PDF oluşturulurken hata!";
        }
    }

    [RelayCommand]
    public async Task ShareFaturaWhatsAppAsync(Fatura? fatura)
    {
        if (fatura == null) return;
        try
        {
            var cari = await _uow.Cariler.GetByIdAsync(fatura.CariId);
            if (cari == null) return;

            var freshFatura = await _uow.Faturalar.GetByIdAsync(fatura.Id) ?? fatura;
            var detaylar = await _uow.Faturalar.GetDetaylarAsync(freshFatura.Id);
            var pdfBytes = await _pdfService.GenerateFaturaPdfBytesAsync(freshFatura, detaylar);
            
            string telefon = cari.Telefon ?? cari.CepTelefon ?? "";
            string mesaj = $"Sayın {cari.Unvan}, {fatura.FaturaNo} numaralı faturanız ekte sunulmuştur.";
            string dosyaAdi = $"Fatura_{fatura.FaturaNo}.pdf";

            var shareService = ResolveShareService();
            if (shareService != null)
            {
                await shareService.ShareViaWhatsAppAsync(telefon, mesaj, pdfBytes, dosyaAdi);
            }
        }
        catch (Exception ex)
        {
            ErrorMessage = $"WhatsApp Paylaşım Hatası: {ex.Message}";
        }
    }

    [RelayCommand]
    public async Task ShareFaturaEmailAsync(Fatura? fatura)
    {
        if (fatura == null) return;
        try
        {
            var cari = await _uow.Cariler.GetByIdAsync(fatura.CariId);
            if (cari == null) return;

            string aliciEposta = cari.Email ?? "";
            if (string.IsNullOrWhiteSpace(aliciEposta))
            {
                ErrorMessage = "Cariye tanımlı e-posta adresi bulunamadı.";
                return;
            }

            var freshFatura = await _uow.Faturalar.GetByIdAsync(fatura.Id) ?? fatura;
            var detaylar = await _uow.Faturalar.GetDetaylarAsync(freshFatura.Id);
            var pdfBytes = await _pdfService.GenerateFaturaPdfBytesAsync(freshFatura, detaylar);
            
            string konu = $"Fatura - {fatura.FaturaNo}";
            string mesaj = $"Sayın {cari.Unvan},\n\n{fatura.FaturaNo} numaralı faturanız ekte yer almaktadır.\n\nİyi çalışmalar.";
            string dosyaAdi = $"Fatura_{fatura.FaturaNo}.pdf";

            var shareService = ResolveShareService();
            if (shareService != null)
            {
                await shareService.SendPdfViaEmailAsync(aliciEposta, konu, mesaj, pdfBytes, dosyaAdi);
            }
        }
        catch (Exception ex)
        {
            ErrorMessage = $"E-posta Gönderim Hatası: {ex.Message}";
        }
    }

    private dynamic? ResolveShareService()
    {
        try
        {
            var appType = Type.GetType("Avalonia.Application, Avalonia.Base");
            if (appType == null) appType = Type.GetType("Avalonia.Application, Avalonia.Controls");
            if (appType == null) return null;

            var currentProp = appType.GetProperty("Current");
            var currentApp = currentProp?.GetValue(null);
            if (currentApp == null) return null;

            var servicesProp = currentApp.GetType().GetProperty("Services");
            var services = servicesProp?.GetValue(currentApp);
            if (services == null) return null;

            var getServiceMethod = services.GetType().GetMethod("GetService", new Type[] { typeof(Type) });
            if (getServiceMethod == null) return null;

            var shareServiceType = Type.GetType("ErmayMuhasebe.Avalonia.Services.ShareService, ErmayMuhasebe.Avalonia");
            if (shareServiceType != null)
            {
                return getServiceMethod.Invoke(services, new object[] { shareServiceType });
            }
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"ResolveShareService Error: {ex.Message}");
        }
        return null;
    }

    [RelayCommand]
    public async Task PrintFaturaAsync(Fatura? fatura) => await ViewFaturaPdfAsync(fatura);

    [RelayCommand]
    public void Search()
    {
        _ = LoadFaturalarAsync();
    }

    [RelayCommand]
    public async Task ExportToExcelAsync()
    {
        if (!Faturalar.Any()) return;
        
        try 
        {
            var excelBytes = await _excelService.ExportListToMemoryAsync(Faturalar.ToList(), "Faturalar");
            await HandleFileOpenAsync(excelBytes, $"Faturalar_{DateTime.Now:yyyyMMdd_HHmm}.xlsx");
        }
        catch (Exception ex) 
        { 
            System.Diagnostics.Debug.WriteLine(ex.Message); 
            ErrorMessage = "Excel oluşturulurken hata!";
        }
    }

    [RelayCommand]
    public virtual async Task ExportAllToPdfAsync()
    {
        if (!Faturalar.Any()) return;
        try 
        {
            var pdfBytes = await _pdfService.GenerateFaturaListPdfBytesAsync(Faturalar.ToList(), ParseDate(StartDateStr), ParseDate(EndDateStr, true));
            await HandleFileOpenAsync(pdfBytes, $"FaturaListesi_{DateTime.Now:yyyyMMdd_HHmm}.pdf");
        }
        catch (Exception ex) 
        {
            System.Diagnostics.Debug.WriteLine($"PDF Error: {ex}");
            ErrorMessage = "Liste PDF oluşturulurken hata!";
        }
    }

    protected abstract Task HandleFileOpenAsync(byte[] content, string fileName);

    [RelayCommand]
    public virtual void OpenCreateInvoice(string type)
    {
        // Platform specific implementation
    }

    [RelayCommand]
    public void CloseCreateInvoice()
    {
        IsCreateVisible = false;
    }

    [RelayCommand]
    public async Task SearchCariAsync()
    {
        if (string.IsNullOrEmpty(CariSearchTerm)) return;
        var all = await _uow.Cariler.GetAllAsync();
        CariSearchResults = new ObservableCollection<CariKart>(
            all.Where(c => c.Unvan != null && c.Unvan.Contains(CariSearchTerm, StringComparison.OrdinalIgnoreCase)));
    }

    [RelayCommand]
    public void SelectCari(CariKart cari)
    {
        SelectedCariForInvoice = cari;
        NewFatura.CariId = cari.Id;
        NewFatura.CariUnvan = cari.Unvan;
        NewFatura.VergiDairesi = cari.VergiDairesi;
        NewFatura.VergiNo = cari.VergiNo;
        CariSearchResults.Clear();
    }

    [RelayCommand]
    public async Task FindStockByCodeAsync()
    {
        if (string.IsNullOrEmpty(LineStokKodu)) return;
        var stok = await _uow.Stoklar.GetByKodAsync(LineStokKodu);
        if (stok != null)
        {
            LineStokKodu = stok.StokKodu ?? "";
            LineStokAdi = stok.StokAdi ?? "";
            bool isSatis = (NewFatura.Tur ?? string.Empty).Contains("Sat", StringComparison.OrdinalIgnoreCase);
            LineFiyat = isSatis ? stok.SatisFiyati : stok.AlisFiyati;
            SelectedStockForLine = stok;
        }
    }

    [RelayCommand]
    public void AddLine()
    {
        if (string.IsNullOrEmpty(LineStokKodu) || LineMiktar <= 0) return;

        var line = new FaturaDetay
        {
            StokId = SelectedStockForLine?.Id ?? 0,
            StokKodu = LineStokKodu,
            StokAdi = LineStokAdi,
            Miktar = LineMiktar,
            BirimFiyat = LineFiyat,
            ToplamTutar = LineMiktar * LineFiyat,
            KDVOrani = SelectedStockForLine?.KDV ?? 20
        };
        line.KDVTutari = line.ToplamTutar * line.KDVOrani / 100m;

        NewFaturaDetaylar.Add(line);
        UpdateTotals();
        
        LineStokKodu = "";
        LineStokAdi = "";
        LineMiktar = 1;
        LineFiyat = 0;
        SelectedStockForLine = null;
    }

    [RelayCommand]
    public void RemoveLine(FaturaDetay line)
    {
        NewFaturaDetaylar.Remove(line);
        UpdateTotals();
    }

    protected void UpdateTotals()
    {
        decimal araToplam = NewFaturaDetaylar.Sum(d => d.ToplamTutar);
        decimal kdv = NewFaturaDetaylar.Sum(d => d.KDVTutari);
        NewFatura.AraToplam = araToplam;
        NewFatura.ToplamKDV = kdv;
        NewFatura.GenelToplam = araToplam + kdv;
        OnPropertyChanged(nameof(NewFatura));
    }

    [RelayCommand]
    public async Task SaveInvoiceAsync()
    {
        if (IsLoading) return;
        if (SelectedCariForInvoice == null || !NewFaturaDetaylar.Any()) return;

        IsLoading = true;
        try
        {
            NewFatura.FaturaNo = NewFatura.FaturaNo ?? ("FAT-" + DateTime.Now.Ticks.ToString().Substring(10));
            NewFatura.KayitTarihi = DateTime.Now;
            if (NewFatura.Id == 0 || NewFatura.MaliYil < 2000 || NewFatura.MaliYil > 2100)
            {
                NewFatura.MaliYil = ActiveYear;
            }
            bool isSatis = (NewFatura.Tur ?? string.Empty).Contains("Sat", StringComparison.OrdinalIgnoreCase);

            await _uow.Faturalar.SaveWithDetailsAndTransactionAsync(NewFatura, NewFaturaDetaylar.ToList(), isSatis);

            IsCreateVisible = false;
            await LoadFaturalarAsync();
        }
        finally
        {
            IsLoading = false;
        }
    }

    protected DateTime ParseDate(string str, bool isEnd = false)
    {
        if (DateTime.TryParseExact(str, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
            return dt;
        return isEnd ? DateTime.MaxValue : DateTime.MinValue;
    }

    protected override Task InvokeOnUIThreadAsync(Action action)
    {
        action();
        return Task.CompletedTask;
    }
}
