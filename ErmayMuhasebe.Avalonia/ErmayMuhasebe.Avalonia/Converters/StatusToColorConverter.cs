using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters
{
    public class StatusToColorConverter : IValueConverter
    {
        public static readonly StatusToColorConverter Instance = new();
        private static readonly IBrush ApprovedBrush = new ImmutableSolidColorBrush(Color.Parse("#059669"));
        private static readonly IBrush InvoicedBrush = new ImmutableSolidColorBrush(Color.Parse("#0284C7"));
        private static readonly IBrush PendingBrush = new ImmutableSolidColorBrush(Color.Parse("#D97706"));
        private static readonly IBrush CancelledBrush = new ImmutableSolidColorBrush(Color.Parse("#DC2626"));
        private static readonly IBrush DefaultBrush = new ImmutableSolidColorBrush(Color.Parse("#64748B"));

        public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            if (value is string durum)
            {
                return durum switch
                {
                    "Onaylandı" => ApprovedBrush,
                    "Siparişleşti" or "Faturalandı" or "Faturalandırıldı" => InvoicedBrush,
                    "Bekliyor" => PendingBrush,
                    "İptal" => CancelledBrush,
                    _ => DefaultBrush
                };
            }
            return DefaultBrush;
        }

        public object? ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            throw new NotImplementedException();
        }
    }
}
