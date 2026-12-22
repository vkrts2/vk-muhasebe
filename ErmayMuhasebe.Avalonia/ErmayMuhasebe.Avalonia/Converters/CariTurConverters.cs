using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters;

public class CariTurToTextConverter : IValueConverter
{
    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value is string tur)
        {
            var g = tur.Trim();
            if (g.Equals("Alici", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Alıcı", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Musteri", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Müşteri", StringComparison.OrdinalIgnoreCase))
                return "MÜŞTERİ";

            if (g.Equals("Satici", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Satıcı", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Tedarikci", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Tedarikçi", StringComparison.OrdinalIgnoreCase))
                return "TEDARİKÇİ";
        }
        return "CARİ";
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture) => throw new NotImplementedException();
}

public class CariGrupToDisplayConverter : IValueConverter
{
    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value is string tur && !string.IsNullOrWhiteSpace(tur))
        {
            var g = tur.Trim();
            if (g.Equals("Alici", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Alıcı", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Musteri", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Müşteri", StringComparison.OrdinalIgnoreCase))
                return "Müşteri";

            if (g.Equals("Satici", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Satıcı", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Tedarikci", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Tedarikçi", StringComparison.OrdinalIgnoreCase))
                return "Tedarikçi";

            return g;
        }
        return "Müşteri";
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture) => throw new NotImplementedException();
}

public class CariTurToBrushConverter : IValueConverter
{
    private static readonly IBrush AliciBrush = new ImmutableSolidColorBrush(Color.Parse("#60A5FA"));
    private static readonly IBrush SaticiBrush = new ImmutableSolidColorBrush(Color.Parse("#FFA500"));
    private static readonly IBrush DefaultBrush = new ImmutableSolidColorBrush(Color.Parse("#888888"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value is string tur)
        {
            var g = tur.Trim();
            if (g.Equals("Alici", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Alıcı", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Musteri", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Müşteri", StringComparison.OrdinalIgnoreCase))
                return AliciBrush; // Blue

            if (g.Equals("Satici", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Satıcı", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Tedarikci", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Tedarikçi", StringComparison.OrdinalIgnoreCase))
                return SaticiBrush; // Orange
        }
        return DefaultBrush; // Grey
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture) => throw new NotImplementedException();
}
public class IslemTuruToBrushConverter : IValueConverter
{
    private static readonly IBrush BlueBrush = new ImmutableSolidColorBrush(Color.Parse("#2F6FED"));
    private static readonly IBrush OrangeBrush = new ImmutableSolidColorBrush(Color.Parse("#F59E0B"));
    private static readonly IBrush GreenBrush = new ImmutableSolidColorBrush(Color.Parse("#10B981"));
    private static readonly IBrush RedBrush = new ImmutableSolidColorBrush(Color.Parse("#EF4444"));
    private static readonly IBrush PurpleBrush = new ImmutableSolidColorBrush(Color.Parse("#8B5CF6"));
    private static readonly IBrush NavyBrush = new ImmutableSolidColorBrush(Color.Parse("#1E3A8A"));
    private static readonly IBrush IndigoBrush = new ImmutableSolidColorBrush(Color.Parse("#6366f1"));
    private static readonly IBrush NeutralBrush = new ImmutableSolidColorBrush(Color.Parse("#6B7280"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value is string islem)
        {
            var upper = islem.ToUpper(new CultureInfo("tr-TR"));
            if (upper.Contains("SATIŞ") || upper.Contains("SATIS")) return BlueBrush; // Blue
            if (upper.Contains("ALIŞ") || upper.Contains("ALIS")) return OrangeBrush; // Orange
            if (upper.Contains("TAHSİLAT") || upper.Contains("TAHSILAT")) return GreenBrush; // Green
            if (upper.Contains("ÖDEME") || upper.Contains("ODEME")) return RedBrush; // Red
            if (upper.Contains("ÇEK") || upper.Contains("CEK") || upper.Contains("SENET")) return PurpleBrush; // Purple
            if (upper.Contains("KREDİ") || upper.Contains("KREDI")) return NavyBrush; // Navy Blue
            
            if (upper.Contains("ALACAK")) return GreenBrush; 
            if (upper.Contains("BORÇ") || upper.Contains("BORC")) return RedBrush; 
            if (upper.Contains("AÇILIŞ") || upper.Contains("ACILIS")) return IndigoBrush; 
        }
        return NeutralBrush; 
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture) => throw new NotImplementedException();
}
