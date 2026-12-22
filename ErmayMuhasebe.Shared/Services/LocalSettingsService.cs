using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Data;
using ErmayMuhasebe.Shared.Helpers;

namespace ErmayMuhasebe.Services
{
    public class LocalSettingsService : ILocalSettingsService
    {
        private readonly object _lock = new();
        private readonly JsonSerializerOptions _jsonOptions = new() { WriteIndented = true };

        public string AppDataDirectory { get; }
        public string CompanyLogoPath => Path.Combine(AppDataDirectory, "company_logo.png");

        private string CloudConfigPath => Path.Combine(AppDataDirectory, "ermay_cloud_config.json");
        private string LegacyRootCloudConfigPath => Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ermay_cloud_config.json");
        private string LocalSettingsPath => Path.Combine(AppDataDirectory, "ermay_local_settings.json");

        public LocalSettingsService() : this(null)
        {
        }

        public LocalSettingsService(string? customAppDataDirectory)
        {
            AppDataDirectory = string.IsNullOrWhiteSpace(customAppDataDirectory)
                ? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe")
                : customAppDataDirectory;
            EnsureDirectory();
        }

        private void EnsureDirectory()
        {
            try
            {
                if (!Directory.Exists(AppDataDirectory))
                {
                    Directory.CreateDirectory(AppDataDirectory);
                }
            }
            catch { }
        }

        public CloudConfig GetCloudConfig()
        {
            lock (_lock)
            {
                var candidatePaths = new[]
                {
                    CloudConfigPath,
                    LegacyRootCloudConfigPath,
                    Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "ermay_cloud_config.json")
                };

                CloudConfig? loaded = null;

                foreach (var path in candidatePaths)
                {
                    if (!File.Exists(path)) continue;
                    try
                    {
                        var json = File.ReadAllText(path);
                        var parsed = JsonSerializer.Deserialize<CloudConfig>(json);
                        if (parsed != null && !string.IsNullOrWhiteSpace(parsed.BaseUrl))
                        {
                            loaded = parsed;
                            break;
                        }
                    }
                    catch { }
                }

                // Fallback to installer bootstrap files if main cloud config does not exist yet
                if (loaded == null || string.IsNullOrWhiteSpace(loaded.BaseUrl) || string.IsNullOrWhiteSpace(loaded.AuthSecret))
                {
                    var setupCandidates = new[]
                    {
                        Path.Combine(AppDataDirectory, "setup_initial_user.json"),
                        Path.Combine(AppDataDirectory, "setup_config.json")
                    };

                    foreach (var sPath in setupCandidates)
                    {
                        if (!File.Exists(sPath)) continue;
                        try
                        {
                            using var doc = JsonDocument.Parse(File.ReadAllText(sPath));
                            var root = doc.RootElement;
                            string sUrl = root.TryGetProperty("SupabaseUrl", out var pUrl) ? (pUrl.GetString() ?? "") : "";
                            string sKey = root.TryGetProperty("SupabaseKey", out var pKey) ? (pKey.GetString() ?? "") : "";

                            if (!string.IsNullOrWhiteSpace(sUrl) && !string.IsNullOrWhiteSpace(sKey))
                            {
                                loaded = new CloudConfig
                                {
                                    BaseUrl = sUrl,
                                    AuthSecret = sKey,
                                    IsActive = true,
                                    IsAutoSyncEnabled = true
                                };
                                break;
                            }
                        }
                        catch { }
                    }
                }

                if (loaded == null)
                {
                    loaded = new CloudConfig
                    {
                        BaseUrl = CloudConfig.DefaultSupabaseUrl,
                        AuthSecret = CloudConfig.DefaultSupabaseKey,
                        IsActive = false,
                        IsAutoSyncEnabled = false
                    };
                }
                else
                {
                    loaded.AuthSecret = DecryptIfNeeded(loaded.AuthSecret, CloudConfig.DefaultSupabaseKey);
                    loaded.BaseUrl = CleanUrl(loaded.BaseUrl);
                    loaded.IsActive = !string.IsNullOrWhiteSpace(loaded.BaseUrl) && !string.IsNullOrWhiteSpace(loaded.AuthSecret);
                }

                return loaded;
            }
        }

        public void SaveCloudConfig(CloudConfig config)
        {
            if (config == null) throw new ArgumentNullException(nameof(config));

            lock (_lock)
            {
                EnsureDirectory();
                var toSave = new CloudConfig
                {
                    BaseUrl = CleanUrl(config.BaseUrl),
                    AuthSecret = EncryptIfNeeded(config.AuthSecret),
                    IsActive = config.IsActive,
                    IsAutoSyncEnabled = config.IsAutoSyncEnabled
                };

                var json = JsonSerializer.Serialize(toSave, _jsonOptions);
                File.WriteAllText(CloudConfigPath, json);
                try
                {
                    File.WriteAllText(LegacyRootCloudConfigPath, json);
                }
                catch { }
            }
        }

        public string GetTenantId()
        {
            var val = GetSetting("TenantId");
            if (string.IsNullOrWhiteSpace(val))
            {
                // Also inspect installer setup JSON once
                try
                {
                    var setupPath = Path.Combine(AppDataDirectory, "setup_initial_user.json");
                    if (File.Exists(setupPath))
                    {
                        using var doc = JsonDocument.Parse(File.ReadAllText(setupPath));
                        if (doc.RootElement.TryGetProperty("TenantId", out var tProp))
                        {
                            var t = tProp.GetString();
                            if (!string.IsNullOrWhiteSpace(t))
                                val = t;
                        }
                    }
                }
                catch { }
            }

            return NormalizeTenantId(val);
        }

        public void SaveTenantId(string tenantId)
        {
            SaveSetting("TenantId", NormalizeTenantId(tenantId));
        }

        public int GetActiveFiscalYear()
        {
            var raw = GetSetting("ActiveFiscalYear");
            if (int.TryParse(raw, out int yr) && yr >= 2000 && yr <= 2100)
                return yr;
            return 0;
        }

        public void SaveActiveFiscalYear(int year)
        {
            if (year >= 2000 && year <= 2100)
            {
                SaveSetting("ActiveFiscalYear", year.ToString());
            }
            else if (year <= 0)
            {
                SaveSetting("ActiveFiscalYear", null);
            }
        }

        public string GetDeviceRole() => DeviceIdentityHelper.DeviceRole;

        public void SaveDeviceRole(string role) => DeviceIdentityHelper.DeviceRole = role;

        public string? GetSetting(string key)
        {
            if (string.IsNullOrWhiteSpace(key)) return null;
            lock (_lock)
            {
                var map = ReadSettingsMap();
                return map.TryGetValue(key, out var val) ? val : null;
            }
        }

        public void SaveSetting(string key, string? value)
        {
            if (string.IsNullOrWhiteSpace(key)) return;
            lock (_lock)
            {
                EnsureDirectory();
                var map = ReadSettingsMap();
                if (value == null)
                    map.Remove(key);
                else
                    map[key] = value;

                File.WriteAllText(LocalSettingsPath, JsonSerializer.Serialize(map, _jsonOptions));
            }
        }

        public async Task SaveCompanyLogoAsync(byte[] bytes)
        {
            if (bytes == null || bytes.Length == 0) return;
            EnsureDirectory();
            await File.WriteAllBytesAsync(CompanyLogoPath, bytes).ConfigureAwait(false);
        }

        public async Task<byte[]?> LoadCompanyLogoAsync()
        {
            if (!File.Exists(CompanyLogoPath)) return null;
            return await File.ReadAllBytesAsync(CompanyLogoPath).ConfigureAwait(false);
        }

        private Dictionary<string, string> ReadSettingsMap()
        {
            try
            {
                if (File.Exists(LocalSettingsPath))
                {
                    var json = File.ReadAllText(LocalSettingsPath);
                    return JsonSerializer.Deserialize<Dictionary<string, string>>(json) ?? new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                }
            }
            catch { }

            return new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        }

        private static string CleanUrl(string? url)
        {
            if (string.IsNullOrWhiteSpace(url)) return string.Empty;
            string clean = url.Trim().TrimEnd('/');
            if (clean.EndsWith("/rest/v1", StringComparison.OrdinalIgnoreCase))
                clean = clean[..^"/rest/v1".Length].TrimEnd('/');
            return clean;
        }

        private static string DecryptIfNeeded(string? value, string fallback)
        {
            if (string.IsNullOrWhiteSpace(value)) return fallback;
            if (!value.StartsWith("ENC::AES::", StringComparison.Ordinal)) return value;
            var decrypted = AuthService.Decrypt(value);
            return string.IsNullOrWhiteSpace(decrypted) ? fallback : decrypted;
        }

        private static string EncryptIfNeeded(string? value)
        {
            if (string.IsNullOrWhiteSpace(value)) return string.Empty;
            if (value.StartsWith("ENC::AES::", StringComparison.Ordinal)) return value;
            return AuthService.Encrypt(value);
        }

        public static string NormalizeTenantId(string? tenantId)
        {
            if (string.IsNullOrWhiteSpace(tenantId)) return Constants.DefaultEnterpriseTenant;
            var trimmed = tenantId.Trim();
            if (trimmed.Equals("default", StringComparison.OrdinalIgnoreCase) ||
                trimmed.Equals("tenant_vkrts", StringComparison.OrdinalIgnoreCase) ||
                trimmed.Equals("tenant_vkrts1992_gmail_com", StringComparison.OrdinalIgnoreCase))
            {
                return Constants.DefaultEnterpriseTenant;
            }
            return trimmed;
        }
    }
}
