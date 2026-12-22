using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters;

public class FaturaTurToColorConverter : IValueConverter
{
    private static readonly IBrush SatisBrush = new ImmutableSolidColorBrush(Color.Parse("#3b82f6"));
    private static readonly IBrush AlisBrush = new ImmutableSolidColorBrush(Color.Parse("#f97316"));
    private static readonly IBrush DefaultBrush = new ImmutableSolidColorBrush(Color.Parse("#6b7280"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value is string tur)
        {
            if (tur.Equals("Satış", StringComparison.OrdinalIgnoreCase) || tur.Equals("Satis", StringComparison.OrdinalIgnoreCase) || tur.Equals("In", StringComparison.OrdinalIgnoreCase)) 
                return SatisBrush; // Blue
            
            if (tur.Equals("Alış", StringComparison.OrdinalIgnoreCase) || tur.Equals("Alis", StringComparison.OrdinalIgnoreCase) || tur.Equals("Out", StringComparison.OrdinalIgnoreCase)) 
                return AlisBrush; // Orange
        }
        return DefaultBrush; // Grey
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        throw new NotImplementedException();
    }
}
