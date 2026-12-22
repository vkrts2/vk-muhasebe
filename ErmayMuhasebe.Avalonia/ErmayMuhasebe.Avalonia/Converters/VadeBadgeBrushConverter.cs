using System;
using System.Globalization;
using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Avalonia.Converters;

public class VadeBadgeBrushConverter : IValueConverter
{
    private static readonly IBrush GreenFg = new ImmutableSolidColorBrush(Color.FromRgb(0x34, 0xD3, 0x99));
    private static readonly IBrush GreenLightFg = new ImmutableSolidColorBrush(Color.Parse("#047857"));
    private static readonly IBrush GreenBg = new ImmutableSolidColorBrush(Color.FromArgb(0x28, 0x10, 0xB9, 0x81));

    private static readonly IBrush RedFg = new ImmutableSolidColorBrush(Color.FromRgb(0xFB, 0x71, 0x85));
    private static readonly IBrush RedLightFg = new ImmutableSolidColorBrush(Color.Parse("#DC2626"));
    private static readonly IBrush RedBg = new ImmutableSolidColorBrush(Color.FromArgb(0x28, 0xFB, 0x71, 0x85));

    private static readonly IBrush PurpleFg = new ImmutableSolidColorBrush(Color.FromRgb(0xC0, 0x84, 0xFC));
    private static readonly IBrush PurpleLightFg = new ImmutableSolidColorBrush(Color.Parse("#7E22CE"));
    private static readonly IBrush PurpleBg = new ImmutableSolidColorBrush(Color.FromArgb(0x28, 0xA8, 0x55, 0xF7));

    private static readonly IBrush BlueFg = new ImmutableSolidColorBrush(Color.FromRgb(0x60, 0xA5, 0xFA));
    private static readonly IBrush BlueLightFg = new ImmutableSolidColorBrush(Color.Parse("#1D4ED8"));
    private static readonly IBrush BlueBg = new ImmutableSolidColorBrush(Color.FromArgb(0x28, 0x3B, 0x82, 0xF6));

    private static readonly IBrush AmberFg = new ImmutableSolidColorBrush(Color.FromRgb(0xFB, 0xBF, 0x24));
    private static readonly IBrush AmberLightFg = new ImmutableSolidColorBrush(Color.Parse("#B45309"));
    private static readonly IBrush AmberBg = new ImmutableSolidColorBrush(Color.FromArgb(0x28, 0xF5, 0x9E, 0x0B));

    private static readonly IBrush NeutralFg = new ImmutableSolidColorBrush(Colors.White);
    private static readonly IBrush NeutralLightFg = new ImmutableSolidColorBrush(Color.Parse("#334155"));
    private static readonly IBrush NeutralBg = new ImmutableSolidColorBrush(Color.FromArgb(0x20, 0xFF, 0xFF, 0xFF));
    private static readonly IBrush NeutralLightBg = new ImmutableSolidColorBrush(Color.Parse("#140F172A"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        bool isBg = string.Equals(parameter?.ToString(), "bg", StringComparison.OrdinalIgnoreCase);
        bool isLight = ThemeService.IsCurrentThemeLight();
        string key = value?.ToString() ?? string.Empty;

        return key switch
        {
            "CustomerReceivable" or "Upcoming" => isBg ? GreenBg : (isLight ? GreenLightFg : GreenFg),
            "SupplierDebt" or "Overdue" => isBg ? RedBg : (isLight ? RedLightFg : RedFg),
            "CustomerAdvance" or "Reverse" => isBg ? PurpleBg : (isLight ? PurpleLightFg : PurpleFg),
            "SupplierPrepayment" => isBg ? BlueBg : (isLight ? BlueLightFg : BlueFg),
            "Today" => isBg ? AmberBg : (isLight ? AmberLightFg : AmberFg),
            _ => isBg ? (isLight ? NeutralLightBg : NeutralBg) : (isLight ? NeutralLightFg : NeutralFg)
        };
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        => throw new NotImplementedException();
}
