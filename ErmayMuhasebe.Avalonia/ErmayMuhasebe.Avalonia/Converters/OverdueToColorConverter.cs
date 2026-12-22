using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters;

public class OverdueToColorConverter : IValueConverter
{
    private static readonly IBrush OverdueBrush = new ImmutableSolidColorBrush(Color.Parse("#FF4D4D"));
    private static readonly IBrush NormalBrush = new ImmutableSolidColorBrush(Color.Parse("#94A3B8"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        bool isOverdue = value is bool b && b;
        return isOverdue ? OverdueBrush : NormalBrush;
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture) => throw new NotImplementedException();
}
