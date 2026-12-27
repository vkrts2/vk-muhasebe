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
            string reportTitle;
            if (ReferenceEquals(CurrentFinansPage, NakitViewModel) || CurrentFinansPage is KasaDetayViewModel)
                reportTitle = "Nakit İşlem Detay Raporu";
            else if (ReferenceEquals(CurrentFinansPage, CekViewModel))
                reportTitle = "Çek Detay Raporu";
            else if (ReferenceEquals(CurrentFinansPage, KrediKartiViewModel))
                reportTitle = "Kredi Kartı Detay Raporu";
            else if (ReferenceEquals(CurrentFinansPage, EFTViewModel))
                reportTitle = "Havale / EFT Detay Raporu";
            else
                reportTitle = "Aylık Tahsilat ve Ödeme Analizi";

            DateTime? startDate = null;
            DateTime? endDate = null;
            string? periodLabel = null;
            if (DashboardViewModel is FinansDashboardViewModel dash)
            {
                startDate = dash.FilterStartDate;
                endDate = dash.FilterEndDate;
                periodLabel = dash.ActivePeriodFilter;
            }

            var raporVm = _serviceProvider.GetRequiredService<RaporListViewModel>();
            await raporVm.ExportReportWithChartsAsync(reportTitle, startDate, endDate, periodLabel);
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Finans PDF hatası: {ex.Message}";
        }
    }
}
