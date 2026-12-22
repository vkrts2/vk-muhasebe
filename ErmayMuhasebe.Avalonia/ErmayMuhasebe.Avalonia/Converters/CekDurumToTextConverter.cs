using Avalonia.Data.Converters;
using ErmayMuhasebe.Models;
using System;
using System.Globalization;

namespace ErmayMuhasebe.Avalonia.Converters
{
    public class CekDurumToTextConverter : IValueConverter
    {
        public static readonly CekDurumToTextConverter Instance = new();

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

                if (!isTerminal && (cek.YonlendirilenCariId.HasValue && cek.YonlendirilenCariId.Value > 0 || !string.IsNullOrWhiteSpace(cek.YonlendirilenCariUnvan)))
                {
                    return "Tedarikçide";
                }

                return NormalizeText(rawDurum);
            }

            if (value is string durum)
            {
                return NormalizeText(durum);
            }
            return value;
        }

        private static string NormalizeText(string durum)
        {
            return durum switch
            {
                "Tahsil" => "Tahsil Edildi",
                "Karsiliksiz" => "Karşılıksız",
                "Portfoyde" => "Portföyde",
                "Tedarikçide" or "Ciro Edildi" or "Tedarikçiye Verildi" or "Tedarikçiye Yönlendirildi" => "Tedarikçide",
                _ => string.IsNullOrWhiteSpace(durum) ? "Portföyde" : durum
            };
        }

        public object? ConvertBack(object? value, Type targetType, object? parameter, CultureInfo culture)
        {
            throw new NotImplementedException();
        }
    }
}
