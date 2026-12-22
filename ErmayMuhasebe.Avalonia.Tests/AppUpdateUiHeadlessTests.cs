using System;
using System.Linq;
using System.Threading;
using System.Threading.Tasks;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.LogicalTree;
using Avalonia.Threading;
using ErmayMuhasebe.Avalonia.Services;
using ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Avalonia.Views;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories.DataProviders;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using Xunit;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;

namespace ErmayMuhasebe.Avalonia.Tests;

public class AppUpdateUiHeadlessTests : HeadlessTestBase
{
    private sealed class FakeAppUpdateService : IAppUpdateService
    {
        public string CurrentVersion => "2.0.0";
        public AppReleaseInfo? LatestAvailableRelease { get; private set; }
        public AppUpdateCheckResult? LastCheckResult { get; set; }
        public bool DownloadCalled { get; private set; }
        public AppUpdateCheckResult NextCheckResult { get; set; } = new()
        {
            IsUpdateAvailable = false,
            CurrentVersion = "2.0.0",
            StatusMessage = "Uygulamanız en güncel sürümde (v2.0.0)."
        };

#pragma warning disable CS0067
        public event Action<AppReleaseInfo?>? UpdateAvailableChanged;
#pragma warning restore CS0067

        public Task<AppUpdateCheckResult> CheckForUpdatesAsync(string channel = "stable", string platform = "win-x64", CancellationToken ct = default)
        {
            LastCheckResult = NextCheckResult;
            LatestAvailableRelease = NextCheckResult.IsUpdateAvailable ? NextCheckResult.LatestRelease : null;
            UpdateAvailableChanged?.Invoke(LatestAvailableRelease);
            return Task.FromResult(NextCheckResult);
        }

        public Task<string> DownloadAndVerifyUpdateAsync(AppReleaseInfo release, IProgress<AppUpdateDownloadProgress>? progress = null, CancellationToken ct = default)
        {
            DownloadCalled = true;
            progress?.Report(new AppUpdateDownloadProgress { BytesReceived = 100, TotalBytes = 100, Percentage = 100, StatusText = "Tamamlandı" });
            return Task.FromResult("fake_verified.zip");
        }

        public Task<AppUpdateApplyResult> StageAndLaunchUpdateAsync(
            string verifiedZipPath, AppReleaseInfo release, string? installDirectoryOverride = null,
            int? currentProcessIdOverride = null, bool launchUpdaterProcess = true, CancellationToken ct = default)
        {
            return Task.FromResult(new AppUpdateApplyResult
            {
                Success = true,
                Message = "Güncelleme hazır.",
                ShouldExitApplication = false
            });
        }
    }

    [AvaloniaFact]
    public async Task SettingsView_UpdateCard_ShowsVersionAndCheckForUpdatesWorks()
    {
        var fakeUpdater = new FakeAppUpdateService
        {
            NextCheckResult = new AppUpdateCheckResult
            {
                IsUpdateAvailable = true,
                CurrentVersion = "2.0.0",
                StatusMessage = "Yeni sürüm mevcut: v2.1.0 (3,50 MB)",
                LatestRelease = new AppReleaseInfo
                {
                    Version = "2.1.0",
                    FileSizeBytes = 3670016,
                    ReleaseNotes = "Yeni fatura tasarım iyileştirmeleri ve hız artışı."
                }
            }
        };

        var vm = new AVM.SettingsViewModel(
            _serviceProvider.GetRequiredService<BackupService>(),
            _serviceProvider.GetRequiredService<ThemeService>(),
            _serviceProvider.GetRequiredService<DisplayService>(),
            _uow,
            _serviceProvider.GetRequiredService<ExternalApiService>(),
            _serviceProvider.GetRequiredService<IYearContext>(),
            _serviceProvider.GetRequiredService<IDataProvider>(),
            _serviceProvider.GetRequiredService<StatusBarService>(),
            _testFileService,
            _supabaseClient,
            _settingsService,
            _serviceProvider.GetRequiredService<YearRolloverService>(),
            fakeUpdater);

        vm.CurrentCategory = vm.Categories.First(c => c.Id == "system");

        var view = new SettingsView { DataContext = vm };
        _ = new Window { Content = view };
        Dispatcher.UIThread.RunJobs();

        Assert.StartsWith("v2.", vm.AppVersion);
        Assert.False(vm.IsUpdateAvailable);

        var checkBtn = view.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, vm.CheckForUpdatesCommand));
        Assert.NotNull(checkBtn);

        await vm.CheckForUpdatesCommand.ExecuteAsync(null);
        Dispatcher.UIThread.RunJobs();

        Assert.True(vm.IsUpdateAvailable);
        Assert.Equal("v2.1.0", vm.AvailableUpdateVersion);
        Assert.Contains("fatura", vm.AvailableUpdateNotes, StringComparison.OrdinalIgnoreCase);
    }

    [AvaloniaFact]
    public async Task MainView_UpdateOverlay_RespectsMandatoryAndOptionalDismissRules()
    {
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();
        var mainView = new MainView { DataContext = mainVm };
        _ = new Window { Content = mainView };
        Dispatcher.UIThread.RunJobs();

        // Mandatory release cannot be dismissed
        mainVm.AvailableUpdate = new AppReleaseInfo
        {
            Version = "2.2.0",
            IsMandatory = true,
            ReleaseNotes = "Zorunlu güvenlik güncellemesi."
        };
        mainVm.IsUpdateAvailable = true;
        mainVm.OpenUpdateDialogCommand.Execute(null);

        Assert.True(mainVm.IsUpdateDialogOpen);
        Assert.False(mainVm.CanDismissUpdateDialog);
        mainVm.CloseUpdateDialogCommand.Execute(null);
        Assert.True(mainVm.IsUpdateDialogOpen);

        // Optional release can be dismissed
        mainVm.AvailableUpdate = new AppReleaseInfo
        {
            Version = "2.2.0",
            IsMandatory = false,
            ReleaseNotes = "Opsiyonel güncelleme."
        };
        Assert.True(mainVm.CanDismissUpdateDialog);
        mainVm.CloseUpdateDialogCommand.Execute(null);
        Assert.False(mainVm.IsUpdateDialogOpen);

        await Task.CompletedTask;
    }

    [AvaloniaFact]
    public async Task SettingsView_SyncsPreDiscoveredUpdate_AndBlocksInAppPatchWhenFullInstallerRequired()
    {
        var fakeUpdater = new FakeAppUpdateService
        {
            LastCheckResult = new AppUpdateCheckResult
            {
                IsUpdateAvailable = true,
                RequiresFullInstaller = true,
                RequiresSchemaMigration = true,
                CurrentVersion = "2.0.0",
                StatusMessage = "Tam kurulum paketi (VK_On_Muhasebe_Kurulum.exe) gereklidir.",
                LatestRelease = new AppReleaseInfo
                {
                    Version = "3.0.0",
                    FileSizeBytes = 5242880,
                    MinSupportedVersion = "2.5.0",
                    MinSchemaVersion = 12,
                    ReleaseNotes = "Büyük mimari sürüm."
                }
            }
        };

        var vm = new AVM.SettingsViewModel(
            _serviceProvider.GetRequiredService<BackupService>(),
            _serviceProvider.GetRequiredService<ThemeService>(),
            _serviceProvider.GetRequiredService<DisplayService>(),
            _uow,
            _serviceProvider.GetRequiredService<ExternalApiService>(),
            _serviceProvider.GetRequiredService<IYearContext>(),
            _serviceProvider.GetRequiredService<IDataProvider>(),
            _serviceProvider.GetRequiredService<StatusBarService>(),
            _testFileService,
            _supabaseClient,
            _settingsService,
            _serviceProvider.GetRequiredService<YearRolloverService>(),
            fakeUpdater);

        // Constructor must automatically sync pre-discovered update state
        Assert.True(vm.IsUpdateAvailable);
        Assert.Equal("v3.0.0", vm.AvailableUpdateVersion);
        Assert.True(vm.RequiresFullInstallerUpdate);
        Assert.False(vm.CanInstallUpdate);
        Assert.Contains("VK_On_Muhasebe_Kurulum.exe", vm.UpdateWarningText);

        // Attempting to run InstallUpdateCommand must be blocked without downloading
        await vm.InstallUpdateCommand.ExecuteAsync(null);
        Assert.False(fakeUpdater.DownloadCalled);
        Assert.Contains("VK_On_Muhasebe_Kurulum.exe", vm.ErrorMessage);
    }
}
