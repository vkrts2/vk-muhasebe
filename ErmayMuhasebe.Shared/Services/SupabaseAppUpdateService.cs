using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Shared.Helpers;

namespace ErmayMuhasebe.Services
{
    /// <summary>
    /// Supabase Native uygulama içi otomatik güncelleme servisi.
    /// Metadata'yı public.app_releases tablosundan okur, hafif ZIP paketini Supabase Storage (app-updates)
    /// üzerinden indirir, SHA-256 bütünlüğünü ve Zip-Slip güvenliğini doğrular, ardından güvenli geri alma (rollback)
    /// destekli güncelleyici betiği başlatır.
    /// </summary>
    public sealed class SupabaseAppUpdateService : IAppUpdateService
    {
        private const long MaxAllowedPackageBytes = 55L * 1024L * 1024L; // 55 MB güvenlik üst sınırı (Supabase Free 50 MB)
        private const long MaxAllowedUncompressedBytes = 250L * 1024L * 1024L; // 250 MB Zip-Bomb güvenlik üst sınırı
        private const int CurrentSupportedSchemaVersion = 12;

        private readonly ISupabaseDataClient _supabaseClient;
        private readonly ILocalSettingsService _settingsService;
        private readonly HttpClient _httpClient;
        private readonly string _currentVersion;

        public string CurrentVersion => _currentVersion;
        public AppReleaseInfo? LatestAvailableRelease { get; private set; }
        public AppUpdateCheckResult? LastCheckResult { get; private set; }
        public event Action<AppReleaseInfo?>? UpdateAvailableChanged;

        public SupabaseAppUpdateService(
            ISupabaseDataClient supabaseClient,
            ILocalSettingsService settingsService,
            HttpClient httpClient,
            string? currentVersionOverride = null)
        {
            _supabaseClient = supabaseClient ?? throw new ArgumentNullException(nameof(supabaseClient));
            _settingsService = settingsService ?? throw new ArgumentNullException(nameof(settingsService));
            _httpClient = httpClient ?? throw new ArgumentNullException(nameof(httpClient));
            _currentVersion = AppVersionHelper.NormalizeVersionString(currentVersionOverride) ?? AppVersionHelper.GetCurrentVersion();
        }

        public async Task<AppUpdateCheckResult> CheckForUpdatesAsync(
            string channel = "stable",
            string platform = "win-x64",
            CancellationToken ct = default)
        {
            if (!_supabaseClient.IsConfigured)
            {
                return new AppUpdateCheckResult
                {
                    IsUpdateAvailable = false,
                    CurrentVersion = _currentVersion,
                    StatusMessage = "Bulut bağlantısı yapılandırılmadığı için güncelleme denetlenemedi."
                };
            }

            string cleanChannel = string.IsNullOrWhiteSpace(channel) ? "stable" : channel.Trim().ToLowerInvariant();
            string cleanPlatform = string.IsNullOrWhiteSpace(platform) ? "win-x64" : platform.Trim().ToLowerInvariant();

            try
            {
                string filter = $"platform=eq.{Uri.EscapeDataString(cleanPlatform)}&channel=eq.{Uri.EscapeDataString(cleanChannel)}&is_active=eq.true";
                var rows = await _supabaseClient.QueryRawAsync(
                    table: "app_releases",
                    queryFilter: filter,
                    select: "*",
                    order: "published_at.desc,id.desc",
                    pageSize: 10,
                    includeDeleted: false,
                    includeAllTenants: true,
                    bypassCache: true,
                    ct: ct).ConfigureAwait(false);

                if (rows == null || rows.Count == 0)
                {
                    var noRowsResult = new AppUpdateCheckResult
                    {
                        IsUpdateAvailable = false,
                        CurrentVersion = _currentVersion,
                        StatusMessage = $"Uygulamanız güncel (v{_currentVersion})."
                    };
                    LastCheckResult = noRowsResult;
                    SetLatestRelease(null);
                    return noRowsResult;
                }

                var releases = rows
                    .Select(MapRelease)
                    .Where(r => !string.IsNullOrWhiteSpace(r.Version))
                    .ToList();

                if (releases.Count == 0)
                {
                    var emptyResult = new AppUpdateCheckResult
                    {
                        IsUpdateAvailable = false,
                        CurrentVersion = _currentVersion,
                        StatusMessage = $"Uygulamanız güncel (v{_currentVersion})."
                    };
                    LastCheckResult = emptyResult;
                    SetLatestRelease(null);
                    return emptyResult;
                }

                // En yüksek SemVer sürümünü seç
                var latest = releases
                    .OrderByDescending(r => r.Version, Comparer<string>.Create(AppVersionHelper.CompareVersions))
                    .ThenByDescending(r => r.PublishedAt)
                    .ThenByDescending(r => r.Id)
                    .First();

                bool isNewer = AppVersionHelper.IsNewerVersion(_currentVersion, latest.Version);
                if (!isNewer)
                {
                    var upToDateResult = new AppUpdateCheckResult
                    {
                        IsUpdateAvailable = false,
                        CurrentVersion = _currentVersion,
                        LatestRelease = latest,
                        StatusMessage = $"Uygulamanız en güncel sürümde (v{_currentVersion})."
                    };
                    LastCheckResult = upToDateResult;
                    SetLatestRelease(null);
                    return upToDateResult;
                }

                bool requiresFullInstaller =
                    !string.IsNullOrWhiteSpace(latest.MinSupportedVersion) &&
                    AppVersionHelper.CompareVersions(_currentVersion, latest.MinSupportedVersion) < 0;

                bool requiresSchemaMigration = latest.MinSchemaVersion > CurrentSupportedSchemaVersion;

                string statusMsg;
                if (requiresFullInstaller)
                {
                    statusMsg = $"Yeni sürüm v{latest.Version} mevcut ancak v{latest.MinSupportedVersion} öncesi sürümler için tam kurulum paketi (VK_On_Muhasebe_Kurulum.exe) gereklidir.";
                }
                else if (requiresSchemaMigration)
                {
                    statusMsg = $"Yeni sürüm v{latest.Version} mevcut (Supabase şema v{latest.MinSchemaVersion} migration gerektirir; mevcut şema v{CurrentSupportedSchemaVersion}).";
                }
                else
                {
                    statusMsg = $"Yeni sürüm mevcut: v{latest.Version} ({latest.FormattedFileSize})";
                }

                var result = new AppUpdateCheckResult
                {
                    IsUpdateAvailable = true,
                    CurrentVersion = _currentVersion,
                    LatestRelease = latest,
                    RequiresFullInstaller = requiresFullInstaller,
                    RequiresSchemaMigration = requiresSchemaMigration,
                    StatusMessage = statusMsg
                };

                LastCheckResult = result;
                SetLatestRelease(latest);
                return result;
            }
            catch (SupabaseException sx) when (
                sx.StatusCode == HttpStatusCode.NotFound ||
                string.Equals(sx.PgCode, "42P01", StringComparison.OrdinalIgnoreCase) ||
                string.Equals(sx.PgCode, "PGRST205", StringComparison.OrdinalIgnoreCase) ||
                (sx.Message?.Contains("app_releases", StringComparison.OrdinalIgnoreCase) == true &&
                 sx.Message.Contains("Could not find", StringComparison.OrdinalIgnoreCase)))
            {
                AppLogger.Warn("AppUpdateService", $"app_releases tablosu bulunamadı: {sx.Message}");
                return new AppUpdateCheckResult
                {
                    IsUpdateAvailable = false,
                    CurrentVersion = _currentVersion,
                    StatusMessage = "Güncelleme altyapısı Supabase üzerinde henüz kurulmamış (11_MIGRATION_APP_AUTO_UPDATE.sql).",
                    ErrorMessage = null
                };
            }
            catch (OperationCanceledException)
            {
                throw;
            }
            catch (Exception ex)
            {
                AppLogger.Warn("AppUpdateService", "Güncelleme kontrolü başarısız", ex);
                return new AppUpdateCheckResult
                {
                    IsUpdateAvailable = false,
                    CurrentVersion = _currentVersion,
                    StatusMessage = "Güncelleme sunucusuna şu anda ulaşılamıyor.",
                    ErrorMessage = ex.Message
                };
            }
        }

        public async Task<string> DownloadAndVerifyUpdateAsync(
            AppReleaseInfo release,
            IProgress<AppUpdateDownloadProgress>? progress = null,
            CancellationToken ct = default)
        {
            if (release == null) throw new ArgumentNullException(nameof(release));
            if (string.IsNullOrWhiteSpace(release.Version))
                throw new ArgumentException("Sürüm bilgisi boş olamaz.", nameof(release));

            string expectedSha = (release.Sha256 ?? string.Empty).Trim().ToLowerInvariant();
            if (expectedSha.Length != 64 || !expectedSha.All(c => Uri.IsHexDigit(c)))
            {
                throw new InvalidDataException("Güncelleme kaydında geçerli bir SHA-256 doğrulama kodu bulunmuyor. Güvenlik nedeniyle indirme iptal edildi.");
            }

            string downloadUrl = ResolveDownloadUrl(release);
            ValidateDownloadUri(downloadUrl);

            string updatesRoot = GetUpdatesRootDirectory();
            string safeVer = SanitizePathSegment(release.Version);
            string versionDir = Path.Combine(updatesRoot, $"v{safeVer}");
            Directory.CreateDirectory(versionDir);

            string partPath = Path.Combine(versionDir, "package.zip.part");
            string finalZipPath = Path.Combine(versionDir, "package.zip");

            TryDeleteFile(partPath);

            progress?.Report(new AppUpdateDownloadProgress
            {
                BytesReceived = 0,
                TotalBytes = release.FileSizeBytes,
                Percentage = 0,
                StatusText = $"v{release.Version} indiriliyor..."
            });

            using var request = new HttpRequestMessage(HttpMethod.Get, downloadUrl);
            AttachSupabaseAuthHeadersIfSameOrigin(request, downloadUrl);

            using var response = await _httpClient.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
            if (!response.IsSuccessStatusCode)
            {
                throw new HttpRequestException($"Güncelleme paketi indirilemedi (HTTP {(int)response.StatusCode}).");
            }

            long totalBytes = response.Content.Headers.ContentLength ?? release.FileSizeBytes;
            if (totalBytes > MaxAllowedPackageBytes)
            {
                throw new InvalidDataException($"Güncelleme paketi izin verilen maksimum boyutu ({MaxAllowedPackageBytes / (1024 * 1024)} MB) aşıyor.");
            }

            try
            {
                long totalRead = 0;
                await using (var networkStream = await response.Content.ReadAsStreamAsync(ct).ConfigureAwait(false))
                await using (var fileStream = new FileStream(partPath, FileMode.Create, FileAccess.Write, FileShare.None, 81920, useAsync: true))
                {
                    var buffer = new byte[81920];
                    int bytesRead;
                    while ((bytesRead = await networkStream.ReadAsync(buffer.AsMemory(0, buffer.Length), ct).ConfigureAwait(false)) > 0)
                    {
                        totalRead += bytesRead;
                        if (totalRead > MaxAllowedPackageBytes)
                        {
                            throw new InvalidDataException("İndirilen güncelleme paketi güvenlik boyut sınırını aştı.");
                        }

                        await fileStream.WriteAsync(buffer.AsMemory(0, bytesRead), ct).ConfigureAwait(false);

                        double pct = totalBytes > 0
                            ? Math.Clamp((double)totalRead / totalBytes * 100.0, 0, 100)
                            : 0;

                        progress?.Report(new AppUpdateDownloadProgress
                        {
                            BytesReceived = totalRead,
                            TotalBytes = totalBytes,
                            Percentage = pct,
                            StatusText = totalBytes > 0
                                ? $"İndiriliyor... %{pct:0} ({FormatBytes(totalRead)} / {FormatBytes(totalBytes)})"
                                : $"İndiriliyor... ({FormatBytes(totalRead)})"
                        });
                    }
                }

                if (totalRead == 0)
                {
                    throw new InvalidDataException("İndirilen güncelleme paketi boş.");
                }

                progress?.Report(new AppUpdateDownloadProgress
                {
                    BytesReceived = totalRead,
                    TotalBytes = totalRead,
                    Percentage = 100,
                    StatusText = "SHA-256 güvenlik doğrulaması yapılıyor..."
                });

                string actualSha = await ComputeSha256HexAsync(partPath, ct).ConfigureAwait(false);
                if (!string.Equals(actualSha, expectedSha, StringComparison.OrdinalIgnoreCase))
                {
                    throw new InvalidDataException(
                        $"Güncelleme paketi SHA-256 bütünlük doğrulamasından geçemedi! Beklenen: {expectedSha[..12]}..., İndirilen: {actualSha[..12]}...");
                }

                ValidateZipArchiveSafety(partPath);

                TryDeleteFile(finalZipPath);
                File.Move(partPath, finalZipPath);

                progress?.Report(new AppUpdateDownloadProgress
                {
                    BytesReceived = totalRead,
                    TotalBytes = totalRead,
                    Percentage = 100,
                    StatusText = "Paket doğrulandı, kuruluma hazır."
                });

                return finalZipPath;
            }
            catch
            {
                TryDeleteFile(partPath);
                throw;
            }
        }

        public async Task<AppUpdateApplyResult> StageAndLaunchUpdateAsync(
            string verifiedZipPath,
            AppReleaseInfo release,
            string? installDirectoryOverride = null,
            int? currentProcessIdOverride = null,
            bool launchUpdaterProcess = true,
            CancellationToken ct = default)
        {
            if (string.IsNullOrWhiteSpace(verifiedZipPath) || !File.Exists(verifiedZipPath))
                throw new FileNotFoundException("Doğrulanmış güncelleme paketi bulunamadı.", verifiedZipPath);
            if (release == null) throw new ArgumentNullException(nameof(release));

            // Zip-Slip ve SHA-256 tekrar doğrula (TOCTOU koruması)
            string expectedSha = (release.Sha256 ?? string.Empty).Trim().ToLowerInvariant();
            string actualSha = await ComputeSha256HexAsync(verifiedZipPath, ct).ConfigureAwait(false);
            if (!string.Equals(actualSha, expectedSha, StringComparison.OrdinalIgnoreCase))
            {
                throw new InvalidDataException("Kurulum öncesi SHA-256 doğrulaması başarısız oldu.");
            }

            ValidateZipArchiveSafety(verifiedZipPath);

            string installDir = string.IsNullOrWhiteSpace(installDirectoryOverride)
                ? AppDomain.CurrentDomain.BaseDirectory.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar)
                : installDirectoryOverride.TrimEnd(Path.DirectorySeparatorChar, Path.AltDirectorySeparatorChar);

            string updatesRoot = GetUpdatesRootDirectory();
            string safeVer = SanitizePathSegment(release.Version);
            string stagedDir = Path.Combine(updatesRoot, $"v{safeVer}", "staged");
            string backupDir = Path.Combine(updatesRoot, $"backup_before_{safeVer}_{DateTime.Now:yyyyMMdd_HHmmss}");
            string logPath = Path.Combine(updatesRoot, "update_log.txt");
            string scriptPath = Path.Combine(updatesRoot, "apply_update.ps1");

            if (Directory.Exists(stagedDir))
            {
                Directory.Delete(stagedDir, recursive: true);
            }
            Directory.CreateDirectory(stagedDir);

            // Güvenli çıkarma
            ExtractZipSafely(verifiedZipPath, stagedDir);

            var extractedFiles = Directory.GetFiles(stagedDir, "*", SearchOption.AllDirectories);
            if (extractedFiles.Length == 0)
            {
                throw new InvalidDataException("Güncelleme paketinden hiçbir dosya çıkarılamadı.");
            }

            int pid = currentProcessIdOverride ?? Environment.ProcessId;
            string exeName = "VK.exe";
            string exeFullPath = Path.Combine(installDir, exeName);

            string scriptContent = BuildUpdaterPowerShellScript(
                targetPid: pid,
                stagedDir: stagedDir,
                installDir: installDir,
                backupDir: backupDir,
                exeFullPath: exeFullPath,
                logPath: logPath,
                targetVersion: release.Version);

            await File.WriteAllTextAsync(scriptPath, scriptContent, new UTF8Encoding(encoderShouldEmitUTF8Identifier: true), ct).ConfigureAwait(false);

            if (launchUpdaterProcess)
            {
                var psi = new ProcessStartInfo
                {
                    FileName = "powershell.exe",
                    Arguments = $"-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File \"{scriptPath}\"",
                    UseShellExecute = false,
                    CreateNoWindow = true,
                    WorkingDirectory = updatesRoot
                };

                var proc = Process.Start(psi);
                if (proc == null)
                {
                    return new AppUpdateApplyResult
                    {
                        Success = false,
                        Message = "Güncelleyici işlemi başlatılamadı.",
                        UpdaterScriptPath = scriptPath,
                        ShouldExitApplication = false
                    };
                }
            }

            return new AppUpdateApplyResult
            {
                Success = true,
                Message = $"v{release.Version} güncellemesi hazırlandı. Uygulama yeniden başlatılıyor...",
                UpdaterScriptPath = scriptPath,
                ShouldExitApplication = true
            };
        }

        private string ResolveDownloadUrl(AppReleaseInfo release)
        {
            if (!string.IsNullOrWhiteSpace(release.DownloadUrl))
            {
                return release.DownloadUrl.Trim();
            }

            string baseUrl = (_supabaseClient.BaseUrl ?? string.Empty).Trim().TrimEnd('/');
            if (string.IsNullOrWhiteSpace(baseUrl))
                throw new InvalidOperationException("Supabase BaseUrl tanımlı değil.");

            string bucket = string.IsNullOrWhiteSpace(release.StorageBucket) ? "app-updates" : release.StorageBucket.Trim().Trim('/');
            string storagePath = (release.StoragePath ?? string.Empty).Trim().TrimStart('/');
            if (string.IsNullOrWhiteSpace(storagePath))
                throw new InvalidDataException("Güncelleme paketinin depolama yolu (storage_path) boş.");

            string encodedPath = string.Join("/",
                storagePath.Split('/', StringSplitOptions.RemoveEmptyEntries).Select(Uri.EscapeDataString));

            return $"{baseUrl}/storage/v1/object/public/{Uri.EscapeDataString(bucket)}/{encodedPath}";
        }

        private static void ValidateDownloadUri(string url)
        {
            if (!Uri.TryCreate(url, UriKind.Absolute, out var uri))
                throw new InvalidDataException($"Geçersiz güncelleme indirme adresi: {url}");

            bool isLocalTestHost = uri.IsLoopback || string.Equals(uri.Host, "localhost", StringComparison.OrdinalIgnoreCase);
            if (!string.Equals(uri.Scheme, Uri.UriSchemeHttps, StringComparison.OrdinalIgnoreCase) && !isLocalTestHost)
            {
                throw new InvalidDataException("Güvenlik gereği güncelleme paketleri yalnızca HTTPS üzerinden indirilebilir.");
            }
        }

        private void AttachSupabaseAuthHeadersIfSameOrigin(HttpRequestMessage request, string downloadUrl)
        {
            try
            {
                var baseUrl = (_supabaseClient.BaseUrl ?? string.Empty).Trim().TrimEnd('/');
                if (string.IsNullOrWhiteSpace(baseUrl)) return;
                if (!downloadUrl.StartsWith(baseUrl, StringComparison.OrdinalIgnoreCase)) return;

                var cfg = _settingsService.GetCloudConfig();
                var apiKey = (cfg?.AuthSecret ?? string.Empty).Trim();
                if (!string.IsNullOrWhiteSpace(apiKey))
                {
                    request.Headers.TryAddWithoutValidation("apikey", apiKey);
                    request.Headers.TryAddWithoutValidation("Authorization", $"Bearer {apiKey}");
                }
            }
            catch
            {
                // Public bucket için auth başlığı opsiyoneldir
            }
        }

        private string GetUpdatesRootDirectory()
        {
            string appData = _settingsService?.AppDataDirectory
                ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe");
            string dir = Path.Combine(appData, "updates");
            Directory.CreateDirectory(dir);
            return dir;
        }

        private void SetLatestRelease(AppReleaseInfo? release)
        {
            LatestAvailableRelease = release;
            UpdateAvailableChanged?.Invoke(release);
        }

        public static async Task<string> ComputeSha256HexAsync(string filePath, CancellationToken ct = default)
        {
            await using var stream = new FileStream(filePath, FileMode.Open, FileAccess.Read, FileShare.Read, 81920, useAsync: true);
            byte[] hash = await SHA256.HashDataAsync(stream, ct).ConfigureAwait(false);
            return Convert.ToHexString(hash).ToLowerInvariant();
        }

        public static void ValidateZipArchiveSafety(string zipPath)
        {
            using var archive = ZipFile.OpenRead(zipPath);
            if (archive.Entries.Count == 0)
            {
                throw new InvalidDataException("Güncelleme ZIP arşivi boş.");
            }

            string probeRoot = Path.GetFullPath(Path.Combine(Path.GetTempPath(), "vk_zip_probe_root"));
            string probeRootWithSep = probeRoot.EndsWith(Path.DirectorySeparatorChar)
                ? probeRoot
                : probeRoot + Path.DirectorySeparatorChar;

            long totalUncompressedBytes = 0;
            foreach (var entry in archive.Entries)
            {
                string entryName = entry.FullName.Replace('/', Path.DirectorySeparatorChar);
                if (Path.IsPathRooted(entryName) || entryName.Contains(".."))
                {
                    throw new InvalidDataException($"Güvenlik ihlali: ZIP içinde geçersiz dosya yolu tespit edildi ({entry.FullName}).");
                }

                string combined = Path.GetFullPath(Path.Combine(probeRoot, entryName));
                if (!combined.StartsWith(probeRootWithSep, StringComparison.OrdinalIgnoreCase) &&
                    !string.Equals(combined, probeRoot, StringComparison.OrdinalIgnoreCase))
                {
                    throw new InvalidDataException($"Güvenlik ihlali (Zip-Slip): {entry.FullName}");
                }

                totalUncompressedBytes += entry.Length;
                if (totalUncompressedBytes > MaxAllowedUncompressedBytes)
                {
                    throw new InvalidDataException("Güncelleme ZIP arşivi açıldığında izin verilen maksimum boyut sınırını (250 MB) aşıyor.");
                }
            }
        }

        private static void ExtractZipSafely(string zipPath, string destinationDir)
        {
            string fullDestRoot = Path.GetFullPath(destinationDir);
            string fullDestRootWithSep = fullDestRoot.EndsWith(Path.DirectorySeparatorChar)
                ? fullDestRoot
                : fullDestRoot + Path.DirectorySeparatorChar;

            using var archive = ZipFile.OpenRead(zipPath);
            foreach (var entry in archive.Entries)
            {
                string relativePath = entry.FullName.Replace('/', Path.DirectorySeparatorChar);
                string targetPath = Path.GetFullPath(Path.Combine(fullDestRoot, relativePath));

                if (string.IsNullOrEmpty(entry.Name) && string.Equals(targetPath, fullDestRoot, StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }

                if (!targetPath.StartsWith(fullDestRootWithSep, StringComparison.OrdinalIgnoreCase))
                {
                    throw new InvalidDataException($"Zip-Slip koruması engelledi: {entry.FullName}");
                }

                if (string.IsNullOrEmpty(entry.Name))
                {
                    Directory.CreateDirectory(targetPath);
                    continue;
                }

                string? parent = Path.GetDirectoryName(targetPath);
                if (!string.IsNullOrEmpty(parent))
                {
                    Directory.CreateDirectory(parent);
                }

                entry.ExtractToFile(targetPath, overwrite: true);
            }
        }

        private static string BuildUpdaterPowerShellScript(
            int targetPid,
            string stagedDir,
            string installDir,
            string backupDir,
            string exeFullPath,
            string logPath,
            string targetVersion)
        {
            static string PsEscape(string s) => (s ?? string.Empty).Replace("'", "''");

            var sb = new StringBuilder();
            sb.AppendLine("$ErrorActionPreference = 'Stop'");
            sb.AppendLine($"$targetPid = {targetPid}");
            sb.AppendLine($"$stagedDir = '{PsEscape(stagedDir)}'");
            sb.AppendLine($"$installDir = '{PsEscape(installDir)}'");
            sb.AppendLine($"$backupDir = '{PsEscape(backupDir)}'");
            sb.AppendLine($"$exeFullPath = '{PsEscape(exeFullPath)}'");
            sb.AppendLine($"$logPath = '{PsEscape(logPath)}'");
            sb.AppendLine($"$targetVersion = '{PsEscape(targetVersion)}'");
            sb.AppendLine(@"
function Write-UpdateLog([string]$msg) {
    try {
        $ts = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
        Add-Content -Path $logPath -Value ""[$ts] $msg"" -Encoding UTF8
    } catch {}
}

Write-UpdateLog ""Guncelleme baslatildi -> v$targetVersion (PID=$targetPid)""

# 1. Mevcut VK.exe surecinin kapanmasini bekle (en fazla 30 sn)
$waited = 0
while ($waited -lt 30000) {
    $proc = Get-Process -Id $targetPid -ErrorAction SilentlyContinue
    if (-not $proc) { break }
    Start-Sleep -Milliseconds 250
    $waited += 250
}

# Hala aciksa nazikce kapat
$proc = Get-Process -Id $targetPid -ErrorAction SilentlyContinue
if ($proc) {
    Write-UpdateLog ""PID $targetPid kapanmadi, zorla sonlandiriliyor...""
    try { Stop-Process -Id $targetPid -Force -ErrorAction SilentlyContinue } catch {}
    Start-Sleep -Milliseconds 750
}

# Ek dosya kilidi gevseme suresi
Start-Sleep -Milliseconds 400

$backedUpFiles = @()
$addedFiles = @()
$updateSucceeded = $false

try {
    if (-not (Test-Path -LiteralPath $stagedDir)) {
        throw ""Staged klasoru bulunamadi: $stagedDir""
    }

    New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    $stagedFiles = Get-ChildItem -LiteralPath $stagedDir -File -Recurse

    # 2. Yedek al (Rollback icin)
    foreach ($sf in $stagedFiles) {
        $rel = $sf.FullName.Substring($stagedDir.Length).TrimStart('\', '/')
        $destFile = Join-Path $installDir $rel
        if (Test-Path -LiteralPath $destFile) {
            $bakFile = Join-Path $backupDir $rel
            $bakParent = Split-Path -Path $bakFile -Parent
            if (-not (Test-Path -LiteralPath $bakParent)) {
                New-Item -ItemType Directory -Path $bakParent -Force | Out-Null
            }
            Copy-Item -LiteralPath $destFile -Destination $bakFile -Force
            $backedUpFiles += $rel
        }
    }

    # 3. Yeni dosyalari kopyala (kilitlere karsi 10 deneme)
    foreach ($sf in $stagedFiles) {
        $rel = $sf.FullName.Substring($stagedDir.Length).TrimStart('\', '/')
        $destFile = Join-Path $installDir $rel
        $existedBefore = Test-Path -LiteralPath $destFile
        $destParent = Split-Path -Path $destFile -Parent
        if (-not (Test-Path -LiteralPath $destParent)) {
            New-Item -ItemType Directory -Path $destParent -Force | Out-Null
        }

        $copied = $false
        for ($attempt = 1; $attempt -le 10; $attempt++) {
            try {
                Copy-Item -LiteralPath $sf.FullName -Destination $destFile -Force
                $copied = $true
                break
            } catch {
                Start-Sleep -Milliseconds 300
            }
        }
        if (-not $copied) {
            throw ""Dosya guncellenemedi: $rel""
        }
        if (-not $existedBefore) {
            $addedFiles += $rel
        }
    }

    $updateSucceeded = $true
    Write-UpdateLog ""v$targetVersion dosyalari basariyla kopyalandi ($($stagedFiles.Count) dosya).""
    try {
        $sh = New-Object -ComObject WScript.Shell
        $lnkCandidates = @(
            (Join-Path ([Environment]::GetFolderPath('Desktop')) 'VK Ön Muhasebe.lnk'),
            (Join-Path $env:USERPROFILE 'OneDrive\Masaüstü\VK Ön Muhasebe.lnk'),
            (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\VK Ön Muhasebe.lnk')
        )
        $icoPath = Join-Path $installDir 'Assets\vk_app.ico'
        foreach ($lp in $lnkCandidates) {
            if ((Test-Path -LiteralPath $lp) -and (Test-Path -LiteralPath $icoPath)) {
                $sc = $sh.CreateShortcut($lp)
                $sc.IconLocation = ""$icoPath,0""
                $sc.Save()
            }
        }
        Start-Process -FilePath ""ie4uinit.exe"" -ArgumentList ""-ClearIconCache"" -WindowStyle Hidden -ErrorAction SilentlyContinue | Out-Null
        Start-Process -FilePath ""ie4uinit.exe"" -ArgumentList ""-show"" -WindowStyle Hidden -ErrorAction SilentlyContinue | Out-Null
    } catch {}
} catch {
    Write-UpdateLog ""HATA: $($_.Exception.Message) — Otomatik geri alma (rollback) baslatiliyor...""
    foreach ($rel in $addedFiles) {
        try {
            $destFile = Join-Path $installDir $rel
            if (Test-Path -LiteralPath $destFile) {
                Remove-Item -LiteralPath $destFile -Force -ErrorAction SilentlyContinue
            }
        } catch {}
    }
    foreach ($rel in $backedUpFiles) {
        try {
            $bakFile = Join-Path $backupDir $rel
            $destFile = Join-Path $installDir $rel
            if (Test-Path -LiteralPath $bakFile) {
                Copy-Item -LiteralPath $bakFile -Destination $destFile -Force
            }
        } catch {}
    }
    Write-UpdateLog ""Geri alma tamamlandi.""
} finally {
    if ($updateSucceeded) {
        try { Remove-Item -LiteralPath $stagedDir -Recurse -Force -ErrorAction SilentlyContinue } catch {}
        try {
            $updatesRootDir = Split-Path -Path $backupDir -Parent
            $oldBackups = Get-ChildItem -LiteralPath $updatesRootDir -Directory -Filter 'backup_before_*' -ErrorAction SilentlyContinue |
                Sort-Object LastWriteTime -Descending | Select-Object -Skip 2
            foreach ($ob in $oldBackups) {
                Remove-Item -LiteralPath $ob.FullName -Recurse -Force -ErrorAction SilentlyContinue
            }
        } catch {}
    }

    if (Test-Path -LiteralPath $exeFullPath) {
        Write-UpdateLog ""Uygulama yeniden baslatiliyor: $exeFullPath""
        try {
            Start-Process -FilePath $exeFullPath -WorkingDirectory $installDir
        } catch {
            Write-UpdateLog ""Uygulama yeniden baslatilamadi: $($_.Exception.Message)""
        }
    }
}
");
            return sb.ToString();
        }

        private static AppReleaseInfo MapRelease(JsonElement r)
        {
            return new AppReleaseInfo
            {
                Id = SupabaseDataClient.GetLong(r, "id"),
                Version = AppVersionHelper.NormalizeVersionString(SupabaseDataClient.GetString(r, "version")) ?? string.Empty,
                Channel = SupabaseDataClient.GetString(r, "channel", "stable"),
                Platform = SupabaseDataClient.GetString(r, "platform", "win-x64"),
                PackageType = SupabaseDataClient.GetString(r, "package_type", "app_patch_zip"),
                StorageBucket = SupabaseDataClient.GetString(r, "storage_bucket", "app-updates"),
                StoragePath = SupabaseDataClient.GetString(r, "storage_path"),
                DownloadUrl = SupabaseDataClient.GetString(r, "download_url"),
                Sha256 = SupabaseDataClient.GetString(r, "sha256"),
                FileSizeBytes = SupabaseDataClient.GetLong(r, "file_size_bytes"),
                ReleaseNotes = SupabaseDataClient.GetString(r, "release_notes"),
                IsMandatory = SupabaseDataClient.GetBool(r, "is_mandatory"),
                MinSupportedVersion = SupabaseDataClient.GetString(r, "min_supported_version", "2.0.0"),
                MinSchemaVersion = SupabaseDataClient.GetInt(r, "min_schema_version", CurrentSupportedSchemaVersion),
                PublishedAt = SupabaseDataClient.GetDateTime(r, "published_at", DateTime.UtcNow)
            };
        }

        private static string SanitizePathSegment(string input)
        {
            var chars = input.Where(c => char.IsLetterOrDigit(c) || c == '.' || c == '-' || c == '_').ToArray();
            return chars.Length > 0 ? new string(chars) : "unknown";
        }

        private static string FormatBytes(long bytes)
        {
            if (bytes >= 1024L * 1024L)
                return $"{bytes / (1024.0 * 1024.0):0.00} MB";
            if (bytes >= 1024L)
                return $"{bytes / 1024.0:0.0} KB";
            return $"{bytes} B";
        }

        private static void TryDeleteFile(string path)
        {
            try
            {
                if (File.Exists(path)) File.Delete(path);
            }
            catch { }
        }
    }
}
