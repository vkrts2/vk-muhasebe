using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using ErmayMuhasebe.Services;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters
{
    public class BoolToBlueBrushConverter : IValueConverter
    {
        private static readonly IBrush MatchedBrush = new ImmutableSolidColorBrush(Color.Parse("#3b82f6"));
        private static readonly IBrush UnmatchedDarkBrush = new ImmutableSolidColorBrush(Color.Parse("#11FFFFFF"));
        private static readonly IBrush UnmatchedLightBrush = new ImmutableSolidColorBrush(Color.Parse("#120F172A"));

        public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            bool isMatched = false;
            if (parameter != null && value != null)
            {
                isMatched = value.ToString() == parameter.ToString();
            }
            else if (value is bool b)
            {
                isMatched = b;
            }

            return isMatched ? MatchedBrush : (ThemeService.IsCurrentThemeLight() ? UnmatchedLightBrush : UnmatchedDarkBrush);
        }

        public object? ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            throw new NotImplementedException();
        }
    }
}
