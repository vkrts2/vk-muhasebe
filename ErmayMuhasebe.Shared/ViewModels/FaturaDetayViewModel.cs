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
using System.Threading.Tasks;
using ErmayMuhasebe.Shared.Helpers;

namespace ErmayMuhasebe.Shared.ViewModels;

public partial class FaturaItemViewModel : ObservableObject
{
    private decimal? _miktar = 1;
    private decimal? _birimFiyat;
    private decimal? _kdvOrani = 10;
    private decimal? _iskontoOrani;

    private string _birim = "Adet";

    public StokKart Stok { get; }

    public FaturaItemViewModel(StokKart stok)
    {
        Stok = stok;
        BirimFiyat = 0;
        KdvOrani = 10;
        _birim = string.IsNullOrWhiteSpace(stok?.Birim) ? "Adet" : stok.Birim;
    }

    public static readonly string[] BirimListesi = new[] { "Adet", "Kg", "Mt", "M2" };
    public string[] Birimler => BirimListesi;

    public string Kod => Stok.StokKodu ?? "";
    public string Ad => Stok.StokAdi ?? "";
    public string Birim
    {
        get => _birim;
        set => SetProperty(ref _birim, value);
    }

    public decimal? Miktar
    {
        get => _miktar;
        set { if (SetProperty(ref _miktar, value)) OnAmountChanged(); }
    }

    public decimal? BirimFiyat
    {
        get => _birimFiyat;
        set { if (SetProperty(ref _birimFiyat, value)) OnAmountChanged(); }
    }

    public decimal? IskontoOrani
    {
        get => _iskontoOrani;
        set { if (SetProperty(ref _iskontoOrani, value)) OnAmountChanged(); }
    }

    public decimal IskontoTutari => Math.Round(((Miktar ?? 0m) * (BirimFiyat ?? 0m)) * ((IskontoOrani ?? 0m) / 100m), 2, MidpointRounding.AwayFromZero);

    public decimal? KdvOrani
    {
        get => _kdvOrani;
        set { if (SetProperty(ref _kdvOrani, value)) OnAmountChanged(); }
    }

    public decimal Tutar => Math.Round(((Miktar ?? 0m) * (BirimFiyat ?? 0m)) - IskontoTutari, 2, MidpointRounding.AwayFromZero);
    public decimal KdvTutari => Math.Round(Math.Max(0m, Tutar) * ((KdvOrani ?? 0m) / 100m), 2, MidpointRounding.AwayFromZero);
    public decimal GenelToplam => Math.Round(Tutar + KdvTutari, 2, MidpointRounding.AwayFromZero);
    
    public string? Aciklama { get; set; }

    public event Action? AmountChanged;
    private void OnAmountChanged() 
    {
        OnPropertyChanged(nameof(IskontoTutari));
        OnPropertyChanged(nameof(Tutar));
        OnPropertyChanged(nameof(KdvTutari));
        OnPropertyChanged(nameof(GenelToplam));
        AmountChanged?.Invoke();
    }
}

public abstract partial class FaturaDetayViewModel : ViewModelBase
{
    protected readonly IUnitOfWork _uow;
    protected readonly IPdfService _pdfService;
    protected readonly IYearContext? _yearContext;

    protected int ActiveYear => (_yearContext?.CurrentYear is >= 2000 and <= 2100) ? _yearContext.CurrentYear : DateTime.Now.Year;

    protected DateTime AlignDateToActiveYear(DateTime source)
    {
        int targetYear = ActiveYear;
        if (source.Year == targetYear) return source;
        int day = Math.Min(source.Day, DateTime.DaysInMonth(targetYear, source.Month));
        return new DateTime(targetYear, source.Month, day, source.Hour, source.Minute, source.Second, source.Millisecond, source.Kind);
    }

    [ObservableProperty] private CariKart? _cari;
    [ObservableProperty] private string _faturaTuru = "Satış";
    [ObservableProperty] private string _faturaNo = "";
    [ObservableProperty] private string? _faturaUuid;
    [ObservableProperty] private DateTime? _tarih = DateTime.Now;
    [ObservableProperty] private string _tarihStr = DateTime.Now.ToString("dd.MM.yyyy");
    [ObservableProperty] private DateTime? _vadeTarihi = DateTime.Now;
    [ObservableProperty] private string _vadeTarihiStr = DateTime.Now.ToString("dd.MM.yyyy");
    [ObservableProperty] private string _aciklama = "";
    private bool _isLoadingExisting;
    [ObservableProperty] private decimal _odenen;

    partial void OnCariChanged(CariKart? value)
    {
        if (_isLoadingExisting) return;
        CalculateVadeFromOdemePlani();
    }

    partial void OnTarihChanged(DateTime? value)
    {
        if (value.HasValue)
        {
            var str = value.Value.ToString("dd.MM.yyyy");
            if (TarihStr != str)
            {
                TarihStr = str;
            }
        }
        if (!_isLoadingExisting)
        {
            CalculateVadeFromOdemePlani();
        }
    }

    partial void OnTarihStrChanged(string value)
    {
        if (DateTime.TryParseExact(value, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
        {
            if (Tarih != dt)
            {
                Tarih = dt;
            }
        }
        if (!_isLoadingExisting)
        {
            CalculateVadeFromOdemePlani();
        }
    }

    partial void OnVadeTarihiChanged(DateTime? value)
    {
        if (value.HasValue)
        {
            var str = value.Value.ToString("dd.MM.yyyy");
            if (VadeTarihiStr != str)
            {
                VadeTarihiStr = str;
            }
        }
    }

    partial void OnVadeTarihiStrChanged(string value)
    {
        if (DateTime.TryParseExact(value, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
        {
            if (VadeTarihi != dt)
            {
                VadeTarihi = dt;
            }
        }
    }

    [ObservableProperty] private decimal _araToplam;
    [ObservableProperty] private decimal _kdvToplam;
    [ObservableProperty] private decimal _genelToplam;
    [ObservableProperty] private int _faturaId;
    private long _existingVersion = 1;
    private int _editingMaliYil;
    private int _originalCariId;
    private decimal _originalUnpaidAmount;
    private bool _originalIsSatis = true;

    [ObservableProperty] private string _odemeSekli = "Açık Hesap";
    [ObservableProperty] private int? _selectedKasaId;
    [ObservableProperty] private int? _selectedBankaId;
    [ObservableProperty] private ObservableCollection<BankaKart> _kasalar = new();
    [ObservableProperty] private ObservableCollection<BankaKart> _bankalar = new();

    public bool IsKasaVisible => OdemeSekli == "Nakit";
    public bool IsBankaVisible => OdemeSekli == "Kredi Kartı";

    partial void OnOdemeSekliChanged(string value)
    {
        OnPropertyChanged(nameof(IsKasaVisible));
        OnPropertyChanged(nameof(IsBankaVisible));
    }

    // Fatura Ayarları
    [ObservableProperty] private bool _settKasa = true;
    [ObservableProperty] private bool _settBilgiFisi = false;
    [ObservableProperty] private bool _settStokFiyat = false;
    [ObservableProperty] private bool _settCariIsle = true;
    [ObservableProperty] private bool _settStokIsle = true;
    [ObservableProperty] private bool _settUretim = false;
    public ObservableCollection<FaturaItemViewModel> Items { get; } = new();

    // Dialog flags
    [ObservableProperty] private bool _isStokSecimVisible;
    [ObservableProperty] private bool _isCariSecimVisible;
    [ObservableProperty] private bool _isQuantityDialogVisible;
    [ObservableProperty] private string _quantityDialogProductName = "";
    [ObservableProperty] private decimal? _quantityDialogValue = 1m;
    [ObservableProperty] private bool _isEditingStokItem;
    private FaturaItemViewModel? _editingItemForReplace;
    private FaturaItemViewModel? _editingItemForQuantity;
    private bool _isSaved;

    public bool HasUnsavedChanges => !_isSaved && (Items.Count > 0 || (Cari != null && Cari.Id > 0) || !string.IsNullOrWhiteSpace(Aciklama));

    public string StokSecimDialogTitle => IsEditingStokItem ? "Ürün Değiştir / Düzelt" : "Stok Seçim Listesi";
    public string StokSecimActionText => IsEditingStokItem ? "SEÇ VE DEĞİŞTİR" : "SEÇ VE EKLE";

    partial void OnIsEditingStokItemChanged(bool value)
    {
        OnPropertyChanged(nameof(StokSecimDialogTitle));
        OnPropertyChanged(nameof(StokSecimActionText));
    }

    partial void OnIsStokSecimVisibleChanged(bool value)
    {
        if (!value)
        {
            _editingItemForReplace = null;
            IsEditingStokItem = false;
        }
    }

    [ObservableProperty] private ObservableCollection<StokKart> _stokListesi = new();
    [ObservableProperty] private ObservableCollection<CariKart> _cariListesi = new();
    [ObservableProperty] private string _stokSearchText = "";
    [ObservableProperty] private string _cariSearchText = "";
    [ObservableProperty] private StokKart? _selectedStokForAdd;
    [ObservableProperty] private CariKart? _selectedCariForAdd;
    [ObservableProperty] private FaturaItemViewModel? _selectedItem;

    public FaturaDetayViewModel(IUnitOfWork uow, IPdfService pdfService, IYearContext? yearContext = null)
    {
        _uow = uow;
        _pdfService = pdfService;
        _yearContext = yearContext ?? (uow as ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider)?.YearContext;
        var initialDate = AlignDateToActiveYear(DateTime.Now);
        _tarih = initialDate;
        _tarihStr = initialDate.ToString("dd.MM.yyyy");
        _vadeTarihi = initialDate;
        _vadeTarihiStr = initialDate.ToString("dd.MM.yyyy");
        FaturaNo = DeviceIdentityHelper.GenerateFaturaNo();
    }

    public async Task InitializeAsync(int? faturaId, int? cariId, string tur)
    {
        FaturaTuru = (tur == "Satis" ? "Satış" : (tur == "Alis" ? "Alış" : tur));
        
        // Auto-enable price updates for Purchase Invoices
        if (FaturaTuru == "Alış") 
        {
            SettStokFiyat = true;
        }
        
        if (faturaId.HasValue && faturaId > 0)
        {
            var fatura = await _uow.Faturalar.GetByIdAsync(faturaId.Value);
            if (fatura != null)
            {
                var detaylar = await _uow.Faturalar.GetDetaylarAsync(faturaId.Value);
                LoadFromExisting(fatura, detaylar);
            }
        }
        else if (cariId.HasValue && cariId > 0)
        {
            Cari = await _uow.Cariler.GetByIdAsync(cariId.Value);
        }

        await LoadKasalarAndBankalarAsync();
    }

    public async Task LoadKasalarAndBankalarAsync()
    {
        var allAccounts = await _uow.Bankalar.GetAllAsync();
        Kasalar = new ObservableCollection<BankaKart>(allAccounts.Where(x => x.KartTuru == "Kasa"));
        Bankalar = new ObservableCollection<BankaKart>(allAccounts.Where(x => x.KartTuru != "Kasa"));
        
        if (SelectedKasaId == null && Kasalar.Any()) SelectedKasaId = Kasalar.First().Id;
        if (SelectedBankaId == null && Bankalar.Any()) SelectedBankaId = Bankalar.First().Id;
    }

    public void LoadFromExisting(Fatura fatura, List<FaturaDetay> detaylar, CariKart? existingCari = null)
    {
        _isLoadingExisting = true;
        try
        {
            FaturaId = fatura.Id;
            FaturaUuid = fatura.Uuid;
            _existingVersion = Math.Max(1, fatura.Version);
            _editingMaliYil = fatura.MaliYil;
            _originalCariId = fatura.CariId;
            _originalIsSatis = (fatura.Tur ?? "Satış").Contains("Sat", StringComparison.OrdinalIgnoreCase);
            bool wasInstantPaid = string.Equals(fatura.OdemeSekli, "Nakit", StringComparison.OrdinalIgnoreCase) ||
                                  string.Equals(fatura.OdemeSekli, "Kredi Kartı", StringComparison.OrdinalIgnoreCase);
            _originalUnpaidAmount = wasInstantPaid ? 0m : Math.Max(0m, fatura.GenelToplam - fatura.Odenen);
            FaturaNo = fatura.FaturaNo ?? "";
            Tarih = fatura.Tarih;
            TarihStr = fatura.Tarih.ToString("dd.MM.yyyy");
            VadeTarihi = fatura.VadeTarihi;
            VadeTarihiStr = fatura.VadeTarihi.ToString("dd.MM.yyyy");
            Aciklama = fatura.Aciklama ?? "";
            
            if (existingCari != null && (existingCari.Id == fatura.CariId || (!string.IsNullOrEmpty(fatura.CariUuid) && existingCari.Uuid == fatura.CariUuid)))
            {
                Cari = existingCari;
            }
            else
            {
                Cari = new CariKart 
                { 
                    Id = fatura.CariId, 
                    Uuid = fatura.CariUuid ?? Guid.NewGuid().ToString("D"),
                    Unvan = fatura.CariUnvan ?? "",
                    VergiDairesi = fatura.VergiDairesi ?? "",
                    VergiNo = fatura.VergiNo ?? "",
                    Adres = fatura.Adres ?? ""
                };
                _ = LoadFullCariAsync(fatura.CariId, fatura.CariUuid);
            }

            OdemeSekli = fatura.OdemeSekli ?? "Açık Hesap";
            SelectedKasaId = fatura.KasaId;
            SelectedBankaId = fatura.BankaId;
            Odenen = fatura.Odenen;
            
            Items.Clear();
            foreach(var d in detaylar)
            {
                var item = new FaturaItemViewModel(new StokKart { Id = d.StokId, Uuid = d.StokUuid ?? "", StokKodu = d.StokKodu, StokAdi = d.StokAdi, Birim = d.Birim });
                item.Miktar = (decimal)d.Miktar;
                item.Birim = d.Birim ?? "";
                item.BirimFiyat = d.BirimFiyat;
                item.KdvOrani = d.KDVOrani;
                item.Aciklama = d.Aciklama;
                item.IskontoOrani = d.IskontoOrani;
                item.AmountChanged += CalculateTotals;
                Items.Add(item);
            }
            if (Items.Any())
            {
                CalculateTotals();
            }
            else
            {
                AraToplam = fatura.AraToplam;
                KdvToplam = fatura.ToplamKDV;
                GenelToplam = fatura.GenelToplam;
            }
        }
        finally
        {
            _isLoadingExisting = false;
        }
    }

    public async Task LoadFullCariAsync(int cariId, string? cariUuid = null)
    {
        try
        {
            CariKart? loaded = null;
            if (cariId > 0)
                loaded = await _uow.Cariler.GetByIdAsync(cariId);
            if (loaded == null && !string.IsNullOrEmpty(cariUuid))
                loaded = await _uow.Cariler.GetByUuidAsync(cariUuid);

            if (loaded != null)
            {
                await InvokeOnUIThreadAsync(() =>
                {
                    Cari = loaded;
                });
            }
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"[LoadFullCariAsync] Error: {ex.Message}");
        }
    }

    private System.Threading.CancellationTokenSource? _stokSearchCts;

    partial void OnStokSearchTextChanged(string value)
    {
        _stokSearchCts?.Cancel();
        _stokSearchCts = new System.Threading.CancellationTokenSource();
        var token = _stokSearchCts.Token;

        Task.Delay(50, token).ContinueWith(t =>
        {
            if (!t.IsCanceled)
            {
                _ = SearchStokAsync();
            }
        }, token);
    }

    [RelayCommand]
    public async Task SearchStokAsync()
    {
        var list = await _uow.Stoklar.GetAllAsync();
        if (!string.IsNullOrWhiteSpace(StokSearchText))
        {
            list = list.Where(s => 
                ErmayMuhasebe.Shared.Helpers.TurkishSearchHelper.MatchSearch($"{s.StokAdi} {s.StokKodu} {s.Barkod} {s.Kategori}", StokSearchText)
            ).ToList();
        }
        
        StokListesi = new ObservableCollection<StokKart>(list);
    }

    [RelayCommand]
    public void AddStokToGrid()
    {
        if(SelectedStokForAdd == null) return;

        if (_editingItemForReplace != null)
        {
            int idx = Items.IndexOf(_editingItemForReplace);
            if (idx >= 0)
            {
                var oldItem = _editingItemForReplace;
                var replacement = new FaturaItemViewModel(SelectedStokForAdd)
                {
                    Miktar = oldItem.Miktar ?? 1m,
                    BirimFiyat = SelectedStokForAdd.SatisFiyati > 0 ? SelectedStokForAdd.SatisFiyati : (oldItem.BirimFiyat ?? 0m),
                    KdvOrani = SelectedStokForAdd.KDV > 0 ? SelectedStokForAdd.KDV : oldItem.KdvOrani,
                    IskontoOrani = oldItem.IskontoOrani,
                    Aciklama = oldItem.Aciklama
                };
                oldItem.AmountChanged -= CalculateTotals;
                replacement.AmountChanged += CalculateTotals;
                Items[idx] = replacement;
                SelectedItem = replacement;
                CalculateTotals();
                WarningMessage = null;
                ErrorMessage = null;
            }
            _editingItemForReplace = null;
            IsEditingStokItem = false;
            IsStokSecimVisible = false;
            SelectedStokForAdd = null;
            return;
        }

        var item = new FaturaItemViewModel(SelectedStokForAdd);
        item.AmountChanged += CalculateTotals;
        Items.Add(item);
        SelectedItem = item;
        CalculateTotals();
        IsStokSecimVisible = false;
        SelectedStokForAdd = null;
    }

    [RelayCommand]
    public async Task OpenEditItemAsync()
    {
        var target = SelectedItem ?? Items.LastOrDefault();
        if (target == null)
        {
            WarningMessage = "Düzeltmek için önce faturaya bir ürün ekleyiniz.";
            return;
        }

        WarningMessage = null;
        ErrorMessage = null;
        _editingItemForReplace = target;
        IsEditingStokItem = true;
        IsStokSecimVisible = true;
        await SearchStokAsync();
    }

    [RelayCommand]
    public void OpenQuantityEdit()
    {
        var target = SelectedItem ?? Items.LastOrDefault();
        if (target == null)
        {
            WarningMessage = "Miktar değiştirmek için önce faturaya bir ürün ekleyiniz.";
            return;
        }

        WarningMessage = null;
        ErrorMessage = null;
        _editingItemForQuantity = target;
        QuantityDialogProductName = string.IsNullOrWhiteSpace(target.Ad) ? target.Kod : target.Ad;
        QuantityDialogValue = target.Miktar ?? 1m;
        IsQuantityDialogVisible = true;
    }

    [RelayCommand]
    public void ApplyQuantityChange()
    {
        if (_editingItemForQuantity != null)
        {
            var newQty = QuantityDialogValue ?? 1m;
            if (newQty <= 0m)
            {
                ErrorMessage = "Miktar 0'dan büyük olmalıdır.";
                return;
            }
            _editingItemForQuantity.Miktar = newQty;
            CalculateTotals();
            ErrorMessage = null;
        }
        _editingItemForQuantity = null;
        IsQuantityDialogVisible = false;
    }

    [RelayCommand]
    public void CloseQuantityDialog()
    {
        _editingItemForQuantity = null;
        IsQuantityDialogVisible = false;
    }

    [RelayCommand]
    public void RemoveItem(FaturaItemViewModel item)
    {
        item.AmountChanged -= CalculateTotals;
        Items.Remove(item);
        CalculateTotals();
    }

    [RelayCommand]
    public void RemoveSelectedItem()
    {
        var itemToRemove = SelectedItem ?? Items.LastOrDefault();
        if (itemToRemove != null)
        {
            RemoveItem(itemToRemove);
            SelectedItem = null;
        }
    }

    protected void CalculateTotals()
    {
        AraToplam = Items.Sum(i => i.Tutar);
        KdvToplam = Items.Sum(i => i.KdvTutari);
        GenelToplam = Items.Sum(i => i.GenelToplam);
    }

    public string HeaderTitle => $"{FaturaTuru?.ToUpper()} FATURASI";
    public string HeaderColor => FaturaTuru == "Satış" ? "#3b82f6" : "#f59e0b"; // Blue for Sales, Orange for Purchase (Alış) matching the UI requests

    partial void OnFaturaTuruChanged(string value)
    {
        OnPropertyChanged(nameof(HeaderTitle));
        OnPropertyChanged(nameof(HeaderColor));
    }

    [RelayCommand]
    public async Task SearchCariAsync()
    {
        var all = await _uow.Cariler.GetAllAsync();
        var list = all.Where(c => !c.IsDeleted).ToList();
        
        // Filter by Type
        if (FaturaTuru == "Alış")
        {
            var suppliers = list.Where(c => 
                (c.Grup?.IndexOf("tedar", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Grup?.IndexOf("sat", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Tur?.IndexOf("tedar", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Tur?.IndexOf("sat", StringComparison.OrdinalIgnoreCase) >= 0)
            ).ToList();
            if (suppliers.Any()) list = suppliers;
        }
        else if (FaturaTuru == "Satış")
        {
            var customers = list.Where(c => 
                (c.Grup?.IndexOf("müş", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Grup?.IndexOf("mus", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Grup?.IndexOf("al", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Tur?.IndexOf("müş", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Tur?.IndexOf("mus", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Tur?.IndexOf("al", StringComparison.OrdinalIgnoreCase) >= 0)
            ).ToList();
            if (customers.Any()) list = customers;
        }

        if (!string.IsNullOrEmpty(CariSearchText))
            list = list.Where(c => TurkishSearchHelper.MatchSearch(c.Unvan, CariSearchText) || TurkishSearchHelper.MatchSearch(c.CariKod, CariSearchText)).ToList();

        CariListesi = new ObservableCollection<CariKart>(list);
    }

    [RelayCommand]
    public void SelectCari()
    {
        if (SelectedCariForAdd == null) return;
        Cari = SelectedCariForAdd;
        IsCariSecimVisible = false;
    }

    [ObservableProperty] private bool _isSaving;

    [RelayCommand]
    public async Task SaveFaturaAsync()
    {
        if (IsSaving) return;
        if (Cari == null) { ErrorMessage = "Lütfen bir cari hesap seçiniz."; return; }
        if (!Items.Any()) { ErrorMessage = "Faturada en az bir ürün olmalı!"; return; }

        try
        {
            IsSaving = true;
            IsLoading = true;

            // RISK LIMIT CHECK
            if (Cari.RiskTakibiYapilsin || Cari.FaturadaRiskKontrolu)
            {
                var freshCari = await _uow.Cariler.GetByIdAsync(Cari.Id);
                if (freshCari != null && freshCari.RiskLimiti > 0)
                {
                    decimal currentBalance = freshCari.Borc - freshCari.Alacak;
                    bool isSatis = (FaturaTuru ?? "").Contains("Sat", StringComparison.OrdinalIgnoreCase);
                    bool isInstantPaid = string.Equals(OdemeSekli, "Nakit", StringComparison.OrdinalIgnoreCase) ||
                                         string.Equals(OdemeSekli, "Kredi Kartı", StringComparison.OrdinalIgnoreCase);
                    decimal newUnpaid = isInstantPaid ? 0m : Math.Max(0m, GenelToplam - (OdemeSekli == "Açık Hesap" ? 0m : Odenen));
                    decimal newImpact = isSatis ? newUnpaid : -newUnpaid;
                    decimal oldImpact = (FaturaId > 0 && _originalCariId == Cari.Id)
                        ? (_originalIsSatis ? _originalUnpaidAmount : -_originalUnpaidAmount)
                        : 0m;
                    decimal projected = currentBalance - oldImpact + newImpact;

                    string turOrGrup = freshCari.Tur ?? freshCari.Grup ?? "";
                    bool isSupplier = turOrGrup.Contains("Sat", StringComparison.OrdinalIgnoreCase) || 
                                     turOrGrup.Contains("Tedar", StringComparison.OrdinalIgnoreCase);

                    bool isLimitExceeded = (!isSupplier && projected > freshCari.RiskLimiti) || 
                                          (isSupplier && (-projected) > freshCari.RiskLimiti);

                    if (isLimitExceeded)
                    {
                        if (freshCari.FaturadaRiskKontrolu)
                        {
                            ErrorMessage = $"RİSK LİMİTİ AŞILDI! İşlem engellendi.\nLimit: {freshCari.RiskLimiti:N2}, Tahmin: {(isSupplier ? -projected : projected):N2}";
                            return;
                        }
                        else if (freshCari.RiskTakibiYapilsin)
                        {
                            WarningMessage = $"UYARI: Risk Limiti aşıldı! (Limit: {freshCari.RiskLimiti:N2})";
                            // Don't return, allow save
                        }
                    }
                }
            }

            decimal finalOdenen = (OdemeSekli == "Nakit" || OdemeSekli == "Kredi Kartı")
                ? GenelToplam
                : (OdemeSekli == "Açık Hesap" ? 0m : Odenen);
            int resolvedMaliYil = FaturaId > 0
                ? (_editingMaliYil is >= 2000 and <= 2100 ? _editingMaliYil : ActiveYear)
                : ActiveYear;

            var fatura = new Fatura
            {
                Id = FaturaId,
                Uuid = !string.IsNullOrEmpty(FaturaUuid) ? FaturaUuid : Guid.NewGuid().ToString("D"),
                Version = FaturaId > 0 ? _existingVersion + 1 : 1,
                UpdatedAt = DateTime.UtcNow,
                CariId = Cari.Id,
                CariUuid = Cari.Uuid,
                CariUnvan = Cari.Unvan,
                VergiDairesi = Cari.VergiDairesi,
                VergiNo = Cari.VergiNo,
                Adres = Cari.Adres,
                FaturaNo = FaturaNo,
                Tarih = Tarih ?? GetParsedDate(TarihStr),
                MaliYil = resolvedMaliYil,
                VadeTarihi = VadeTarihi ?? GetParsedDate(VadeTarihiStr),
                Tur = FaturaTuru,
                Aciklama = Aciklama,
                AraToplam = AraToplam,
                ToplamKDV = KdvToplam,
                IskontoToplam = Items.Sum(i => i.IskontoTutari),
                GenelToplam = GenelToplam,
                Odenen = finalOdenen,
                OdemeSekli = OdemeSekli,
                KasaId = OdemeSekli == "Nakit" ? SelectedKasaId : null,
                BankaId = OdemeSekli == "Kredi Kartı" ? SelectedBankaId : null
            };
            
            var detaylar = Items.Select(i => new FaturaDetay
            {
                StokId = i.Stok?.Id ?? 0,
                StokUuid = i.Stok?.Uuid,
                StokKodu = i.Kod,
                StokAdi = i.Ad,
                Miktar = i.Miktar ?? 0m,
                Birim = i.Birim,
                BirimFiyat = i.BirimFiyat ?? 0,
                KDVOrani = (int)(i.KdvOrani ?? 0),
                ToplamTutar = i.Tutar,
                KDVTutari = i.KdvTutari,
                Aciklama = i.Aciklama ?? "",
                IskontoOrani = i.IskontoOrani ?? 0m,
                IskontoTutari = i.IskontoTutari
            }).ToList();

            await _uow.Faturalar.SaveWithTransactionAsync(fatura, detaylar, Cari, SettCariIsle, SettStokIsle, SettStokFiyat);
            NotifyFinancialDataChanged();
            
            if (SettBilgiFisi)
            {
                var pdfBytes = await _pdfService.GenerateFaturaPdfBytesAsync(fatura, detaylar);
                await HandleFileOpenAsync(pdfBytes, $"Fatura_{fatura.FaturaNo}.pdf");
            }

            _isSaved = true;
            SuccessMessage = "Fatura başarıyla kaydedildi.";
            await Task.Delay(500);
            OnRequestClose();
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Kaydetme hatası: {ex.Message}";
        }
        finally
        {
            IsSaving = false;
            IsLoading = false;
        }
    }

    [RelayCommand]
    public void Cancel() => OnRequestClose();

    protected abstract void NotifyFinancialDataChanged();

    protected DateTime GetParsedDate(string str)
    {
        if (DateTime.TryParseExact(str, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
            return dt;
        return AlignDateToActiveYear(DateTime.Now);
    }

    protected abstract Task HandleFileOpenAsync(byte[] content, string fileName);
    
    private void CalculateVadeFromOdemePlani()
    {
        if (Cari == null) return;
        
        DateTime baseDate = Tarih ?? GetParsedDate(TarihStr);
        int daysToAdd = (Cari.VadeGunu > 0) ? Cari.VadeGunu : 0;

        if (daysToAdd == 0 && !string.IsNullOrEmpty(Cari.OdemePlani))
        {
            string plan = Cari.OdemePlani.ToLowerInvariant();
            if (plan.Contains("7 gün") || plan.Contains("haftalık")) daysToAdd = 7;
            else if (plan.Contains("15 gün")) daysToAdd = 15;
            else if (plan.Contains("30 gün") || plan.Contains("aylık")) daysToAdd = 30;
            else if (plan.Contains("45 gün")) daysToAdd = 45;
            else if (plan.Contains("60 gün")) daysToAdd = 60;
            else if (plan.Contains("90 gün")) daysToAdd = 90;
        }
        
        if (daysToAdd == 0)
        {
            daysToAdd = 30;
        }

        var targetDate = baseDate.AddDays(daysToAdd);
        VadeTarihi = targetDate;
        VadeTarihiStr = targetDate.ToString("dd.MM.yyyy");
    }

    protected override Task InvokeOnUIThreadAsync(Action action)
    {
        action();
        return Task.CompletedTask;
    }
}
