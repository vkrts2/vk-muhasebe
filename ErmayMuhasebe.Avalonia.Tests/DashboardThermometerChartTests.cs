using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.LogicalTree;
using ErmayMuhasebe.Avalonia.Controls;
using ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Avalonia.Views;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace ErmayMuhasebe.Avalonia.Tests;

public class DashboardThermometerChartTests : HeadlessTestBase
{
    [Fact]
    public void GoalCapsuleItem_ComputesVarianceAndCompletionCorrectly()
    {
        var underTarget = new GoalCapsuleItem("Oca", 416_667m, 200_000m);
        Assert.Equal(-216_667m, underTarget.Variance);
        Assert.Equal(48, underTarget.CompletionPercent);
        Assert.False(underTarget.IsTargetMet);

        var beatTarget = new GoalCapsuleItem("Şub", 416_666m, 500_000m);
        Assert.Equal(83_334m, beatTarget.Variance);
        Assert.Equal(120, beatTarget.CompletionPercent);
        Assert.True(beatTarget.IsTargetMet);

        var zeroTargetWithSale = new GoalCapsuleItem("Ara", 0m, 244_332m);
        Assert.Equal(244_332m, zeroTargetWithSale.Variance);
        Assert.Equal(100, zeroTargetWithSale.CompletionPercent);
        Assert.False(zeroTargetWithSale.IsTargetMet);
    }

    [Fact]
    public void ThermometerCapsuleChart_ComputeNiceCeiling_ReturnsCleanRoundedTicks()
    {
        Assert.Equal(100m, ThermometerCapsuleChart.ComputeNiceCeiling(0m));
        Assert.Equal(500_000m, ThermometerCapsuleChart.ComputeNiceCeiling(416_667m));
        Assert.Equal(300_000m, ThermometerCapsuleChart.ComputeNiceCeiling(244_332m));
    }

    [AvaloniaFact]
    public async Task ButcePlanlama_AutoFillAndSave_PersistsAll12Months_EvenIfRealtimeReloadFiresMidSave()
    {
        var yearContext = _serviceProvider.GetRequiredService<IYearContext>();
        int activeYear = yearContext.CurrentYear > 0 ? yearContext.CurrentYear : DateTime.Now.Year;

        // Sadece Ocak ve Şubat önceden dolu olsun (kullanıcı senaryosu)
        await _uow.Hedefler.SaveAylikHedefAsync(new SatisHedefi { Yil = activeYear, Ay = 1, HedefTutari = 416_667m });
        await _uow.Hedefler.SaveAylikHedefAsync(new SatisHedefi { Yil = activeYear, Ay = 2, HedefTutari = 416_667m });

        var vm = _serviceProvider.GetRequiredService<ButcePlanlamaViewModel>();
        await vm.LoadDataAsync();

        vm.IsEditMode = true;
        vm.YillikHedef = 5_000_000m;
        await vm.UpdateYillikHedefCommand.ExecuteAsync(null);

        Assert.Equal(12, vm.AylikPlanlar.Count);
        Assert.Equal(5_000_000m, vm.AylikPlanlar.Sum(x => x.Hedef));
        Assert.All(vm.AylikPlanlar, p => Assert.True(p.Hedef > 400_000m));

        // Kayıt sırasında Realtime WebSocket tetiklemesini simüle et
        var saveTask = vm.SaveAylikPlanlarCommand.ExecuteAsync(null);
        await vm.LoadDataAsync();
        await saveTask;

        var savedMonthly = await _uow.Hedefler.GetAylikHedeflerAsync(activeYear);
        Assert.Equal(12, savedMonthly.Count);
        Assert.Equal(5_000_000m, savedMonthly.Sum(x => x.HedefTutari));
        Assert.All(savedMonthly, m => Assert.True(m.HedefTutari > 400_000m));
        Assert.False(vm.IsEditMode);
    }

    [AvaloniaFact]
    public async Task DashboardViewModel_LoadStatsAndTogglePeriod_PopulatesGoalCapsuleItems()
    {
        var yearContext = _serviceProvider.GetRequiredService<IYearContext>();
        int activeYear = yearContext.CurrentYear > 0 ? yearContext.CurrentYear : DateTime.Now.Year;

        await _uow.Hedefler.SaveAylikHedefAsync(new SatisHedefi { Yil = activeYear, Ay = 1, HedefTutari = 416_667m });
        await _uow.Hedefler.SaveAylikHedefAsync(new SatisHedefi { Yil = activeYear, Ay = 2, HedefTutari = 416_666m });

        var satisFaturasi = new Fatura
        {
            FaturaNo = "FTR-TERM-01",
            Tur = "Satış Faturası",
            Tarih = new DateTime(activeYear, 1, 15),
            MaliYil = activeYear,
            GenelToplam = 244_332m,
            CariId = 1,
            CariUnvan = "ABAYLI PERDE"
        };
        await _uow.Faturalar.SaveAsync(satisFaturasi);

        var vm = _serviceProvider.GetRequiredService<DashboardViewModel>();
        await vm.LoadStatsAsync();

        // Varsayılan görünüm: Aylık (12 ay)
        Assert.False(vm.IsWeeklyGoal);
        Assert.Equal(12, vm.GoalCapsuleItems.Count);
        Assert.Equal(416_667m, vm.GoalCapsuleItems[0].Target);
        Assert.Equal(244_332m, vm.GoalCapsuleItems[0].Actual);
        Assert.Equal(59, vm.GoalCapsuleItems[0].CompletionPercent);

        // Haftalık görünüme geçiş
        vm.ToggleGoalPeriodCommand.Execute("Weekly");
        Assert.True(vm.IsWeeklyGoal);
        Assert.NotEmpty(vm.GoalCapsuleItems);
        Assert.All(vm.GoalCapsuleItems, c => Assert.EndsWith(".H", c.Label));

        // Tekrar Aylık görünüme dönüş
        vm.ToggleGoalPeriodCommand.Execute("Monthly");
        Assert.False(vm.IsWeeklyGoal);
        Assert.Equal(12, vm.GoalCapsuleItems.Count);
    }

    [AvaloniaFact]
    public async Task ThermometerCapsuleChart_And_DashboardView_BindAndMeasureSafely()
    {
        var chart = new ThermometerCapsuleChart
        {
            Width = 680,
            Height = 250,
            Items = new List<GoalCapsuleItem>
            {
                new("Oca", 416_667m, 450_000m),
                new("Şub", 416_666m, 180_000m),
                new("Mar", 0m, 0m),
                new("Ara", 0m, 244_332m)
            }
        };

        Assert.Equal(4, chart.Items.Count);
        chart.Items = Array.Empty<GoalCapsuleItem>();
        Assert.Empty(chart.Items);

        var dashVm = _serviceProvider.GetRequiredService<DashboardViewModel>();
        await dashVm.LoadStatsAsync();

        var dashView = new DashboardView { DataContext = dashVm };
        var embeddedChart = dashView.GetLogicalDescendants().OfType<ThermometerCapsuleChart>().FirstOrDefault();
        Assert.NotNull(embeddedChart);
        Assert.Equal(dashVm.GoalCapsuleItems, embeddedChart.Items);
    }
}
