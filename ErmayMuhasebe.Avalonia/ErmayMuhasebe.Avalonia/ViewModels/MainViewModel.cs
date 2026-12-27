using CommunityToolkit.Mvvm.ComponentModel;
using System.Collections.ObjectModel;
using System.Linq;
using Microsoft.Extensions.DependencyInjection;
using ErmayMuhasebe.Avalonia.Messages; 
using CommunityToolkit.Mvvm.Messaging;
using System;
using SVM = ErmayMuhasebe.Shared.ViewModels;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Avalonia.Services;
using Avalonia.Threading;
using Avalonia.Media;
using Avalonia.Media.Immutable;
using CommunityToolkit.Mvvm.Input;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class MainViewModel : ViewModelBase
{
    private readonly IServiceProvider _serviceProvider;
    private readonly ErmayMuhasebe.Services.DisplayService _displayService;
    private readonly ErmayMuhasebe.Repositories.IUnitOfWork _uow;
    private readonly ErmayMuhasebe.Services.ISupabaseDataClient _supabaseClient;
    private readonly ErmayMuhasebe.Services.ILocalSettingsService _settings;
    private readonly ErmayMuhasebe.Services.YearRolloverService _rolloverService;
    private readonly ErmayMuhasebe.Services.IYearContext _yearContext;
    private readonly ErmayMuhasebe.Services.IAppUpdateService? _appUpdateService;

    [ObservableProperty]
    private bool _isAuthenticated = false;

    [ObservableProperty]
    private LoginViewModel? _loginViewModel;

    [ObservableProperty]
    private YearSelectionViewModel? _yearSelectionViewModel;

    [ObservableProperty]
    private object? _activeAuthView;

    [ObservableProperty]
    private double _scaling = 1.0;

    [ObservableProperty]
    private bool _isPaneOpen = false;

    [ObservableProperty]
    private ErmayMuhasebe.Shared.ViewModels.ViewModelBase? _currentPage;

    [ObservableProperty]
    private MenuItemViewModel? _selectedMenuItem;
    
    [ObservableProperty] private string _appVersion = $"v{ErmayMuhasebe.Shared.Helpers.AppVersionHelper.GetCurrentVersion()}";
    [ObservableProperty] private bool _isUpdateAvailable;
    [ObservableProperty] private ErmayMuhasebe.Models.AppReleaseInfo? _availableUpdate;
    [ObservableProperty] private string _updateBannerText = string.Empty;
    [ObservableProperty] private bool _isUpdateDialogOpen;
    [ObservableProperty] private bool _isUpdatingApp;
    [ObservableProperty] private double _updateProgressPercent;
    [ObservableProperty] private string _updateProgressText = string.Empty;
    [ObservableProperty] private string _updateErrorText = string.Empty;
    [ObservableProperty] private string _updateWarningText = string.Empty;
    [ObservableProperty] private bool _requiresFullInstallerUpdate;

    public bool CanDismissUpdateDialog => !IsUpdatingApp && !(AvailableUpdate?.IsMandatory ?? false);
    public bool CanInstallUpdate => !IsUpdatingApp && !RequiresFullInstallerUpdate && AvailableUpdate != null;

    partial void OnIsUpdatingAppChanged(bool value)
    {
        OnPropertyChanged(nameof(CanDismissUpdateDialog));
        OnPropertyChanged(nameof(CanInstallUpdate));
    }
    partial void OnAvailableUpdateChanged(ErmayMuhasebe.Models.AppReleaseInfo? value)
    {
        OnPropertyChanged(nameof(CanDismissUpdateDialog));
        OnPropertyChanged(nameof(CanInstallUpdate));
    }
    partial void OnRequiresFullInstallerUpdateChanged(bool value) => OnPropertyChanged(nameof(CanInstallUpdate));
    [ObservableProperty] private string _currentUserName = "Admin";
    [ObservableProperty] private string _currentTheme = "IDEProfessional";

    partial void OnCurrentThemeChanged(string value)
    {
        OnPropertyChanged(nameof(IsStandardLayout));
        OnPropertyChanged(nameof(IsPaneLayout));
        OnPropertyChanged(nameof(IsRivetLayout));
        OnPropertyChanged(nameof(IsIDELayout));
        OnPropertyChanged(nameof(IsFluentMicaLayout));
        OnPropertyChanged(nameof(IsTokyoLayout));
        OnPropertyChanged(nameof(IsNotionLayout));
        OnPropertyChanged(nameof(IsClassicErpLayout));
        OnPropertyChanged(nameof(IsVisionOsLayout));
        OnPropertyChanged(nameof(IsLinearGraphiteLayout));
        OnPropertyChanged(nameof(IsMacOsClearGlassDockLayout));
        OnPropertyChanged(nameof(IsMacOsTahoeDarkLayout));
    }

    public bool IsIDELayout => CurrentTheme == "IDEProfessional";
    public bool IsPaneLayout => CurrentTheme == "Pane";
    public bool IsRivetLayout => CurrentTheme == "Rivet";
    public bool IsFluentMicaLayout => CurrentTheme == "WindowsFluentMica";
    public bool IsTokyoLayout => CurrentTheme == "TokyoMinimalIndigo";
    public bool IsNotionLayout => CurrentTheme == "NotionWorkspace";
    public bool IsClassicErpLayout => CurrentTheme == "ClassicErpRibbon";
    public bool IsVisionOsLayout => CurrentTheme == "VisionOsGlass";
    public bool IsLinearGraphiteLayout => CurrentTheme == "LinearGraphite";
    public bool IsMacOsClearGlassDockLayout => CurrentTheme == "MacOsClearGlassDock";
    public bool IsMacOsTahoeDarkLayout => CurrentTheme == "MacOsTahoeDark";
    public bool IsStandardLayout =>
        !IsIDELayout &&
        !IsPaneLayout &&
        !IsRivetLayout &&
        !IsFluentMicaLayout &&
        !IsTokyoLayout &&
        !IsNotionLayout &&
        !IsClassicErpLayout &&
        !IsVisionOsLayout &&
        !IsLinearGraphiteLayout &&
        !IsMacOsClearGlassDockLayout &&
        !IsMacOsTahoeDarkLayout;

    public System.Collections.Generic.IEnumerable<MenuItemViewModel> VisibleNavMenuItems =>
        MenuItems.Where(m => !m.IsHeader);

    [RelayCommand]
    public void SelectMenuItem(MenuItemViewModel? item)
    {
        if (item != null && !item.IsHeader)
        {
            SelectedMenuItem = item;
        }
    }

    [RelayCommand]
    public void TriggerQuickAction(string? actionKey)
    {
        if (string.IsNullOrWhiteSpace(actionKey)) return;
        var pdf = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.IPdfService>();
        switch (actionKey)
        {
            case "Alis":
                var alisVm = new FaturaDetayViewModel(_uow, pdf, null, "Alış");
                alisVm.RequestClose += () => WeakReferenceMessenger.Default.Send(new NavigationRequestMessage(typeof(DashboardViewModel)));
                WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(alisVm));
                break;

            case "Satis":
                var satisVm = new FaturaDetayViewModel(_uow, pdf, null, "Satış");
                satisVm.RequestClose += () => WeakReferenceMessenger.Default.Send(new NavigationRequestMessage(typeof(DashboardViewModel)));
                WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(satisVm));
                break;

            case "Siparis":
                var siparisVm = new SiparisDetayViewModel(_uow, null);
                siparisVm.RequestClose += () => WeakReferenceMessenger.Default.Send(new NavigationRequestMessage(typeof(DashboardViewModel)));
                WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(siparisVm));
                break;

            case "Teklif":
                var teklifVm = new TeklifDetayViewModel(_uow, null);
                teklifVm.RequestClose += () => WeakReferenceMessenger.Default.Send(new NavigationRequestMessage(typeof(DashboardViewModel)));
                WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(teklifVm));
                break;
        }
    }

    partial void OnCurrentUserNameChanged(string value)
    {
        RefreshStatusBarItems();
    }

    [ObservableProperty] private string _liveDateTime = "";
    [ObservableProperty] private string _liveSystemUsage = "";
    [ObservableProperty] private string _liveExchangeRates = "";
    [ObservableProperty] private string _syncStatusText = "Canlı Bulut Modu Aktif";
    [ObservableProperty] private string _syncBadgeText = "Canlı (Bulut)";
    [ObservableProperty] private string _syncBadgeColor = "#10B981";
    [ObservableProperty] private string _syncBadgeIcon = "CloudCheckmark";
    [ObservableProperty] private int _pendingOutboxCount = 0;
    [ObservableProperty] private bool _isOnline = true;

    private static readonly IBrush OnlineDarkBrush = new ImmutableSolidColorBrush(Color.Parse("#10B981"));
    private static readonly IBrush OfflineDarkBrush = new ImmutableSolidColorBrush(Color.Parse("#EF4444"));
    private static readonly IBrush OnlineLightBrush = new ImmutableSolidColorBrush(Color.Parse("#047857"));
    private static readonly IBrush OfflineLightBrush = new ImmutableSolidColorBrush(Color.Parse("#DC2626"));
    private static readonly IBrush OnlineOnDarkBarBrush = new ImmutableSolidColorBrush(Color.Parse("#86EFAC"));
    private static readonly IBrush OfflineOnDarkBarBrush = new ImmutableSolidColorBrush(Color.Parse("#FCA5A5"));

    public string ConnectionStatusText => IsOnline ? "Çevrimiçi" : "Çevrimdışı";
    public string ConnectionStatusIcon => IsOnline ? "Wifi" : "WifiWarning";
    public IBrush ConnectionStatusBrush =>
        ErmayMuhasebe.Services.ThemeService.IsCurrentThemeLight()
            ? (IsOnline ? OnlineLightBrush : OfflineLightBrush)
            : (IsOnline ? OnlineDarkBrush : OfflineDarkBrush);
    public IBrush StatusBarDarkBgConnectionBrush => IsOnline ? OnlineOnDarkBarBrush : OfflineOnDarkBarBrush;

    partial void OnIsOnlineChanged(bool value)
    {
        OnPropertyChanged(nameof(ConnectionStatusText));
        OnPropertyChanged(nameof(ConnectionStatusIcon));
        OnPropertyChanged(nameof(ConnectionStatusBrush));
        OnPropertyChanged(nameof(StatusBarDarkBgConnectionBrush));
        RefreshStatusBarItems();

        if (!IsAuthenticated || _yearContext == null || _yearContext.CurrentYear <= 0) return;

        try
        {
            _ = Task.Run(async () =>
            {
                try
                {
                    var profil = await _uow.GetFirmaProfiliAsync();
                    if (profil != null && profil.EnableCloudSyncAlert)
                    {
                        await global::Avalonia.Threading.Dispatcher.UIThread.InvokeAsync(() =>
                        {
                            if (value)
                                AddNotification("Ağ Bağlantısı Sağlandı", "Sistem çevrimiçi moduna geçti. Veriler bulut ile otomatik olarak eşitlenecektir.", "Wifi", typeof(DashboardViewModel));
                            else
                                AddNotification("Ağ Bağlantısı Koptu", "İnternet bağlantısı kesildi. Sistem çevrimdışı (offline) modunda çalışıyor.", "WifiWarning", typeof(DashboardViewModel));
                        });
                    }
                }
                catch (Exception ex)
                {
                    System.Diagnostics.Debug.WriteLine($"[MainViewModel] OnIsOnlineChanged error: {ex.Message}");
                }
            });
        }
        catch { }
    }

    public string ActiveFiscalYear => $"Çalışma Yılı: {(_yearContext?.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year)}";
    public string DatabaseModeText => "Bulut PostgreSQL (Canlı)";

    [ObservableProperty]
    private ObservableCollection<NotificationItem> _notifications = new();

    [ObservableProperty]
    private bool _hasUnreadNotifications = false;

    private string GetNotificationsFilePath()
    {
        var dir = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe");
        if (!System.IO.Directory.Exists(dir)) System.IO.Directory.CreateDirectory(dir);
        var safeUser = string.IsNullOrWhiteSpace(CurrentUserName) ? "admin" : CurrentUserName.ToLower().Trim();
        return System.IO.Path.Combine(dir, $"notifications_{safeUser}.json");
    }

    private HashSet<string> _dismissedAlertKeys = new();

    private string GetDismissedAlertsFilePath()
    {
        var dir = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe");
        if (!System.IO.Directory.Exists(dir)) System.IO.Directory.CreateDirectory(dir);
        var safeUser = string.IsNullOrWhiteSpace(CurrentUserName) ? "admin" : CurrentUserName.ToLower().Trim();
        return System.IO.Path.Combine(dir, $"dismissed_alerts_{safeUser}.json");
    }

    private void LoadDismissedAlerts()
    {
        try
        {
            var filePath = GetDismissedAlertsFilePath();
            if (System.IO.File.Exists(filePath))
            {
                var json = System.IO.File.ReadAllText(filePath);
                var list = System.Text.Json.JsonSerializer.Deserialize<List<string>>(json);
                if (list != null)
                {
                    _dismissedAlertKeys = new HashSet<string>(list);
                }
            }
        }
        catch { }
    }

    private void SaveDismissedAlerts()
    {
        try
        {
            var filePath = GetDismissedAlertsFilePath();
            var json = System.Text.Json.JsonSerializer.Serialize(_dismissedAlertKeys.ToList());
            System.IO.File.WriteAllText(filePath, json);
        }
        catch { }
    }

    public void LoadSavedNotifications()
    {
        try
        {
            LoadDismissedAlerts();
            var filePath = GetNotificationsFilePath();
            if (System.IO.File.Exists(filePath))
            {
                var json = System.IO.File.ReadAllText(filePath);
                var list = System.Text.Json.JsonSerializer.Deserialize<List<NotificationItem>>(json);
                if (list != null)
                {
                    Notifications.Clear();
                    foreach (var item in list)
                    {
                        Notifications.Add(item);
                    }
                    HasUnreadNotifications = Notifications.Any(n => !n.IsRead);
                }
            }
        }
        catch { }
    }

    public void SaveCurrentNotifications()
    {
        try
        {
            var filePath = GetNotificationsFilePath();
            var json = System.Text.Json.JsonSerializer.Serialize(Notifications.Take(50).ToList());
            System.IO.File.WriteAllText(filePath, json);
        }
        catch { }
    }

    [RelayCommand]
    public void MarkAllAsRead()
    {
        foreach (var item in Notifications)
        {
            item.IsRead = true;
        }
        HasUnreadNotifications = false;
        SaveCurrentNotifications();
    }

    [RelayCommand]
    public void ClearNotifications()
    {
        foreach (var n in Notifications)
        {
            _dismissedAlertKeys.Add($"{n.Title}_{DateTime.Today:yyyyMMdd}");
        }
        Notifications.Clear();
        HasUnreadNotifications = false;
        SaveCurrentNotifications();
        SaveDismissedAlerts();
    }

    [RelayCommand]
    public void DeleteNotification(NotificationItem item)
    {
        if (item != null)
        {
            _dismissedAlertKeys.Add($"{item.Title}_{DateTime.Today:yyyyMMdd}");
            Notifications.Remove(item);
            HasUnreadNotifications = Notifications.Any(n => !n.IsRead);
            SaveCurrentNotifications();
            SaveDismissedAlerts();
        }
    }

    [RelayCommand]
    public void MarkAsRead(NotificationItem item)
    {
        if (item != null)
        {
            item.IsRead = true;
            HasUnreadNotifications = Notifications.Any(n => !n.IsRead);
            SaveCurrentNotifications();
        }
    }

    [RelayCommand]
    public void NotificationClick(NotificationItem item)
    {
        if (item == null) return;
        
        MarkAsRead(item);
        
        if (item.TargetPageType != null)
        {
            NavigateTo(item.TargetPageType, true);
            
            var menuItem = MenuItems.FirstOrDefault(m => m.ModelType == item.TargetPageType);
            if (menuItem != null)
            {
                SelectedMenuItem = menuItem;
            }

            if (item.TargetPageType == typeof(MusteriTakipViewModel) &&
                item.TargetEntityId is int targetKlasorId &&
                targetKlasorId > 0 &&
                CurrentPage is MusteriTakipViewModel mtVm)
            {
                _ = mtVm.OpenKlasorByIdAsync(targetKlasorId, item.TargetTab ?? "Gorevler");
            }
        }
    }

    public void AddNotification(
        string title,
        string message,
        string icon,
        Type? targetPageType = null,
        int? targetEntityId = null,
        string? targetTab = null)
    {
        if (!Dispatcher.UIThread.CheckAccess())
        {
            Dispatcher.UIThread.Post(() => AddNotification(title, message, icon, targetPageType, targetEntityId, targetTab));
            return;
        }

        // Kullanıcı bu bildirimi bugün temizlediyse tekrar çıkarma
        var alertKey = $"{title}_{DateTime.Today:yyyyMMdd}";
        if (_dismissedAlertKeys.Contains(alertKey)) return;

        // Başlık bazında kontrol et: Zaten listede varsa ve okunmuşsa, tekrar unread yapma
        var existing = Notifications.FirstOrDefault(n => n.Title == title);
        if (existing != null)
        {
            bool changed = false;
            if (existing.Message != message)
            {
                existing.Message = message;
                existing.Timestamp = DateTime.Now;
                changed = true;
            }
            if (existing.TargetEntityId != targetEntityId)
            {
                existing.TargetEntityId = targetEntityId;
                changed = true;
            }
            if (existing.TargetTab != targetTab)
            {
                existing.TargetTab = targetTab;
                changed = true;
            }
            if (changed)
            {
                SaveCurrentNotifications();
            }
            return;
        }

        var item = new NotificationItem(title, message, icon, targetPageType, targetEntityId, targetTab);
        Notifications.Insert(0, item);
        HasUnreadNotifications = true;
        SaveCurrentNotifications();

        try
        {
            _ = System.Threading.Tasks.Task.Run(async () =>
            {
                try
                {
                    var profil = await _uow.GetFirmaProfiliAsync();
                    if (profil != null && profil.EnableWindowsToastAlert)
                    {
                        ShowWindowsNotification(title, message);
                    }
                }
                catch { }
            });
        }
        catch { }
    }

    private void ShowWindowsNotification(string title, string message)
    {
        try
        {
            // Güvenlik (HIGH-DSK-04): Harici powershell.exe çağrısı yerine yerel uygulama içi güvenli bildirim kullanılır
            Dispatcher.UIThread.Post(() =>
            {
                try
                {
                    HasUnreadNotifications = true;
                }
                catch { }
            });
        }
        catch { }
    }

    [ObservableProperty] private ObservableCollection<StatusBarItemViewModel> _statusBarItems = new();

    public ObservableCollection<MenuItemViewModel> MenuItems { get; } = new()
    {
        new MenuItemViewModel(typeof(DashboardViewModel), "Ana Menü", "Home"),
        new MenuItemViewModel(typeof(CariListViewModel), "Cari Hesaplar", "People"),
        new MenuItemViewModel(typeof(StokListViewModel), "Stok Kartları", "Box"),
        new MenuItemViewModel(typeof(FaturaListViewModel), "Faturalar", "Document"),
        new MenuItemViewModel(typeof(SVM.FinansViewModel), "Finans", "Money"), 
        new MenuItemViewModel(typeof(VadeTakipViewModel), "Vade Takip", "CalendarClock"),
        new MenuItemViewModel(typeof(RaporListViewModel), "Raporlar", "ChartMultiple"),
        new MenuItemViewModel(typeof(SiparisListViewModel), "Siparişler", "ClipboardText"),
        new MenuItemViewModel(typeof(TeklifListViewModel), "Teklifler", "Tag"),
        new MenuItemViewModel(typeof(KanbanViewModel), "Görev Panosu", "Board"),
        new MenuItemViewModel(typeof(MaliyetHesaplamaViewModel), "Hesap Makinesi", "Calculator"),
        new MenuItemViewModel(typeof(MusteriTakipViewModel), "Müşteri Takip", "PeopleSearch"),
        new MenuItemViewModel(typeof(ToolsViewModel), "Araçlar", "Wrench"),
        new MenuItemViewModel(typeof(SettingsViewModel), "Ayarlar", "Settings"),
    };



    [ObservableProperty]
    private StatusBarService _statusService;

    public StatusBarSettings CurrentSettings => StatusService.Settings;

    private readonly ErmayMuhasebe.Services.DovizService _dovizService;
    private DispatcherTimer? _cronTimer;
    private readonly SemaphoreSlim _syncSemaphore = new(1, 1);
    private readonly DispatcherTimer _liveUpdateTimer;

    public MainViewModel(
        IServiceProvider serviceProvider, 
        ErmayMuhasebe.Services.DisplayService displayService, 
        ErmayMuhasebe.Repositories.IUnitOfWork uow, 
        ErmayMuhasebe.Services.ThemeService themeService, 
        StatusBarService statusBarService, 
        ErmayMuhasebe.Services.DovizService dovizService)
    {
        _serviceProvider = serviceProvider;
        _displayService = displayService;
        _uow = uow;
        _statusService = statusBarService;
        _dovizService = dovizService;
        _supabaseClient = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.ISupabaseDataClient>();
        _settings = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.ILocalSettingsService>();
        _rolloverService = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.YearRolloverService>();
        _yearContext = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.IYearContext>();
        _appUpdateService = _serviceProvider.GetService<ErmayMuhasebe.Services.IAppUpdateService>();
        _yearContext.YearChanged += (newYear) =>
        {
            Dispatcher.UIThread.Post(() =>
            {
                OnPropertyChanged(nameof(ActiveFiscalYear));
                OnPropertyChanged(nameof(DatabaseModeText));
                RefreshStatusBarItems();
            });
        };
        
        themeService.ThemeChanged += (t) =>
        {
            CurrentTheme = t.ToString();
            OnPropertyChanged(nameof(ConnectionStatusBrush));
            OnPropertyChanged(nameof(StatusBarDarkBgConnectionBrush));
        };
        CurrentTheme = themeService.CurrentTheme.ToString();
        
        _displayService.ScalingChanged += (s) => Scaling = s;
        Scaling = _displayService.Scaling;

        // Force UI update on settings changed
        _statusService.SettingsChanged += () => {
            OnPropertyChanged(nameof(StatusService));
            OnPropertyChanged(nameof(CurrentSettings));
            // Trigger refresh for all elements that depend on service settings
            OnPropertyChanged("CurrentSettings.ShowVersion");
            OnPropertyChanged("CurrentSettings.ShowUser");
            OnPropertyChanged("CurrentSettings.ShowExchangeRates");
            OnPropertyChanged("CurrentSettings.ShowDateTime");
            OnPropertyChanged("CurrentSettings.ShowSystemUsage");
            OnPropertyChanged("CurrentSettings.CustomLeftText");
            OnPropertyChanged("CurrentSettings.CustomRightText");
            RefreshStatusBarItems();
        };

        RefreshStatusBarItems();

        // Initialize Live Update Timer
        _liveUpdateTimer = new DispatcherTimer
        {
            Interval = TimeSpan.FromSeconds(1)
        };
        _liveUpdateTimer.Tick += async (s, e) => await UpdateLiveStatusBarInfo();
        _liveUpdateTimer.Start();

        LiveDateTime = DateTime.Now.ToString("dd.MM.yyyy HH:mm:ss");
        _ = UpdateExchangeRatesAsync();

        var session = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.SessionService>();
        session.OnTimeout += () => Logout();
// ... (rest of constructor)

        WeakReferenceMessenger.Default.Register<NavigationRequestMessage>(this, (r, m) => 
        {
            session.ResetActivity();
            NavigateTo(m.Value, false);
        });

        WeakReferenceMessenger.Default.Register<LogoutMessage>(this, (r, m) => 
        {
            Logout();
        });

        WeakReferenceMessenger.Default.Register<NavigateViewModelMessage>(this, (r, m) => 
        { 
            session.ResetActivity();
            if (m.Value != null)
            {
                // Dashboard veya ana menü öğeleri ana pencerede kalır.
                // Masaüstünde değilsek her şey ana pencerede kalır.
                if (IsMainModule(m.Value) || global::Avalonia.Application.Current?.ApplicationLifetime is not global::Avalonia.Controls.ApplicationLifetimes.IClassicDesktopStyleApplicationLifetime)
                {
                    CurrentPage = m.Value;
                }
            }
        });

        // Initialize Login ViewModel
        LoginViewModel = new LoginViewModel(_supabaseClient, _settings, _uow, (username) => 
        {
            if (!string.IsNullOrEmpty(username))
            {
                // Set CurrentUserName from LoginViewModel parameter
                CurrentUserName = username;

                // Transition to Year Selection view
                ShowYearSelection(session);
            }
        });

        ActiveAuthView = LoginViewModel;

        _supabaseClient.OnConnectivityChanged += (isOnline) =>
        {
            IsOnline = isOnline;
            IsOffline = !isOnline;
            UpdateSyncBadge();
        };
        _supabaseClient.OnTableChanged += HandleRealtimeTableChanged;
        _dovizService.OnLiveRatesUpdated += () =>
        {
            Dispatcher.UIThread.Post(() => _ = UpdateExchangeRatesAsync());
        };
        if (!_supabaseClient.BaseUrl.Contains("fake.supabase.local", StringComparison.OrdinalIgnoreCase))
        {
            _dovizService.StartLiveWebSocketStream();
            _ = CheckForUpdatesSilentlyAsync();
        }
        UpdateSyncBadge();
    }

    private void HandleRealtimeTableChanged(string tableName)
    {
        if (!IsAuthenticated || ErmayMuhasebe.Services.AppLifecycleState.IsResetting || string.IsNullOrWhiteSpace(tableName))
            return;

        string t = tableName.ToLowerInvariant();
        Dispatcher.UIThread.Post(() =>
        {
            DispatchRealtimeRefresh(t);
        });
    }

    private void DispatchRealtimeRefresh(string t)
    {
        if (CurrentPage != null)
        {
            RefreshViewModelForTable(CurrentPage, t);
        }

        if (global::Avalonia.Application.Current is App app)
        {
            foreach (var openVm in app.GetOpenWindowViewModels())
            {
                if (!ReferenceEquals(openVm, CurrentPage))
                {
                    RefreshViewModelForTable(openVm, t);
                }
            }
        }
    }

    private void RefreshViewModelForTable(object? targetVm, string t)
    {
        if (targetVm == null) return;

        try
        {
            switch (targetVm)
            {
                case SVM.FinansViewModel finansVm:
                    RefreshViewModelForTable(finansVm.CurrentFinansPage, t);
                    break;

                case AVM.DashboardViewModel dash when t is "*" or "cariler" or "stoklar" or "faturalar" or "fatura_detaylar" or "fatura_kalemleri" or "kasalar" or "bankalar" or "cekler" or "senetler" or "cekler_senetler" or "cari_hareketler" or "kasa_hareketler" or "banka_hareketler" or "stok_hareketler" or "eft_islemler" or "eft_islemleri" or "kredi_karti_islemler" or "kredi_karti_islemleri" or "satis_hedefleri" or "haftalik_satis_hedefleri" or "yillik_satis_hedefleri" or "notlar" or "gorevler":
                    _ = dash.LoadStatsAsync();
                    break;

                case SVM.PortfoyListViewModel portfoy when t is "*" or "portfoy_kartlar" or "cariler":
                    if (!portfoy.IsAddDialogVisible && !portfoy.IsBulkDialogVisible)
                    {
                        _ = portfoy.LoadPortfoyAsync();
                    }
                    break;

                case SVM.CariListViewModel cariList when t is "*" or "cariler" or "cari_hareketler" or "faturalar":
                    _ = cariList.LoadCarilerAsync(true);
                    break;

                case SVM.StokListViewModel stokList when t is "*" or "stoklar" or "stok_hareketler" or "stok_gruplar" or "faturalar":
                    _ = stokList.LoadStoklarAsync(null, true);
                    break;

                case SVM.FaturaListViewModel fatList when t is "*" or "faturalar" or "fatura_detaylar" or "fatura_kalemleri":
                    _ = fatList.LoadFaturalarAsync();
                    break;

                case SVM.BankaListViewModel bnkList when t is "*" or "bankalar" or "banka_hareketler" or "kasalar" or "kasa_hareketler":
                    _ = bnkList.LoadBankalarAsync();
                    break;

                case SVM.KasaListViewModel kasaList when t is "*" or "kasalar" or "kasa_hareketler" or "bankalar" or "banka_hareketler":
                    _ = kasaList.LoadKasalarAsync();
                    break;

                case SVM.CekSenetListViewModel csList when t is "*" or "cekler" or "senetler" or "cekler_senetler" or "cek_hareketler":
                    _ = csList.LoadDataAsync();
                    break;

                case SVM.EFTListViewModel eftList when t is "*" or "eft_islemler" or "eft_islemleri" or "bankalar" or "banka_hareketler":
                    _ = eftList.LoadIslemlerAsync();
                    break;

                case SVM.KrediKartiListViewModel kkList when t is "*" or "kredi_karti_islemler" or "kredi_karti_islemleri" or "bankalar" or "banka_hareketler":
                    _ = kkList.LoadIslemlerAsync();
                    break;

                case AVM.SiparisListViewModel sipList when t is "*" or "siparisler" or "siparis_detaylar":
                    _ = sipList.LoadSiparislerAsync();
                    break;

                case SVM.SiparisListViewModel sSipList when t is "*" or "siparisler" or "siparis_detaylar":
                    _ = sSipList.LoadSiparislerAsync();
                    break;

                case AVM.TeklifListViewModel tekList when t is "*" or "teklifler" or "teklif_detaylar":
                    _ = tekList.LoadTekliflerAsync();
                    break;

                case SVM.TeklifListViewModel sTekList when t is "*" or "teklifler" or "teklif_detaylar":
                    _ = sTekList.LoadTekliflerAsync();
                    break;

                case AVM.StokSayimViewModel sayim when t is "*" or "stok_sayim_fisileri" or "stok_sayim_detaylari" or "stok_sayim_detaylar" or "stoklar":
                    _ = sayim.LoadFislerAsync();
                    break;

                case AVM.MusteriTakipViewModel mt when t is "*" or "musteri_takip" or "musteri_takip_klasorler" or "musteri_takip_detay" or "musteri_takip_detaylar" or "musteri_takipler" or "musteri_takip_gorevler":
                    _ = mt.LoadKlasorlerAsync();
                    break;

                case AVM.MusteriTakipDetayViewModel mtd when t is "*" or "musteri_takip" or "musteri_takip_klasorler" or "musteri_takip_detay" or "musteri_takip_detaylar" or "musteri_takip_gorevler":
                    _ = mtd.LoadDetaylarAsync();
                    break;

                case SVM.FinansDashboardViewModel fdash when t is "*" or "cariler" or "kasalar" or "bankalar" or "cekler" or "senetler" or "cekler_senetler" or "faturalar" or "kasa_hareketler" or "banka_hareketler" or "eft_islemler" or "kredi_karti_islemler":
                    _ = fdash.LoadFinansStatsAsync();
                    break;

                case AVM.VadeTakipViewModel vade when t is "*" or "faturalar" or "cekler" or "senetler" or "cekler_senetler":
                    _ = vade.LoadVadelerAsync(true);
                    break;

                case AVM.HedefTakipViewModel hedef when t is "*" or "satis_hedefleri" or "yillik_satis_hedefleri" or "haftalik_satis_hedefleri" or "hedefler" or "faturalar":
                    _ = hedef.LoadDataAsync();
                    break;

                case AVM.HaftalikHedefTakipViewModel hhedef when t is "*" or "haftalik_satis_hedefleri" or "satis_hedefleri" or "hedefler" or "faturalar":
                    _ = hhedef.LoadDataAsync();
                    break;

                case SVM.HaftalikHedefTakipViewModel shhedef when t is "*" or "haftalik_satis_hedefleri" or "satis_hedefleri" or "hedefler" or "faturalar":
                    _ = shhedef.LoadDataAsync();
                    break;

                case SVM.CariDetayViewModel cariDetay when t is "*" or "cariler" or "cari_hareketler" or "faturalar" or "cekler" or "senetler" or "kasa_hareketler" or "banka_hareketler":
                    _ = cariDetay.LoadHareketlerAsync();
                    break;

                case SVM.KasaDetayViewModel kasaDetay when t is "*" or "kasalar" or "kasa_hareketler":
                    if (!kasaDetay.IsTransactionDialogVisible)
                    {
                        _ = kasaDetay.LoadHareketlerAsync();
                    }
                    break;

                case SVM.BankaDetayViewModel bnkDetay when t is "*" or "bankalar" or "banka_hareketler":
                    if (!bnkDetay.IsTransactionDialogVisible)
                    {
                        _ = bnkDetay.LoadHareketlerAsync();
                    }
                    break;

                case AVM.BelgeArsivViewModel belgeArsiv when t is "*" or "belge_arsiv":
                    _ = belgeArsiv.LoadDocumentsAsync();
                    break;

                case AVM.KanbanViewModel kanban when t is "gorevler" || (t == "*" && string.IsNullOrWhiteSpace(kanban.NewTaskTitle)):
                    kanban.LoadData();
                    break;

                case SVM.DovizOtomasyonViewModel dovizOto when t is "*" or "doviz_kurlari":
                    _ = dovizOto.LoadKurlarAsync();
                    break;

                case AVM.DovizDonusturucuViewModel dovizDon when t is "*" or "doviz_kurlari":
                    _ = dovizDon.LoadDataAsync();
                    break;

                case AVM.CariBirlestirmeViewModel cariBirl when t is "cariler" or "cari_hareketler":
                    _ = cariBirl.LoadDataAsync();
                    break;

                case SVM.CariBirlestirmeViewModel sCariBirl when t is "cariler" or "cari_hareketler":
                    _ = sCariBirl.LoadDataAsync();
                    break;

                case AVM.UrunBirlestirmeViewModel urunBirl when t is "stoklar" or "stok_hareketler":
                    _ = urunBirl.LoadDataAsync();
                    break;

                case AVM.TopluFiyatViewModel topluFiyat when t is "stoklar" or "stok_gruplar":
                    _ = topluFiyat.LoadDataAsync();
                    break;

                case SVM.TopluFiyatViewModel sTopluFiyat when t is "stoklar" or "stok_gruplar":
                    _ = sTopluFiyat.LoadDataAsync();
                    break;

                case SVM.MusteriLimitViewModel mustLimit when t is "*" or "cariler" or "cari_hareketler" or "faturalar":
                    _ = mustLimit.LoadDataAsync();
                    break;

                case SVM.CekRiskAnalizViewModel cekRisk when t is "*" or "cariler" or "cekler" or "senetler" or "cekler_senetler":
                    _ = cekRisk.LoadDataAsync();
                    break;

                case SVM.ButcePlanlamaViewModel butce when t is "*" or "satis_hedefleri" or "yillik_satis_hedefleri" or "haftalik_satis_hedefleri" or "faturalar":
                    if (!butce.IsEditMode && !butce.IsBusy)
                        _ = butce.LoadDataAsync();
                    break;

                case AVM.BarkodTasarimViewModel barkod when t is "stoklar":
                    _ = barkod.LoadDataAsync();
                    break;

                case SVM.BarkodTasarimViewModel sBarkod when t is "stoklar":
                    _ = sBarkod.LoadDataAsync();
                    break;

                case AVM.BorcHatirlaticiViewModel borcHat when t is "*" or "cariler" or "faturalar" or "cari_hareketler":
                    _ = borcHat.LoadDataAsync();
                    break;

                case AVM.StokGrupDuzenleViewModel stokGrup when t is "stok_gruplar" or "stoklar":
                    _ = stokGrup.LoadDataAsync();
                    break;

                case SVM.StokGrupDuzenleViewModel sStokGrup when t is "stok_gruplar" or "stoklar":
                    _ = sStokGrup.LoadDataAsync();
                    break;

                case AVM.KarZararHaritasiViewModel karZarar when t is "*" or "faturalar" or "fatura_detaylar" or "fatura_kalemleri" or "stoklar":
                    _ = karZarar.LoadStatsAsync();
                    break;

                case AVM.SettingsViewModel settingsVm when t is "kullanicilar" or "firma_profili":
                    _ = settingsVm.LoadUsersAsync();
                    break;
            }
        }
        catch { }
    }

    [ObservableProperty]
    private bool _isOffline;

    public void UpdateSyncBadge()
    {
        global::Avalonia.Threading.Dispatcher.UIThread.Post(() =>
        {
            if (ErmayMuhasebe.Services.AppLifecycleState.IsResetting)
            {
                SyncStatusText = "Fabrika Ayarlarına Dönülüyor...";
                SyncBadgeText = "Sıfırlanıyor...";
                SyncBadgeColor = "#F59E0B";
                SyncBadgeIcon = "ArrowSync";
                return;
            }

            if (!_supabaseClient.IsConfigured)
            {
                SyncStatusText = "Bulut Yapılandırılmadı";
                SyncBadgeText = "Yapılandır";
                SyncBadgeColor = "#64748B";
                SyncBadgeIcon = "CloudOff";
                return;
            }

            bool online = _supabaseClient.IsOnline;
            bool realtime = _supabaseClient.IsRealtimeConnected;

            PendingOutboxCount = 0;
            IsOnline = online;
            IsOffline = !online;

            if (online)
            {
                SyncStatusText = realtime ? "Canlı Bulut Modu Aktif (WebSocket)" : "Doğrudan Bulut Bağlantısı Aktif";
                SyncBadgeText = realtime ? "Canlı (WebSocket)" : "Canlı (Bulut)";
                SyncBadgeColor = "#10B981";
                SyncBadgeIcon = "CloudCheckmark";
            }
            else
            {
                SyncStatusText = "Sunucu bağlantısı kesildi — Salt okunur mod";
                SyncBadgeText = "Bağlantı Yok";
                SyncBadgeColor = "#EF4444";
                SyncBadgeIcon = "CloudOff";
            }
        });
    }

    private bool _isAutoSyncRunning;

    private async System.Threading.Tasks.Task StartAutoSync()
    {
        if (_isAutoSyncRunning) return;
        _isAutoSyncRunning = true;
        try
        {
            while (true)
            {
                if (ErmayMuhasebe.Services.AppLifecycleState.IsResetting)
                {
                    UpdateSyncBadge();
                    await System.Threading.Tasks.Task.Delay(2000);
                    continue;
                }

                if (!IsAuthenticated || !_supabaseClient.IsConfigured)
                {
                    UpdateSyncBadge();
                    await System.Threading.Tasks.Task.Delay(5000);
                    continue;
                }

                try
                {
                    await _supabaseClient.PingAsync();
                    if (_supabaseClient.IsOnline && !_supabaseClient.IsRealtimeConnected)
                    {
                        _ = _supabaseClient.StartRealtimeAsync();
                    }
                    IsOffline = !_supabaseClient.IsOnline;
                    UpdateSyncBadge();
                }
                catch (Exception ex)
                {
                    System.Diagnostics.Debug.WriteLine($"[MainViewModel] Health monitor error: {ex.Message}");
                    IsOffline = !_supabaseClient.IsOnline;
                    UpdateSyncBadge();
                }

                await System.Threading.Tasks.Task.Delay(30000);
            }
        }
        finally
        {
            _isAutoSyncRunning = false;
        }
    }

    private async System.Threading.Tasks.Task RunAlertChecksAsync()
    {
        try
        {
            var profil = await _uow.GetFirmaProfiliAsync();

            // 1. Düşük Stok Uyarısı
            if (profil.EnableLowStockAlert)
            {
                var stoklar = await _uow.Stoklar.GetAllAsync();
                var kritikStoklar = stoklar.Where(s => !s.IsDeleted && s.Miktar < profil.LowStockThreshold).ToList();
                if (kritikStoklar.Any())
                {
                    AddNotification("Düşük Stok Uyarısı", $"{kritikStoklar.Count} adet ürünün stoku kritik seviyenin ({profil.LowStockThreshold} Adet) altına düştü!", "Box", typeof(StokListViewModel));
                }
            }

            // 2. Negatif Stok Uyarısı
            if (profil.EnableNegativeStockAlert)
            {
                var stoklar = await _uow.Stoklar.GetAllAsync();
                var negatifStoklar = stoklar.Where(s => !s.IsDeleted && s.Miktar < 0).ToList();
                if (negatifStoklar.Any())
                {
                    AddNotification("Negatif Stok Uyarısı", $"{negatifStoklar.Count} adet ürünün stoku sıfırın altına (eksi bakiye) düştü!", "Box", typeof(StokListViewModel));
                }
            }

             // 4. Vadesi Geçen Alacaklar
            if (profil.EnableOverdueAlert)
            {
                var faturalar = await _uow.Faturalar.GetAllAsync();
                var overdueFaturalar = faturalar.Where(f => !f.IsDeleted && f.OdemeSekli == "Açık Hesap" && f.VadeTarihi < DateTime.Now && f.Kalan > 0).ToList();
                if (overdueFaturalar.Any())
                {
                    AddNotification("Geciken Alacak Uyarısı", $"{overdueFaturalar.Count} adet açık hesap faturanın ödeme vadesi geçti!", "Alert", typeof(VadeTakipViewModel));
                }
            }

            // 5. Vade Yaklaşma Uyarısı (Eşik Gününe Göre)
            if (profil.EnableOverdueAlert && profil.OverdueDaysThreshold > 0)
            {
                var faturalar = await _uow.Faturalar.GetAllAsync();
                var limitDate = DateTime.Now.AddDays(profil.OverdueDaysThreshold);
                var yaklasanFaturalar = faturalar.Where(f => !f.IsDeleted && f.OdemeSekli == "Açık Hesap" && f.VadeTarihi >= DateTime.Now && f.VadeTarihi <= limitDate && f.Kalan > 0).ToList();
                if (yaklasanFaturalar.Any())
                {
                    AddNotification("Yaklaşan Fatura Vadesi", $"{yaklasanFaturalar.Count} adet faturanın vadesine {profil.OverdueDaysThreshold} günden az kaldı!", "CalendarClock", typeof(VadeTakipViewModel));
                }
            }

            // 6. Cari Risk Limiti Aşımları
            if (profil.EnableRiskLimitAlert)
            {
                var cariler = await _uow.Cariler.GetAllAsync();
                var limitiAsanlar = cariler.Where(c => !c.IsDeleted && c.RiskLimiti > 0 && (c.Borc - c.Alacak) > c.RiskLimiti).ToList();
                if (limitiAsanlar.Any())
                {
                    AddNotification("Risk Limiti Aşımı", $"{limitiAsanlar.Count} adet carinin borcu tanımlı risk limitini aştı!", "ShieldLock", typeof(CariListViewModel));
                }
            }

            // 7. Çek / Senet Vade Uyarısı
            if (profil.EnableChequeSenetAlert)
            {
                var cekler = await _uow.Cekler.GetAllAsync();
                var senetler = await _uow.Senetler.GetAllAsync();
                var ikiGunSonra = DateTime.Now.AddDays(2);

                var yaklasanCekler = cekler.Where(c => c.VadeTarihi >= DateTime.Now && c.VadeTarihi <= ikiGunSonra && c.Durum != "Tahsil Edildi" && c.Durum != "Ödendi").ToList();
                var yaklasanSenetler = senetler.Where(s => s.VadeTarihi >= DateTime.Now && s.VadeTarihi <= ikiGunSonra && s.Durum != "Tahsil Edildi" && s.Durum != "Ödendi").ToList();

                int toplamEvrak = yaklasanCekler.Count + yaklasanSenetler.Count;
                if (toplamEvrak > 0)
                {
                    AddNotification("Evrak Vade Hatırlatıcısı", $"{toplamEvrak} adet çek/senedin vadesine 2 gün veya daha az kaldı!", "CalendarClock", typeof(VadeTakipViewModel));
                }
            }

            // 8. Bakiye Yaşlandırma Bildirimi
            if (profil.EnableAgingDebtAlert)
            {
                var faturalar = await _uow.Faturalar.GetAllAsync();
                var otuzGunOnce = DateTime.Now.AddDays(-30);
                var yasliFaturalar = faturalar.Where(f => !f.IsDeleted && f.OdemeSekli == "Açık Hesap" && f.VadeTarihi < otuzGunOnce && f.Kalan > 0).ToList();
                if (yasliFaturalar.Any())
                {
                    AddNotification("Yaşlandırılmış Borç Uyarısı", $"{yasliFaturalar.Count} adet faturanın ödeme vadesi 30 günden fazla gecikti!", "Alert", typeof(VadeTakipViewModel));
                }
            }

            // 9. Gün Sonu / Giriş Özeti
            if (profil.EnableDailySummaryAlert)
            {
                var faturalar = await _uow.Faturalar.GetAllAsync();
                var bugunFaturalar = faturalar.Where(f => !f.IsDeleted && f.Tarih.Date == DateTime.Today).ToList();
                decimal bugunSatis = bugunFaturalar.Where(f => f.Tur == "Satış").Sum(f => f.GenelToplam);
                decimal bugunTahsilat = bugunFaturalar.Sum(f => f.GenelToplam - f.Kalan);

                decimal toplamKasa = await _uow.Kasalar.GetBakiyeAsync();
                var bankalar = await _uow.Bankalar.GetAllAsync();
                decimal toplamBanka = bankalar.Sum(b => b.Bakiye);

                AddNotification("Günlük Finansal Özet", $"Satış: {bugunSatis:N2} TL | Tahsilat: {bugunTahsilat:N2} TL | Kasa/Banka: {(toplamKasa + toplamBanka):N2} TL", "Money", typeof(SVM.FinansViewModel));
            }

            // 10. Müşteri Takip Görevleri
            try
            {
                var aktifGorevler = await _uow.MusteriTakip.GetAllActiveGorevlerAsync();
                var vadesiGelenGorevler = aktifGorevler
                    .Where(g => !g.IsDeleted && !g.Tamamlandi && g.GorevTarihi.ToLocalTime().Date <= DateTime.Today)
                    .OrderBy(g => g.GorevTarihi)
                    .ToList();

                if (vadesiGelenGorevler.Any())
                {
                    var klasorler = await _uow.MusteriTakip.GetKlasorlerAsync();
                    var activeKlasorler = klasorler.Where(k => !k.IsDeleted).ToList();
                    var klasorById = activeKlasorler.ToDictionary(k => k.Id);

                    var gecerliGorevler = vadesiGelenGorevler
                        .Where(g => !g.KlasorId.HasValue || g.KlasorId.Value <= 0 || klasorById.ContainsKey(g.KlasorId.Value))
                        .ToList();

                    if (gecerliGorevler.Any())
                    {
                        var ilkGorev = gecerliGorevler[0];
                        ErmayMuhasebe.Models.MusteriTakipKlasor? targetKlasor = null;
                        if (ilkGorev.KlasorId is > 0 && klasorById.TryGetValue(ilkGorev.KlasorId.Value, out var byId))
                        {
                            targetKlasor = byId;
                        }
                        else if (!string.IsNullOrWhiteSpace(ilkGorev.KlasorUuid))
                        {
                            targetKlasor = activeKlasorler.FirstOrDefault(k => string.Equals(k.Uuid, ilkGorev.KlasorUuid, StringComparison.OrdinalIgnoreCase));
                        }

                        int? targetKlasorId = targetKlasor?.Id ?? (ilkGorev.KlasorId is > 0 ? ilkGorev.KlasorId : null);
                        string musteriAdi = !string.IsNullOrWhiteSpace(targetKlasor?.CariUnvan) ? targetKlasor!.CariUnvan : "Müşteri";

                        string msg = gecerliGorevler.Count == 1
                            ? $"{musteriAdi}: {ilkGorev.Baslik} (Tarih: {ilkGorev.GorevTarihi.ToLocalTime():dd.MM.yyyy})"
                            : $"{gecerliGorevler.Count} adet bekleyen müşteri takip görevi var! Öncelikli: {musteriAdi} - {ilkGorev.Baslik}";

                        AddNotification(
                            "Müşteri Takip Görevi",
                            msg,
                            "CalendarClock",
                            typeof(MusteriTakipViewModel),
                            targetKlasorId,
                            "Gorevler");
                    }
                }
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine("MusteriTakipGorev Alert Error: " + ex.Message);
            }
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine("Alert Error: " + ex.Message);
        }
    }

    private async System.Threading.Tasks.Task RunAutoBackupWithNotificationAsync()
    {
        try
        {
            var profil = await _uow.GetFirmaProfiliAsync();
            var backupService = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.BackupService>();
            
            var result = await backupService.RunAutoBackupAsync();
            if (result == true && profil.EnableBackupAlert)
            {
                AddNotification("Otomatik Yedekleme", "Günlük otomatik veritabanı yedeklemesi başarıyla tamamlandı.", "Database", typeof(SettingsViewModel));
            }
        }
        catch (Exception ex)
        {
            var profil = await _uow.GetFirmaProfiliAsync();
            if (profil.EnableBackupAlert)
            {
                AddNotification("Yedekleme Başarısız", $"Otomatik yedekleme işlemi sırasında bir hata oluştu: {ex.Message}", "Database", typeof(SettingsViewModel));
            }
        }
    }

    private void StartCronTimer()
    {
        _cronTimer = new DispatcherTimer
        {
            Interval = TimeSpan.FromMinutes(1)
        };
        _cronTimer.Tick += async (s, e) => await RunCronJobsAsync();
        _cronTimer.Start();
    }

    private async System.Threading.Tasks.Task RunCronJobsAsync()
    {
        try
        {
            // Simple cron: Check if time is 18:00 for backup
            if (DateTime.Now.Hour == 18 && DateTime.Now.Minute == 0)
            {
                var backupService = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.BackupService>();
                // Not running it for now because CreateBackupAsync needs a path
                // await backupService.CreateBackupAsync(null);
            }
        }
        catch { }
    }

    private System.Collections.Generic.Stack<ErmayMuhasebe.Shared.ViewModels.ViewModelBase> _history = new();
    private bool _isNavigatingBack;
    private bool _suppressMenuSelectionNavigation;

    public bool CanGoBack => _history.Count > 0 || (CurrentPage != null && CurrentPage.GetType() != typeof(DashboardViewModel));
    public bool IsNotOnDashboard => CurrentPage != null && CurrentPage.GetType() != typeof(DashboardViewModel);
    public string CurrentPageTitle => ResolvePageTitle(CurrentPage);

    private string ResolvePageTitle(ErmayMuhasebe.Shared.ViewModels.ViewModelBase? page)
    {
        if (page == null) return "Ana Menü";
        var type = page.GetType();
        var menu = MenuItems.FirstOrDefault(m => m.ModelType == type);
        if (menu != null) return menu.Name;
        if (type == typeof(SVM.PortfoyListViewModel)) return "Portföy Listesi";
        return SelectedMenuItem?.Name ?? "Ana Menü";
    }

    [CommunityToolkit.Mvvm.Input.RelayCommand]
    public void GoHome()
    {
        NavigateTo(typeof(DashboardViewModel), isRoot: true);
        if (CurrentPage is DashboardViewModel dash)
        {
            _ = dash.LoadStatsAsync();
        }
    }

    [CommunityToolkit.Mvvm.Input.RelayCommand]
    public void GoBack()
    {
        if (IsQuickSearchOpen)
        {
            IsQuickSearchOpen = false;
            return;
        }

        if (CurrentPage is IHandleBack handler && handler.HandleBack())
        {
            return;
        }

        if (CurrentPage is SVM.FinansViewModel finansVm && finansVm.HandleBack())
        {
            return;
        }

        while (_history.Count > 0)
        {
            var prev = _history.Pop();
            if (prev != null && prev.GetType() != CurrentPage?.GetType())
            {
                _isNavigatingBack = true;
                CurrentPage = prev;
                _isNavigatingBack = false;

                var matchingMenu = MenuItems.FirstOrDefault(m => m.ModelType == prev.GetType());
                if (matchingMenu != null && SelectedMenuItem != matchingMenu)
                {
                    _suppressMenuSelectionNavigation = true;
                    SelectedMenuItem = matchingMenu;
                    _suppressMenuSelectionNavigation = false;
                }

                OnPropertyChanged(nameof(CanGoBack));
                OnPropertyChanged(nameof(IsNotOnDashboard));
                OnPropertyChanged(nameof(CurrentPageTitle));
                return;
            }
        }

        if (CurrentPage != null && CurrentPage.GetType() != typeof(DashboardViewModel))
        {
            // Geçmiş yığını boşsa doğrudan Ana Menü (Dashboard) ekranına dön
            GoHome();
        }
    }

    partial void OnCurrentPageChanging(ErmayMuhasebe.Shared.ViewModels.ViewModelBase? value)
    {
        // Geri gitmiyorsak ve sayfa gerçekten değişiyorsa geçmişe at
        if (!_isNavigatingBack && CurrentPage != null && value != null && value != CurrentPage)
        {
            // Aynı tipte sayfalar arası geçişte (örn. menüden tekrar tıklama) yığına ekleme
            if (value.GetType() == CurrentPage.GetType()) return;

            _history.Push(CurrentPage);
            
            if (_history.Count > 20)
            {
                var temp = _history.ToArray().Take(20).Reverse();
                _history = new System.Collections.Generic.Stack<ErmayMuhasebe.Shared.ViewModels.ViewModelBase>(temp);
            }
        }
    }

    partial void OnCurrentPageChanged(ErmayMuhasebe.Shared.ViewModels.ViewModelBase? value)
    {
        if (value != null)
        {
            var matchingMenu = MenuItems.FirstOrDefault(m => m.ModelType == value.GetType());
            if (matchingMenu != null && SelectedMenuItem != matchingMenu)
            {
                _suppressMenuSelectionNavigation = true;
                SelectedMenuItem = matchingMenu;
                _suppressMenuSelectionNavigation = false;
            }
        }

        OnPropertyChanged(nameof(CanGoBack));
        OnPropertyChanged(nameof(IsNotOnDashboard));
        OnPropertyChanged(nameof(CurrentPageTitle));
        value?.OnNavigatedTo();
    }

    partial void OnSelectedMenuItemChanged(MenuItemViewModel? value)
    {
        if (_suppressMenuSelectionNavigation || value == null || value.IsHeader) return;
        
        // Ana Menü'ye tıklandığında geçmişi sıfırla; diğer menüler arası geçişte geçmişi koru ki Geri butonu bir önceki menüye dönebilsin
        bool isHome = value.ModelType == typeof(DashboardViewModel);
        NavigateTo(value.ModelType, isRoot: isHome);
    }

    public void HandleMenuItemClicked(MenuItemViewModel? item)
    {
        if (item == null || item.IsHeader || item.ModelType == null) return;
        bool isHome = item.ModelType == typeof(DashboardViewModel);
        if (SelectedMenuItem != item)
        {
            SelectedMenuItem = item;
        }
        else if (CurrentPage == null || CurrentPage.GetType() != item.ModelType)
        {
            NavigateTo(item.ModelType, isRoot: isHome);
        }
        else if (isHome && CurrentPage is DashboardViewModel dash)
        {
            _ = dash.LoadStatsAsync();
        }
    }

    public void NavigateTo(System.Type? viewModelType, bool isRoot = false)
    {
        if (viewModelType == null) return;
        
        if (isRoot)
        {
            _isNavigatingBack = true;
            _history.Clear();
        }

        var vm = _serviceProvider.GetRequiredService(viewModelType) as ErmayMuhasebe.Shared.ViewModels.ViewModelBase;
        if (vm != null)
        {
            if (isRoot || IsMainModule(vm) || global::Avalonia.Application.Current?.ApplicationLifetime is not global::Avalonia.Controls.ApplicationLifetimes.IClassicDesktopStyleApplicationLifetime)
            {
                CurrentPage = vm;
            }
            else
            {
                // Masaüstünde ve root olmayan (alt sayfa/detay) modülleri pencere olarak aç
                WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(vm));
            }

            var matchingMenu = MenuItems.FirstOrDefault(m => m.ModelType == vm.GetType());
            if (matchingMenu != null && SelectedMenuItem != matchingMenu)
            {
                _suppressMenuSelectionNavigation = true;
                SelectedMenuItem = matchingMenu;
                _suppressMenuSelectionNavigation = false;
            }
        }

        if (isRoot)
        {
            _isNavigatingBack = false;
        }

        OnPropertyChanged(nameof(CanGoBack));
        OnPropertyChanged(nameof(IsNotOnDashboard));
        OnPropertyChanged(nameof(CurrentPageTitle));
    }

    [CommunityToolkit.Mvvm.Input.RelayCommand]
    private void Logout()
    {
        _ = _supabaseClient.StopRealtimeAsync();
        try { _cronTimer?.Stop(); } catch { }
        try
        {
            if (global::Avalonia.Application.Current is App app)
            {
                app.CloseAllModuleWindows();
            }
        }
        catch { }

        _yearContext.CurrentYear = 0;
        IsAuthenticated = false;
        CurrentPage = null;
        _history.Clear();
        Notifications.Clear();
        _dismissedAlertKeys.Clear();
        ActiveAuthView = LoginViewModel;

        CurrentUserName = "Admin";

        _supabaseClient.SessionToken = string.Empty;
        _supabaseClient.CurrentTenantId = ErmayMuhasebe.Data.Constants.DefaultEnterpriseTenant;
        _supabaseClient.InvalidateAllCache();
        _supabaseClient.ClearDiskCache();
        _settings.SaveTenantId(ErmayMuhasebe.Data.Constants.DefaultEnterpriseTenant);

        if (LoginViewModel != null)
        {
            if (LoginViewModel.RememberMe && !ErmayMuhasebe.Services.AppLifecycleState.IsResetting)
            {
                LoginViewModel.LoadSavedCredentials();
            }
            else
            {
                LoginViewModel.Password = "";
            }
        }
    }

    public void ShowYearSelection(ErmayMuhasebe.Services.SessionService? session = null)
    {
        try
        {
            ShowYearSelectionInternal(session);
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"[MainVM] ShowYearSelection error: {ex.Message}");
        }
    }

    private void ShowYearSelectionInternal(ErmayMuhasebe.Services.SessionService? session = null)
    {
        var sess = session ?? _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.SessionService>();
        var yearCtx = _serviceProvider.GetRequiredService<ErmayMuhasebe.Services.IYearContext>();
        var dataProvider = _serviceProvider.GetRequiredService<ErmayMuhasebe.Repositories.DataProviders.IDataProvider>();

        // Kullanıcı adı ve şifre girildikten sonra (mali yıl daha önce belirlenmiş olsa bile)
        // her zaman Mali Yıl Seçimi ekranı gösterilir; otomatik geçiş yapılmaz.
        YearSelectionViewModel = new YearSelectionViewModel(
            yearCtx,
            dataProvider,
            _supabaseClient,
            _settings,
            _rolloverService,
            onYearSelected: (selectedYear) =>
            {
                CompleteLoginWithYear(selectedYear, sess);
            },
            onBackToLogin: () =>
            {
                if (IsAuthenticated)
                {
                    ActiveAuthView = this;
                }
                else
                {
                    _supabaseClient.CurrentTenantId = ErmayMuhasebe.Data.Constants.DefaultEnterpriseTenant;
                    _settings.SaveTenantId(ErmayMuhasebe.Data.Constants.DefaultEnterpriseTenant);
                    ActiveAuthView = LoginViewModel;
                }
            },
            isAlreadyAuthenticated: IsAuthenticated);

        ActiveAuthView = YearSelectionViewModel;
    }

    public void RefreshFiscalYearInfo()
    {
        OnPropertyChanged(nameof(ActiveFiscalYear));
        OnPropertyChanged(nameof(DatabaseModeText));
        RefreshStatusBarItems();
    }

    [RelayCommand]
    public void SwitchFiscalYear()
    {
        ShowYearSelection();
    }

    private void CompleteLoginWithYear(int selectedYear, ErmayMuhasebe.Services.SessionService session)
    {
        _yearContext.CurrentYear = selectedYear;

        IsAuthenticated = true;
        ActiveAuthView = this;
        _history.Clear();

        try
        {
            var newDbVm = _serviceProvider.GetRequiredService<DashboardViewModel>();
            _isNavigatingBack = true;
            CurrentPage = newDbVm;
            _isNavigatingBack = false;
            _ = newDbVm.LoadStatsAsync();
        }
        catch { }

        _suppressMenuSelectionNavigation = true;
        SelectedMenuItem = MenuItems.First();
        _suppressMenuSelectionNavigation = false;

        OnPropertyChanged(nameof(ActiveFiscalYear));
        OnPropertyChanged(nameof(DatabaseModeText));
        OnPropertyChanged(nameof(CanGoBack));
        OnPropertyChanged(nameof(IsNotOnDashboard));
        OnPropertyChanged(nameof(CurrentPageTitle));
        RefreshStatusBarItems();

        // Kullanıcının kayıtlı ve okunmuş/silinmiş bildirim durumunu diskten yükle
        LoadSavedNotifications();
        AddNotification("Giriş Yapıldı", $"{CurrentUserName} kullanıcısı {selectedYear} yılına başarıyla giriş yaptı.", "Person", typeof(DashboardViewModel));
        
        // Start Direct Supabase Realtime & Health Monitor cleanly after UI renders
        _ = Task.Run(async () =>
        {
            try
            {
                await _supabaseClient.PingAsync();
                await _supabaseClient.StartRealtimeAsync();
                UpdateSyncBadge();
            }
            catch { }
            try { _ = StartAutoSync(); } catch { }
            try { _ = RunAutoBackupWithNotificationAsync(); } catch { }
            try { _ = RunAlertChecksAsync(); } catch { }
        });

        // Firma profili ve PDF ayarlarını seçilen yıla göre yükle
        _ = Task.Run(async () =>
        {
            try
            {
                var pdf = _serviceProvider.GetService<ErmayMuhasebe.Services.PdfService>();
                if (pdf != null)
                {
                    var profil = await _uow.GetFirmaProfiliAsync();
                    if (profil != null)
                    {
                        pdf.ShowLogoFatura = profil.LogoFatura;
                        pdf.ShowLogoSiparis = profil.LogoSiparis;
                        pdf.ShowLogoTeklif = profil.LogoTeklif;
                        pdf.ShowLogoEkstre = profil.LogoEkstre;
                        pdf.ShowLogoRaporlar = profil.LogoRaporlar;
                        pdf.ShowLogoTahsilat = profil.LogoTahsilat;
                        pdf.ShowLogoOdeme = profil.LogoOdeme;
                        pdf.ShowLogoAcilisBakiye = profil.LogoAcilisBakiye;
                        if (!string.IsNullOrEmpty(profil.LogoBase64))
                        {
                            try { pdf.LogoBytes = Convert.FromBase64String(profil.LogoBase64); } catch { }
                        }
                    }
                }
            }
            catch { }
        });
        
        // Start Cron Timer
        StartCronTimer();
        
        // Start Session Monitor (30 min)
        session.Start(30);
    }

    private bool IsMainModule(object vm)
    {
        if (vm == null) return false;
        var type = vm.GetType();
        var name = type.Name;
        return MenuItems.Any(m => m.ModelType == type) ||
               name.EndsWith("ListViewModel") ||
               name == "DashboardViewModel" ||
               name == "SettingsViewModel" ||
               name == "ToolsViewModel" ||
               name == "FinansViewModel" ||
               name == "KanbanViewModel" ||
               name == "VadeTakipViewModel" ||
               name == "MusteriTakipViewModel" ||
               name == "MaliyetHesaplamaViewModel" ||
               name == "PortfoyListViewModel";
    }

    private int _internetCheckCounter = 0;
    private int _liveModuleSyncCounter = 0;
    private bool _lastInternetStatus = true;
    private bool _isCheckingInternet = false;

    private async Task<bool> CheckInternetConnectionAsync()
    {
        try
        {
            if (!System.Net.NetworkInformation.NetworkInterface.GetIsNetworkAvailable())
                return false;

            using (var client = new System.Net.Sockets.TcpClient())
            {
                using (var cts = new System.Threading.CancellationTokenSource(2000))
                {
                    await client.ConnectAsync("8.8.8.8", 53, cts.Token);
                    return client.Connected;
                }
            }
        }
        catch
        {
            return false;
        }
    }

    public async Task TriggerInternetCheckAsync()
    {
        if (_isCheckingInternet) return;
        _isCheckingInternet = true;
        try
        {
            _lastInternetStatus = await CheckInternetConnectionAsync();
            IsOnline = _lastInternetStatus;
            
            global::Avalonia.Threading.Dispatcher.UIThread.Post(() => 
            {
                RefreshStatusBarItems();
            });
        }
        catch { }
        finally
        {
            _isCheckingInternet = false;
        }
    }

    private async System.Threading.Tasks.Task UpdateLiveStatusBarInfo()
    {
        try
        {
            LiveDateTime = DateTime.Now.ToString("dd.MM.yyyy HH:mm:ss");

            if (CurrentSettings.ShowSystemUsage)
            {
                try
                {
                    var process = System.Diagnostics.Process.GetCurrentProcess();
                    var ramUsage = process.PrivateMemorySize64 / 1024 / 1024; // MB
                    LiveSystemUsage = $"RAM: {ramUsage} MB";
                }
                catch { }
            }

            // Update exchange rates every 15 seconds (or immediately via wss://socket.doviz.com event)
            if (CurrentSettings.ShowExchangeRates && (DateTime.Now.Second % 15 == 0 || string.IsNullOrEmpty(LiveExchangeRates) || LiveExchangeRates.Contains("Yükleniyor")))
            {
                _ = UpdateExchangeRatesAsync();
            }

            // Akıllı arka plan canlı senkronizasyon nabzı:
            // WebSocket bağlıyken anlık olaylar zaten OnTableChanged ile gelir (gereksiz 4 sn cache silme fırtınası yapılmaz);
            // WebSocket geçici koptuğunda 15 saniyede bir güvenli yedek yenileme çalışır.
            _liveModuleSyncCounter++;
            if (_liveModuleSyncCounter >= 15)
            {
                _liveModuleSyncCounter = 0;
                if (IsAuthenticated && _supabaseClient.IsOnline && !_supabaseClient.IsRealtimeConnected &&
                    !ErmayMuhasebe.Services.AppLifecycleState.IsResetting &&
                    !_supabaseClient.BaseUrl.Contains("fake.supabase.local", StringComparison.OrdinalIgnoreCase))
                {
                    _supabaseClient.InvalidateAllCache();
                    DispatchRealtimeRefresh("*");
                }
            }

            // Internet Status Check (every 5 seconds or first tick) without blocking UI timer
            _internetCheckCounter++;
            if ((_internetCheckCounter >= 5 || _internetCheckCounter == 1) && !_isCheckingInternet)
            {
                if (_internetCheckCounter >= 5) _internetCheckCounter = 1;
                _ = TriggerInternetCheckAsync();
            }

            // Update Online Status
            IsOnline = _lastInternetStatus;

            // Refresh text in items
            RefreshStatusBarItems();
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"[MainViewModel] Live Status Update Exception: {ex.Message}");
        }
    }

    private bool _isUpdatingRates = false;
    private async System.Threading.Tasks.Task UpdateExchangeRatesAsync()
    {
        if (_isUpdatingRates) return;
        _isUpdatingRates = true;
        try
        {
            if (string.IsNullOrEmpty(LiveExchangeRates))
            {
                LiveExchangeRates = "USD: Yükleniyor...";
            }

            var usd = await _dovizService.GetLiveRateAsync("USD");
            var brent = await _dovizService.GetLiveRateAsync("BRENT");

            var parts = new List<string>();
            if (usd > 0) parts.Add($"USD: {usd:N4} ₺");
            if (brent > 0)
            {
                // doviz.com Brent Petrol (USD) -> TRY ve USD gösterimi
                decimal brentTry = (usd > 0) ? Math.Round(brent * usd, 2) : 0;
                if (brentTry > 0)
                {
                    parts.Add($"BRENT: {brentTry:N2} ₺ (${brent:N2})");
                }
                else
                {
                    parts.Add($"BRENT: ${brent:N2}");
                }
            }

            if (parts.Count > 0)
            {
                LiveExchangeRates = string.Join(" | ", parts);
            }

            RefreshStatusBarItems();
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"[MainViewModel] Exchange rate update exception: {ex.Message}");
        }
        finally
        {
            _isUpdatingRates = false;
        }
    }

    [ObservableProperty] private bool _isStatusBarEditMode = false;
    private List<string>? _pendingItemsOrder;

    public void RefreshStatusBarItems()
    {
        var items = new List<StatusBarItemViewModel>();
        var settings = CurrentSettings;
        var order = IsStatusBarEditMode && _pendingItemsOrder != null ? _pendingItemsOrder : settings.ItemsOrder;

        foreach (var itemId in order)
        {
            double itemOffsetX = 0;
            if (settings.ItemsMargins != null && settings.ItemsMargins.ContainsKey(itemId))
            {
                itemOffsetX = settings.ItemsMargins[itemId];
            }

            switch (itemId)
            {
                case "Version":
                    if (settings.ShowVersion) items.Add(new StatusBarItemViewModel("Version", AppVersion, "Tag", itemOffsetX));
                    break;
                case "User":
                    if (settings.ShowUser) items.Add(new StatusBarItemViewModel("User", CurrentUserName, "Person", itemOffsetX));
                    break;
                case "SyncStatus":
                    if (settings.ShowSyncStatus) items.Add(new StatusBarItemViewModel("SyncStatus", SyncStatusText, "CloudCheckmark", itemOffsetX));
                    break;
                case "ConnectionStatus":
                    if (settings.ShowConnectionStatus) items.Add(new StatusBarItemViewModel("ConnectionStatus", IsOnline ? "Çevrimiçi" : "Çevrimdışı", IsOnline ? "Wifi" : "WifiWarning", itemOffsetX));
                    break;
                case "ExchangeRates":
                    if (settings.ShowExchangeRates) items.Add(new StatusBarItemViewModel("ExchangeRates", LiveExchangeRates, "Money", itemOffsetX));
                    break;
                case "SystemUsage":
                    if (settings.ShowSystemUsage) items.Add(new StatusBarItemViewModel("SystemUsage", LiveSystemUsage, "Laptop", itemOffsetX));
                    break;
                case "DateTime":
                    if (settings.ShowDateTime) items.Add(new StatusBarItemViewModel("DateTime", LiveDateTime, "Clock", itemOffsetX));
                    break;
                case "Copyright":
                    if (settings.ShowCopyright) items.Add(new StatusBarItemViewModel("Copyright", "ERMAY Bilişim A.Ş. © 2025", "ShieldCheckmark", itemOffsetX));
                    break;
            }
        }

        // Smart update: Avoid replacing the entire collection if not necessary
        // This is crucial for maintaining drag-drop state and animations
        if (StatusBarItems.Count != items.Count)
        {
            StatusBarItems = new ObservableCollection<StatusBarItemViewModel>(items);
        }
        else
        {
            // If count is same, update properties of existing items or reorder them if needed
            // But if we are in EditMode, we let MoveStatusBarItem handle the UI order
            if (!IsStatusBarEditMode)
            {
                for (int i = 0; i < items.Count; i++)
                {
                    if (StatusBarItems[i].Id != items[i].Id)
                    {
                        // Different item at this position, find it and move or replace
                        var existing = StatusBarItems.FirstOrDefault(x => x.Id == items[i].Id);
                        if (existing != null)
                        {
                            int oldIndex = StatusBarItems.IndexOf(existing);
                            StatusBarItems.Move(oldIndex, i);
                        }
                        else
                        {
                            StatusBarItems[i] = items[i];
                        }
                    }
                    
                    // Update text/icon if changed
                    if (StatusBarItems[i].Text != items[i].Text) StatusBarItems[i].Text = items[i].Text;
                    if (StatusBarItems[i].Icon != items[i].Icon) StatusBarItems[i].Icon = items[i].Icon;
                    if (StatusBarItems[i].OffsetX != items[i].OffsetX) StatusBarItems[i].OffsetX = items[i].OffsetX;
                }
            }
            else
            {
                // In edit mode, only update text/icon, don't touch the order (user is managing it)
                foreach (var newItem in items)
                {
                    var existing = StatusBarItems.FirstOrDefault(x => x.Id == newItem.Id);
                    if (existing != null)
                    {
                        if (existing.Text != newItem.Text) existing.Text = newItem.Text;
                        if (existing.Icon != newItem.Icon) existing.Icon = newItem.Icon;
                        if (existing.OffsetX != newItem.OffsetX) existing.OffsetX = newItem.OffsetX;
                    }
                }
            }
        }
    }

    public void MoveStatusBarItem(string draggedId, string targetId)
    {
        if (draggedId == targetId) return;

        if (!IsStatusBarEditMode)
        {
            StartStatusBarEdit();
        }

        if (_pendingItemsOrder != null)
        {
            int oldIndex = _pendingItemsOrder.IndexOf(draggedId);
            int newIndex = _pendingItemsOrder.IndexOf(targetId);

            if (oldIndex != -1 && newIndex != -1)
            {
                _pendingItemsOrder.RemoveAt(oldIndex);
                _pendingItemsOrder.Insert(newIndex, draggedId);
                
                // Optimized update: Move the item in the actual UI collection
                var itemToMove = StatusBarItems.FirstOrDefault(i => i.Id == draggedId);
                var targetItem = StatusBarItems.FirstOrDefault(i => i.Id == targetId);

                if (itemToMove != null && targetItem != null)
                {
                    int currentUiIndex = StatusBarItems.IndexOf(itemToMove);
                    int targetUiIndex = StatusBarItems.IndexOf(targetItem);
                    
                    if (currentUiIndex != -1 && targetUiIndex != -1 && currentUiIndex != targetUiIndex)
                    {
                        var newList = StatusBarItems.ToList();
                        newList.RemoveAt(currentUiIndex);
                        newList.Insert(targetUiIndex, itemToMove);
                        StatusBarItems = new ObservableCollection<StatusBarItemViewModel>(newList);
                    }
                }
                
                // Anında otomatik kaydet: Ayarlar sekmesindeyken sürükle-bırak yapıldığında sola kaymasını önler
                CurrentSettings.ItemsOrder = _pendingItemsOrder.ToList();
                StatusService.SaveSettings(CurrentSettings);
            }
        }
    }

    public void AdjustItemMargin(string draggedId, double deltaX)
    {
        if (CurrentSettings.ItemsMargins == null) CurrentSettings.ItemsMargins = new System.Collections.Generic.Dictionary<string, double>();
        
        double currentOffsetX = CurrentSettings.ItemsMargins.ContainsKey(draggedId) ? CurrentSettings.ItemsMargins[draggedId] : 0;
        double newOffsetX = currentOffsetX + deltaX;
        
        CurrentSettings.ItemsMargins[draggedId] = newOffsetX;
        
        var item = StatusBarItems.FirstOrDefault(i => i.Id == draggedId);
        if (item != null)
        {
            item.OffsetX = newOffsetX;
        }
        
        StatusService.SaveSettings(CurrentSettings);
    }

    [RelayCommand]
    public void StartStatusBarEdit()
    {
        _pendingItemsOrder = CurrentSettings.ItemsOrder.ToList();
        IsStatusBarEditMode = true;
        RefreshStatusBarItems();
    }

    [RelayCommand]
    public void SaveStatusBarEdit()
    {
        if (_pendingItemsOrder != null)
        {
            CurrentSettings.ItemsOrder = _pendingItemsOrder.ToList();
            StatusService.SaveSettings(CurrentSettings);
        }
        IsStatusBarEditMode = false;
        _pendingItemsOrder = null;
        RefreshStatusBarItems();
    }

    [RelayCommand]
    public void CancelStatusBarEdit()
    {
        IsStatusBarEditMode = false;
        _pendingItemsOrder = null;
        RefreshStatusBarItems();
    }

    // ==================== HIZLI ARAMA (Ctrl+K) ====================
    [ObservableProperty] private bool _isQuickSearchOpen;
    [ObservableProperty] private string _quickSearchQuery = "";
    [ObservableProperty] private ObservableCollection<QuickSearchResultItem> _quickSearchResults = new();

    private System.Threading.CancellationTokenSource? _quickSearchCts;

    partial void OnQuickSearchQueryChanged(string value)
    {
        _quickSearchCts?.Cancel();
        _quickSearchCts = new System.Threading.CancellationTokenSource();
        var token = _quickSearchCts.Token;
        _ = System.Threading.Tasks.Task.Delay(120, token).ContinueWith(t =>
        {
            if (!t.IsCanceled)
            {
                _ = PerformQuickSearchAsync(value);
            }
        }, token);
    }

    [RelayCommand]
    public async System.Threading.Tasks.Task OpenQuickSearchAsync()
    {
        IsQuickSearchOpen = true;
        QuickSearchQuery = "";
        await PerformQuickSearchAsync("");
    }

    [RelayCommand]
    public void CloseQuickSearch()
    {
        IsQuickSearchOpen = false;
    }

    private async System.Threading.Tasks.Task PerformQuickSearchAsync(string query)
    {
        try
        {
            var results = new System.Collections.Generic.List<QuickSearchResultItem>();
            var trimmed = (query ?? "").Trim();

            // 1. Modül / Menü sonuçları
            foreach (var m in MenuItems.Where(x => !x.IsHeader && x.ModelType != null))
            {
                if (string.IsNullOrEmpty(trimmed) ||
                    ErmayMuhasebe.Shared.Helpers.TurkishSearchHelper.MatchSearch(m.Name, trimmed))
                {
                    results.Add(new QuickSearchResultItem(
                        Category: "Modül",
                        Title: m.Name,
                        Subtitle: "Sayfaya git",
                        IconKey: m.IconKey,
                        TargetType: m.ModelType,
                        SearchText: null));
                }
            }

            // 2. Canlı Cari ve Stok arama (kullanıcı yazmaya başladığında)
            if (!string.IsNullOrEmpty(trimmed))
            {
                try
                {
                    var cariler = await _uow.Cariler.GetAllAsync();
                    foreach (var c in cariler
                        .Where(c => !c.IsDeleted &&
                                    ErmayMuhasebe.Shared.Helpers.TurkishSearchHelper.MatchSearch($"{c.Unvan} {c.CariKod}", trimmed))
                        .Take(5))
                    {
                        results.Add(new QuickSearchResultItem(
                            Category: "Cari Hesap",
                            Title: c.Unvan ?? "",
                            Subtitle: $"{c.Grup ?? "Cari"} • Bakiye: {c.Bakiye:N2} ₺",
                            IconKey: "People",
                            TargetType: typeof(CariListViewModel),
                            SearchText: c.Unvan ?? ""));
                    }
                }
                catch { }

                try
                {
                    var stoklar = await _uow.Stoklar.GetAllAsync();
                    foreach (var s in stoklar
                        .Where(s => !s.IsDeleted &&
                                    ErmayMuhasebe.Shared.Helpers.TurkishSearchHelper.MatchSearch($"{s.StokAdi} {s.StokKodu}", trimmed))
                        .Take(5))
                    {
                        results.Add(new QuickSearchResultItem(
                            Category: "Stok Kartı",
                            Title: s.StokAdi ?? "",
                            Subtitle: $"Kod: {s.StokKodu} • Miktar: {s.Miktar:N2} {s.Birim}",
                            IconKey: "Box",
                            TargetType: typeof(StokListViewModel),
                            SearchText: s.StokAdi ?? ""));
                    }
                }
                catch { }
            }

            await Dispatcher.UIThread.InvokeAsync(() =>
            {
                QuickSearchResults = new ObservableCollection<QuickSearchResultItem>(results.Take(12));
            });
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"[QuickSearch] Error: {ex.Message}");
        }
    }

    [RelayCommand]
    public void SelectQuickSearchItem(QuickSearchResultItem? item)
    {
        if (item == null) return;
        IsQuickSearchOpen = false;
        if (item.TargetType != null)
        {
            bool isHome = item.TargetType == typeof(DashboardViewModel);
            NavigateTo(item.TargetType, isRoot: isHome);

            if (!string.IsNullOrEmpty(item.SearchText))
            {
                if (CurrentPage is CariListViewModel cariVm)
                {
                    cariVm.SearchString = item.SearchText;
                }
                else if (CurrentPage is StokListViewModel stokVm)
                {
                    stokVm.FilterStokAdi = item.SearchText;
                }
            }
        }
    }

    // =========================================================================
    // SUPABASE NATIVE OTOMATİK GÜNCELLEME (EV PC & İŞ PC TEK TIKLA GÜNCELLEME)
    // =========================================================================
    private async Task CheckForUpdatesSilentlyAsync()
    {
        if (_appUpdateService == null) return;
        try
        {
            await Task.Delay(3500).ConfigureAwait(false);
            var result = await _appUpdateService.CheckForUpdatesAsync().ConfigureAwait(false);
            if (result.IsUpdateAvailable && result.LatestRelease != null)
            {
                await Dispatcher.UIThread.InvokeAsync(() =>
                {
                    ApplyUpdateCheckResult(result);
                    AddNotification(
                        $"Yeni Sürüm Hazır (v{result.LatestRelease.Version})",
                        string.IsNullOrWhiteSpace(result.LatestRelease.ReleaseNotes)
                            ? "Yeni güncelleme mevcut. Üst bardaki Güncelleme butonuna tıklayarak tek tıkla güncelleyebilirsiniz."
                            : result.LatestRelease.ReleaseNotes,
                        "ArrowDownload",
                        typeof(SettingsViewModel));

                    if (result.LatestRelease.IsMandatory)
                    {
                        IsUpdateDialogOpen = true;
                    }
                });
            }
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"[MainViewModel] Silent update check error: {ex.Message}");
        }
    }

    private void ApplyUpdateCheckResult(ErmayMuhasebe.Models.AppUpdateCheckResult result)
    {
        if (result.IsUpdateAvailable && result.LatestRelease != null)
        {
            AvailableUpdate = result.LatestRelease;
            IsUpdateAvailable = true;
            RequiresFullInstallerUpdate = result.RequiresFullInstaller;
            UpdateBannerText = $"Güncelleme v{result.LatestRelease.Version}";
            UpdateErrorText = string.Empty;

            if (result.RequiresFullInstaller)
            {
                UpdateWarningText = $"Bu sürüm (v{result.LatestRelease.Version}), mevcut sürümünüzden doğrudan yama ile kurulamaz. Lütfen tam kurulum paketini (VK_On_Muhasebe_Kurulum.exe) çalıştırın.";
            }
            else if (result.RequiresSchemaMigration)
            {
                UpdateWarningText = $"Uyarı: Bu sürüm Supabase veritabanı şeması v{result.LatestRelease.MinSchemaVersion} gerektirir. Güncellemeden önce ilgili SQL migration dosyasını Supabase'de çalıştırdığınızdan emin olun.";
            }
            else
            {
                UpdateWarningText = string.Empty;
            }
        }
        else
        {
            AvailableUpdate = null;
            IsUpdateAvailable = false;
            RequiresFullInstallerUpdate = false;
            UpdateBannerText = string.Empty;
            UpdateWarningText = string.Empty;
        }
    }

    [RelayCommand]
    private async Task CheckForUpdatesAsync()
    {
        if (_appUpdateService == null || IsUpdatingApp) return;
        UpdateErrorText = string.Empty;
        try
        {
            var result = await _appUpdateService.CheckForUpdatesAsync();
            ApplyUpdateCheckResult(result);
            if (result.IsUpdateAvailable && result.LatestRelease != null)
            {
                IsUpdateDialogOpen = true;
            }
        }
        catch (Exception ex)
        {
            UpdateErrorText = $"Güncelleme kontrolü başarısız: {ex.Message}";
        }
    }

    [RelayCommand]
    private void OpenUpdateDialog()
    {
        if (AvailableUpdate == null) return;
        UpdateErrorText = string.Empty;
        IsUpdateDialogOpen = true;
    }

    [RelayCommand]
    private void CloseUpdateDialog()
    {
        if (!CanDismissUpdateDialog) return;
        IsUpdateDialogOpen = false;
    }

    [RelayCommand]
    private async Task InstallUpdateAsync()
    {
        if (_appUpdateService == null || AvailableUpdate == null || IsUpdatingApp) return;
        if (RequiresFullInstallerUpdate)
        {
            UpdateErrorText = "Bu güncelleme için tam kurulum paketi (VK_On_Muhasebe_Kurulum.exe) gereklidir.";
            return;
        }

        IsUpdatingApp = true;
        UpdateErrorText = string.Empty;
        UpdateProgressPercent = 0;
        UpdateProgressText = $"v{AvailableUpdate.Version} indiriliyor...";

        try
        {
            var progress = new Progress<ErmayMuhasebe.Models.AppUpdateDownloadProgress>(p =>
            {
                Dispatcher.UIThread.Post(() =>
                {
                    UpdateProgressPercent = p.Percentage;
                    UpdateProgressText = p.StatusText;
                });
            });

            string verifiedZip = await _appUpdateService.DownloadAndVerifyUpdateAsync(AvailableUpdate, progress);

            UpdateProgressPercent = 100;
            UpdateProgressText = "Dosyalar hazırlanıyor ve uygulama yeniden başlatılıyor...";

            var applyResult = await _appUpdateService.StageAndLaunchUpdateAsync(verifiedZip, AvailableUpdate);
            if (!applyResult.Success)
            {
                UpdateErrorText = applyResult.Message;
                IsUpdatingApp = false;
                return;
            }

            if (applyResult.ShouldExitApplication)
            {
                try { await _supabaseClient.StopRealtimeAsync(); } catch { }
                Dispatcher.UIThread.Post(() =>
                {
                    if (global::Avalonia.Application.Current?.ApplicationLifetime is global::Avalonia.Controls.ApplicationLifetimes.IClassicDesktopStyleApplicationLifetime desktop)
                    {
                        desktop.Shutdown(0);
                    }
                });
            }
        }
        catch (Exception ex)
        {
            UpdateErrorText = $"Güncelleme başarısız: {ex.Message}";
            UpdateProgressText = string.Empty;
            IsUpdatingApp = false;
        }
    }
}

public record QuickSearchResultItem(
    string Category,
    string Title,
    string Subtitle,
    string IconKey,
    System.Type? TargetType,
    string? SearchText);

public partial class StatusBarItemViewModel : ObservableObject
{
    public string Id { get; }
    [ObservableProperty] private string _text;
    [ObservableProperty] private string _icon;
    [ObservableProperty] private double _offsetX;

    public StatusBarItemViewModel(string id, string text, string icon, double offsetX = 0)
    {
        Id = id;
        _text = text;
        _icon = icon;
        _offsetX = offsetX;
    }
}

public class MenuItemViewModel
{
    public string Name { get; }
    public string IconKey { get; }
    public System.Type? ModelType { get; }
    public bool IsHeader => ModelType == null;
    public IBrush DockBadgeBrush { get; }

    public MenuItemViewModel(System.Type? modelType, string name, string iconKey)
    {
        ModelType = modelType!;
        Name = name;
        IconKey = iconKey;
        DockBadgeBrush = CreateDockSquircleBrush(iconKey);
    }

    private static IBrush CreateDockSquircleBrush(string iconKey)
    {
        (string start, string end) = iconKey switch
        {
            "Home" => ("#2563EB", "#5E5CE6"),
            "People" => ("#38BDF8", "#0284C7"),
            "Box" => ("#FB923C", "#EA580C"),
            "Document" => ("#FF5F57", "#DC2626"),
            "Money" => ("#34D399", "#059669"),
            "CalendarClock" => ("#A78BFA", "#7C3AED"),
            "ChartMultiple" => ("#60A5FA", "#2563EB"),
            "ClipboardText" => ("#FBBF24", "#D97706"),
            "Tag" => ("#2DD4BF", "#0D9488"),
            "Board" => ("#818CF8", "#4F46E5"),
            "Calculator" => ("#22D3EE", "#0891B2"),
            "PeopleSearch" => ("#F472B6", "#DB2777"),
            "Wrench" => ("#94A3B8", "#475569"),
            "Settings" => ("#64748B", "#334155"),
            _ => ("#3B82F6", "#2563EB")
        };

        return new ImmutableLinearGradientBrush(
            new[]
            {
                new ImmutableGradientStop(0, Color.Parse(start)),
                new ImmutableGradientStop(1, Color.Parse(end))
            },
            startPoint: new global::Avalonia.RelativePoint(0, 0, global::Avalonia.RelativeUnit.Relative),
            endPoint: new global::Avalonia.RelativePoint(1, 1, global::Avalonia.RelativeUnit.Relative));
    }
}
