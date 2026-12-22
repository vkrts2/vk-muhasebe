using Avalonia.Data.Converters;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using ErmayMuhasebe.Models;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters
{
    public class CekDurumToColorConverter : IValueConverter
    {
        public static readonly CekDurumToColorConverter Instance = new();

        private static readonly IBrush TahsilBrush = new ImmutableSolidColorBrush(Color.Parse("#10B981"));
        private static readonly IBrush KarsiliksizBrush = new ImmutableSolidColorBrush(Color.Parse("#EF4444"));
        private static readonly IBrush PortfoyBrush = new ImmutableSolidColorBrush(Color.Parse("#2F6FED"));
        private static readonly IBrush CiroBrush = new ImmutableSolidColorBrush(Color.Parse("#F59E0B"));
        private static readonly IBrush IptalBrush = new ImmutableSolidColorBrush(Color.Parse("#6B7280"));
        private static readonly IBrush DefaultBrush = new ImmutableSolidColorBrush(Color.Parse("#4B5563"));

        public object? Convert(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            if (value is Cek cek)
            {
                string rawDurum = cek.Durum ?? "Portföyde";
                bool isTerminal = rawDurum.Equals("Tahsil", StringComparison.OrdinalIgnoreCase) ||
                                  rawDurum.Equals("Tahsil Edildi", StringComparison.OrdinalIgnoreCase) ||
                                  rawDurum.Equals("Karsiliksiz", StringComparison.OrdinalIgnoreCase) ||
                                  rawDurum.Equals("Karşılıksız", StringComparison.OrdinalIgnoreCase) ||
                                  rawDurum.Equals("Karşılıksız Çıktı", StringComparison.OrdinalIgnoreCase) ||
                                  rawDurum.Equals("İptal", StringComparison.OrdinalIgnoreCase) ||
                                  rawDurum.Equals("Iptal", StringComparison.OrdinalIgnoreCase);

                if (!isTerminal && ((cek.YonlendirilenCariId.HasValue && cek.YonlendirilenCariId.Value > 0) || !string.IsNullOrWhiteSpace(cek.YonlendirilenCariUnvan)))
                {
                    return CiroBrush;
                }

                return MapColor(rawDurum);
            }

            if (value is string durum)
            {
                return MapColor(durum);
            }
            return DefaultBrush;
        }

        private static IBrush MapColor(string durum)
        {
            return durum switch
            {
                "Tahsil" or "Tahsil Edildi" or "Tamamlandı" => TahsilBrush,
                "Karsiliksiz" or "Karşılıksız" or "Karşılıksız Çıktı" => KarsiliksizBrush,
                "Portföyde" or "Portfoyde" or "Bankaya Geçti" => PortfoyBrush,
                "Tedarikçide" or "Tedarikçiye Verildi" or "Ciro Edildi" or "Tedarikçiye Yönlendirildi" => CiroBrush,
                "İptal" or "Iptal" => IptalBrush,
                _ => DefaultBrush
            };
        }

        public object? ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            throw new NotImplementedException();
        }
    }
}
