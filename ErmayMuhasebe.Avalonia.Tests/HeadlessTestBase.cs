using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Reflection;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Avalonia.Threading;
using Microsoft.Extensions.DependencyInjection;
using ErmayMuhasebe.Repositories;
using ErmayMuhasebe.Repositories.DataProviders;
using ErmayMuhasebe.Repositories.Supabase;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Avalonia.Services;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;
using SVM = ErmayMuhasebe.Shared.ViewModels;
using Xunit;

namespace ErmayMuhasebe.Avalonia.Tests;

public class TestFileService : IFileService
{
    public byte[]? LastSavedBytes { get; set; }
    public string? LastSavedFileName { get; set; }
    public string? LastSavedContentType { get; set; }
    public int SaveCount { get; private set; }

    public Task SaveAndOpenFileAsync(string fileName, byte[] content, string contentType)
    {
        LastSavedFileName = fileName;
        LastSavedBytes = content;
        LastSavedContentType = contentType;
        SaveCount++;
        return Task.CompletedTask;
    }

    public Task SaveFileAsync(string fileName, byte[] content)
    {
        LastSavedFileName = fileName;
        LastSavedBytes = content;
        LastSavedContentType = null;
        SaveCount++;
        return Task.CompletedTask;
    }

    public Task<IFileWrapper?> OpenFilePickerAsync(string title, string[] extensions) => Task.FromResult<IFileWrapper?>(null);
    public Task<string?> SaveFilePickerAsync(string title, string defaultFileName, string extension) => Task.FromResult<string?>(Path.Combine(Path.GetTempPath(), defaultFileName));
    public Task<string?> OpenFolderPickerAsync(string title) => Task.FromResult<string?>(Path.GetTempPath());
    public Task<bool> ShowConfirmationAsync(string title, string message) => Task.FromResult(true);
}

public sealed class StubOfflineHttpMessageHandler : HttpMessageHandler
{
    public List<Uri> RequestedUris { get; } = new();

    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        if (request.RequestUri != null)
            RequestedUris.Add(request.RequestUri);

        var url = request.RequestUri?.ToString() ?? string.Empty;

        if (url.Contains("tcmb.gov.tr", StringComparison.OrdinalIgnoreCase))
        {
            const string tcmbHtml = "<html><body>politika faizi olan bir hafta vadeli repo ihale faiz oranı yüzde 50</body></html>";
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(tcmbHtml, Encoding.UTF8, "text/html")
            });
        }

        if (url.Contains("doviz.com", StringComparison.OrdinalIgnoreCase))
        {
            const string dovizHtml = @"<div class=""header"">
                <span class=""value"" data-socket-key=""USD"" data-socket-attr=""s"">38,5000</span>
                <span class=""value"" data-socket-key=""EUR"" data-socket-attr=""s"">41,8000</span>
                <span class=""value"" data-socket-key=""gram-altin"" data-socket-attr=""s"">3.450,00</span>
                <span class=""value"" data-socket-key=""BRENT"" data-socket-attr=""s"">$74,20</span>
            </div>";
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(dovizHtml, Encoding.UTF8, "text/html")
            });
        }

        if (url.Contains("open.er-api.com", StringComparison.OrdinalIgnoreCase) ||
            url.Contains("exchangerate", StringComparison.OrdinalIgnoreCase) ||
            url.Contains("frankfurter", StringComparison.OrdinalIgnoreCase))
        {
            const string fxJson = "{\"result\":\"success\",\"rates\":{\"USD\":0.026,\"EUR\":0.024,\"GBP\":0.020}}";
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(fxJson, Encoding.UTF8, "application/json")
            });
        }

        return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
        {
            Content = new StringContent("{}", Encoding.UTF8, "application/json")
        });
    }
}

public sealed class DiskIsolationGuard : IDisposable
{
    private readonly List<(string Path, byte[]? Content, DateTime? LastWriteTimeUtc, bool Existed)> _snapshots = new();
    private readonly List<string> _createdDirs = new();
    private readonly string _tempDir;
    private bool _disposed;

    public DiskIsolationGuard(string tempDir)
    {
        _tempDir = tempDir;
        Directory.CreateDirectory(_tempDir);

        var localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        var ermayDir = Path.Combine(localAppData, "ErmayMuhasebe");

        SnapshotFile(Path.Combine(localAppData, "display_settings.json"));
        SnapshotFile(Path.Combine(localAppData, "statusbar_settings.json"));
        SnapshotFile(Path.Combine(localAppData, "ermay_cloud_config.json"));
        SnapshotFile(Path.Combine(localAppData, "ErmayRoutes.json"));
        SnapshotFile(Path.Combine(localAppData, "ErmayKanban.json"));
        SnapshotFile(Path.Combine(ermayDir, "theme_settings.json"));
        SnapshotFile(Path.Combine(ermayDir, "notifications_admin.json"));
        SnapshotFile(Path.Combine(ermayDir, "dismissed_alerts_admin.json"));
        SnapshotFile(Path.Combine(ermayDir, "login_settings.txt"));
        SnapshotFile(Path.Combine(ermayDir, ".vault_key"));
        SnapshotFile(Path.Combine(ermayDir, "ermay_device_identity.json"));
        SnapshotFile(Path.Combine(ermayDir, "ermay_local_settings.json"));
        SnapshotFile(Path.Combine(ermayDir, "ermay_cloud_config.json"));
        SnapshotFile(Path.Combine(ermayDir, "company_logo.png"));

        string todayBackupName = $"Ermay_AutoBackup_{DateTime.Now:yyyyMMdd}.json";
        foreach (var cloudDir in BackupService.DetectCloudBackupFolders())
        {
            if (!Directory.Exists(cloudDir))
                _createdDirs.Add(cloudDir);
            SnapshotFile(Path.Combine(cloudDir, todayBackupName));
        }
    }

    private void SnapshotFile(string path)
    {
        try
        {
            if (File.Exists(path))
                _snapshots.Add((path, File.ReadAllBytes(path), File.GetLastWriteTimeUtc(path), true));
            else
                _snapshots.Add((path, null, null, false));
        }
        catch { }
    }

    public void Dispose()
    {
        if (_disposed) return;
        _disposed = true;

        foreach (var (path, content, lastWriteTimeUtc, existed) in _snapshots)
        {
            try
            {
                if (existed && content != null)
                {
                    if (File.Exists(path) && File.ReadAllBytes(path).AsSpan().SequenceEqual(content))
                    {
                        if (lastWriteTimeUtc.HasValue && File.GetLastWriteTimeUtc(path) != lastWriteTimeUtc.Value)
                            File.SetLastWriteTimeUtc(path, lastWriteTimeUtc.Value);
                        continue;
                    }
                    var dir = Path.GetDirectoryName(path);
                    if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
                    File.WriteAllBytes(path, content);
                    if (lastWriteTimeUtc.HasValue)
                        File.SetLastWriteTimeUtc(path, lastWriteTimeUtc.Value);
                }
                else if (!existed && File.Exists(path))
                {
                    File.Delete(path);
                }
            }
            catch { }
        }

        foreach (var dir in _createdDirs)
        {
            try
            {
                if (Directory.Exists(dir) && !Directory.EnumerateFileSystemEntries(dir).Any())
                    Directory.Delete(dir, false);
            }
            catch { }
        }

        try
        {
            if (Directory.Exists(_tempDir))
                Directory.Delete(_tempDir, recursive: true);
        }
        catch { }
    }
}

public class TestableRaporListViewModel : AVM.RaporListViewModel
{
    public byte[]? LastOpenedBytes { get; private set; }
    public string? LastOpenedFileName { get; private set; }
    public byte[]? LastPrintedBytes { get; private set; }
    public string? LastPrintedFileName { get; private set; }

    public TestableRaporListViewModel(IUnitOfWork uow, IPdfService pdfService) : base(uow, pdfService)
    {
    }

    protected override Task HandleFileOpenAsync(byte[] content, string fileName)
    {
        LastOpenedBytes = content;
        LastOpenedFileName = fileName;
        return Task.CompletedTask;
    }

    protected override Task HandleFilePrintAsync(byte[] content, string fileName)
    {
        LastPrintedBytes = content;
        LastPrintedFileName = fileName;
        return Task.CompletedTask;
    }
}

public class TestableFaturaDetayViewModel : AVM.FaturaDetayViewModel
{
    public byte[]? LastOpenedBytes { get; private set; }
    public string? LastOpenedFileName { get; private set; }

    public TestableFaturaDetayViewModel(IUnitOfWork uow, IPdfService pdfService, Models.CariKart? cari, string tur)
        : base(uow, pdfService, cari, tur)
    {
    }

    public TestableFaturaDetayViewModel(IUnitOfWork uow, IPdfService pdfService, Models.CariKart? cari, Models.Fatura fatura, List<Models.FaturaDetay> detaylar)
        : base(uow, pdfService, cari, fatura, detaylar)
    {
    }

    protected override Task HandleFileOpenAsync(byte[] content, string fileName)
    {
        LastOpenedBytes = content;
        LastOpenedFileName = fileName;
        return Task.CompletedTask;
    }
}

public abstract class HeadlessTestBase : IAsyncLifetime, IDisposable
{
    protected readonly string TempAppDataDir;
    protected readonly DiskIsolationGuard _diskGuard;
    protected readonly StubOfflineHttpMessageHandler _httpHandler;
    protected readonly IServiceProvider _serviceProvider;
    protected readonly FakeSupabaseDataClient _supabaseClient;
    protected readonly ILocalSettingsService _settingsService;
    protected readonly IUnitOfWork _uow;
    protected readonly TestFileService _testFileService;
    protected readonly IPdfService _pdfService;

    private AVM.MainViewModel? _createdMainVm;
    private IServiceProvider? _originalAppServices;
    private bool _appServicesSwapped;
    private readonly List<AVM.SettingsViewModel> _createdSettingsVms = new();
    private readonly object _settingsVmsLock = new();
    private bool _disposed;

    protected HeadlessTestBase()
    {
        TempAppDataDir = Path.Combine(Path.GetTempPath(), "ErmayHeadlessTests", Guid.NewGuid().ToString("N"));
        _diskGuard = new DiskIsolationGuard(TempAppDataDir);

        var services = new ServiceCollection();

        _httpHandler = new StubOfflineHttpMessageHandler();
        services.AddSingleton<HttpClient>(_ => new HttpClient(_httpHandler));

        var yearContext = new YearContext();
        services.AddSingleton<IYearContext>(yearContext);

        _settingsService = new LocalSettingsService(TempAppDataDir);
        services.AddSingleton<ILocalSettingsService>(_settingsService);

        _supabaseClient = new FakeSupabaseDataClient();
        services.AddSingleton<ISupabaseDataClient>(_supabaseClient);
        services.AddSingleton<IConnectivityService, SupabaseConnectivityServiceAdapter>();

        var dataProvider = new SupabaseDataProvider(_supabaseClient, _settingsService, yearContext);
        services.AddSingleton<IDataProvider>(dataProvider);
        _uow = dataProvider;
        services.AddSingleton<IUnitOfWork>(_uow);

        _testFileService = new TestFileService();
        services.AddSingleton<IFileService>(_testFileService);

        _pdfService = new PdfService(_testFileService);
        services.AddSingleton<IPdfService>(_pdfService);
        services.AddSingleton<PdfService>((PdfService)_pdfService);

        services.AddSingleton<IExcelService, ErmayMuhasebe.Avalonia.Services.ExcelService>();
        services.AddSingleton<ExternalApiService>();
        services.AddSingleton<ThemeService>();
        services.AddSingleton<DisplayService>();
        services.AddSingleton<IFinansService, SupabaseFinansService>();
        services.AddSingleton<StatusBarService>();
        services.AddSingleton<DovizService>();
        services.AddSingleton<BackupService>();
        services.AddSingleton<SessionService>();
        services.AddSingleton<ShareService>();
        services.AddSingleton<YearRolloverService>();
        services.AddSingleton<IAppUpdateService, SupabaseAppUpdateService>();

        // ViewModels
        services.AddSingleton<AVM.MainViewModel>(sp =>
        {
            _createdMainVm = new AVM.MainViewModel(
                sp,
                sp.GetRequiredService<DisplayService>(),
                sp.GetRequiredService<IUnitOfWork>(),
                sp.GetRequiredService<ThemeService>(),
                sp.GetRequiredService<StatusBarService>(),
                sp.GetRequiredService<DovizService>());
            StopPrivateTimer(_createdMainVm, "_liveUpdateTimer");
            return _createdMainVm;
        });
        services.AddSingleton<AVM.DashboardViewModel>(sp => new AVM.DashboardViewModel(
            sp.GetRequiredService<IUnitOfWork>(),
            sp.GetRequiredService<ThemeService>(),
            sp.GetRequiredService<IPdfService>(),
            sp.GetRequiredService<IYearContext>(),
            disableAutoRefresh: true));
        services.AddTransient<AVM.CariListViewModel>();
        services.AddTransient<AVM.MusteriTakipViewModel>();
        services.AddTransient<AVM.StokListViewModel>();
        services.AddTransient<AVM.FaturaListViewModel>();
        services.AddTransient<AVM.BankaListViewModel>();
        services.AddTransient<AVM.RaporListViewModel>();
        services.AddTransient<AVM.SiparisListViewModel>();
        services.AddTransient<AVM.TeklifListViewModel>();
        services.AddTransient<SVM.PortfoyListViewModel>();
        services.AddTransient<AVM.SettingsViewModel>(sp =>
        {
            var vm = ActivatorUtilities.CreateInstance<AVM.SettingsViewModel>(sp);
            lock (_settingsVmsLock)
            {
                _createdSettingsVms.Add(vm);
            }
            return vm;
        });
        services.AddTransient<AVM.KasaDetayViewModel>();
        services.AddTransient<SVM.KasaDetayViewModel>(sp => sp.GetRequiredService<AVM.KasaDetayViewModel>());
        services.AddTransient<AVM.CekSenetListViewModel>();
        services.AddTransient<SVM.CekSenetListViewModel>(sp => sp.GetRequiredService<AVM.CekSenetListViewModel>());
        services.AddTransient<AVM.VadeTakipViewModel>(sp => new AVM.VadeTakipViewModel(
            sp.GetRequiredService<IUnitOfWork>(),
            sp.GetRequiredService<IExcelService>(),
            sp.GetRequiredService<IPdfService>(),
            sp.GetRequiredService<IFileService>(),
            disableAutoRefresh: true));
        services.AddTransient<AVM.FinansDashboardViewModel>(sp => new AVM.FinansDashboardViewModel(sp.GetRequiredService<IUnitOfWork>()) { DisableAutoRefresh = true });
        services.AddTransient<SVM.FinansDashboardViewModel>(sp => sp.GetRequiredService<AVM.FinansDashboardViewModel>());
        services.AddTransient<SVM.FinansViewModel>();
        services.AddTransient<AVM.KasaListViewModel>();
        services.AddTransient<SVM.KasaListViewModel>(sp => sp.GetRequiredService<AVM.KasaListViewModel>());
        services.AddTransient<AVM.KrediKartiListViewModel>();
        services.AddTransient<SVM.KrediKartiListViewModel>(sp => sp.GetRequiredService<AVM.KrediKartiListViewModel>());
        services.AddTransient<AVM.EFTListViewModel>();
        services.AddTransient<SVM.EFTListViewModel>(sp => sp.GetRequiredService<AVM.EFTListViewModel>());
        services.AddTransient<AVM.StokSayimViewModel>();
        services.AddTransient<AVM.HedefTakipViewModel>();
        services.AddTransient<AVM.HaftalikHedefTakipViewModel>();
        services.AddTransient<AVM.ToolsViewModel>();
        services.AddTransient<AVM.TopluFiyatViewModel>();
        services.AddTransient<AVM.DbBakimViewModel>();
        services.AddTransient<AVM.BarkodTasarimViewModel>();
        services.AddTransient<AVM.BelgeArsivViewModel>();
        services.AddTransient<SVM.DovizOtomasyonViewModel>();
        services.AddTransient<AVM.OptimalFiyatViewModel>();
        services.AddTransient<AVM.UrunBirlestirmeViewModel>();
        services.AddTransient<AVM.CariBirlestirmeViewModel>();
        services.AddTransient<AVM.StokGrupDuzenleViewModel>();
        services.AddTransient<AVM.GecikmeFaiziViewModel>();
        services.AddTransient<AVM.DovizDonusturucuViewModel>();
        services.AddTransient<SVM.CekRiskAnalizViewModel>();
        services.AddTransient<AVM.ButcePlanlamaViewModel>();
        services.AddTransient<SVM.ButcePlanlamaViewModel>(sp => sp.GetRequiredService<AVM.ButcePlanlamaViewModel>());
        services.AddTransient<SVM.MusteriLimitViewModel>();
        services.AddTransient<AVM.BorcHatirlaticiViewModel>();
        services.AddTransient<AVM.TeklifSiparisViewModel>();
        services.AddTransient<AVM.RotaPlanlamaViewModel>();
        services.AddTransient<AVM.FiyatListesiViewModel>();
        services.AddTransient<AVM.EvrakNoDuzenleViewModel>();
        services.AddTransient<AVM.VeriTemizlikViewModel>();
        services.AddTransient<AVM.KanbanViewModel>();
        services.AddTransient<AVM.SistemSaglikViewModel>();
        services.AddTransient<AVM.KisayolTusuViewModel>();
        services.AddTransient<AVM.MaliyetHesaplamaViewModel>();
        services.AddTransient<AVM.KarZararHaritasiViewModel>();

        _serviceProvider = services.BuildServiceProvider();
        AttachTestServicesToApp();
    }

    private void AttachTestServicesToApp()
    {
        if (global::Avalonia.Application.Current is App app)
        {
            if (!_appServicesSwapped)
            {
                _originalAppServices = app.Services;
                _appServicesSwapped = true;
            }
            typeof(App).GetProperty(nameof(App.Services))?.SetValue(app, _serviceProvider);
        }
    }

    protected async Task LoginAsAdminAsync(AVM.MainViewModel mainVm)
    {
        mainVm.LoginViewModel!.Username = "admin";
        mainVm.LoginViewModel.Password = "123";
        await mainVm.LoginViewModel.LoginCommand.ExecuteAsync(null);
        if (mainVm.YearSelectionViewModel != null)
        {
            await mainVm.YearSelectionViewModel.LoadCloudYearsAsync();
            if (mainVm.YearSelectionViewModel.SelectedYear == null)
            {
                mainVm.YearSelectionViewModel.NewYearToCreateText = DateTime.Now.Year.ToString();
                await mainVm.YearSelectionViewModel.CreateNewYearCommand.ExecuteAsync(null);
            }
            else
            {
                await mainVm.YearSelectionViewModel.SelectYearCommand.ExecuteAsync(null);
            }
        }
    }

    private void StopBackgroundTimers()
    {
        try
        {
            if (_createdMainVm != null)
            {
                StopPrivateTimer(_createdMainVm, "_liveUpdateTimer");
                StopPrivateTimer(_createdMainVm, "_cronTimer");
            }
        }
        catch { }

        try
        {
            var session = _serviceProvider.GetService<SessionService>();
            session?.Stop();
        }
        catch { }
    }

    private static void StopPrivateTimer(object target, string fieldName)
    {
        var field = target.GetType().GetField(fieldName, BindingFlags.Instance | BindingFlags.NonPublic);
        if (field?.GetValue(target) is DispatcherTimer timer)
        {
            timer.Stop();
        }
    }

    public virtual Task InitializeAsync()
    {
        AttachTestServicesToApp();
        CommunityToolkit.Mvvm.Messaging.WeakReferenceMessenger.Default.Reset();
        return Task.CompletedTask;
    }

    public virtual async Task DisposeAsync()
    {
        await CleanupAsync().ConfigureAwait(false);
    }

    public virtual void Dispose()
    {
        CleanupAsync().GetAwaiter().GetResult();
    }

    private async Task CleanupAsync()
    {
        if (_disposed) return;
        _disposed = true;

        try
        {
            if (_createdMainVm != null)
            {
                _createdMainVm.IsAuthenticated = false;
                var cronField = _createdMainVm.GetType().GetField("_cronTimer", BindingFlags.Instance | BindingFlags.NonPublic);
                if (cronField?.GetValue(_createdMainVm) != null)
                {
                    string backupDir = Path.Combine(TempAppDataDir, "Backups");
                    string expectedBackup = Path.Combine(backupDir, $"Ermay_AutoBackup_{DateTime.Now:yyyyMMdd}.json");
                    var cloudDirs = BackupService.DetectCloudBackupFolders().ToList();
                    var sw = System.Diagnostics.Stopwatch.StartNew();
                    while (sw.ElapsedMilliseconds < 3000)
                    {
                        bool backupExists = File.Exists(expectedBackup);
                        bool anyTmpInBackup = Directory.Exists(backupDir) &&
                            Directory.EnumerateFiles(backupDir, "*.tmp").Any();
                        bool anyTmpInCloud = cloudDirs.Any(d =>
                            Directory.Exists(d) && Directory.EnumerateFiles(d, "*.tmp").Any());
                        if (backupExists && !anyTmpInBackup && !anyTmpInCloud)
                            break;
                        await Task.Delay(25).ConfigureAwait(false);
                    }
                    await Task.Delay(100).ConfigureAwait(false);
                }
            }
        }
        catch { }

        try
        {
            List<AVM.SettingsViewModel> settingsVms;
            lock (_settingsVmsLock)
            {
                settingsVms = _createdSettingsVms.ToList();
            }

            if (OperatingSystem.IsWindows() && settingsVms.Count > 0)
            {
                var sw = System.Diagnostics.Stopwatch.StartNew();
                while (sw.ElapsedMilliseconds < 2000)
                {
                    if (settingsVms.All(vm => vm.PrinterList.Count > 0 && !string.IsNullOrEmpty(vm.SelectedPrinter)))
                        break;
                    await Task.Delay(25).ConfigureAwait(false);
                }
            }
        }
        catch { }

        StopBackgroundTimers();
        CommunityToolkit.Mvvm.Messaging.WeakReferenceMessenger.Default.Reset();

        try
        {
            if (_appServicesSwapped && global::Avalonia.Application.Current is App app)
            {
                typeof(App).GetProperty(nameof(App.Services))?.SetValue(app, _originalAppServices);
                _appServicesSwapped = false;
            }
        }
        catch { }

        try { (_serviceProvider as IDisposable)?.Dispose(); } catch { }
        _diskGuard.Dispose();
    }
}
