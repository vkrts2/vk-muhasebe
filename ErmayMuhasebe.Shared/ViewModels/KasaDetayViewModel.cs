using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using System;
using System.Collections.Generic;
using ErmayMuhasebe.Helpers;

namespace ErmayMuhasebe.Shared.ViewModels;

public abstract partial class KasaDetayViewModel : ViewModelBase
{
    public event Action? GoBackRequest;
    protected readonly IUnitOfWork _uow;
    protected readonly IPdfService _pdfService;
    protected readonly IYearContext? _yearContext;
    protected BankaKart? _kasa;
    private int _lastAppliedYear;
    private bool _hasUserModifiedDateFilter;

    protected int ActiveYear => (_yearContext?.CurrentYear is >= 2000 and <= 2100) ? _yearContext.CurrentYear : DateTime.Now.Year;

    protected DateTime AlignDateToActiveYear(DateTime source)
    {
        int targetYear = ActiveYear;
        if (source.Year == targetYear) return source;
        int day = Math.Min(source.Day, DateTime.DaysInMonth(targetYear, source.Month));
        return new DateTime(targetYear, source.Month, day, source.Hour, source.Minute, source.Second, source.Millisecond, source.Kind);
    }

    [ObservableProperty] private string _kasaAdi = "İsimsiz Kasa";
    [ObservableProperty] private decimal _guncelBakiye;
    [ObservableProperty] private string _dovizTuru = "TL";
    [ObservableProperty] private ObservableCollection<KasaHareket> _hareketler = new();
    [ObservableProperty] private KasaHareket? _selectedHareket;

    // Transaction Edit Dialog Properties
    [ObservableProperty] private bool _isTransactionDialogVisible;
    [ObservableProperty] private KasaHareket? _editingHareket;
    [ObservableProperty] private string _transactionTitle = "İşlem Düzenle";
    [ObservableProperty] private decimal _transactionAmount;
    [ObservableProperty] private DateTime _transactionDate = DateTime.Now;
    [ObservableProperty] private string _transactionDateStr = DateTime.Now.ToString("dd.MM.yyyy");
    partial void OnTransactionDateChanged(DateTime value)
    {
        if (value != default)
        {
            TransactionDateStr = value.ToString("dd.MM.yyyy");
        }
    }
    [ObservableProperty] private string _transactionDescription = "";
    [ObservableProperty] private string _transactionType = "";
    [ObservableProperty] private bool _isReadOnly;
    [ObservableProperty] private bool _isEditMode;
    [ObservableProperty] private bool _isDetailMode;

    // New Transaction (Giriş/Çıkış) Properties
    [ObservableProperty] private bool _isNewTransactionMode;
    [ObservableProperty] private bool _isSaving;

    // Cari Selection for New Transaction
    [ObservableProperty] private string _newCariSearchText = "";
    [ObservableProperty] private ObservableCollection<CariKart> _newCariSearchResults = new();
    [ObservableProperty] private CariKart? _selectedNewCari;
    [ObservableProperty] private bool _isCariAssociation; // Whether to link to a cari

    // Filtering
    [ObservableProperty] private DateTime _filterBaslangicTarihi = DateTime.Now.AddMonths(-1);
    [ObservableProperty] private DateTime _filterBitisTarihi = DateTime.Now;
    [ObservableProperty] private string _filterText = "";

    private bool _isSyncingDates;

    partial void OnFilterBaslangicTarihiChanged(DateTime value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _ = LoadHareketlerAsync();
    }

    partial void OnFilterBitisTarihiChanged(DateTime value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _ = LoadHareketlerAsync();
    }

    partial void OnFilterTextChanged(string value) => _ = LoadHareketlerAsync();

    public KasaDetayViewModel(IUnitOfWork uow, IPdfService pdfService, IYearContext? yearContext = null)
    {
        _uow = uow;
        _pdfService = pdfService;
        _yearContext = yearContext ?? (uow as ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider)?.YearContext;

        var alignedNow = AlignDateToActiveYear(DateTime.Now);
        _transactionDate = alignedNow;
        _transactionDateStr = alignedNow.ToString("dd.MM.yyyy");

        ApplyDefaultDateRangeForActiveYear();
        if (_yearContext != null)
        {
            _yearContext.YearChanged += newYear =>
            {
                if (!_hasUserModifiedDateFilter)
                {
                    ApplyDefaultDateRangeForActiveYear();
                    _ = LoadHareketlerAsync();
                }
            };
        }
    }

    private void ApplyDefaultDateRangeForActiveYear()
    {
        int activeYear = ActiveYear;
        int nowYear = DateTime.Now.Year;
        _lastAppliedYear = activeYear;
        _isSyncingDates = true;
        if (activeYear != nowYear)
        {
            FilterBaslangicTarihi = new DateTime(Math.Min(nowYear, activeYear), 1, 1);
            FilterBitisTarihi = new DateTime(Math.Max(nowYear, activeYear), 12, 31);
        }
        else
        {
            FilterBaslangicTarihi = DateTime.Now.AddMonths(-1);
            FilterBitisTarihi = DateTime.Now;
        }
        _isSyncingDates = false;
    }

    public async Task InitializeAsync(int kasaId)
    {
        var all = await _uow.Bankalar.GetAllAsync();
        var kasa = all.FirstOrDefault(b => b.Id == kasaId && string.Equals(b.KartTuru, "Kasa", StringComparison.OrdinalIgnoreCase))
                   ?? await _uow.Bankalar.GetByIdAsync(kasaId);
        if (kasa == null) return;
        await InitializeAsync(kasa);
    }

    public async Task InitializeAsync(BankaKart kasa)
    {
        _kasa = kasa;
        KasaAdi = kasa.BankaAdi ?? "İsimsiz Kasa";
        GuncelBakiye = kasa.AcilisBakiyesi; 
        DovizTuru = GetCleanDoviz(kasa.DovizTuru);
        
        await LoadHareketlerAsync();
    }

    protected string GetCleanDoviz(string? val)
    {
        if (string.IsNullOrEmpty(val)) return "TL";
        string s = val.ToString();
        if (s.Contains(":")) s = s.Split(':').Last();
        if (s.Contains(".")) s = s.Split('.').Last();
        return s.Trim();
    }

    [RelayCommand]
    public async Task LoadHareketlerAsync()
    {
        if (_kasa == null) return;
        if (!_hasUserModifiedDateFilter && _lastAppliedYear != ActiveYear)
        {
            ApplyDefaultDateRangeForActiveYear();
        }
        try 
        {
            IsLoading = true;
            var list = await _uow.Kasalar.GetHareketlerAsync(_kasa.Id);
            
            await InvokeOnUIThreadAsync(() => 
            {
                var filtered = list.Where(h => h.Tarih.Date >= FilterBaslangicTarihi.Date && h.Tarih.Date <= FilterBitisTarihi.Date);
                
                if (!string.IsNullOrWhiteSpace(FilterText))
                {
                    filtered = filtered.Where(h => (h.Aciklama ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                                 (h.CariUnvan ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                                 (h.YonlendirilenCariUnvan ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                                 (h.EvrakNo ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                                 (h.IslemTuru ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase));
                }

                var ordered = filtered.OrderByDescending(h => h.Tarih).ThenByDescending(h => h.Id).ToList();
                var selectedId = SelectedHareket?.Id;

                Hareketler.SyncWith(ordered, h => h.Id, (target, src) =>
                {
                    if (target.Tarih != src.Tarih) target.Tarih = src.Tarih;
                    if (target.IslemTuru != src.IslemTuru) target.IslemTuru = src.IslemTuru;
                    if (target.EvrakNo != src.EvrakNo) target.EvrakNo = src.EvrakNo;
                    if (target.Aciklama != src.Aciklama) target.Aciklama = src.Aciklama;
                    if (target.CariUnvan != src.CariUnvan) target.CariUnvan = src.CariUnvan;
                    if (target.YonlendirilenCariId != src.YonlendirilenCariId) target.YonlendirilenCariId = src.YonlendirilenCariId;
                    if (target.YonlendirilenCariUnvan != src.YonlendirilenCariUnvan) target.YonlendirilenCariUnvan = src.YonlendirilenCariUnvan;
                    if (target.Giren != src.Giren) target.Giren = src.Giren;
                    if (target.Cikan != src.Cikan) target.Cikan = src.Cikan;
                    if (target.Tutar != src.Tutar) target.Tutar = src.Tutar;
                    if (target.CariId != src.CariId) target.CariId = src.CariId;
                });

                if (selectedId.HasValue)
                {
                    var reselected = Hareketler.FirstOrDefault(h => h.Id == selectedId.Value);
                    if (reselected != null && SelectedHareket != reselected)
                    {
                        SelectedHareket = reselected;
                    }
                }
                
                decimal bakiye = _kasa.AcilisBakiyesi;
                foreach (var h in list)
                {
                    bakiye += (h.Giren - h.Cikan);
                }
                GuncelBakiye = bakiye;
            });
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Hareket yükleme hatası: {ex.Message}";
        }
        finally
        {
            IsLoading = false;
        }
    }

    [RelayCommand]
    public async Task DeleteHareketAsync(KasaHareket? hareket)
    {
        try 
        {
            KasaHareket? target = hareket ?? SelectedHareket;
            if (target == null || target.Id == 0) return;

            string evrak = target.EvrakNo ?? "";
            string baseEvrak = evrak.EndsWith("-SUP") ? evrak.Substring(0, evrak.Length - 4) : evrak;
            string supEvrak = !string.IsNullOrEmpty(baseEvrak) ? baseEvrak + "-SUP" : "";
            string refId = target.RefId ?? "";
            string baseRef = refId.EndsWith("-SUP") ? refId.Substring(0, refId.Length - 4) : refId;
            string supRef = !string.IsNullOrEmpty(baseRef) ? baseRef + "-SUP" : "";

            int deletedCari = 0;
            if (!string.IsNullOrEmpty(baseEvrak))
            {
                deletedCari += await _uow.Cariler.DeleteHareketByEvrakNoAsync(baseEvrak);
                if (!string.IsNullOrEmpty(supEvrak))
                    deletedCari += await _uow.Cariler.DeleteHareketByEvrakNoAsync(supEvrak);
            }

            var affectedCariIds = new HashSet<int>();
            if (target.CariId.HasValue && target.CariId.Value > 0) affectedCariIds.Add(target.CariId.Value);
            if (target.YonlendirilenCariId.HasValue && target.YonlendirilenCariId.Value > 0) affectedCariIds.Add(target.YonlendirilenCariId.Value);

            var allCariHareketler = await _uow.Cariler.GetAllHareketlerAsync();
            var matchingCariMoves = allCariHareketler.Where(c => !c.IsDeleted && (
                (!string.IsNullOrEmpty(baseEvrak) && (string.Equals(c.EvrakNo, baseEvrak, StringComparison.OrdinalIgnoreCase) || string.Equals(c.EvrakNo, supEvrak, StringComparison.OrdinalIgnoreCase))) ||
                (!string.IsNullOrEmpty(baseRef) && (string.Equals(c.RefId, baseRef, StringComparison.OrdinalIgnoreCase) || string.Equals(c.RefId, supRef, StringComparison.OrdinalIgnoreCase)))
            )).ToList();

            foreach (var cm in matchingCariMoves)
            {
                if (cm.CariId > 0) affectedCariIds.Add(cm.CariId);
                deletedCari += await _uow.Cariler.DeleteHareketAsync(cm);
            }

            // İkiz ciro kasa hareketini de bul ve sil
            var allKasalar = await _uow.Kasalar.GetAllHareketlerAsync();
            var siblings = allKasalar.Where(k => k.Id != target.Id && (
                (!string.IsNullOrEmpty(baseEvrak) && (k.EvrakNo == baseEvrak || k.EvrakNo == supEvrak)) ||
                (!string.IsNullOrEmpty(baseRef) && (k.RefId == baseRef || k.RefId == supRef))
            )).ToList();

            foreach (var s in siblings)
            {
                if (s.CariId.HasValue && s.CariId.Value > 0) affectedCariIds.Add(s.CariId.Value);
                if (s.YonlendirilenCariId.HasValue && s.YonlendirilenCariId.Value > 0) affectedCariIds.Add(s.YonlendirilenCariId.Value);
                await _uow.Kasalar.DeleteAsync(s);
            }

            int deletedRows = await _uow.Kasalar.DeleteAsync(target);

            foreach (var cid in affectedCariIds)
            {
                await _uow.Cariler.RecalculateBalanceAsync(cid);
            }
            
            if (deletedRows > 0 || deletedCari > 0 || target != null)
            {
                if (SelectedHareket == target) SelectedHareket = null;
                await LoadHareketlerAsync();
                NotifyFinancialDataChanged();
                SuccessMessage = "İşlem silindi.";
            }
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Silme hatası: {ex.Message}";
        }
    }

    protected abstract void NotifyFinancialDataChanged();

    [RelayCommand]
    public void OpenEditTransactionDialog(KasaHareket? hareket)
    {
        if (hareket == null) hareket = SelectedHareket;
        if (hareket == null) return;

        IsReadOnly = false;
        IsEditMode = true;
        IsDetailMode = false;
        IsNewTransactionMode = false;
        SetupTransactionDialog(hareket, "İŞLEMİ DÜZENLE");
    }

    [RelayCommand]
    public void ViewTransactionDetail(KasaHareket? hareket)
    {
        if (hareket == null) hareket = SelectedHareket;
        if (hareket == null) return;

        IsReadOnly = true;
        IsEditMode = false;
        IsDetailMode = true;
        IsNewTransactionMode = false;
        SetupTransactionDialog(hareket, "İŞLEM DETAYLARI");
    }

    protected void SetupTransactionDialog(KasaHareket hareket, string title)
    {
        EditingHareket = hareket;
        TransactionAmount = hareket.Giren > 0 ? hareket.Giren : hareket.Cikan;
        TransactionDate = hareket.Tarih;
        TransactionDateStr = hareket.Tarih.ToString("dd.MM.yyyy");
        TransactionDescription = hareket.Aciklama ?? "";
        TransactionType = hareket.IslemTuru ?? "";
        TransactionTitle = $"{title}: {hareket.EvrakNo}";
        IsTransactionDialogVisible = true;
    }

    // === New Transaction (Giriş / Çıkış) ===

    [RelayCommand]
    public void OpenNewGirisDialog()
    {
        ResetNewTransaction();
        TransactionType = "Kasa Girişi";
        TransactionTitle = "KASA GİRİŞİ";
        IsNewTransactionMode = true;
        IsEditMode = false;
        IsDetailMode = false;
        IsReadOnly = false;
        IsTransactionDialogVisible = true;
    }

    [RelayCommand]
    public void OpenNewCikisDialog()
    {
        ResetNewTransaction();
        TransactionType = "Kasa Çıkışı";
        TransactionTitle = "KASA ÇIKIŞI";
        IsNewTransactionMode = true;
        IsEditMode = false;
        IsDetailMode = false;
        IsReadOnly = false;
        IsTransactionDialogVisible = true;
    }

    private void ResetNewTransaction()
    {
        var alignedNow = AlignDateToActiveYear(DateTime.Now);
        TransactionAmount = 0;
        TransactionDescription = "";
        TransactionDate = alignedNow;
        TransactionDateStr = alignedNow.ToString("dd.MM.yyyy");
        SelectedNewCari = null;
        NewCariSearchText = "";
        IsCariAssociation = false;
        ErrorMessage = "";
        SuccessMessage = "";
    }

    private System.Threading.CancellationTokenSource? _newCariCts;

    partial void OnNewCariSearchTextChanged(string value)
    {
        _newCariCts?.Cancel();
        _newCariCts = new System.Threading.CancellationTokenSource();
        var token = _newCariCts.Token;

        Task.Delay(300, token).ContinueWith(t =>
        {
            if (!t.IsCanceled)
            {
                InvokeOnUIThreadAsync(async () => await SearchCariForNewTransactionAsync());
            }
        }, token);
    }

    private async Task SearchCariForNewTransactionAsync()
    {
        try
        {
            var all = await _uow.Cariler.GetAllAsync();
            var filtered = all.Where(c => !c.IsDeleted);

            if (!string.IsNullOrWhiteSpace(NewCariSearchText))
            {
                filtered = filtered.Where(c =>
                    (c.Unvan ?? "").Contains(NewCariSearchText, StringComparison.OrdinalIgnoreCase) ||
                    (c.CariKod ?? "").Contains(NewCariSearchText, StringComparison.OrdinalIgnoreCase));
            }

            await InvokeOnUIThreadAsync(() =>
            {
                NewCariSearchResults = new ObservableCollection<CariKart>(filtered.Take(30));
            });
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"Cari search error: {ex.Message}");
        }
    }

    [RelayCommand]
    public void SelectNewCari(CariKart? cari)
    {
        if (cari != null)
        {
            SelectedNewCari = cari;
            IsCariAssociation = true;
        }
    }

    [RelayCommand]
    public void ClearNewCari()
    {
        SelectedNewCari = null;
        IsCariAssociation = false;
    }

    [RelayCommand]
    public async Task SaveNewTransactionAsync()
    {
        if (IsSaving) return;
        if (_kasa == null) return;

        if (TransactionAmount <= 0)
        {
            ErrorMessage = "Tutar 0'dan büyük olmalıdır!";
            return;
        }

        IsSaving = true;
        try
        {
            var tarih = GetParsedTransactionDate();
            var evrakNo = "K-" + DateTime.Now.ToString("yyMMddHHmmss");
            bool isGiris = TransactionType == "Kasa Girişi";

            // 1. Create KasaHareket
            var kasaHareket = new KasaHareket
            {
                KasaId = _kasa.Id,
                Tarih = tarih,
                Aciklama = IsCariAssociation && SelectedNewCari != null
                    ? $"{SelectedNewCari.Unvan} - {TransactionDescription}"
                    : TransactionDescription,
                EvrakNo = evrakNo,
                IslemTuru = TransactionType,
                Giren = isGiris ? TransactionAmount : 0,
                Cikan = !isGiris ? TransactionAmount : 0,
                CariUnvan = SelectedNewCari?.Unvan
            };
            await _uow.Kasalar.SaveAsync(kasaHareket);

            // 2. Update Kasa Balance
            _kasa.GuncelBakiye += (kasaHareket.Giren - kasaHareket.Cikan);
            await _uow.Bankalar.SaveAsync(_kasa);

            // 3. If linked to Cari, create CariHareket
            if (IsCariAssociation && SelectedNewCari != null)
            {
                var cariHareket = new CariHareket
                {
                    CariId = SelectedNewCari.Id,
                    CariUnvan = SelectedNewCari.Unvan,
                    Tarih = tarih,
                    Aciklama = $"[Nakit] {TransactionDescription}".Trim(),
                    IslemTuru = isGiris ? "Tahsilat (Nakit)" : "Ödeme (Nakit)",
                    EvrakNo = evrakNo,
                    Alacak = isGiris ? TransactionAmount : 0,
                    Borc = !isGiris ? TransactionAmount : 0
                };
                await _uow.Cariler.SaveHareketAsync(cariHareket);
                await _uow.Cariler.RecalculateBalanceAsync(SelectedNewCari.Id);
            }

            IsTransactionDialogVisible = false;
            ResetNewTransaction();
            await LoadHareketlerAsync();
            NotifyFinancialDataChanged();
            SuccessMessage = isGiris ? "Kasa girişi kaydedildi." : "Kasa çıkışı kaydedildi.";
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

    [RelayCommand]
    public async Task SaveTransactionAsync()
    {
        if (EditingHareket == null) return;

        DateTime parsedDate = GetParsedTransactionDate();
        EditingHareket.Tarih = parsedDate;
        EditingHareket.Aciklama = TransactionDescription;
        
        if (EditingHareket.Giren > 0) EditingHareket.Giren = TransactionAmount;
        else EditingHareket.Cikan = TransactionAmount;
        EditingHareket.Tutar = TransactionAmount;

        string evrak = (EditingHareket.EvrakNo ?? "").Trim();
        string baseEvrak = evrak.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && evrak.Length > 4 ? evrak[..^4] : evrak;
        string supEvrak = !string.IsNullOrEmpty(baseEvrak) ? baseEvrak + "-SUP" : "";
        string refId = (EditingHareket.RefId ?? "").Trim();
        string baseRef = refId.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && refId.Length > 4 ? refId[..^4] : refId;
        string supRef = !string.IsNullOrEmpty(baseRef) ? baseRef + "-SUP" : "";

        await _uow.Kasalar.SaveAsync(EditingHareket);

        // İkiz yönlendirmeli kasa hareketi varsa tutar ve tarihini de senkronize et
        var allKasalar = await _uow.Kasalar.GetAllHareketlerAsync();
        var siblingKasas = allKasalar.Where(k => !k.IsDeleted && k.Id != EditingHareket.Id && (
            (!string.IsNullOrEmpty(baseRef) && (string.Equals(k.RefId, baseRef, StringComparison.OrdinalIgnoreCase) || string.Equals(k.RefId, supRef, StringComparison.OrdinalIgnoreCase))) ||
            (!string.IsNullOrEmpty(baseEvrak) && (string.Equals(k.EvrakNo, baseEvrak, StringComparison.OrdinalIgnoreCase) || string.Equals(k.EvrakNo, supEvrak, StringComparison.OrdinalIgnoreCase))))).ToList();

        foreach (var sk in siblingKasas)
        {
            sk.Tarih = EditingHareket.Tarih;
            if (sk.Giren > 0) sk.Giren = TransactionAmount;
            else sk.Cikan = TransactionAmount;
            sk.Tutar = TransactionAmount;
            await _uow.Kasalar.SaveAsync(sk);
        }

        // Bağlı tüm Cari hareketlerini (hem Müşteri hem Yönlendirilen Tedarikçi) güncelle
        var affectedCariIds = new HashSet<int>();
        var allCariMoves = await _uow.Cariler.GetAllHareketlerAsync();
        var matchingCariMoves = allCariMoves.Where(c => !c.IsDeleted && (
            (!string.IsNullOrEmpty(baseRef) && (string.Equals(c.RefId, baseRef, StringComparison.OrdinalIgnoreCase) || string.Equals(c.RefId, supRef, StringComparison.OrdinalIgnoreCase))) ||
            (!string.IsNullOrEmpty(baseEvrak) && (string.Equals(c.EvrakNo, baseEvrak, StringComparison.OrdinalIgnoreCase) || string.Equals(c.EvrakNo, supEvrak, StringComparison.OrdinalIgnoreCase))))).ToList();

        foreach (var cm in matchingCariMoves)
        {
            cm.Tarih = EditingHareket.Tarih;
            if (siblingKasas.Count == 0 && !string.Equals(cm.IslemTuru, "Tahsilat (Yönlendirme)", StringComparison.OrdinalIgnoreCase) && !string.Equals(cm.IslemTuru, "Ödeme (Yönlendirme)", StringComparison.OrdinalIgnoreCase))
            {
                cm.Aciklama = EditingHareket.Aciklama;
            }
            if (cm.Alacak > 0) cm.Alacak = TransactionAmount;
            else cm.Borc = TransactionAmount;
            cm.KalanBakiye = TransactionAmount;

            await _uow.Cariler.SaveHareketAsync(cm);
            if (cm.CariId > 0) affectedCariIds.Add(cm.CariId);
        }

        foreach (var cid in affectedCariIds)
        {
            await _uow.Cariler.RecalculateBalanceAsync(cid);
        }

        IsTransactionDialogVisible = false;
        await LoadHareketlerAsync();
        NotifyFinancialDataChanged();
        SuccessMessage = "İşlem güncellendi.";
    }

    [RelayCommand]
    public void CloseTransactionDialog()
    {
        IsTransactionDialogVisible = false;
        EditingHareket = null;
        IsNewTransactionMode = false;
    }

    [RelayCommand]
    public async Task ViewMakbuzAsync(KasaHareket? hareket)
    {
        if (hareket == null) hareket = EditingHareket ?? SelectedHareket;
        if (hareket == null) return;

        try
        {
            var pdfBytes = await _pdfService.GenerateMakbuzFromKasaPdfBytesAsync(hareket);
            await HandleFileOpenAsync(pdfBytes, $"Makbuz_{hareket.Id}.pdf");
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Makbuz hatası: {ex.Message}";
        }
    }

    [RelayCommand]
    public async Task PrintMakbuzAsync(KasaHareket? hareket)
    {
        await ViewMakbuzAsync(hareket);
    }

    [RelayCommand]
    public async Task GenerateFilteredReportAsync()
    {
        if (_kasa == null) return;
        try 
        {
            var pdfBytes = await _pdfService.GenerateKasaEkstrePdfBytesAsync(_kasa, Hareketler.ToList());
            await HandleFileOpenAsync(pdfBytes, $"KasaEkstre_{_kasa.BankaAdi}_{FilterBaslangicTarihi:ddMM}_{FilterBitisTarihi:ddMM}.pdf");
        }
        catch (Exception ex) { ErrorMessage = ex.Message; }
    }

    protected abstract Task HandleFileOpenAsync(byte[] content, string fileName);

    [RelayCommand]
    public virtual void GoBack() 
    {
        GoBackRequest?.Invoke();
    }

    protected DateTime GetParsedTransactionDate()
    {
        if (TransactionDate != default)
            return TransactionDate;
        if (DateTime.TryParseExact(TransactionDateStr, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
            return dt;
        return AlignDateToActiveYear(DateTime.Now);
    }

    protected override Task InvokeOnUIThreadAsync(Action action)
    {
        action();
        return Task.CompletedTask;
    }
}

