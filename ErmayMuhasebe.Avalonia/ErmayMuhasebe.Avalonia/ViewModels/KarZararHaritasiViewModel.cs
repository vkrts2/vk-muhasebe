using CommunityToolkit.Mvvm.ComponentModel;
using System.Collections.ObjectModel;
using System.Threading.Tasks;
using System.Collections.Generic;
using System.Linq;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories;
using System;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class KarZararHaritasiViewModel : ViewModelBase
{
    private readonly IUnitOfWork _uow;

    [ObservableProperty] private ObservableCollection<CityProfitStat> _stats = new();
    [ObservableProperty] private bool _isLoading;
    [ObservableProperty] private CityProfitStat? _selectedCity;
    [ObservableProperty] private decimal _totalSales;
    [ObservableProperty] private decimal _totalCost;
    [ObservableProperty] private decimal _totalProfit;
    [ObservableProperty] private decimal _maxProfit = 1;

    public KarZararHaritasiViewModel(IUnitOfWork uow)
    {
        _uow = uow;
        _ = LoadStatsAsync();
    }

    public async Task LoadStatsAsync()
    {
        IsLoading = true;
        try
        {
            var data = await _uow.GetCityProfitStatsAsync() ?? new List<CityProfitStat>();

            Stats = new ObservableCollection<CityProfitStat>(data.OrderByDescending(x => x.Profit));

            TotalSales = data.Sum(x => x.SatisToplam);
            TotalCost = data.Sum(x => x.AlisToplam);
            TotalProfit = data.Sum(x => x.Profit);

            if (data.Any()) MaxProfit = data.Max(x => x.Profit);
            if (MaxProfit <= 0) MaxProfit = 1;
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"Heatmap Hatası: {ex.Message}");
        }
        finally
        {
            IsLoading = false;
        }
    }

    public int GetIntensity(decimal profit)
    {
        if (profit <= 0) return 0;
        return (int)((profit / MaxProfit) * 100);
    }
}
