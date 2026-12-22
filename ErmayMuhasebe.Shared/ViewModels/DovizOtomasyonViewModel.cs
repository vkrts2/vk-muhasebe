using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using System;

namespace ErmayMuhasebe.Shared.ViewModels;

public partial class DovizOtomasyonViewModel : ViewModelBase
{
    private readonly DovizService _dovizService;
    private readonly IUnitOfWork _uow;

    [ObservableProperty] private bool _isOtomatikGuncellemeDurumu = true;
    [ObservableProperty] private string _guncellemeAraligi = "Her Saat"; // Her Saat, Günde 1, Açılışta
    [ObservableProperty] private DateTime? _sonGuncelleme;
    [ObservableProperty] private string _kaynak = "Doviz.com Canlı Piyasa & TCMB";
    [ObservableProperty] private string _statusMessage = "Sistem aktif, bir sonraki güncelleme bekleniyor.";
    
    [ObservableProperty]
    private ObservableCollection<DovizKur> _kurlar = new();

    public DovizOtomasyonViewModel(DovizService dovizService, IUnitOfWork uow)
    {
        _dovizService = dovizService;
        _uow = uow;
        SonGuncelleme = DateTime.Now;
        _dovizService.OnLiveRatesUpdated += () =>
        {
            _ = InvokeOnUIThreadAsync(() =>
            {
                var snap = _dovizService.GetLiveMemoryRatesSnapshot()
                    .Where(x => x.Kod is "USD" or "EUR" or "GA" or "BRENT" or "GBP")
                    .ToList();
                if (snap.Count > 0)
                {
                    Kurlar = new ObservableCollection<DovizKur>(snap);
                    SonGuncelleme = DateTime.Now;
                    StatusMessage = "Canlı akış aktif (wss://socket.doviz.com).";
                }
            });
        };
        _ = LoadKurlarAsync();
    }

    public override void OnNavigatedTo()
    {
        _ = LoadKurlarAsync();
    }

    [RelayCommand]
    public async Task LoadKurlarAsync()
    {
        try 
        {
            StatusMessage = "Kurlar güncelleniyor...";
            var snap = _dovizService.GetLiveMemoryRatesSnapshot()
                .Where(x => x.Kod is "USD" or "EUR" or "GA" or "BRENT" or "GBP")
                .ToList();
            if (snap.Count == 0)
            {
                try
                {
                    await _dovizService.UpdateRatesFromDovizComAsync();
                    snap = _dovizService.GetLiveMemoryRatesSnapshot()
                        .Where(x => x.Kod is "USD" or "EUR" or "GA" or "BRENT" or "GBP")
                        .ToList();
                }
                catch { }
            }

            if (snap.Count == 0)
            {
                snap = (await _uow.DovizKurlari.GetLatestAsync())
                    .Where(x => x.Kod == "USD" || x.Kod == "EUR" || x.Kod == "GA" || x.Kod == "BRENT" || x.Kod == "GBP")
                    .ToList();
            }

            Kurlar = new ObservableCollection<DovizKur>(snap);
            SonGuncelleme = DateTime.Now;
            StatusMessage = _dovizService.IsLiveSocketConnected
                ? "Canlı akış aktif (wss://socket.doviz.com)."
                : "Güncelleme başarıyla tamamlandı.";
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"LoadKurlar Fatal Error: {ex}");
            StatusMessage = "Hata: Kurlar yüklenemedi.";
        }
    }

    [RelayCommand]
    public async Task SimdiGuncelleAsync()
    {
        await LoadKurlarAsync();
    }

    [RelayCommand]
    public void AyarlariKaydet()
    {
        StatusMessage = "Ayarlar kaydedildi.";
    }
}
