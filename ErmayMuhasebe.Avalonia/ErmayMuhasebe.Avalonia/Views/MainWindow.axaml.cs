using Avalonia.Controls;

namespace ErmayMuhasebe.Avalonia.Views;

public partial class MainWindow : Window
{
    private ErmayMuhasebe.Models.FirmaProfili? _cachedFirmaProfil;
    public ErmayMuhasebe.Models.FirmaProfili? CachedFirmaProfil 
    { 
        get => _cachedFirmaProfil; 
        set => _cachedFirmaProfil = value; 
    }

    public async Task RefreshCachedFirmaProfilAsync()
    {
        try
        {
            var app = global::Avalonia.Application.Current as App;
            var uow = Microsoft.Extensions.DependencyInjection.ServiceProviderServiceExtensions.GetService<ErmayMuhasebe.Repositories.IUnitOfWork>(app?.Services!);
            if (uow != null)
            {
                _cachedFirmaProfil = await uow.GetFirmaProfiliAsync();
            }
        }
        catch { }
    }

    public MainWindow()
    {
        InitializeComponent();
        try
        {
            var uri = new System.Uri("avares://ErmayMuhasebe.Avalonia/Assets/avalonia-logo.ico");
            if (global::Avalonia.Platform.AssetLoader.Exists(uri))
            {
                using var stream = global::Avalonia.Platform.AssetLoader.Open(uri);
                this.Icon = new global::Avalonia.Controls.WindowIcon(stream);
            }
        }
        catch { }

        Loaded += async (s, e) =>
        {
            await RefreshCachedFirmaProfilAsync();
        };

        // Tunneling Escape handler so DataGrid / ListBox cannot swallow ESC before MainWindow navigates back
        this.AddHandler(KeyDownEvent, OnPreviewKeyDown, global::Avalonia.Interactivity.RoutingStrategies.Tunnel);

        Activated += async (s, e) =>
        {
            if (ErmayMuhasebe.Services.AppLifecycleState.IsResetting) return;
            if (DataContext is ErmayMuhasebe.Avalonia.ViewModels.MainViewModel mvm && !mvm.IsAuthenticated) return;
            await RefreshCachedFirmaProfilAsync();

            if ((System.DateTime.UtcNow - _lastWindowActivatedSync).TotalSeconds > 60)
            {
                _lastWindowActivatedSync = System.DateTime.UtcNow;
                try
                {
                    var app = global::Avalonia.Application.Current as App;
                    var uow = Microsoft.Extensions.DependencyInjection.ServiceProviderServiceExtensions.GetService<ErmayMuhasebe.Repositories.IUnitOfWork>(app?.Services!);
                    if (uow != null && !ErmayMuhasebe.Services.AppLifecycleState.IsResetting)
                    {
                        await uow.SyncFromCloudAsync(false);
                    }
                }
                catch { }
            }
        };

        Closing += async (s, e) =>
        {
            if (_isClosingHandled) return;
            e.Cancel = true;
            _isClosingHandled = true;

            try
            {
                var app = global::Avalonia.Application.Current as App;
                var backupService = Microsoft.Extensions.DependencyInjection.ServiceProviderServiceExtensions.GetService<ErmayMuhasebe.Services.BackupService>(app?.Services!);
                if (backupService != null)
                {
                    await backupService.RunClosingBackupAsync();
                }
            }
            catch { }
            finally
            {
                Close();
            }
        };
    }

    private System.DateTime _lastWindowActivatedSync = System.DateTime.MinValue;
    private bool _isClosingHandled = false;

    protected override void OnPointerPressed(global::Avalonia.Input.PointerPressedEventArgs e)
    {
        base.OnPointerPressed(e);

        // Session reset on any click
        var app = global::Avalonia.Application.Current as App;
        var session = Microsoft.Extensions.DependencyInjection.ServiceProviderServiceExtensions.GetService<ErmayMuhasebe.Services.SessionService>(app?.Services!);
        session?.ResetActivity();

        var point = e.GetCurrentPoint(this);
        if (point.Properties.IsLeftButtonPressed && point.Position.Y <= 42 && point.Position.X > 220)
        {
            // Tıklanan görsel bir Button veya ListBoxItem içindeyse pencere sürüklemesini başlatma
            var visual = e.Source as global::Avalonia.Visual;
            bool isInteractiveControl = false;
            while (visual != null)
            {
                if (visual is Button or ListBoxItem or TextBox or ComboBox)
                {
                    isInteractiveControl = true;
                    break;
                }
                visual = global::Avalonia.VisualTree.VisualExtensions.GetVisualParent(visual);
            }

            if (!isInteractiveControl)
            {
                BeginMoveDrag(e);
            }
        }
    }

    private void OnPreviewKeyDown(object? sender, global::Avalonia.Input.KeyEventArgs e)
    {
        if (DataContext is ViewModels.MainViewModel vm && vm.IsAuthenticated)
        {
            // Ctrl+K Hızlı Arama Paleti
            if (e.Key == global::Avalonia.Input.Key.K &&
                e.KeyModifiers.HasFlag(global::Avalonia.Input.KeyModifiers.Control))
            {
                if (vm.IsQuickSearchOpen)
                    vm.CloseQuickSearch();
                else
                    _ = vm.OpenQuickSearchAsync();
                e.Handled = true;
                return;
            }

            if (e.Key == global::Avalonia.Input.Key.Escape)
            {
                // Eğer bir ComboBox veya Flyout açıksa önce onun kapanmasına izin ver
                var src = e.Source as global::Avalonia.Visual;
                while (src != null)
                {
                    if (src is ComboBox cb && cb.IsDropDownOpen)
                    {
                        return;
                    }
                    src = global::Avalonia.VisualTree.VisualExtensions.GetVisualParent(src);
                }

                vm.GoBack();
                e.Handled = true;
            }
        }
    }
    protected override void OnKeyDown(global::Avalonia.Input.KeyEventArgs e)
    {
        if (DataContext is ViewModels.MainViewModel vm)
        {
            // Escape handling
            if (e.Key == global::Avalonia.Input.Key.Escape)
            {
                vm.GoBack();
                e.Handled = true;
                return;
            }

            // Global F11 reset scaling
            if (e.Key == global::Avalonia.Input.Key.F11)
            {
                var app = global::Avalonia.Application.Current as App;
                var ds = Microsoft.Extensions.DependencyInjection.ServiceProviderServiceExtensions.GetService<ErmayMuhasebe.Services.DisplayService>(app?.Services!);
                ds?.SetScaling(1.0);
                e.Handled = true;
                return;
            }

            // Don't trigger letter-based global shortcuts if the user is typing in a text control
            if (e.Source is global::Avalonia.Controls.TextBox or global::Avalonia.Controls.AutoCompleteBox)
            {
                if (e.Key is not (>= global::Avalonia.Input.Key.F1 and <= global::Avalonia.Input.Key.F12))
                {
                    base.OnKeyDown(e);
                    return;
                }
            }

            // Global Dinamik Kısayollar (In-Memory Cached, 0 DB queries on keystroke)
            var profil = _cachedFirmaProfil;
            if (profil != null)
            {
                var currentApp = global::Avalonia.Application.Current as App;
                var uow = Microsoft.Extensions.DependencyInjection.ServiceProviderServiceExtensions.GetService<ErmayMuhasebe.Repositories.IUnitOfWork>(currentApp?.Services!);
                string pressedKey = e.Key.ToString();
                
                if (pressedKey == profil.ShortcutNewInvoice && uow != null)
                {
                    var pdfService = Microsoft.Extensions.DependencyInjection.ServiceProviderServiceExtensions.GetService<ErmayMuhasebe.Services.IPdfService>(currentApp?.Services!);
                    if (pdfService != null)
                    {
                        var invoiceVm = new ViewModels.FaturaDetayViewModel(uow, pdfService, null, "Satış");
                        invoiceVm.RequestClose += () => {
                            vm.NavigateTo(typeof(ViewModels.DashboardViewModel), true);
                        };
                        vm.CurrentPage = invoiceVm;
                        e.Handled = true;
                        return;
                    }
                }
                else if (pressedKey == profil.ShortcutNewCari)
                {
                    vm.NavigateTo(typeof(ViewModels.CariListViewModel));
                    var listVm = vm.CurrentPage as ViewModels.CariListViewModel;
                    listVm?.OpenAddCariDialog();
                    e.Handled = true;
                    return;
                }
                else if (pressedKey == profil.ShortcutNewStok)
                {
                    vm.NavigateTo(typeof(ViewModels.StokListViewModel));
                    var listVm = vm.CurrentPage as ViewModels.StokListViewModel;
                    listVm?.CreateNew();
                    e.Handled = true;
                    return;
                }
                else if (pressedKey == profil.ShortcutOpenRaporlar)
                {
                    vm.NavigateTo(typeof(ViewModels.RaporListViewModel));
                    e.Handled = true;
                    return;
                }
                else if (pressedKey == profil.ShortcutOpenFaturalar)
                {
                    vm.NavigateTo(typeof(ViewModels.FaturaListViewModel));
                    e.Handled = true;
                    return;
                }
                else if (pressedKey == profil.ShortcutOpenCariler)
                {
                    vm.NavigateTo(typeof(ViewModels.CariListViewModel));
                    e.Handled = true;
                    return;
                }
            }

            // Function Keys for Faturalar / Other views (ModuleWindow ile birebir uyumlu: F2=Ürün Ekle, F3=Ürün Düzelt, F4=Kaydet, F7=Cari Seç, F10=Miktar Değiştir)
            if (vm.CurrentPage is ViewModels.FaturaDetayViewModel fvm)
            {
                switch (e.Key)
                {
                    case global::Avalonia.Input.Key.F2:
                        _ = fvm.OpenStokSecim();
                        e.Handled = true;
                        break;
                    case global::Avalonia.Input.Key.F3:
                        _ = fvm.OpenEditItemAsync();
                        e.Handled = true;
                        break;
                    case global::Avalonia.Input.Key.F4:
                        _ = fvm.SaveFaturaAsync();
                        e.Handled = true;
                        break;
                    case global::Avalonia.Input.Key.F7:
                        _ = fvm.OpenCariSecim();
                        e.Handled = true;
                        break;
                    case global::Avalonia.Input.Key.F10:
                        fvm.OpenQuantityEdit();
                        e.Handled = true;
                        break;
                }
            }
            else if (vm.CurrentPage is ErmayMuhasebe.Shared.ViewModels.FaturaDetayViewModel sharedFvm)
            {
                 // Handle shared viewmodel if accessed directly
            }
        }
        base.OnKeyDown(e);
    }

    private void InitializeComponent()
    {
        global::Avalonia.Markup.Xaml.AvaloniaXamlLoader.Load(this);
    }
}
