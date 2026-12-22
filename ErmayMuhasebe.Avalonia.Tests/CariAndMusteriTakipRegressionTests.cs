using System;
using System.Globalization;
using System.Linq;
using System.Threading.Tasks;
using Avalonia.Headless.XUnit;
using Avalonia.Media;
using ErmayMuhasebe.Avalonia.Converters;
using ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Models;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace ErmayMuhasebe.Avalonia.Tests;

public class CariAndMusteriTakipRegressionTests : HeadlessTestBase
{
    [Theory]
    [InlineData("Alici", "Müşteri")]
    [InlineData("Alıcı", "Müşteri")]
    [InlineData("Musteri", "Müşteri")]
    [InlineData("Müşteri", "Müşteri")]
    [InlineData(" alici ", "Müşteri")]
    [InlineData("Satici", "Tedarikçi")]
    [InlineData("Satıcı", "Tedarikçi")]
    [InlineData("Tedarikci", "Tedarikçi")]
    [InlineData("Tedarikçi", "Tedarikçi")]
    [InlineData(" satici ", "Tedarikçi")]
    [InlineData("", "Müşteri")]
    [InlineData(null, "Müşteri")]
    public void CariGrupToDisplayConverter_NormalizesLegacyAliciSaticiValues(string? raw, string expected)
    {
        var converter = new CariGrupToDisplayConverter();
        var result = converter.Convert(raw, typeof(string), null, CultureInfo.InvariantCulture);
        Assert.Equal(expected, result);
    }

    [Fact]
    public void CariTurToBrushConverter_RecognizesLegacyAndTurkishLabels()
    {
        var converter = new CariTurToBrushConverter();

        var aliciBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
            converter.Convert("Alici", typeof(IBrush), null, CultureInfo.InvariantCulture));
        var musteriBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
            converter.Convert("Müşteri", typeof(IBrush), null, CultureInfo.InvariantCulture));
        Assert.Equal(musteriBrush.Color, aliciBrush.Color);

        var saticiBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
            converter.Convert("Satici", typeof(IBrush), null, CultureInfo.InvariantCulture));
        var tedarikciBrush = Assert.IsAssignableFrom<ISolidColorBrush>(
            converter.Convert("Tedarikçi", typeof(IBrush), null, CultureInfo.InvariantCulture));
        Assert.Equal(tedarikciBrush.Color, saticiBrush.Color);
    }

    [AvaloniaFact]
    public async Task MusteriTakip_SelectAdayAndCreateKlasor_KeepsModalOpen_ForConsecutiveImports()
    {
        await _uow.Cariler.SaveAsync(new CariKart { Unvan = "ABAYLI PERDE", Grup = "Müşteri", CariKod = "CR-001" });
        await _uow.Cariler.SaveAsync(new CariKart { Unvan = "ERMAY TEKNİK TEKSTİL", Grup = "Müşteri", CariKod = "CR-002" });

        var vm = _serviceProvider.GetRequiredService<MusteriTakipViewModel>();
        await vm.OpenCariSelectionAsync();

        Assert.True(vm.IsCariSelectionOpen);
        Assert.True(vm.FilteredAdaylar.Count >= 2);

        var ilkAday = vm.FilteredAdaylar.First(a => a.Unvan == "ABAYLI PERDE");
        await vm.SelectAdayAndCreateKlasorAsync(ilkAday);

        Assert.True(vm.IsCariSelectionOpen, "SEÇ & AKTAR sonrası modal açık kalmalı.");
        Assert.DoesNotContain(vm.FilteredAdaylar, a => a.Unvan == "ABAYLI PERDE");
        Assert.False(string.IsNullOrWhiteSpace(vm.AktarimDurumMesaji));

        var ikinciAday = vm.FilteredAdaylar.First(a => a.Unvan == "ERMAY TEKNİK TEKSTİL");
        await vm.SelectAdayAndCreateKlasorAsync(ikinciAday);

        Assert.True(vm.IsCariSelectionOpen, "İkinci aktarım sonrasında da modal açık kalmalı.");
        Assert.DoesNotContain(vm.FilteredAdaylar, a => a.Unvan == "ERMAY TEKNİK TEKSTİL");

        var klasorler = await _uow.MusteriTakip.GetKlasorlerAsync();
        Assert.Contains(klasorler, k => k.CariUnvan == "ABAYLI PERDE");
        Assert.Contains(klasorler, k => k.CariUnvan == "ERMAY TEKNİK TEKSTİL");
    }
}
