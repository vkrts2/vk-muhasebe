using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Repositories;
using ErmayMuhasebe.Services;
using System;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;

namespace ErmayMuhasebe.Shared.ViewModels;

public partial class YearSelectionViewModel : ViewModelBase
{
    private readonly IYearContext _yearContext;
    private readonly IUnitOfWork _uow;
    private readonly ILocalSettingsService _settings;

    [ObservableProperty] private ObservableCollection<int> _years = new();
    [ObservableProperty] private int? _selectedYear;
    [ObservableProperty] private bool _isBusy;
    [ObservableProperty] private string _statusMessage = "";

    public YearSelectionViewModel(IYearContext yearContext, IUnitOfWork uow, ILocalSettingsService settings)
    {
        _yearContext = yearContext;
        _uow = uow;
        _settings = settings;
        _ = LoadYearsAsync();
    }

    private async Task LoadYearsAsync()
    {
        var list = new ObservableCollection<int>();
        try
        {
            var available = await _uow.GetAvailableYearsAsync();
            foreach (var y in available.OrderByDescending(y => y))
            {
                list.Add(y);
            }
        }
        catch { }

        if (list.Count == 0)
        {
            int fallbackYear = DateTime.Today.Year;
            list.Add(fallbackYear);
        }

        Years = list;
        int preferred = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : _settings.GetActiveFiscalYear();
        SelectedYear = list.Contains(preferred) ? preferred : list[0];
    }

    [RelayCommand]
    public Task SelectYearAsync()
    {
        if (SelectedYear == null) return Task.CompletedTask;

        IsBusy = true;
        StatusMessage = $"{SelectedYear} yılı seçiliyor...";

        try
        {
            _yearContext.CurrentYear = SelectedYear.Value;
            _settings.SaveActiveFiscalYear(SelectedYear.Value);
            StatusMessage = "Yıl seçimi başarılı.";
        }
        catch (Exception ex)
        {
            StatusMessage = "Hata: " + ex.Message;
        }
        finally
        {
            IsBusy = false;
        }

        return Task.CompletedTask;
    }
}
