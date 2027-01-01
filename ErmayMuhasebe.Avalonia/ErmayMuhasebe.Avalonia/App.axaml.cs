using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Data.Core;
using Avalonia.Data.Core.Plugins;
using System.Linq;
using Avalonia.Markup.Xaml;
using Avalonia.Threading;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;
using SVM = ErmayMuhasebe.Shared.ViewModels;
using ErmayMuhasebe.Avalonia.Views;
using Microsoft.Extensions.DependencyInjection;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Avalonia.Services;
using ErmayMuhasebe.Repositories.DataProviders;
using System;
using System.Net.Http;
using System.Threading.Tasks;

using ErmayMuhasebe.Avalonia.Messages;
using CommunityToolkit.Mvvm.Messaging;
using FluentIcons.Avalonia.Fluent;
using FluentIcons.Common;

namespace ErmayMuhasebe.Avalonia;

public partial class App : Application, IRecipient<ShowCariDetailMessage>, IRecipient<NavigateViewModelMessage>
{
    public IServiceProvider? Services { get; private set; }

    public App()
    {
        var serviceCollection = new ServiceCollection();
        ConfigureServices(serviceCollection);
        Services = serviceCollection.BuildServiceProvider();

        // Register global UI thread dispatcher for all Shared ViewModels (MED-DSK-01)
        ErmayMuhasebe.Shared.ViewModels.ViewModelBase.PlatformUIDispatcher = action =>
        {
            if (Dispatcher.UIThread.CheckAccess())
            {
                action();
                return Task.CompletedTask;
            }
            return Dispatcher.UIThread.InvokeAsync(action).GetTask();
        };
    }

    public override void Initialize()
    {
        AvaloniaXamlLoader.Load(this);
        QuestPDF.Settings.License = QuestPDF.Infrastructure.LicenseType.Community;
    }

    private void ConfigureServices(IServiceCollection services)
    {
        // Utils
        services.AddSingleton<HttpClient>();

        // Business Services (Direct Supabase PostgreSQL Single Source of Truth)
        services.AddSingleton<IYearContext, YearContext>();
        services.AddSingleton<ILocalSettingsService, LocalSettingsService>();
        services.AddSingleton<ISupabaseDataClient, SupabaseDataClient>();
        services.AddSingleton<IConnectivityService, SupabaseConnectivityServiceAdapter>();
        services.AddSingleton<ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider>();
        services.AddSingleton<ErmayMuhasebe.Repositories.DataProviders.IDataProvider>(sp =>
            sp.GetRequiredService<ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider>());
        services.AddSingleton<ErmayMuhasebe.Repositories.IUnitOfWork>(sp =>
            sp.GetRequiredService<ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider>());
        services.AddSingleton<IFinansService, SupabaseFinansService>();
        services.AddSingleton<DovizService>();
        services.AddSingleton<YearRolloverService>();
        services.AddSingleton<PdfService>();
        services.AddSingleton<IPdfService>(sp => sp.GetRequiredService<PdfService>());
        services.AddSingleton<ExternalApiService>();
        services.AddSingleton<ThemeService>();
        services.AddSingleton<DisplayService>();
        services.AddSingleton<IFileService, ErmayMuhasebe.Avalonia.Services.FileService>();

        // ViewModels
        services.AddSingleton<AVM.MainViewModel>();
        services.AddSingleton<AVM.DashboardViewModel>(); 
        services.AddTransient<AVM.CariListViewModel>();
        services.AddTransient<AVM.MusteriTakipViewModel>();
        services.AddTransient<AVM.StokListViewModel>();
        services.AddTransient<AVM.FaturaListViewModel>();
        services.AddTransient<AVM.BankaListViewModel>();
        services.AddTransient<AVM.RaporListViewModel>();
        services.AddTransient<SVM.RaporListViewModel>(sp => sp.GetRequiredService<AVM.RaporListViewModel>());
        
        // New Modules
        services.AddTransient<AVM.SiparisListViewModel>();
        services.AddTransient<AVM.TeklifListViewModel>();

        services.AddTransient<SVM.PortfoyListViewModel>();
        services.AddTransient<AVM.SettingsViewModel>();
        
        services.AddTransient<AVM.KasaDetayViewModel>();
        services.AddTransient<SVM.KasaDetayViewModel>(sp => sp.GetRequiredService<AVM.KasaDetayViewModel>());
        
        // Phase 1
        services.AddTransient<AVM.CekSenetListViewModel>();
        services.AddTransient<SVM.CekSenetListViewModel>(sp => sp.GetRequiredService<AVM.CekSenetListViewModel>());
        services.AddTransient<AVM.VadeTakipViewModel>();
        services.AddTransient<AVM.FinansDashboardViewModel>();
        services.AddTransient<SVM.FinansDashboardViewModel>(sp => sp.GetRequiredService<AVM.FinansDashboardViewModel>());
        services.AddTransient<SVM.FinansViewModel>();
        services.AddTransient<AVM.KasaListViewModel>();
        services.AddTransient<SVM.KasaListViewModel>(sp => sp.GetRequiredService<AVM.KasaListViewModel>());
        services.AddTransient<AVM.KrediKartiListViewModel>();
        services.AddTransient<SVM.KrediKartiListViewModel>(sp => sp.GetRequiredService<AVM.KrediKartiListViewModel>());
        services.AddTransient<AVM.EFTListViewModel>();
        services.AddTransient<SVM.EFTListViewModel>(sp => sp.GetRequiredService<AVM.EFTListViewModel>());
        
        // Phase 2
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

        // Phase 3 - Services
        services.AddSingleton<IExcelService, ErmayMuhasebe.Avalonia.Services.ExcelService>();
        services.AddSingleton<BackupService>();
        services.AddSingleton<SessionService>();
        services.AddSingleton<StatusBarService>();
        services.AddSingleton<ShareService>();
        services.AddSingleton<IAppUpdateService, SupabaseAppUpdateService>();
    }

    public override void OnFrameworkInitializationCompleted()
    {
        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
        {
            // Avoid duplicate validations from both Avalonia and the CommunityToolkit. 
            // More info: https://docs.avaloniaui.net/docs/guides/development-guides/data-validation#manage-validationplugins
            DisableAvaloniaDataAnnotationValidation();

            var mainVm = Services?.GetRequiredService<AVM.MainViewModel>();
            
            desktop.MainWindow = new MainWindow
            {
                DataContext = mainVm,
                WindowState = WindowState.Maximized
            };

            desktop.MainWindow.Closed += async (s, e) => {
                var supa = Services?.GetService<ISupabaseDataClient>();
                if (supa != null) await supa.StopRealtimeAsync();
            };

            var displayService = Services?.GetRequiredService<DisplayService>();
            if (displayService != null)
            {
                // Initial detection
                displayService.AutoDetectScaling();

                // Detect changes when window moves to a different screen or is resized
                desktop.MainWindow.PositionChanged += (s, e) => {
                    displayService.AutoDetectScaling();
                };
                desktop.MainWindow.Resized += (s, e) => {
                    displayService.AutoDetectScaling();
                };
            }

            // Load cached company logo if present
            try
            {
                var settingsSvc = Services?.GetService<ILocalSettingsService>();
                var logoPath = settingsSvc?.CompanyLogoPath ?? System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe", "company_logo.png");
                var pdfService = Services?.GetService<PdfService>();
                if (System.IO.File.Exists(logoPath) && pdfService != null)
                {
                    pdfService.LogoBytes = System.IO.File.ReadAllBytes(logoPath);
                }
            }
            catch { }
        }
        else if (ApplicationLifetime is ISingleViewApplicationLifetime singleViewPlatform)
        {
            singleViewPlatform.MainView = new MainView
            {
                DataContext = Services?.GetRequiredService<AVM.MainViewModel>()
            };
        }

        base.OnFrameworkInitializationCompleted();

        if (ApplicationLifetime is not global::Avalonia.Controls.ApplicationLifetimes.IClassicDesktopStyleApplicationLifetime)
        {
            return;
        }

        // Remove stale clean_install_pending flags from previous installer upgrades
        try
        {
            var configDir = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe");
            var pendingFlag1 = System.IO.Path.Combine(configDir, "clean_install_pending.flag");
            var pendingFlag2 = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "clean_install_pending.flag");
            if (System.IO.File.Exists(pendingFlag1)) System.IO.File.Delete(pendingFlag1);
            if (System.IO.File.Exists(pendingFlag2)) System.IO.File.Delete(pendingFlag2);
        }
        catch { }

        // Set Default Theme
        var themeService = Services?.GetRequiredService<ThemeService>();
        if (themeService != null) themeService.SetTheme(themeService.CurrentTheme);

        // Listen to Supabase Realtime Postgres Changes and notify ViewModels (Debounced)
        var supabaseClient = Services?.GetService<ISupabaseDataClient>();
        if (supabaseClient != null)
        {
            var debounceLock = new object();
            System.Threading.CancellationTokenSource? debounceCts = null;
            supabaseClient.OnTableChanged += (tableName) =>
            {
                System.Threading.CancellationToken token;
                lock (debounceLock)
                {
                    try { debounceCts?.Cancel(); debounceCts?.Dispose(); } catch { }
                    debounceCts = new System.Threading.CancellationTokenSource();
                    token = debounceCts.Token;
                }
                Task.Delay(250, token).ContinueWith(t =>
                {
                    if (t.IsCanceled) return;
                    Dispatcher.UIThread.Post(() =>
                    {
                        WeakReferenceMessenger.Default.Send(new FinancialDataChangedMessage());
                    });

                    if (string.Equals(tableName, "firma_profili", StringComparison.OrdinalIgnoreCase))
                    {
                        _ = Task.Run(async () =>
                        {
                            try
                            {
                                var uow = Services?.GetService<ErmayMuhasebe.Repositories.IUnitOfWork>();
                                if (uow == null) return;
                                var profil = await uow.GetFirmaProfiliAsync();
                                Dispatcher.UIThread.Post(() =>
                                {
                                    var pdf = Services?.GetService<PdfService>();
                                    if (pdf != null && profil != null)
                                    {
                                        pdf.ResetLogoCache();
                                        if (!string.IsNullOrEmpty(profil.LogoBase64))
                                        {
                                            try { pdf.LogoBytes = Convert.FromBase64String(profil.LogoBase64); } catch { }
                                        }
                                        else
                                        {
                                            pdf.LogoBytes = Array.Empty<byte>();
                                        }
                                        pdf.ShowLogoFatura = profil.LogoFatura;
                                        pdf.ShowLogoSiparis = profil.LogoSiparis;
                                        pdf.ShowLogoTeklif = profil.LogoTeklif;
                                        pdf.ShowLogoEkstre = profil.LogoEkstre;
                                        pdf.ShowLogoRaporlar = profil.LogoRaporlar;
                                        pdf.ShowLogoTahsilat = profil.LogoTahsilat;
                                        pdf.ShowLogoOdeme = profil.LogoOdeme;
                                        pdf.ShowLogoAcilisBakiye = profil.LogoAcilisBakiye;
                                    }
                                    if (profil != null)
                                    {
                                        WeakReferenceMessenger.Default.Send(new FirmaProfiliChangedMessage(profil));
                                    }
                                });
                            }
                            catch { }
                        });
                    }
                }, TaskScheduler.Default);
            };
        }

        // Cari Detay Penceresini Açan Mesajı Dinle
        WeakReferenceMessenger.Default.Register<ShowCariDetailMessage>(this);
        
        // Genel Modül Penceresi Açma Mesajlarını Dinle
        WeakReferenceMessenger.Default.Register<NavigateViewModelMessage>(this);
    }

    private readonly System.Collections.Generic.Dictionary<(Type VmType, string EntityKey), Window> _openWindows = new();

    public System.Collections.Generic.List<object> GetOpenWindowViewModels()
    {
        var list = new System.Collections.Generic.List<object>();
        foreach (var w in _openWindows.Values)
        {
            if (w?.DataContext != null)
            {
                list.Add(w.DataContext);
            }
        }
        return list;
    }

    public void CloseAllModuleWindows()
    {
        var windows = new System.Collections.Generic.List<Window>(_openWindows.Values);
        _openWindows.Clear();
        foreach (var w in windows)
        {
            try { w?.Close(); } catch { }
        }
    }

    public static string ResolveWindowEntityKey(object vm)
    {
        if (vm == null) return "singleton";
        if (vm is AVM.GenericToolViewModel gtVm && !string.IsNullOrWhiteSpace(gtVm.ToolName)) return $"Tool_{gtVm.ToolName}";

        var vmType = vm.GetType();
        string[] candidateProps = { "CurrentFatura", "SelectedFatura", "Fatura", "Cari", "SelectedCari", "CurrentSiparis", "Siparis", "CurrentTeklif", "Teklif", "Klasor" };
        foreach (var propName in candidateProps)
        {
            var prop = vmType.GetProperty(propName, System.Reflection.BindingFlags.Public | System.Reflection.BindingFlags.Instance);
            var entity = prop?.GetValue(vm);
            if (entity != null)
            {
                var idProp = entity.GetType().GetProperty("Id", System.Reflection.BindingFlags.Public | System.Reflection.BindingFlags.Instance);
                if (idProp?.GetValue(entity) is int intId && intId > 0)
                {
                    return $"{propName}:{intId}";
                }
                var uuidProp = entity.GetType().GetProperty("Uuid", System.Reflection.BindingFlags.Public | System.Reflection.BindingFlags.Instance);
                if (uuidProp?.GetValue(entity) is string uuid && !string.IsNullOrWhiteSpace(uuid))
                {
                    return $"{propName}:{uuid}";
                }
            }
        }
        return "singleton";
    }

    public void Receive(NavigateViewModelMessage message)
    {
        if (message.Value == null) return;
        
        // Mobilde/WebAssembly'de harici pencere (Window) açılmasını engelleyerek çökmeleri önlüyoruz.
        // Bu durumda MainViewModel zaten mesajı yakalayıp CurrentPage'i güncelleyecektir.
        if (ApplicationLifetime is not global::Avalonia.Controls.ApplicationLifetimes.IClassicDesktopStyleApplicationLifetime) return;

        // Ana modüller (Listeler vs.) ana pencerede kalmalı
        if (IsMainModule(message.Value)) return;

        Dispatcher.UIThread.Post(() =>
        {
            var vm = message.Value;
            var vmType = vm.GetType();
            var windowKey = (vmType, ResolveWindowEntityKey(vm));

            // Eğer halihazırda bu (Type, EntityKey) için açık bir pencere varsa öne getir
            if (_openWindows.TryGetValue(windowKey, out var existingWindow))
            {
                if (existingWindow.DataContext == vm)
                {
                    existingWindow.Activate();
                    if (existingWindow.WindowState == WindowState.Minimized)
                        existingWindow.WindowState = WindowState.Normal;
                    
                    if (vm is ErmayMuhasebe.Shared.ViewModels.ViewModelBase activeVm)
                    {
                        activeVm.OnNavigatedTo();
                    }
                    return;
                }
                else
                {
                    if (existingWindow.DataContext is ErmayMuhasebe.Shared.ViewModels.ViewModelBase oldVm)
                    {
                        oldVm.OnNavigatedFrom();
                    }
                    existingWindow.DataContext = vm;
                    var viewLocator = new ViewLocator();
                    var view = viewLocator.Build(vm);
                    if (existingWindow is ModuleWindow mw)
                    {
                        var (currentTitle, currentIcon) = ResolveModuleTitleAndIcon(vm);
                        mw.SetModuleInfo(currentTitle, currentIcon);
                        if (view != null) mw.SetContent(view);
                    }
                    existingWindow.Activate();
                    if (existingWindow.WindowState == WindowState.Minimized)
                        existingWindow.WindowState = WindowState.Normal;

                    if (vm is ErmayMuhasebe.Shared.ViewModels.ViewModelBase switchedVm)
                    {
                        switchedVm.OnNavigatedTo();
                    }
                    return;
                }
            }

            try
            {
                Window? window = null;

                // ViewLocator ile UserControl veya doğrudan View kontrolünü oluştur
                var viewLocator = new ViewLocator();
                var view = viewLocator.Build(vm);

                if (view is Window customWindow)
                {
                    window = customWindow;
                    window.DataContext = vm;
                }
                else
                {
                    // Generic ModuleWindow içine UserControl olarak göm
                    var moduleWindow = new ModuleWindow { DataContext = vm };
                    
                    var (title, icon) = ResolveModuleTitleAndIcon(vm);
                    moduleWindow.SetModuleInfo(title, icon);
                    
                    if (view != null) moduleWindow.SetContent(view);
                    
                    window = moduleWindow;
                }

                if (window != null)
                {
                    window.Closed += (s, e) => 
                    {
                        _openWindows.Remove(windowKey);
                        vm.OnNavigatedFrom();
                    };
                    _openWindows[windowKey] = window;
                    window.Show();
                    vm.OnNavigatedTo();
                }
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine($"Pencere Açılamadı: {ex.Message}");
            }
        });
    }

    public void Receive(ShowCariDetailMessage message)
    {
        Dispatcher.UIThread.Post(async () =>
        {
            try
            {
                var uow = Services?.GetRequiredService<ErmayMuhasebe.Repositories.IUnitOfWork>();
                var pdf = Services?.GetRequiredService<PdfService>();
                if (uow != null && pdf != null)
                {
                    var detailVm = new AVM.CariDetayViewModel(uow, pdf);
                    await detailVm.InitializeAsync(message.Value);
                    
                    // CariDetayWindow özel olduğu için NavigateViewModelMessage üzerinden gönderelim
                    // Böylece hem mobilde ana sayfada gösterilir hem de masaüstünde harici pencere açılır.
                    WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(detailVm));
                }
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine($"Cari Detay Penceresi Açılamadı: {ex.Message}");
            }
        });
    }

    private bool IsMainModule(object vm)
    {
        if (vm == null) return false;
        var name = vm.GetType().Name;
        return name.EndsWith("ListViewModel") || name == "DashboardViewModel" || 
               name == "SettingsViewModel" || name == "ToolsViewModel" || 
               name == "FinansViewModel" || name == "KanbanViewModel" || 
               name == "VadeTakipViewModel" || name == "MusteriTakipViewModel" ||
               name == "MaliyetHesaplamaViewModel" || name == "PortfoyListViewModel";
    }

    private (string Title, Symbol Icon) ResolveModuleTitleAndIcon(object vm)
    {
        if (vm == null) return ("VK Muhasebe", Symbol.Box);
        var vmType = vm.GetType();
        string title = "VK Muhasebe";
        Symbol icon = Symbol.Box;

        // Özel ViewModel Kontrolleri
        if (vm is AVM.MusteriTakipDetayViewModel mtdVm)
        {
            title = !string.IsNullOrWhiteSpace(mtdVm.CariUnvan)
                ? $"{mtdVm.CariUnvan} - Müşteri Takip"
                : "Müşteri Takip";
            icon = Symbol.FolderPeople;
            return (title, icon);
        }

        if (vm is AVM.MusteriTakipViewModel)
        {
            return ("Müşteri Takip", Symbol.FolderPeople);
        }

        if (vm is AVM.FaturaDetayViewModel fdVm)
        {
            title = fdVm.FaturaTuru == "Alış" ? "Alış Faturası" : "Satış Faturası";
            icon = Symbol.Document;
            return (title, icon);
        }

        if (vm is ErmayMuhasebe.Shared.ViewModels.FaturaDetayViewModel sfdVm)
        {
            title = sfdVm.FaturaTuru == "Alış" ? "Alış Faturası" : "Satış Faturası";
            icon = Symbol.Document;
            return (title, icon);
        }

        if (vm is AVM.SiparisDetayViewModel || vmType.Name.StartsWith("SiparisDetay"))
        {
            return ("Sipariş", Symbol.DocumentBulletListMultiple);
        }

        if (vm is AVM.TeklifDetayViewModel || vmType.Name.StartsWith("TeklifDetay"))
        {
            return ("Teklif", Symbol.DocumentText);
        }

        if (vm is AVM.CariDetayViewModel)
        {
            return ("Cari Kart Detayı", Symbol.People);
        }

        if (vm is AVM.GenericToolViewModel gtvm && !string.IsNullOrWhiteSpace(gtvm.ToolName))
        {
            return (gtvm.ToolName, Symbol.Wrench);
        }

        var mainVm = Services?.GetRequiredService<AVM.MainViewModel>();
        var menuItem = mainVm?.MenuItems.FirstOrDefault(m => m.ModelType == vmType);
        if (menuItem != null)
        {
            title = menuItem.Name;
            if (Enum.TryParse<Symbol>(menuItem.IconKey, out var sym)) icon = sym;
            return (title, icon);
        }

        var rawName = vmType.Name;
        if (rawName.EndsWith("ViewModel")) rawName = rawName.Substring(0, rawName.Length - 9);

        title = rawName switch
        {
            "FaturaList" => "Faturalar",
            "SiparisList" => "Siparişler",
            "TeklifList" => "Teklifler",
            "CariList" => "Cari Hesaplar",
            "StokList" => "Stok Kartları",
            "KasaList" => "Kasa & Nakit",
            "BankaList" => "Banka Hesapları",
            "FinansDashboard" or "Finans" => "Finans Yönetimi",
            "CekSenetList" => "Çek & Senetler",
            "RaporList" => "Raporlar",
            "VadeTakip" => "Vade Takip",
            "Kanban" => "Görev Panosu (Kanban)",
            "Dashboard" => "Ana Sayfa",
            "Settings" => "Ayarlar",
            "Tools" => "Araçlar",
            "BarkodTasarim" => "Barkod Tasarımı",
            "BelgeArsiv" => "Belge Arşivi",
            "BorcHatirlatici" => "Borç Hatırlatıcı",
            "CariBirlestirme" => "Cari Kart Birleştirme",
            "DbBakim" => "Veritabanı Bakımı",
            "DovizDonusturucu" => "Döviz Dönüştürücü",
            "EFTList" => "EFT & Havale Takibi",
            "EvrakNoDuzenle" => "Evrak No Düzenleme",
            "FiyatListesi" => "Fiyat Listesi",
            "GecikmeFaizi" => "Gecikme Faizi Hesaplama",
            "HaftalikHedefTakip" => "Haftalık Hedef Takip",
            "HedefTakip" => "Hedef Takip",
            "KarZararHaritasi" => "Kâr / Zarar Haritası",
            "KasaDetay" => "Kasa Detayı",
            "BankaDetay" => "Banka Detayı",
            "KisayolTusu" => "Kısayol Tuşları",
            "KrediKartiList" => "Kredi Kartı İşlemleri",
            "MaliyetHesaplama" => "Maliyet Hesaplama",
            "OptimalFiyat" => "Optimal Fiyat Analizi",
            "RotaPlanlama" => "Rota Planlama",
            "SiparisAciklama" => "Sipariş Açıklamaları",
            "SistemSaglik" => "Sistem Sağlığı",
            "StokGrupDuzenle" => "Stok Grup Düzenleme",
            "StokSayim" => "Stok Sayım",
            "TeklifSiparis" => "Teklif / Sipariş",
            "TopluFiyat" => "Toplu Fiyat Güncelleme",
            "UrunBirlestirme" => "Ürün Birleştirme",
            "VeriTemizlik" => "Veri Temizliği",
            "YearSelection" => "Mali Yıl Seçimi",
            _ => rawName.Replace("List", "").Replace("Detay", " Detayı")
        };

        if (title.Contains("Fatura")) icon = Symbol.Document;
        else if (title.Contains("Siparis") || title.Contains("Sipariş")) icon = Symbol.DocumentBulletListMultiple;
        else if (title.Contains("Teklif")) icon = Symbol.DocumentText;
        else if (title.Contains("Stok")) icon = Symbol.Box;
        else if (title.Contains("Cari")) icon = Symbol.People;
        else if (title.Contains("Banka") || title.Contains("Kasa")) icon = Symbol.BuildingBank;

        return (title, icon);
    }

    private void DisableAvaloniaDataAnnotationValidation()
    {
        // Get an array of plugins to remove
        var dataValidationPluginsToRemove =
            BindingPlugins.DataValidators.OfType<DataAnnotationsValidationPlugin>().ToArray();

        // remove each entry found
        foreach (var plugin in dataValidationPluginsToRemove)
        {
            BindingPlugins.DataValidators.Remove(plugin);
        }
    }
}
