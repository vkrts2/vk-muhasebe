using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using Microsoft.Extensions.DependencyInjection;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

namespace ErmayMuhasebe.Shared.ViewModels;

public partial class FinansViewModel : ViewModelBase
{
    private readonly IServiceProvider _serviceProvider;

    [ObservableProperty]
    private ErmayMuhasebe.Shared.ViewModels.ViewModelBase? _currentFinansPage;

    public ErmayMuhasebe.Shared.ViewModels.ViewModelBase DashboardViewModel { get; }
    public ErmayMuhasebe.Shared.ViewModels.ViewModelBase NakitViewModel { get; }
    public ErmayMuhasebe.Shared.ViewModels.ViewModelBase CekViewModel { get; }
    public ErmayMuhasebe.Shared.ViewModels.ViewModelBase KrediKartiViewModel { get; }
    public ErmayMuhasebe.Shared.ViewModels.ViewModelBase EFTViewModel { get; }


    public FinansViewModel(IServiceProvider serviceProvider)
    {
        _serviceProvider = serviceProvider;
        
        // Mevcut ViewModel'leri alıyoruz
        DashboardViewModel = _serviceProvider.GetRequiredService<FinansDashboardViewModel>();
        NakitViewModel = _serviceProvider.GetRequiredService<KasaListViewModel>();
        CekViewModel = _serviceProvider.GetRequiredService<CekSenetListViewModel>();
        KrediKartiViewModel = _serviceProvider.GetRequiredService<KrediKartiListViewModel>();
        EFTViewModel = _serviceProvider.GetRequiredService<EFTListViewModel>();


        // Varsayılan sayfa Dashboard olsun
        CurrentFinansPage = DashboardViewModel;

        if (NakitViewModel is KasaListViewModel kasaList)
        {
            kasaList.KasaSelected += async (kasa) => 
            {
                var detayVm = _serviceProvider.GetRequiredService<KasaDetayViewModel>();
                await detayVm.InitializeAsync(kasa);
                detayVm.GoBackRequest += () => CurrentFinansPage = NakitViewModel;
                CurrentFinansPage = detayVm;
            };
        }
    }

    public override void OnNavigatedTo()
    {
        DashboardViewModel?.OnNavigatedTo();
        NakitViewModel?.OnNavigatedTo();
        CekViewModel?.OnNavigatedTo();
        KrediKartiViewModel?.OnNavigatedTo();
        EFTViewModel?.OnNavigatedTo();

    }

    private IUnitOfWork _uow => _serviceProvider.GetRequiredService<IUnitOfWork>();

    [RelayCommand]
    public void SetPage(string pageName)
    {
        var newPage = pageName switch
        {
            "Dashboard" => DashboardViewModel,
            "Nakit" => NakitViewModel,
            "Cek" => CekViewModel,
            "KrediKarti" => KrediKartiViewModel,
            "EFT" => EFTViewModel,
            _ => DashboardViewModel
        };

        bool changed = !ReferenceEquals(CurrentFinansPage, newPage);
        CurrentFinansPage = newPage;
        if (!changed)
        {
            CurrentFinansPage?.OnNavigatedTo();
        }
    }

    partial void OnCurrentFinansPageChanged(ErmayMuhasebe.Shared.ViewModels.ViewModelBase? value)
    {
        value?.OnNavigatedTo();
    }

    public bool HandleBack()
    {
        if (CurrentFinansPage is KasaDetayViewModel)
        {
            CurrentFinansPage = NakitViewModel;
            return true;
        }
        if (CurrentFinansPage != null && CurrentFinansPage != DashboardViewModel)
        {
            CurrentFinansPage = DashboardViewModel;
            return true;
        }
        return false;
    }

    [RelayCommand]
    public async Task ExportFinansPdfAsync()
    {
        try
        {
            var pdfService = _serviceProvider.GetRequiredService<IPdfService>();
            var fileService = _serviceProvider.GetRequiredService<IFileService>();

            string title;
            string subtitle;
            string[] headers;
            List<string[]> rows;

            if (ReferenceEquals(CurrentFinansPage, NakitViewModel) || CurrentFinansPage is KasaDetayViewModel)
            {
                title = "NAKİT İŞLEM DETAY RAPORU";
                var hareketler = (await _uow.Kasalar.GetAllHareketlerAsync()).Where(x => !x.IsDeleted).OrderByDescending(x => x.Tarih).Take(200).ToList();
                subtitle = $"Toplam {hareketler.Count} kasa hareketi";
                headers = new[] { "Tarih", "İşlem Türü", "Cari / Muhatap", "Açıklama", "Tutar" };
                rows = hareketler.Select(h => new[]
                {
                    h.Tarih.ToString("dd.MM.yyyy"),
                    h.IslemTuru ?? "-",
                    h.CariUnvan ?? "Peşin İşlem",
                    h.Aciklama ?? "-",
                    $"{h.Tutar:N2} ₺"
                }).ToList();
            }
            else if (ReferenceEquals(CurrentFinansPage, CekViewModel))
            {
                title = "ÇEK DETAY RAPORU";
                var cekler = (await _uow.Cekler.GetAllAsync()).Where(x => !x.IsDeleted).OrderBy(x => x.VadeTarihi).ToList();
                subtitle = $"Toplam {cekler.Count} çek kaydı";
                headers = new[] { "Vade", "Cari / Borçlu", "Banka", "Durum", "Tutar" };
                rows = cekler.Select(c => new[]
                {
                    c.VadeTarihi.ToString("dd.MM.yyyy"),
                    c.CariUnvan ?? "-",
                    c.Banka ?? "-",
                    c.Durum ?? "-",
                    $"{c.Tutar:N2} ₺"
                }).ToList();
            }
            else if (ReferenceEquals(CurrentFinansPage, KrediKartiViewModel))
            {
                title = "KREDİ KARTI DETAY RAPORU";
                var kk = (await _uow.KrediKartlari.GetAllAsync()).Where(x => !x.IsDeleted).OrderByDescending(x => x.Tarih).Take(200).ToList();
                subtitle = $"Toplam {kk.Count} kredi kartı işlemi";
                headers = new[] { "Tarih", "Müşteri", "Banka", "Durum", "Tutar" };
                rows = kk.Select(k => new[]
                {
                    k.Tarih.ToString("dd.MM.yyyy"),
                    k.MusteriUnvan ?? "-",
                    k.Banka ?? "-",
                    k.Durum ?? "-",
                    $"{k.Tutar:N2} ₺"
                }).ToList();
            }
            else if (ReferenceEquals(CurrentFinansPage, EFTViewModel))
            {
                title = "HAVALE / EFT DETAY RAPORU";
                var eft = (await _uow.EftIslemleri.GetAllAsync()).Where(x => !x.IsDeleted).OrderByDescending(x => x.Tarih).Take(200).ToList();
                subtitle = $"Toplam {eft.Count} havale/EFT işlemi";
                headers = new[] { "Tarih", "Müşteri", "Banka", "Dekont No", "Tutar" };
                rows = eft.Select(e => new[]
                {
                    e.Tarih.ToString("dd.MM.yyyy"),
                    e.MusteriUnvan ?? "-",
                    e.Banka ?? "-",
                    e.DekontNo ?? "-",
                    $"{e.Tutar:N2} ₺"
                }).ToList();
            }
            else
            {
                title = "FİNANSAL ÖZET RAPORU";
                var kasaHareketler = (await _uow.Kasalar.GetAllHareketlerAsync()).Where(x => !x.IsDeleted).ToList();
                var bankalar = (await _uow.Bankalar.GetAllAsync()).Where(x => !x.IsDeleted).ToList();
                decimal netKasa = kasaHareketler.Sum(k =>
                    (k.IslemTuru ?? "").Contains("Tahsilat", StringComparison.OrdinalIgnoreCase) ||
                    (k.IslemTuru ?? "").Contains("Giriş", StringComparison.OrdinalIgnoreCase) ||
                    (k.IslemTuru ?? "").Contains("Giris", StringComparison.OrdinalIgnoreCase)
                        ? k.Tutar
                        : -k.Tutar);
                subtitle = $"Net Kasa Akışı: {netKasa:N2} ₺ | Banka: {bankalar.Sum(b => b.Bakiye):N2} ₺";
                headers = new[] { "Tür", "Hesap / İşlem", "Döviz", "Tutar / Bakiye" };
                rows = new List<string[]>
                {
                    new[] { "Kasa", $"Toplam Kasa Hareketi ({kasaHareketler.Count} kayıt)", "TRY", $"{netKasa:N2} ₺" }
                };
                rows.AddRange(bankalar.Select(b => new[] { "Banka", b.BankaAdi ?? "-", b.DovizTuru ?? "TRY", $"{b.Bakiye:N2} ₺" }));
            }

            var pdfBytes = await pdfService.GenerateGenericTablePdfBytesAsync(title, headers, rows, subtitle);
            await fileService.SaveAndOpenFileAsync($"Finans_{DateTime.Now:yyyyMMdd_HHmm}.pdf", pdfBytes, "application/pdf");
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Finans PDF hatası: {ex.Message}";
        }
    }
}
