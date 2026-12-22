using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using System.Collections.Generic;

namespace ErmayMuhasebe.Shared.ViewModels;

public partial class SiparisItemViewModel : ObservableObject
{
    private decimal? _miktar = 1;
    private decimal? _birimFiyat;
    private decimal? _kdvOrani = 10;

    private string _birim = "Adet";

    public string Uuid { get; set; } = Guid.NewGuid().ToString("D");

    public StokKart Stok { get; }

    public SiparisItemViewModel(StokKart stok)
    {
        Stok = stok;
        BirimFiyat = stok.SatisFiyati;
        KdvOrani = 10;
        _birim = string.IsNullOrWhiteSpace(stok?.Birim) ? "Adet" : stok.Birim;
    }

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

    public decimal? KdvOrani
    {
        get => _kdvOrani;
        set { if (SetProperty(ref _kdvOrani, value)) OnAmountChanged(); }
    }

    public decimal Tutar => (Miktar ?? 0) * (BirimFiyat ?? 0);
    public decimal KdvTutari => Tutar * ((KdvOrani ?? 0) / 100m);
    public decimal GenelToplam => Tutar + KdvTutari;

    public string? Aciklama { get; set; }
    public string? MiktarAciklama { get; set; }

    public event Action? AmountChanged;
    private void OnAmountChanged() 
    {
        OnPropertyChanged(nameof(Tutar));
        OnPropertyChanged(nameof(KdvTutari));
        OnPropertyChanged(nameof(GenelToplam));
        AmountChanged?.Invoke();
    }
}

public partial class SiparisDetayViewModel : ViewModelBase
{
    protected readonly IUnitOfWork _uow;
    [ObservableProperty] private CariKart? _cari;
    
    public string Title => $"Sipariş - {Cari?.Unvan ?? "Seçilmedi"}";
    public string HeaderTitle => "SİPARİŞ FORMU";

    [ObservableProperty] private string _siparisNo = "";
    [ObservableProperty] private DateTime _tarih = DateTime.Now;
    [ObservableProperty] private DateTime _teslimatTarihi = DateTime.Now.AddDays(7);
    
    [ObservableProperty] private string _aciklama = "";
    [ObservableProperty] private string _pdfNotlar = "";
    [ObservableProperty] private string _odemeBilgisi = "";

    [ObservableProperty] private decimal _araToplam;
    [ObservableProperty] private decimal _kdvToplam;
    [ObservableProperty] private decimal _genelToplam;

    public int SiparisId { get; set; } = 0;
    public string SiparisUuid { get; set; } = "";

    public ObservableCollection<SiparisItemViewModel> Items { get; } = new();

    // Stok Seçim
    [ObservableProperty] private bool _isStokSecimVisible;
    [ObservableProperty] private ObservableCollection<StokKart> _stokListesi = new();
    [ObservableProperty] private StokKart? _selectedStokForAdd;
    [ObservableProperty] private string _stokSearchText = "";

    // Cari Seçim
    [ObservableProperty] private bool _isCariSecimVisible;
    [ObservableProperty] private ObservableCollection<CariKart> _cariListesi = new();
    [ObservableProperty] private CariKart? _selectedCariForAdd;
    [ObservableProperty] private string _cariSearchText = "";

    [ObservableProperty] private bool _isSaving;
    [ObservableProperty] private SiparisItemViewModel? _selectedItem;

    public SiparisDetayViewModel(IUnitOfWork uow)
    {
        _uow = uow;
        Cari = new CariKart();
        SiparisNo = ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.GenerateSiparisNo();
    }

    public async Task LoadFromExistingAsync(int id)
    {
        var siparis = await _uow.Siparisler.GetByIdAsync(id);
        if (siparis == null) return;
        var detaylar = await _uow.Siparisler.GetDetaylarAsync(id);
        await LoadFromExistingAsync(siparis, detaylar);
    }

    public async Task LoadFromExistingAsync(Siparis siparis, List<SiparisDetay> detaylar, CariKart? existingCari = null)
    {
        IsLoading = true;
        try
        {
            SiparisId = siparis.Id;
            SiparisUuid = siparis.Uuid ?? "";
            SiparisNo = siparis.SiparisNo ?? "";
            Tarih = siparis.Tarih;
            
            if (siparis.TeslimatTarihi.HasValue)
                TeslimatTarihi = siparis.TeslimatTarihi.Value;
            
            Aciklama = siparis.Aciklama ?? "";
            PdfNotlar = siparis.PdfNotlar ?? "";
            OdemeBilgisi = siparis.OdemeBilgisi ?? "";
            
            if (existingCari != null && (existingCari.Id == siparis.CariId || (!string.IsNullOrEmpty(siparis.CariUuid) && existingCari.Uuid == siparis.CariUuid)))
            {
                Cari = existingCari;
            }
            else
            {
                CariKart? loaded = null;
                if (siparis.CariId > 0)
                    loaded = await _uow.Cariler.GetByIdAsync(siparis.CariId);
                if (loaded == null && !string.IsNullOrEmpty(siparis.CariUuid))
                    loaded = await _uow.Cariler.GetByUuidAsync(siparis.CariUuid);

                Cari = loaded ?? new CariKart 
                { 
                    Id = siparis.CariId, 
                    Uuid = siparis.CariUuid ?? Guid.NewGuid().ToString("D"),
                    Unvan = siparis.CariUnvan ?? "" 
                };
            }
            
            Items.Clear();
            foreach(var d in detaylar)
            {
                var stok = await _uow.Stoklar.GetByIdAsync(d.StokId);
                if(stok == null)
                   stok = new StokKart { Id = d.StokId, Uuid = d.StokUuid ?? "", StokKodu = "", StokAdi = d.StokAdi, Birim = d.Birim };

                var item = new SiparisItemViewModel(stok);
                if (!string.IsNullOrEmpty(d.Uuid)) item.Uuid = d.Uuid;
                item.Miktar = (decimal)d.Miktar;
                if (!string.IsNullOrWhiteSpace(d.Birim)) item.Birim = d.Birim;
                item.BirimFiyat = d.BirimFiyat;
                item.Aciklama = d.Aciklama;
                item.MiktarAciklama = d.MiktarAciklama;
                item.AmountChanged += CalculateTotals;
                Items.Add(item);
            }
            CalculateTotals();
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Yükleme Hatası: {ex.Message}";
        }
        finally
        {
            IsLoading = false;
        }
    }

    [RelayCommand]
    public void OpenStokSecim()
    {
        _ = LoadStoklarAsync();
        IsStokSecimVisible = true;
    }

    [RelayCommand]
    public void CloseStokSecim() => IsStokSecimVisible = false;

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
                _ = LoadStoklarAsync();
            }
        }, token);
    }

    private async Task LoadStoklarAsync()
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
    public void SearchStok() => _ = LoadStoklarAsync();

    [RelayCommand]
    public void AddStokToGrid()
    {
        if(SelectedStokForAdd == null) return;
        
        var item = new SiparisItemViewModel(SelectedStokForAdd);
        item.AmountChanged += CalculateTotals;
        Items.Add(item);
        CalculateTotals();
        IsStokSecimVisible = false;
        SelectedStokForAdd = null;
    }

    [RelayCommand]
    public void RemoveItem(SiparisItemViewModel item)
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

    private void CalculateTotals()
    {
        AraToplam = Items.Sum(i => i.Tutar);
        KdvToplam = Items.Sum(i => i.KdvTutari);
        GenelToplam = Items.Sum(i => i.GenelToplam);
    }

    [RelayCommand]
    public void OpenCariSecim()
    {
        _ = LoadCarilerAsync();
        IsCariSecimVisible = true;
    }

    [RelayCommand]
    public void CloseCariSecim() => IsCariSecimVisible = false;

    private async Task LoadCarilerAsync()
    {
        var list = await _uow.Cariler.GetAllAsync();
        if (!string.IsNullOrEmpty(CariSearchText))
            list = list.Where(c => (c.Unvan ?? "").Contains(CariSearchText, StringComparison.OrdinalIgnoreCase)).ToList();

        CariListesi = new ObservableCollection<CariKart>(list);
    }

    [RelayCommand]
    public void SearchCari() => _ = LoadCarilerAsync();

    [RelayCommand]
    public void SelectCari()
    {
        if (SelectedCariForAdd == null) return;
        Cari = SelectedCariForAdd;
        IsCariSecimVisible = false;
        OnPropertyChanged(nameof(Title));
    }

    [RelayCommand]
    public async Task SaveSiparisAsync()
    {
        if (IsSaving) return;
        if (Cari == null || string.IsNullOrWhiteSpace(Cari.Unvan))
        {
            ErrorMessage = "HATA: Cari seçilmeli!";
            return;
        }

        if (!Items.Any()) 
        {
            ErrorMessage = "HATA: En az bir ürün olmalı!";
            return;
        }

        IsSaving = true;
        try
        {
            var siparis = new Siparis
            {
                Id = SiparisId,
                Uuid = !string.IsNullOrEmpty(SiparisUuid) ? SiparisUuid : Guid.NewGuid().ToString("D"),
                CariId = Cari.Id,
                CariUuid = Cari.Uuid,
                CariUnvan = Cari.Unvan,
                SiparisNo = SiparisNo,
                Tarih = Tarih,
                TeslimatTarihi = TeslimatTarihi,
                Durum = "Bekliyor",
                Aciklama = Aciklama,
                PdfNotlar = PdfNotlar,
                OdemeBilgisi = OdemeBilgisi,
                GenelToplam = GenelToplam,
                KayitTarihi = DateTime.Now
            };
            
            var detaylar = Items.Select(i => new SiparisDetay
            {
                Uuid = !string.IsNullOrEmpty(i.Uuid) ? i.Uuid : Guid.NewGuid().ToString("D"),
                StokId = i.Stok.Id,
                StokUuid = i.Stok.Uuid,
                StokAdi = i.Ad,
                Miktar = i.Miktar ?? 0m,
                Birim = i.Birim,
                BirimFiyat = i.BirimFiyat ?? 0,
                Tutar = i.Tutar,
                KdvOrani = (double)(i.KdvOrani ?? 0),
                Aciklama = i.Aciklama ?? "",
                MiktarAciklama = i.MiktarAciklama ?? ""
            }).ToList();
            
            if (Cari.Id == 0)
            {
                await _uow.Cariler.SaveAsync(Cari);
                siparis.CariId = Cari.Id;
            }

            await _uow.Siparisler.SaveWithDetailsAsync(siparis, detaylar);
            SuccessMessage = "Başarıyla kaydedildi.";
            
            await Task.Delay(700);
            OnRequestClose();
        }
        catch (Exception ex)
        {
            ErrorMessage = $"HATA: {ex.Message}";
        }
        finally
        {
            IsSaving = false;
        }
    }
    
    [RelayCommand]
    public void Cancel() => OnRequestClose();
}
