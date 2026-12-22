using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using ErmayMuhasebe.Services;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters;

public class VadeIncomingToColorConverter : IValueConverter
{
    private static readonly IBrush IncomingBgBrush = new ImmutableSolidColorBrush(Color.Parse("#1F00FFA3"));
    private static readonly IBrush OutgoingBgBrush = new ImmutableSolidColorBrush(Color.Parse("#1FFF4D4D"));
    private static readonly IBrush IncomingFgDark = new ImmutableSolidColorBrush(Color.Parse("#00FFA3"));
    private static readonly IBrush OutgoingFgDark = new ImmutableSolidColorBrush(Color.Parse("#FF6B6B"));
    private static readonly IBrush IncomingFgLight = new ImmutableSolidColorBrush(Color.Parse("#047857"));
    private static readonly IBrush OutgoingFgLight = new ImmutableSolidColorBrush(Color.Parse("#DC2626"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        bool isIncoming = value is bool b && b;
        string mode = parameter?.ToString() ?? "fg";

        if (mode == "bg")
        {
            return isIncoming ? IncomingBgBrush : OutgoingBgBrush;
        }

        if (ThemeService.IsCurrentThemeLight())
            return isIncoming ? IncomingFgLight : OutgoingFgLight;

        return isIncoming ? IncomingFgDark : OutgoingFgDark;
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture) => throw new NotImplementedException();
}
