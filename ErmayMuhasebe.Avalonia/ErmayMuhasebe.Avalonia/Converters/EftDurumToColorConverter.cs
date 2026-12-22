using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using System;
using System.Globalization;
using ErmayMuhasebe.Models;

namespace ErmayMuhasebe.Avalonia.Converters
{
    public class EftDurumToColorConverter : IValueConverter
    {
        public static readonly EftDurumToColorConverter Instance = new();

        private static readonly IBrush RedirectedBrush = new ImmutableSolidColorBrush(Color.Parse("#F59E0B"));
        private static readonly IBrush CancelledBrush = new ImmutableSolidColorBrush(Color.Parse("#6B7280"));
        private static readonly IBrush OutgoingBrush = new ImmutableSolidColorBrush(Color.Parse("#2F6FED"));
        private static readonly IBrush IncomingBrush = new ImmutableSolidColorBrush(Color.Parse("#10B981"));
        private static readonly IBrush DefaultBrush = new ImmutableSolidColorBrush(Color.Parse("#4B5563"));

        public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            if (value is EftIslem islem)
            {
                if (islem.YonlendirilenCariId.HasValue || !string.IsNullOrEmpty(islem.YonlendirilenCariUnvan))
                {
                    return RedirectedBrush; // Orange
                }

                if (islem.Durum == "İptal" || islem.Durum == "Iptal")
                {
                    return CancelledBrush; // Gray
                }

                string tur = islem.IslemTuru ?? "Tahsilat";
                if (tur == "Ödeme" || tur == "Borç Dekontu")
                {
                    return OutgoingBrush; // Blue (or Red, let's use Blue to fit the theme)
                }

                return IncomingBrush; // Green for Tahsilat / Receipt
            }

            return DefaultBrush;
        }

        public object? ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            throw new NotImplementedException();
        }
    }
}
