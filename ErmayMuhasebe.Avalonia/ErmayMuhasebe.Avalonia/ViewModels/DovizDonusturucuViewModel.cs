using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using System.Collections.ObjectModel;
using System.Threading.Tasks;
using System.Linq;
using System;
using System.Collections.Generic;
using ErmayMuhasebe.Repositories;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public record DovizVarlik(string DovizKodu, decimal Miktar, decimal Kur, decimal TryKarsiligi);

public partial class DovizDonusturucuViewModel : ViewModelBase
{
    private readonly IUnitOfWork _uow;
    private readonly DovizService? _dovizService;

    [ObservableProperty] private ObservableCollection<DovizVarlik> _varliklar = new();
    [ObservableProperty] private decimal _toplamTry;
    [ObservableProperty] private decimal _hedefDovizKuru = 1;
    [ObservableProperty] private string _hedefDovizKodu = "TRY";
    [ObservableProperty] private decimal _donusturulmusTutar;

    public DovizDonusturucuViewModel(IUnitOfWork uow, DovizService? dovizService = null)
    {
        _uow = uow;
        _dovizService = dovizService;
        _ = LoadDataAsync();
    }

    public async Task LoadDataAsync()
    {
        try
        {
            var bankalar = await _uow.Bankalar.GetAllAsync();

            decimal usdKur = _dovizService != null ? await _dovizService.GetLiveRateAsync("USD") : 0m;
            decimal eurKur = _dovizService != null ? await _dovizService.GetLiveRateAsync("EUR") : 0m;

            if (usdKur <= 0m)
            {
                var kurlar = await _uow.DovizKurlari.GetAllAsync();
                usdKur = kurlar.FirstOrDefault(k => string.Equals(k.Kod, "USD", StringComparison.OrdinalIgnoreCase))?.Satis ?? 1m;
                eurKur = kurlar.FirstOrDefault(k => string.Equals(k.Kod, "EUR", StringComparison.OrdinalIgnoreCase))?.Satis ?? 1m;
            }

            var grouped = new Dictionary<string, decimal>(StringComparer.OrdinalIgnoreCase)
            {
                ["TRY"] = 0m,
                ["USD"] = 0m,
                ["EUR"] = 0m
            };

            foreach (var b in bankalar.Where(x => !x.IsDeleted))
            {
                string raw = string.IsNullOrWhiteSpace(b.DovizTuru) ? "TRY" : b.DovizTuru.Trim().ToUpperInvariant();
                string pb = raw == "TL" ? "TRY" : raw;
                if (!grouped.ContainsKey(pb)) grouped[pb] = 0m;
                grouped[pb] += b.Bakiye;
            }

            var list = new List<DovizVarlik>();
            foreach (var kvp in grouped)
            {
                decimal kur = kvp.Key switch
                {
                    "USD" => usdKur > 0 ? usdKur : 1m,
                    "EUR" => eurKur > 0 ? eurKur : 1m,
                    _ => 1m
                };
                decimal tryKarsiligi = Math.Round(kvp.Value * kur, 2, MidpointRounding.AwayFromZero);
                list.Add(new DovizVarlik(kvp.Key, kvp.Value, kur, tryKarsiligi));
            }

            Varliklar = new ObservableCollection<DovizVarlik>(list);
            ToplamTry = list.Sum(x => x.TryKarsiligi);
            HesaplaDonusum();
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"[DovizDonusturucuViewModel] LoadDataAsync Error: {ex.Message}");
        }
    }

    partial void OnHedefDovizKuruChanged(decimal value) => HesaplaDonusum();

    private void HesaplaDonusum()
    {
        if (HedefDovizKuru > 0)
            DonusturulmusTutar = Math.Round(ToplamTry / HedefDovizKuru, 2, MidpointRounding.AwayFromZero);
    }
}
