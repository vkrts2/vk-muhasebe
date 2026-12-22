using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using ErmayMuhasebe.Services;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters;

public class TransactionTypeToBrushConverter : IValueConverter
{
    private static readonly IBrush InLightBrush = new ImmutableSolidColorBrush(Color.Parse("#047857"));
    private static readonly IBrush OutLightBrush = new ImmutableSolidColorBrush(Color.Parse("#DC2626"));
    private static readonly IBrush InDarkBrush = new ImmutableSolidColorBrush(Color.Parse("#34D399"));
    private static readonly IBrush OutDarkBrush = new ImmutableSolidColorBrush(Color.Parse("#F87171"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        bool isLight = ThemeService.IsCurrentThemeLight();
        bool isIn = string.Equals(value?.ToString(), "In", StringComparison.OrdinalIgnoreCase);

        if (isLight)
            return isIn ? InLightBrush : OutLightBrush;

        return isIn ? InDarkBrush : OutDarkBrush;
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        => throw new NotImplementedException();
}
