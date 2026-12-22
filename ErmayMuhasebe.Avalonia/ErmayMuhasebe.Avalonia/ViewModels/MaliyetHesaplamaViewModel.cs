using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class MaliyetHesaplamaViewModel : ErmayMuhasebe.Shared.ViewModels.ViewModelBase
{
    private static decimal ParseDecimal(string? value)
    {
        if (string.IsNullOrWhiteSpace(value)) return 0m;
        var clean = value.Trim();

        int lastDot = clean.LastIndexOf('.');
        int lastComma = clean.LastIndexOf(',');

        if (lastDot >= 0 && lastComma >= 0)
        {
            if (lastComma > lastDot)
            {
                // Türkçe format: 1.250,50
                clean = clean.Replace(".", string.Empty).Replace(",", ".");
            }
            else
            {
                // İngilizce format: 1,250.50
                clean = clean.Replace(",", string.Empty);
            }
        }
        else if (lastComma >= 0)
        {
            clean = clean.Replace(",", ".");
        }

        if (decimal.TryParse(clean, NumberStyles.Any, CultureInfo.InvariantCulture, out decimal result))
            return result;
        return 0m;
    }

    // Section 1: Toplam KG Hesaplama
    [ObservableProperty] private string _gr = "0";
    [ObservableProperty] private string _en = "160";
    [ObservableProperty] private string _sarim = "0";
    [ObservableProperty] private string _toplamKgSonuc = "0,00 KG";

    [RelayCommand]
    private void HesaplaKg()
    {
        decimal g = ParseDecimal(Gr);
        decimal e = ParseDecimal(En);
        decimal s = ParseDecimal(Sarim);

        decimal sonuc = Math.Round((g * e * s) / 100000m, 4, MidpointRounding.AwayFromZero);
        ToplamKgSonuc = $"{sonuc:N2} KG";

        // Transfer to Section 2
        ToplamKg = sonuc.ToString("F2", CultureInfo.CurrentCulture);
    }

    partial void OnSarimChanged(string value)
    {
        // Transfer Sarim to Metrekare Section (Top Boy)
        TopBoy = value;
    }

    // Section 2: Top Fiyatı Hesaplama
    [ObservableProperty] private string _toplamKg = "0";
    [ObservableProperty] private string _kgFiyati = "0";
    [ObservableProperty] private string _topFiyatiSonuc = "0,00 $";

    [RelayCommand]
    private void HesaplaTopFiyati()
    {
        decimal kg = ParseDecimal(ToplamKg);
        decimal f = ParseDecimal(KgFiyati);

        decimal sonuc = Math.Round(kg * f, 4, MidpointRounding.AwayFromZero);
        TopFiyatiSonuc = $"{sonuc:N2} $";

        // Transfer to Section 4
        TopFiyatiInput = sonuc.ToString("F2", CultureInfo.CurrentCulture);
    }

    // Section 3: Metrekare Hesaplama
    [ObservableProperty] private string _topBoy = "0";
    [ObservableProperty] private string _metrekareSonuc = "0,00 m²";

    [RelayCommand]
    private void HesaplaMetrekare()
    {
        decimal boy = ParseDecimal(TopBoy);
        // En is fixed at 160cm = 1.6m as per UI title
        decimal sonuc = Math.Round(boy * 1.6m, 4, MidpointRounding.AwayFromZero);
        MetrekareSonuc = $"{sonuc:N2} m²";

        // Transfer to Section 4
        ToplamMetrekare = sonuc.ToString("F2", CultureInfo.CurrentCulture);
    }

    // Section 4: Birim Metrekare Maliyeti Hesaplama
    [ObservableProperty] private string _toplamMetrekare = "0";
    [ObservableProperty] private string _topFiyatiInput = "0";
    [ObservableProperty] private string _birimMaliyetSonuc = "0,00 $";

    [RelayCommand]
    private void HesaplaBirimMaliyet()
    {
        decimal m2 = ParseDecimal(ToplamMetrekare);
        decimal f = ParseDecimal(TopFiyatiInput);

        if (m2 == 0m)
        {
            BirimMaliyetSonuc = "0,00 $";
            return;
        }

        decimal sonuc = Math.Round(f / m2, 4, MidpointRounding.AwayFromZero);
        BirimMaliyetSonuc = $"{sonuc:N2} $";
    }
}
