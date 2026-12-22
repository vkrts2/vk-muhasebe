using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using System;
using System.Collections.Generic;

namespace ErmayMuhasebe.Shared.ViewModels;

public abstract partial class VadeTakipViewModel : ViewModelBase
{
    protected readonly IUnitOfWork _uow;

    [ObservableProperty] private ObservableCollection<VadeItem> _vadeler = new();
    [ObservableProperty] private decimal _toplamAlacak;
    [ObservableProperty] private decimal _toplamBorc;
    [ObservableProperty] private int _gecikmisAdet;

    public VadeTakipViewModel(IUnitOfWork uow)
    {
        _uow = uow;
        _ = LoadVadelerAsync();
    }

    [RelayCommand]
    public async Task LoadVadelerAsync()
    {
        if (IsLoading) return;

        try
        {
            IsLoading = true;
            ErrorMessage = null;

            var carilerTask = _uow.Cariler.GetAllAsync();
            var hareketlerTask = _uow.Cariler.GetAllHareketlerAsync();
            var faturalarTask = _uow.Faturalar.GetAllAsync();

            await Task.WhenAll(carilerTask, hareketlerTask, faturalarTask);

            var summaries = CariVadeAgingCalculator.Calculate(
                await carilerTask,
                await hareketlerTask,
                await faturalarTask);

            var items = summaries.Select(s => new VadeItem
            {
                Type = "Cari",
                SourceId = s.CariId,
                EvrakNo = !string.IsNullOrWhiteSpace(s.CariKod) ? s.CariKod : $"CARİ-{s.CariId}",
                CariId = s.CariId,
                CariKod = s.CariKod,
                Tur = s.Tur,
                BadgeKind = s.BadgeKind,
                StatusKind = s.StatusKind,
                CariAdi = s.CariAdi,
                VadeTarihi = s.EnEskiAcikVadeTarihi,
                SonOdemeTahsilatTarihi = s.SonOdemeTahsilatTarihi,
                ToplamOlusanTutar = s.ToplamOlusanTutar,
                ToplamKapananTutar = s.ToplamKapananTutar,
                Tutar = s.AcikBakiye,
                VadesiGecmisTutar = s.VadesiGecmisTutar,
                AcikKalemSayisi = s.AcikKalemSayisi,
                GecikmeGunu = s.GecikmeGunu,
                OrtalamaVadeGunu = s.OrtalamaVadeGunu,
                IsIncoming = s.IsIncoming,
                IsReverseBalance = s.IsReverseBalance,
                DurumText = s.DurumText,
                AltBilgiText = s.AltBilgiText,
                KirilimOzetText = s.KirilimOzetText,
                AcikKalemler = s.AcikKalemler
            }).ToList();

            await InvokeOnUIThreadAsync(() =>
            {
                Vadeler = new ObservableCollection<VadeItem>(items);
                ToplamAlacak = items.Where(x => x.BadgeKind == "CustomerReceivable").Sum(x => x.Tutar);
                ToplamBorc = items.Where(x => x.BadgeKind == "SupplierDebt").Sum(x => x.Tutar);
                GecikmisAdet = items.Count(x => x.IsOverdue);
            });
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Vade Takip yükleme hatası: {ex.Message}";
            Console.WriteLine($"VadeTakip Error: {ex}");
        }
        finally
        {
            IsLoading = false;
        }
    }

    public override void OnNavigatedTo()
    {
        _ = LoadVadelerAsync();
    }

    protected override Task InvokeOnUIThreadAsync(Action action)
    {
        action();
        return Task.CompletedTask;
    }
}

public class VadeItem
{
    public string Type { get; set; } = "Cari";
    public int SourceId { get; set; }
    public string EvrakNo { get; set; } = "";
    public int CariId { get; set; }
    public string CariKod { get; set; } = "";
    public string Tur { get; set; } = "";
    public string BadgeKind { get; set; } = "CustomerReceivable";
    public string StatusKind { get; set; } = "Upcoming";
    public string CariAdi { get; set; } = "";
    public DateTime VadeTarihi { get; set; }
    public DateTime? SonOdemeTahsilatTarihi { get; set; }
    public decimal ToplamOlusanTutar { get; set; }
    public decimal ToplamKapananTutar { get; set; }
    public decimal Tutar { get; set; }
    public decimal VadesiGecmisTutar { get; set; }
    public int AcikKalemSayisi { get; set; }
    public int GecikmeGunu { get; set; }
    public int OrtalamaVadeGunu { get; set; }
    public bool IsIncoming { get; set; }
    public bool IsReverseBalance { get; set; }
    public bool IsOverdue => !IsReverseBalance && GecikmeGunu > 0;
    public bool RenkliUyari => IsOverdue;
    public string SonOdemeText => SonOdemeTahsilatTarihi.HasValue ? SonOdemeTahsilatTarihi.Value.ToString("dd.MM.yyyy") : "—";
    public string DurumText { get; set; } = "";
    public string AltBilgiText { get; set; } = "";
    public string KirilimOzetText { get; set; } = "";
    public List<CariVadeOpenSlice> AcikKalemler { get; set; } = new();

    public int KalanGun => (VadeTarihi.Date - DateTime.Today).Days;
    public string KalanGunText => !string.IsNullOrWhiteSpace(DurumText)
        ? DurumText
        : (KalanGun < 0 ? $"{Math.Abs(KalanGun)} GÜN GERİDE" : (KalanGun == 0 ? "VADESİ BUGÜN" : $"{KalanGun} Gün Var"));
}
