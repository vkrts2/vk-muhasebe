using System;
using System.Globalization;

namespace ErmayMuhasebe.Models
{
    public sealed class AppReleaseInfo
    {
        public long Id { get; set; }
        public string Version { get; set; } = string.Empty;
        public string Channel { get; set; } = "stable";
        public string Platform { get; set; } = "win-x64";
        public string PackageType { get; set; } = "app_patch_zip";
        public string StorageBucket { get; set; } = "app-updates";
        public string StoragePath { get; set; } = string.Empty;
        public string DownloadUrl { get; set; } = string.Empty;
        public string Sha256 { get; set; } = string.Empty;
        public long FileSizeBytes { get; set; }
        public string ReleaseNotes { get; set; } = string.Empty;
        public bool IsMandatory { get; set; }
        public string MinSupportedVersion { get; set; } = "2.0.0";
        public int MinSchemaVersion { get; set; } = 12;
        public DateTime PublishedAt { get; set; } = DateTime.UtcNow;

        public string FormattedFileSize
        {
            get
            {
                if (FileSizeBytes <= 0) return "Bilinmiyor";
                var tr = CultureInfo.GetCultureInfo("tr-TR");
                if (FileSizeBytes >= 1024L * 1024L)
                    return string.Format(tr, "{0:N2} MB", FileSizeBytes / (1024.0 * 1024.0));
                if (FileSizeBytes >= 1024L)
                    return string.Format(tr, "{0:N1} KB", FileSizeBytes / 1024.0);
                return $"{FileSizeBytes} B";
            }
        }
    }

    public sealed class AppUpdateCheckResult
    {
        public bool IsUpdateAvailable { get; set; }
        public string CurrentVersion { get; set; } = string.Empty;
        public AppReleaseInfo? LatestRelease { get; set; }
        public string StatusMessage { get; set; } = string.Empty;
        public string? ErrorMessage { get; set; }
        public bool RequiresFullInstaller { get; set; }
        public bool RequiresSchemaMigration { get; set; }
    }

    public sealed class AppUpdateDownloadProgress
    {
        public long BytesReceived { get; set; }
        public long TotalBytes { get; set; }
        public double Percentage { get; set; }
        public string StatusText { get; set; } = string.Empty;
    }

    public sealed class AppUpdateApplyResult
    {
        public bool Success { get; set; }
        public string Message { get; set; } = string.Empty;
        public string? UpdaterScriptPath { get; set; }
        public bool ShouldExitApplication { get; set; }
    }
}
