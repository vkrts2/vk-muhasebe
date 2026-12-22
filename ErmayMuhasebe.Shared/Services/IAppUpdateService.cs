using System;
using System.Threading;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;

namespace ErmayMuhasebe.Services
{
    public interface IAppUpdateService
    {
        string CurrentVersion { get; }
        AppReleaseInfo? LatestAvailableRelease { get; }
        AppUpdateCheckResult? LastCheckResult { get; }
        event Action<AppReleaseInfo?>? UpdateAvailableChanged;

        Task<AppUpdateCheckResult> CheckForUpdatesAsync(
            string channel = "stable",
            string platform = "win-x64",
            CancellationToken ct = default);

        Task<string> DownloadAndVerifyUpdateAsync(
            AppReleaseInfo release,
            IProgress<AppUpdateDownloadProgress>? progress = null,
            CancellationToken ct = default);

        Task<AppUpdateApplyResult> StageAndLaunchUpdateAsync(
            string verifiedZipPath,
            AppReleaseInfo release,
            string? installDirectoryOverride = null,
            int? currentProcessIdOverride = null,
            bool launchUpdaterProcess = true,
            CancellationToken ct = default);
    }
}
