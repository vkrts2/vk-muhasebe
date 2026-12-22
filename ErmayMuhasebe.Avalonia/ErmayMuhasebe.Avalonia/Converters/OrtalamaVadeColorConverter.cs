using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using ErmayMuhasebe.Services;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters;

public class OrtalamaVadeColorConverter : IValueConverter
{
    private static readonly IBrush OverdueDark = new ImmutableSolidColorBrush(Color.Parse("#F87171"));
    private static readonly IBrush NearDueDark = new ImmutableSolidColorBrush(Color.Parse("#FBBF24"));
    private static readonly IBrush SafeDueDark = new ImmutableSolidColorBrush(Color.Parse("#34D399"));
    private static readonly IBrush FallbackDark = new ImmutableSolidColorBrush(Color.Parse("#CBD5E1"));

    private static readonly IBrush OverdueLight = new ImmutableSolidColorBrush(Color.Parse("#DC2626"));
    private static readonly IBrush NearDueLight = new ImmutableSolidColorBrush(Color.Parse("#B45309"));
    private static readonly IBrush SafeDueLight = new ImmutableSolidColorBrush(Color.Parse("#047857"));
    private static readonly IBrush FallbackLight = new ImmutableSolidColorBrush(Color.Parse("#475569"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        bool isLight = ThemeService.IsCurrentThemeLight();
        if (value is int days)
        {
            if (days < 0) return isLight ? OverdueLight : OverdueDark;
            if (days <= 7) return isLight ? NearDueLight : NearDueDark;
            return isLight ? SafeDueLight : SafeDueDark;
        }
        return isLight ? FallbackLight : FallbackDark;
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        throw new NotImplementedException();
    }
}
