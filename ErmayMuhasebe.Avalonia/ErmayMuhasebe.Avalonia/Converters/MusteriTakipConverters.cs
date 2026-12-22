using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using ErmayMuhasebe.Services;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters
{
    public class TabMatchConverter : IValueConverter
    {
        public static readonly TabMatchConverter Instance = new();

        public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            if (value is string activeTab && parameter is string targetTab)
            {
                return string.Equals(activeTab, targetTab, StringComparison.OrdinalIgnoreCase);
            }
            return false;
        }

        public object? ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            throw new NotImplementedException();
        }
    }

    public class ActiveTabBrushConverter : IValueConverter
    {
        public static readonly ActiveTabBrushConverter Instance = new();
        private static readonly IBrush ActiveDarkBrush = new ImmutableSolidColorBrush(Color.Parse("#22242A"));
        private static readonly IBrush ActiveLightBrush = new ImmutableSolidColorBrush(Color.Parse("#E2E8F0"));
        private static readonly IBrush InactiveBrush = Brushes.Transparent;

        public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            if (value is string activeTab && parameter is string targetTab)
            {
                bool isMatch = string.Equals(activeTab, targetTab, StringComparison.OrdinalIgnoreCase);
                if (isMatch)
                {
                    return ThemeService.IsCurrentThemeLight() ? ActiveLightBrush : ActiveDarkBrush;
                }
            }
            return InactiveBrush;
        }

        public object? ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            throw new NotImplementedException();
        }
    }

    public class ActiveTabBorderBrushConverter : IValueConverter
    {
        public static readonly ActiveTabBorderBrushConverter Instance = new();
        private static readonly IBrush ActiveBorderBrush = new ImmutableSolidColorBrush(Color.Parse("#4060A5FA"));
        private static readonly IBrush InactiveBorderBrush = Brushes.Transparent;

        public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            if (value is string activeTab && parameter is string targetTab)
            {
                bool isMatch = string.Equals(activeTab, targetTab, StringComparison.OrdinalIgnoreCase);
                if (isMatch)
                {
                    // Aktif sekme: İnce parlak mavi/kenarlık vurgusu
                    return ActiveBorderBrush;
                }
            }
            return InactiveBorderBrush;
        }

        public object? ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            throw new NotImplementedException();
        }
    }
}
