using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using Avalonia.Controls;
using Avalonia.Data.Converters;
using Avalonia.Headless.XUnit;
using Avalonia.LogicalTree;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using Avalonia.Threading;
using Avalonia.VisualTree;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Avalonia.Converters;
using ErmayMuhasebe.Avalonia.Messages;
using ErmayMuhasebe.Avalonia.Services;
using ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Avalonia.Views;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories.DataProviders;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using Xunit;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;
using SVM = ErmayMuhasebe.Shared.ViewModels;

namespace ErmayMuhasebe.Avalonia.Tests;

public class UiBindingsAndSettingsTests : HeadlessTestBase
{
    private sealed class TrackingConfirmationFileService : IFileService
    {
        private readonly Func<string, string, bool> _onConfirm;
        public List<(string Title, string Message)> Confirmations { get; } = new();

        public TrackingConfirmationFileService(Func<string, string, bool> onConfirm)
        {
            _onConfirm = onConfirm;
        }

        public Task SaveAndOpenFileAsync(string fileName, byte[] content, string contentType) => Task.CompletedTask;
        public Task SaveFileAsync(string fileName, byte[] content) => Task.CompletedTask;
        public Task<IFileWrapper?> OpenFilePickerAsync(string title, string[] extensions) => Task.FromResult<IFileWrapper?>(null);
        public Task<string?> SaveFilePickerAsync(string title, string defaultFileName, string extension) =>
            Task.FromResult<string?>(Path.Combine(Path.GetTempPath(), defaultFileName));
        public Task<string?> OpenFolderPickerAsync(string title) => Task.FromResult<string?>(Path.GetTempPath());

        public Task<bool> ShowConfirmationAsync(string title, string message)
        {
            Confirmations.Add((title, message));
            return Task.FromResult(_onConfirm(title, message));
        }
    }

    private AVM.SettingsViewModel CreateSettingsViewModel(IFileService? fileServiceOverride = null)
    {
        return new AVM.SettingsViewModel(
            _serviceProvider.GetRequiredService<BackupService>(),
            _serviceProvider.GetRequiredService<ThemeService>(),
            _serviceProvider.GetRequiredService<DisplayService>(),
            _uow,
            _serviceProvider.GetRequiredService<ExternalApiService>(),
            _serviceProvider.GetRequiredService<IYearContext>(),
            _serviceProvider.GetRequiredService<IDataProvider>(),
            _serviceProvider.GetRequiredService<StatusBarService>(),
            fileServiceOverride ?? _testFileService,
            _supabaseClient,
            _settingsService,
            _serviceProvider.GetRequiredService<YearRolloverService>());
    }

    [AvaloniaFact]
    public async Task SettingsView_FactoryReset_WithEmptyOrInvalidPassword_SetsExactErrorMessage_AndDoesNotReset()
    {
        const string expectedError = "Fabrika ayarlarına dönmek için geçerli Onay Şifresini veya Yönetici Şifresini girmelisiniz.";
        var trackingFileService = new TrackingConfirmationFileService((_, _) => true);
        var vm = CreateSettingsViewModel(trackingFileService);
        vm.CurrentCategory = vm.Categories.First(c => c.Id == "advanced");

        var view = new SettingsView { DataContext = vm };
        _ = new Window { Content = view };

        try
        {
            Dispatcher.UIThread.RunJobs();

            var resetTextBox = view.GetLogicalDescendants()
                .OfType<TextBox>()
                .FirstOrDefault(tb => tb.Watermark == "Kurulum onay şifresini veya yönetici şifresini girin");
            Assert.NotNull(resetTextBox);

            var factoryResetButton = view.GetLogicalDescendants()
                .OfType<Button>()
                .FirstOrDefault(b => ReferenceEquals(b.Command, vm.FactoryResetCommand));
            Assert.NotNull(factoryResetButton);

            // Empty password
            resetTextBox!.Text = "";
            Dispatcher.UIThread.RunJobs();
            Assert.Equal("", vm.ResetPassword);

            await vm.FactoryResetCommand.ExecuteAsync(null);
            Assert.Equal(expectedError, vm.ErrorMessage);
            Assert.False(vm.IsBusy);
            Assert.Empty(trackingFileService.Confirmations);

            // Invalid password via TextBox two-way binding
            resetTextBox.Text = "gecersiz_sifre_999";
            Dispatcher.UIThread.RunJobs();
            Assert.Equal("gecersiz_sifre_999", vm.ResetPassword);

            await vm.FactoryResetCommand.ExecuteAsync(null);
            Assert.Equal(expectedError, vm.ErrorMessage);
            Assert.False(vm.IsBusy);
            Assert.Empty(trackingFileService.Confirmations);
        }
        finally
        {
            AppLifecycleState.IsResetting = false;
        }
    }

    [AvaloniaFact]
    public async Task SettingsView_FactoryReset_WithValidApprovalOrAdminPassword_SucceedsAndLogsOut()
    {
        // Isolated TempAppDataDir is verified via _settingsService.AppDataDirectory
        Assert.Equal(TempAppDataDir, _settingsService.AppDataDirectory);

        var trackingFileService = new TrackingConfirmationFileService((title, _) =>
            title == "Fabrika Ayarlarına Dön"); // Confirm reset, skip backup prompt

        var logoutCount = 0;
        var recipient = new object();
        WeakReferenceMessenger.Default.Register<object, LogoutMessage>(recipient, (_, _) => logoutCount++);

        try
        {
            // Case 1: Admin user password ("123") from seeded kullanicilar
            var vmAdmin = CreateSettingsViewModel(trackingFileService);
            vmAdmin.ResetPassword = "123";
            await vmAdmin.FactoryResetCommand.ExecuteAsync(null);

            Assert.Equal(string.Empty, vmAdmin.ErrorMessage);
            Assert.Equal("Sistem yerel önbelleği sıfırlandı ve oturum kapatıldı.", vmAdmin.SuccessMessage);
            Assert.Equal(1, logoutCount);
            Assert.Contains(trackingFileService.Confirmations, c => c.Title == "Fabrika Ayarlarına Dön");

            AppLifecycleState.IsResetting = false;

            // Case 2: setup_config.json FactoryResetPassword inside isolated TempAppDataDir
            var setupConfigPath = Path.Combine(TempAppDataDir, "setup_config.json");
            var setupJson = JsonSerializer.Serialize(new
            {
                FactoryResetPassword = AuthService.Encrypt("OnaySifre2026!")
            });
            await File.WriteAllTextAsync(setupConfigPath, setupJson);

            var vmApproval = CreateSettingsViewModel(trackingFileService);
            vmApproval.ResetPassword = "OnaySifre2026!";
            await vmApproval.FactoryResetCommand.ExecuteAsync(null);

            Assert.Equal(string.Empty, vmApproval.ErrorMessage);
            Assert.Equal("Sistem yerel önbelleği sıfırlandı ve oturum kapatıldı.", vmApproval.SuccessMessage);
            Assert.Equal(2, logoutCount);

            AppLifecycleState.IsResetting = false;

            // Case 3: FirmaProfili.FactoryResetPassword persisted in database
            File.Delete(setupConfigPath);
            var profil = await _uow.GetFirmaProfiliAsync();
            profil.FactoryResetPassword = "FirmaOnay2026!";
            await _uow.SaveFirmaProfiliAsync(profil);

            var vmProfil = CreateSettingsViewModel(trackingFileService);
            vmProfil.ResetPassword = "FirmaOnay2026!";
            await vmProfil.FactoryResetCommand.ExecuteAsync(null);

            Assert.Equal(string.Empty, vmProfil.ErrorMessage);
            Assert.Equal("Sistem yerel önbelleği sıfırlandı ve oturum kapatıldı.", vmProfil.SuccessMessage);
            Assert.Equal(3, logoutCount);
        }
        finally
        {
            WeakReferenceMessenger.Default.UnregisterAll(recipient);
            AppLifecycleState.IsResetting = false;
        }
    }

    [AvaloniaFact]
    public async Task SettingsView_Commands_SaveStartingYear_OpenRecycleBin_And_UserPasswordVerificationPanel_Work()
    {
        var vm = CreateSettingsViewModel();
        vm.IsAdmin = true;
        var view = new SettingsView { DataContext = vm };
        _ = new Window { Content = view };

        Dispatcher.UIThread.RunJobs();

        // Verify logical tree controls exist across relevant SettingsView sections
        var resetBox = view.GetLogicalDescendants()
            .OfType<TextBox>()
            .FirstOrDefault(tb => tb.Watermark == "Kurulum onay şifresini veya yönetici şifresini girin");
        Assert.NotNull(resetBox);

        var saveStartingYearBtn = view.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, vm.SaveStartingYearCommand));
        Assert.NotNull(saveStartingYearBtn);

        var openRecycleBinBtn = view.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, vm.OpenRecycleBinCommand));
        Assert.NotNull(openRecycleBinBtn);

        var sendFactoryTelegramBtn = view.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, vm.SendFactoryResetCodeViaTelegramCommand));
        Assert.NotNull(sendFactoryTelegramBtn);

        var sendUserEmailBtn = view.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, vm.SendUserPasswordCodeViaEmailCommand));
        Assert.NotNull(sendUserEmailBtn);

        var sendUserTelegramBtn = view.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, vm.SendUserPasswordCodeViaTelegramCommand));
        Assert.NotNull(sendUserTelegramBtn);

        var confirmUserPassBtn = view.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, vm.ConfirmUserPasswordChangeCommand));
        Assert.NotNull(confirmUserPassBtn);

        var verificationCodeBox = view.GetLogicalDescendants()
            .OfType<TextBox>()
            .FirstOrDefault(tb => tb.Watermark == "6 Haneli Doğrulama Kodu");
        Assert.NotNull(verificationCodeBox);

        // 1. SaveStartingYearCommand persists StartingYear
        vm.StartingYear = 2028;
        await vm.SaveStartingYearCommand.ExecuteAsync(null);
        Assert.Equal("Başlangıç yılı başarıyla kaydedildi.", vm.SuccessMessage);
        var savedProfil = await _uow.GetFirmaProfiliAsync();
        Assert.Equal(2028, savedProfil.StartingYear);

        // 2. OpenRecycleBinCommand toggles ShowRecycleBin
        Assert.False(vm.ShowRecycleBin);
        await vm.OpenRecycleBinCommand.ExecuteAsync(null);
        Assert.True(vm.ShowRecycleBin);
        await vm.OpenRecycleBinCommand.ExecuteAsync(null);
        Assert.False(vm.ShowRecycleBin);

        // 3. UpdateUserPasswordCommand opens ShowUserPasswordVerificationPanel
        vm.CurrentCategory = vm.Categories.First(c => c.Id == "security");
        Dispatcher.UIThread.RunJobs();

        var targetUser = new User { Username = "testpersonel", Email = "test@ermay.local", Role = "Operatör" };
        await vm.UpdateUserPasswordCommand.ExecuteAsync(targetUser);
        Dispatcher.UIThread.RunJobs();

        Assert.True(vm.ShowUserPasswordVerificationPanel);
        Assert.Equal("testpersonel", vm.PendingPasswordUsername);
        Assert.False(vm.IsUserPasswordCodeSent);

        var panelHeader = view.GetLogicalDescendants()
            .OfType<TextBlock>()
            .FirstOrDefault(tb => tb.Text == "Kullanıcı Şifre Sıfırlama Doğrulaması");
        Assert.NotNull(panelHeader);
        var panelBorder = panelHeader!.GetLogicalAncestors().OfType<Border>().FirstOrDefault();
        Assert.NotNull(panelBorder);
        Assert.True(panelBorder!.IsVisible);
    }

    [AvaloniaFact]
    public async Task DetailAndToolViews_AllFixedBindingsAndCommands_Work()
    {
        // 1. SiparisDetayView back button -> CancelCommand -> RequestClose
        var siparisVm = new AVM.SiparisDetayViewModel(_uow, null);
        var siparisView = new SiparisDetayView { DataContext = siparisVm };
        _ = new Window { Content = siparisView };
        bool siparisClosed = false;
        siparisVm.RequestClose += () => siparisClosed = true;
        Dispatcher.UIThread.RunJobs();

        var siparisBackBtn = siparisView.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, siparisVm.CancelCommand));
        Assert.NotNull(siparisBackBtn);
        siparisBackBtn!.Command!.Execute(siparisBackBtn.CommandParameter);
        Assert.True(siparisClosed);

        // 2. TeklifDetayView back button -> CancelCommand -> RequestClose
        var teklifVm = new AVM.TeklifDetayViewModel(_uow, null);
        var teklifView = new TeklifDetayView { DataContext = teklifVm };
        _ = new Window { Content = teklifView };
        bool teklifClosed = false;
        teklifVm.RequestClose += () => teklifClosed = true;
        Dispatcher.UIThread.RunJobs();

        var teklifBackBtn = teklifView.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, teklifVm.CancelCommand));
        Assert.NotNull(teklifBackBtn);
        teklifBackBtn!.Command!.Execute(teklifBackBtn.CommandParameter);
        Assert.True(teklifClosed);

        // 3. FaturaDetayView '+' button -> GenerateNewFaturaNoCommand & SuccessMessage TextBlock
        var faturaVm = new AVM.FaturaDetayViewModel(_uow, _pdfService, null, "Satış");
        var faturaView = new FaturaDetayView { DataContext = faturaVm };
        _ = new Window { Content = faturaView };
        Dispatcher.UIThread.RunJobs();

        var plusBtn = faturaView.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => b.Content?.ToString() == "+" && ReferenceEquals(b.Command, faturaVm.GenerateNewFaturaNoCommand));
        Assert.NotNull(plusBtn);

        faturaVm.FaturaNo = "OLD-FATURA-001";
        plusBtn!.Command!.Execute(plusBtn.CommandParameter);
        Assert.NotEqual("OLD-FATURA-001", faturaVm.FaturaNo);
        Assert.Contains("FTR-", faturaVm.FaturaNo);

        faturaVm.SuccessMessage = "Fatura başarıyla kaydedildi.";
        Dispatcher.UIThread.RunJobs();

        var successTextBlock = faturaView.GetLogicalDescendants()
            .OfType<TextBlock>()
            .FirstOrDefault(tb => tb.Text == "Fatura başarıyla kaydedildi.");
        Assert.NotNull(successTextBlock);
        Assert.True(successTextBlock!.IsVisible);

        // 4. RotaPlanlamaView -> PaylasCommand
        var rotaVm = new AVM.RotaPlanlamaViewModel(_testFileService);
        var rotaView = new RotaPlanlamaView { DataContext = rotaVm };
        _ = new Window { Content = rotaView };
        Dispatcher.UIThread.RunJobs();

        var shareBtn = rotaView.GetLogicalDescendants()
            .OfType<Button>()
            .FirstOrDefault(b => ReferenceEquals(b.Command, rotaVm.PaylasCommand));
        Assert.NotNull(shareBtn);

        await rotaVm.PaylasCommand.ExecuteAsync(null);
        Dispatcher.UIThread.RunJobs();

        Assert.True(string.IsNullOrEmpty(rotaVm.ErrorMessage));
        Assert.False(string.IsNullOrWhiteSpace(rotaVm.SuccessMessage));
        Assert.Equal("Rota_Plani.txt", _testFileService.LastSavedFileName);

        // 5. ButcePlanlamaView + DI forwarding (SVM.ButcePlanlamaViewModel -> AVM.ButcePlanlamaViewModel)
        var resolvedSharedButce = _serviceProvider.GetRequiredService<SVM.ButcePlanlamaViewModel>();
        var butceVm = Assert.IsType<AVM.ButcePlanlamaViewModel>(resolvedSharedButce);
        var butceView = new ButcePlanlamaView { DataContext = butceVm };
        _ = new Window { Content = butceView };
        Dispatcher.UIThread.RunJobs();

        Assert.NotNull(butceVm.TrendSeries);
        Assert.NotNull(butceVm.TrendXAxis);

        butceVm.TrendLabels = new List<string> { "Oca", "Şub" };
        butceVm.TrendValuesA = new List<double> { 1000, 2000 };
        butceVm.TrendValuesB = new List<double> { 800, 1500 };
        Dispatcher.UIThread.RunJobs();

        Assert.Equal(2, butceVm.TrendSeries.Length);
        Assert.Single(butceVm.TrendXAxis);
        Assert.NotNull(butceVm.TrendXAxis[0].Labels);
        Assert.Contains("Oca", butceVm.TrendXAxis[0].Labels!);
        Assert.Contains("Şub", butceVm.TrendXAxis[0].Labels!);
    }

    [Fact]
    public async Task All_Brush_Converters_Return_Immutable_Brushes()
    {
        static void AssertAllCasesImmutable(IValueConverter converter, IEnumerable<(object? Value, object? Param)> cases)
        {
            foreach (var (value, param) in cases)
            {
                var result = converter.Convert(value, typeof(IBrush), param, CultureInfo.GetCultureInfo("tr-TR"));
                var brush = Assert.IsAssignableFrom<IBrush>(result);
                Assert.True(
                    brush is ImmutableSolidColorBrush || brush is IImmutableBrush,
                    $"{converter.GetType().Name}.Convert({value}, {param}) returned non-immutable brush {brush.GetType().FullName}");
                Assert.IsNotType<SolidColorBrush>(brush);
            }
        }

        void RunAllConverterAssertions()
        {
            AssertAllCasesImmutable(new BakiyeToStatusBrushConverter(), new (object?, object?)[]
            {
                (-100m, null),
                (100m, null),
                (0m, null),
                (null, null)
            });

            AssertAllCasesImmutable(new BoolToBlueBrushConverter(), new (object?, object?)[]
            {
                (true, null),
                (false, null),
                ("x", "x"),
                ("x", "y")
            });

            AssertAllCasesImmutable(new CariTurToBrushConverter(), new (object?, object?)[]
            {
                ("Alici", null),
                ("Satici", null),
                ("Diğer", null),
                (null, null)
            });

            AssertAllCasesImmutable(new IslemTuruToBrushConverter(), new (object?, object?)[]
            {
                ("Satış", null),
                ("Alış", null),
                ("Tahsilat", null),
                ("Ödeme", null),
                ("Çek", null),
                ("Kredi", null),
                ("Alacak", null),
                ("Borç", null),
                ("Açılış", null),
                ("Diğer", null)
            });

            AssertAllCasesImmutable(CekDurumToColorConverter.Instance, new (object?, object?)[]
            {
                ("Tahsil", null),
                ("Karsiliksiz", null),
                ("Portföyde", null),
                ("Ciro Edildi", null),
                ("İptal", null),
                ("Diğer", null),
                (null, null)
            });

            AssertAllCasesImmutable(EftDurumToColorConverter.Instance, new (object?, object?)[]
            {
                (new EftIslem { YonlendirilenCariId = 1 }, null),
                (new EftIslem { Durum = "İptal" }, null),
                (new EftIslem { IslemTuru = "Ödeme" }, null),
                (new EftIslem { IslemTuru = "Tahsilat" }, null),
                (null, null)
            });

            AssertAllCasesImmutable(new FaturaTurToColorConverter(), new (object?, object?)[]
            {
                ("Satış", null),
                ("Alış", null),
                ("Diğer", null),
                (null, null)
            });

            AssertAllCasesImmutable(ActiveTabBrushConverter.Instance, new (object?, object?)[]
            {
                ("genel", "genel"),
                ("genel", "hareketler"),
                (null, "genel")
            });

            AssertAllCasesImmutable(ActiveTabBorderBrushConverter.Instance, new (object?, object?)[]
            {
                ("genel", "genel"),
                ("genel", "hareketler"),
                (null, "genel")
            });

            AssertAllCasesImmutable(new OrtalamaVadeColorConverter(), new (object?, object?)[]
            {
                (-5, null),
                (3, null),
                (30, null),
                (null, null)
            });

            AssertAllCasesImmutable(new OverdueToColorConverter(), new (object?, object?)[]
            {
                (true, null),
                (false, null),
                (null, null)
            });

            AssertAllCasesImmutable(new VadeIncomingToColorConverter(), new (object?, object?)[]
            {
                (true, "bg"),
                (false, "bg"),
                (true, "fg"),
                (false, "fg"),
                (null, null)
            });
        }

        // Verify on calling thread and on ThreadPool background thread
        RunAllConverterAssertions();
        await Task.Run(RunAllConverterAssertions);
    }
}
