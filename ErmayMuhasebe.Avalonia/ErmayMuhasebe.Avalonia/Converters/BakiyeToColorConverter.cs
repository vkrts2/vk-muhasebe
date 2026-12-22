using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using ErmayMuhasebe.Services;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters;

public class BakiyeToColorConverter : IValueConverter
{
    private static readonly IBrush PositiveLightFg = new ImmutableSolidColorBrush(Color.Parse("#047857"));
    private static readonly IBrush NegativeLightFg = new ImmutableSolidColorBrush(Color.Parse("#DC2626"));
    private static readonly IBrush NeutralLightFg = new ImmutableSolidColorBrush(Color.Parse("#334155"));
    private static readonly IBrush PositiveLightBg = new ImmutableSolidColorBrush(Color.Parse("#18047857"));
    private static readonly IBrush NegativeLightBg = new ImmutableSolidColorBrush(Color.Parse("#18DC2626"));
    private static readonly IBrush NeutralLightBg = new ImmutableSolidColorBrush(Color.Parse("#140F172A"));

    private static readonly IBrush PositiveDarkFg = new ImmutableSolidColorBrush(Color.Parse("#4ADE80"));
    private static readonly IBrush NegativeDarkFg = new ImmutableSolidColorBrush(Color.Parse("#F87171"));
    private static readonly IBrush NeutralDarkFg = Brushes.White;
    private static readonly IBrush PositiveDarkBg = new ImmutableSolidColorBrush(Color.Parse("#2632CD32"));
    private static readonly IBrush NegativeDarkBg = new ImmutableSolidColorBrush(Color.Parse("#26FF6347"));
    private static readonly IBrush NeutralDarkBg = new ImmutableSolidColorBrush(Color.Parse("#26FFFFFF"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        bool isPositive = false;
        bool isNegative = false;

        if (value is decimal d) { isPositive = d > 0; isNegative = d < 0; }
        else if (value is bool b) { isPositive = b; isNegative = !b; }

        bool isLight = ThemeService.IsCurrentThemeLight();

        if (parameter?.ToString() == "bg")
        {
            if (isLight)
                return isPositive ? PositiveLightBg : (isNegative ? NegativeLightBg : NeutralLightBg);

            return isPositive ? PositiveDarkBg : (isNegative ? NegativeDarkBg : NeutralDarkBg);
        }

        if (isLight)
            return isPositive ? PositiveLightFg : (isNegative ? NegativeLightFg : NeutralLightFg);

        return isPositive ? PositiveDarkFg : (isNegative ? NegativeDarkFg : NeutralDarkFg);
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        throw new NotImplementedException();
    }
}
