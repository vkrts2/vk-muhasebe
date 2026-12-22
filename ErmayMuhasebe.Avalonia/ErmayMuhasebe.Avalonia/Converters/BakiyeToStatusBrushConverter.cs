using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters;

public class BakiyeToStatusBrushConverter : IValueConverter
{
    private static readonly IBrush NegativeBrush = new ImmutableSolidColorBrush(Color.Parse("#e74c3c"));
    private static readonly IBrush PositiveBrush = new ImmutableSolidColorBrush(Color.Parse("#2ecc71"));
    private static readonly IBrush NeutralBrush = new ImmutableSolidColorBrush(Color.Parse("#34495e"));

    public object Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        if (value is decimal bakiye)
        {
            // Negative (Alacaklı/Payable) -> Red
            if (bakiye < 0) return NegativeBrush;
            // Positive (Borçlu/Receivable) -> Green/Blue (Matching design)
            if (bakiye > 0) return PositiveBrush;
        }
        return NeutralBrush; // Neutral
    }

    public object ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
    {
        throw new NotImplementedException();
    }
}
