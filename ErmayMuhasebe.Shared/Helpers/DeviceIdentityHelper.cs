using System;
using System.IO;
using System.Text.Json;

namespace ErmayMuhasebe.Shared.Helpers
{
    public static class DeviceIdentityHelper
    {
        private static readonly string ConfigPath = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ErmayMuhasebe",
            "ermay_device_identity.json"
        );

        private static string _deviceRole = "PC1";
        private static bool _isLoaded = false;
        private static readonly object _lock = new();

        public static string DeviceRole
        {
            get
            {
                EnsureLoaded();
                return _deviceRole;
            }
            set
            {
                lock (_lock)
                {
                    _deviceRole = value == "PC2" ? "PC2" : "PC1";
                    Save();
                }
            }
        }

        public static string DevicePrefix => DeviceRole switch
        {
            "PC2" or "IS" or "İS" => "İS-",
            "MB" or "MBL" or "Mobile" => "MBL-",
            _ => "EV-"
        };

        public static string GetTransactionPrefix(string? txType, string? method)
        {
            var t = (txType ?? string.Empty).Trim();
            var m = (method ?? string.Empty).Trim();

            if (m.Contains("Kredi", StringComparison.OrdinalIgnoreCase) || m.Equals("POS", StringComparison.OrdinalIgnoreCase))
                return "KK";
            if (m.Contains("Havale", StringComparison.OrdinalIgnoreCase) || m.Contains("EFT", StringComparison.OrdinalIgnoreCase))
                return "HVL";
            if (m.Contains("Çek", StringComparison.OrdinalIgnoreCase) || m.Contains("Cek", StringComparison.OrdinalIgnoreCase))
                return "CEK";
            if (t.Contains("Alacaklandır", StringComparison.OrdinalIgnoreCase) || t.Contains("Alacaklandir", StringComparison.OrdinalIgnoreCase) || t.Contains("Alacak Dekont", StringComparison.OrdinalIgnoreCase))
                return "ALCK";
            if (t.Contains("Borçlandır", StringComparison.OrdinalIgnoreCase) || t.Contains("Borclandir", StringComparison.OrdinalIgnoreCase) || t.Contains("Borç Dekont", StringComparison.OrdinalIgnoreCase))
                return "BRÇ";
            if (t.Contains("Tahsilat", StringComparison.OrdinalIgnoreCase))
                return "THST";
            if (t.Contains("Ödeme", StringComparison.OrdinalIgnoreCase) || t.Contains("Odeme", StringComparison.OrdinalIgnoreCase) || t.Contains("Tediye", StringComparison.OrdinalIgnoreCase))
                return "ÖDM";
            if (m.Contains("Nakit", StringComparison.OrdinalIgnoreCase))
                return "NKT";
            return "DKT";
        }

        public static string GenerateFaturaNo() => $"{DevicePrefix}FTR-{DateTime.Now:yyyyMMddHHmmss}";
        public static string GenerateSiparisNo() => $"{DevicePrefix}SIP-{DateTime.Now:yyyyMMddHHmmss}";
        public static string GenerateTeklifNo() => $"{DevicePrefix}TKF-{DateTime.Now:yyyyMMddHHmmss}";

        public static int MinId => DeviceRole == "PC2" ? 500_000_000 : 1;
        public static int MaxId => DeviceRole == "PC2" ? 999_999_999 : 499_999_999;
        public static (int Min, int Max) GetIdRange() => (MinId, MaxId);

        private static void EnsureLoaded()
        {
            if (_isLoaded) return;
            lock (_lock)
            {
                if (_isLoaded) return;
                try
                {
                    if (File.Exists(ConfigPath))
                    {
                        var json = File.ReadAllText(ConfigPath);
                        using var doc = JsonDocument.Parse(json);
                        if (doc.RootElement.TryGetProperty("DeviceRole", out var prop))
                        {
                            var role = prop.GetString();
                            _deviceRole = role == "PC2" ? "PC2" : "PC1";
                        }
                    }
                }
                catch
                {
                    _deviceRole = "PC1";
                }
                _isLoaded = true;
            }
        }

        private static void Save()
        {
            try
            {
                var dir = Path.GetDirectoryName(ConfigPath);
                if (!string.IsNullOrEmpty(dir) && !Directory.Exists(dir))
                {
                    Directory.CreateDirectory(dir);
                }
                var json = JsonSerializer.Serialize(new { DeviceRole = _deviceRole, MachineName = Environment.MachineName });
                File.WriteAllText(ConfigPath, json);
            }
            catch { }
        }
    }
}
