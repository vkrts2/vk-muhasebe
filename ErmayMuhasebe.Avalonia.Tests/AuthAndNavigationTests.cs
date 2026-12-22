using System;
using System.Threading.Tasks;
using Microsoft.Extensions.DependencyInjection;
using Avalonia.Headless.XUnit;
using Xunit;
using ErmayMuhasebe.Avalonia.ViewModels;

namespace ErmayMuhasebe.Avalonia.Tests;

public class AuthAndNavigationTests : HeadlessTestBase
{

    [Fact]
    public async Task DashboardViewModel_Can_Be_Accessed_And_Created_From_Background_Thread()
    {
        // Act: Run from a ThreadPool background thread
        await Task.Run(() =>
        {
            var uow = _serviceProvider.GetRequiredService<ErmayMuhasebe.Repositories.IUnitOfWork>();
            var themeService = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.ThemeService>();
            var pdfService = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.IPdfService>();
            var yearContext = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.IYearContext>();

            var vm = new DashboardViewModel(uow, themeService, pdfService, yearContext, disableAutoRefresh: true);
            Assert.NotNull(vm);
            Assert.NotNull(vm.NetColorBrush);
            Assert.NotNull(vm.GoalProgressBrush);
        });
    }

    [AvaloniaFact]
    public async Task Admin_Login_With_Valid_Credentials_Succeeds_And_Navigates_To_MainView()
    {
        // 1. Arrange
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();
        Assert.False(mainVm.IsAuthenticated);
        Assert.NotNull(mainVm.LoginViewModel);
        Assert.Same(mainVm.LoginViewModel, mainVm.ActiveAuthView);

        // 2. Act (Kullanıcı son kullanıcı gibi kullanıcı adı ve şifresini yazar)
        mainVm.LoginViewModel.Username = "admin";
        mainVm.LoginViewModel.Password = "123";

        // Giriş butonuna tıklar -> Mali Yıl Seçimi ekranı mutlaka açılmalı (otomatik geçilmemeli)
        await mainVm.LoginViewModel.LoginCommand.ExecuteAsync(null);
        Assert.NotNull(mainVm.YearSelectionViewModel);
        Assert.Same(mainVm.YearSelectionViewModel, mainVm.ActiveAuthView);
        Assert.False(mainVm.IsAuthenticated, "Yıl seçilmeden ana ekrana geçilmemeli.");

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

        // 3. Assert (Yıl seçildikten sonra giriş başarılı olmalı, ana sayfa açılmalı)
        Assert.True(mainVm.IsAuthenticated, "Kullanıcı doğrulanmış olmalı.");
        Assert.Same(mainVm, mainVm.ActiveAuthView);
        Assert.Equal("admin", mainVm.CurrentUserName);
        Assert.NotNull(mainVm.SelectedMenuItem);
        Assert.Equal("Ana Menü", mainVm.SelectedMenuItem.Name);
        Assert.NotNull(mainVm.CurrentPage);
        Assert.IsType<DashboardViewModel>(mainVm.CurrentPage);
        var viewLocator = new ViewLocator();
        var control = viewLocator.Build(mainVm.CurrentPage);
        Assert.NotNull(control);
        Assert.IsType<ErmayMuhasebe.Avalonia.Views.DashboardView>(control);
    }

    [AvaloniaFact]
    public async Task Invalid_Password_Shows_Error_And_Stays_Unauthenticated()
    {
        // 1. Arrange
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();

        // 2. Act
        mainVm.LoginViewModel!.Username = "admin";
        mainVm.LoginViewModel.Password = "yanlis_sifre_999";

        await mainVm.LoginViewModel.LoginCommand.ExecuteAsync(null);

        // 3. Assert
        Assert.False(mainVm.IsAuthenticated, "Giriş başarısız olmalı.");
        Assert.NotEmpty(mainVm.LoginViewModel.ErrorMessage);
        Assert.Contains("Hatalı", mainVm.LoginViewModel.ErrorMessage);
    }

    [AvaloniaFact]
    public async Task All_14_Left_Menu_Items_Navigate_To_Correct_ViewModels()
    {
        // 1. Arrange & Login
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();
        mainVm.LoginViewModel!.Username = "admin";
        mainVm.LoginViewModel.Password = "123";
        await mainVm.LoginViewModel.LoginCommand.ExecuteAsync(null);
        Assert.NotNull(mainVm.YearSelectionViewModel);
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
        Assert.True(mainVm.IsAuthenticated);

        // 2. Act & Assert: Sol menüdeki 14 modülün tamamında tek tek gezin
        Assert.Equal(14, mainVm.MenuItems.Count);

        foreach (var item in mainVm.MenuItems)
        {
            if (item.IsHeader) continue;

            mainVm.SelectedMenuItem = item;

            Assert.NotNull(mainVm.CurrentPage);
            Assert.Equal(item.ModelType, mainVm.CurrentPage.GetType());
        }
    }

    [AvaloniaFact]
    public async Task Logout_Resets_Authentication_And_Navigates_To_LoginView()
    {
        // 1. Login
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();
        mainVm.LoginViewModel!.Username = "admin";
        mainVm.LoginViewModel.Password = "123";
        await mainVm.LoginViewModel.LoginCommand.ExecuteAsync(null);
        Assert.NotNull(mainVm.YearSelectionViewModel);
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
        Assert.True(mainVm.IsAuthenticated);

        // 2. Logout
        mainVm.LogoutCommand.Execute(null);

        // 3. Assert
        Assert.False(mainVm.IsAuthenticated);
        Assert.Same(mainVm.LoginViewModel, mainVm.ActiveAuthView);
    }

    [AvaloniaFact]
    public void LoginViewModel_RememberMe_Google_Credentials_Saved_And_Loaded()
    {
        var credPath = System.IO.Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ErmayMuhasebe",
            "login_settings.txt");
        string? backupContent = System.IO.File.Exists(credPath) ? System.IO.File.ReadAllText(credPath) : null;
        try
        {
            if (System.IO.File.Exists(credPath)) System.IO.File.Delete(credPath);

            var supabase = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.ISupabaseDataClient>();
            var settings = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.ILocalSettingsService>();
            var uow = _serviceProvider.GetRequiredService<ErmayMuhasebe.Repositories.IUnitOfWork>();
            string? loggedUser = null;
            var vm = new LoginViewModel(supabase, settings, uow, u => loggedUser = u);

            vm.RememberMe = true;
            vm.SaveGoogleCredentials("test_google_user", "test@gmail.com");

            // İkinci bir VM başlatıldığında kayıtlı Google oturumunu hatırlar
            var vm2 = new LoginViewModel(supabase, settings, uow, u => loggedUser = u);
            Assert.True(vm2.RememberMe);
            Assert.Equal("test_google_user", vm2.Username);

            // Beni Hatırla kapatıldığında ayar dosyasını temizler
            vm2.RememberMe = false;
            credPath = System.IO.Path.Combine(
                Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
                "ErmayMuhasebe",
                "login_settings.txt");
            Assert.False(System.IO.File.Exists(credPath));
        }
        finally
        {
            if (backupContent != null)
            {
                var dir = System.IO.Path.GetDirectoryName(credPath);
                if (!string.IsNullOrEmpty(dir)) System.IO.Directory.CreateDirectory(dir);
                System.IO.File.WriteAllText(credPath, backupContent);
            }
            else if (System.IO.File.Exists(credPath))
            {
                System.IO.File.Delete(credPath);
            }
        }
    }
}
