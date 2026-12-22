using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using ErmayMuhasebe.Services;
using System;
using System.Collections.Concurrent;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters;

public class BoolToColorConverter : IValueConverter
{
    public static readonly BoolToColorConverter Instance = new();
    private static readonly ConcurrentDictionary<string, IBrush> BrushCache = new(StringComparer.OrdinalIgnoreCase);

    private static readonly IBrush ActiveBgDark = new ImmutableSolidColorBrush(Color.Parse("#30FFFFFF"));
    private static readonly IBrush InactiveFgDark = new ImmutableSolidColorBrush(Color.Parse("#80FFFFFF"));

    private static readonly IBrush ActiveBgLight = new ImmutableSolidColorBrush(Color.Parse("#1A0F172A"));
    private static readonly IBrush ActiveFgLight = new ImmutableSolidColorBrush(Color.Parse("#0F172A"));
    private static readonly IBrush InactiveFgLight = new ImmutableSolidColorBrush(Color.Parse("#64748B"));

    private static IBrush GetCachedBrush(string hex) =>
        BrushCache.GetOrAdd(hex, static h => new ImmutableSolidColorBrush(Color.Parse(h)));

    public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        bool isActive = value is bool b && b;
        string param = parameter as string ?? "Foreground";

        if (param.Contains(":"))
        {
            var parts = param.Split(':');
            var trueColor = parts[0];
            var falseColor = parts[1];
            return isActive ? GetCachedBrush(trueColor) : GetCachedBrush(falseColor);
        }

        bool isLight = ThemeService.IsCurrentThemeLight();

        if (param == "Background")
        {
            return isActive ? (isLight ? ActiveBgLight : ActiveBgDark) : Brushes.Transparent;
        }
        else // Foreground
        {
            if (isLight)
                return isActive ? ActiveFgLight : InactiveFgLight;

            return isActive ? Brushes.White : InactiveFgDark;
        }
    }

    public object? ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        throw new NotImplementedException();
    }
}
