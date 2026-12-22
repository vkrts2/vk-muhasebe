using System;
using System.IO;
using System.Net.Http;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.Json;
using Avalonia;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Avalonia.Desktop;

sealed class Program
{
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern int MessageBox(IntPtr hWnd, string text, string caption, uint type);

    // Initialization code. Don't use any Avalonia, third-party APIs or any
    // SynchronizationContext-reliant code before AppMain is called: things aren't initialized
    // yet and stuff might break.
    [STAThread]
    public static void Main(string[] args)
    {
        // Global Unhandled Exception Handlers
        AppDomain.CurrentDomain.UnhandledException += (sender, e) =>
        {
            if (e.ExceptionObject is Exception ex)
            {
                HandleCrash(ex, "AppDomain Unhandled Exception");
            }
        };

        System.Threading.Tasks.TaskScheduler.UnobservedTaskException += (sender, e) =>
        {
            HandleCrash(e.Exception, "TaskScheduler Unobserved Task Exception", showDialog: false);
            e.SetObserved();
        };

        try
        {
            if (args != null && args.Length > 0)
            {
                for (int i = 0; i < args.Length; i++)
                {
                    var arg = args[i]?.Trim().ToLowerInvariant();
                    if (arg == "--clean-install" || arg == "--clear-database" || arg == "/cleaninstall")
                    {
                        PerformCleanInstallCli(args);
                        return;
                    }
                }
            }

            BuildAvaloniaApp().StartWithClassicDesktopLifetime(args ?? Array.Empty<string>());
        }
        catch (Exception ex)
        {
            HandleCrash(ex, "Critical Startup Error");
            throw;
        }
    }

    private static void HandleCrash(Exception ex, string type, bool showDialog = true)
    {
        var logContent = $"=== ERMAY MUHASEBE CRASH REPORT ===\n" +
                         $"Time: {DateTime.Now}\n" +
                         $"Type: {type}\n" +
                         $"Message: {ex.Message}\n" +
                         $"Details:\n{ex}\n" +
                         $"==================================\n";

        // Log to persistent daily AppLogger
        AppLogger.Error("DesktopProgram", $"Fatal crash ({type})", ex);

        // Log to local directory
        try
        {
            File.WriteAllText("crash_log.txt", logContent);
        }
        catch { }

        // Log to AppDomain Base Directory
        try
        {
            string baseDirLog = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "ermay_crash_log.txt");
            File.WriteAllText(baseDirLog, logContent);
        }
        catch { }

        // Log to Desktop
        if (showDialog)
        {
            try
            {
                string desktop = Environment.GetFolderPath(Environment.SpecialFolder.Desktop);
                if (!string.IsNullOrEmpty(desktop))
                {
                    File.WriteAllText(Path.Combine(desktop, "ermay_crash.txt"), logContent);
                }
            }
            catch { }
        }

        // Show Native MessageBox on Windows only for fatal crashes
        if (showDialog && OperatingSystem.IsWindows())
        {
            string message = $"Program beklenmedik bir hata nedeniyle durduruldu.\n\n" +
                             $"Hata Türü: {type}\n" +
                             $"Hata Mesajı: {ex.Message}\n\n" +
                             $"Hata detayları masaüstünüze 'ermay_crash.txt' olarak kaydedilmiştir.\n\n" +
                             $"Lütfen bu dosyayı geliştiriciye iletin.";
            try
            {
                MessageBox(IntPtr.Zero, message, "Ermay Muhasebe - Kritik Hata", 0x10); // 0x10 is MB_ICONERROR
            }
            catch { }
        }
    }

    private static void PerformCleanInstallCli(string[]? args = null)
    {
        string localAppData = Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData);
        string appDir = Path.Combine(localAppData, "ErmayMuhasebe");
        string logPath = Path.Combine(appDir, "clean_install.log");
        if (!Directory.Exists(appDir)) Directory.CreateDirectory(appDir);

        void Log(string msg)
        {
            try { File.AppendAllText(logPath, $"[{DateTime.Now:HH:mm:ss}] {msg}\n"); } catch { }
            Console.WriteLine(msg);
        }

        Log("[VK Clean Install CLI] Starting comprehensive clean install reset...");
        try
        {
            AppLifecycleState.IsResetting = true;

            string? cliUrl = null;
            string? cliKey = null;
            string? cliMode = null; // "first_install" or "existing_company"
            string? cliTenant = null;

            if (args != null)
            {
                for (int i = 0; i < args.Length; i++)
                {
                    var a = args[i]?.Trim();
                    if (string.Equals(a, "--url", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length)
                        cliUrl = args[++i]?.Trim();
                    else if (string.Equals(a, "--key", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length)
                        cliKey = args[++i]?.Trim();
                    else if (string.Equals(a, "--mode", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length)
                        cliMode = args[++i]?.Trim()?.ToLowerInvariant();
                    else if (string.Equals(a, "--tenant", StringComparison.OrdinalIgnoreCase) && i + 1 < args.Length)
                        cliTenant = args[++i]?.Trim();
                }
            }

            // Fallback: Read configuration from disk if not provided on CLI
            if (string.IsNullOrEmpty(cliUrl) || string.IsNullOrEmpty(cliKey))
            {
                var candidateFiles = new[]
                {
                    Path.Combine(appDir, "setup_config.json"),
                    Path.Combine(appDir, "setup_initial_user.json"),
                    Path.Combine(appDir, "ermay_cloud_config.json"),
                    Path.Combine(localAppData, "ermay_cloud_config.json")
                };

                foreach (var cf in candidateFiles)
                {
                    if (File.Exists(cf))
                    {
                        try
                        {
                            var json = File.ReadAllText(cf);
                            using var doc = JsonDocument.Parse(json);
                            var root = doc.RootElement;
                            if (string.IsNullOrEmpty(cliUrl))
                            {
                                if (root.TryGetProperty("SupabaseUrl", out var su) && su.ValueKind == JsonValueKind.String)
                                    cliUrl = su.GetString()?.Trim();
                                else if (root.TryGetProperty("BaseUrl", out var bu) && bu.ValueKind == JsonValueKind.String)
                                    cliUrl = bu.GetString()?.Trim();
                            }
                            if (string.IsNullOrEmpty(cliKey))
                            {
                                if (root.TryGetProperty("SupabaseKey", out var sk) && sk.ValueKind == JsonValueKind.String)
                                    cliKey = sk.GetString()?.Trim();
                                else if (root.TryGetProperty("AuthSecret", out var asProp) && asProp.ValueKind == JsonValueKind.String)
                                    cliKey = asProp.GetString()?.Trim();
                            }
                            if (string.IsNullOrEmpty(cliTenant) && root.TryGetProperty("TenantId", out var ti) && ti.ValueKind == JsonValueKind.String)
                            {
                                cliTenant = ti.GetString()?.Trim();
                            }
                        }
                        catch { }
                    }
                    if (!string.IsNullOrEmpty(cliUrl) && !string.IsNullOrEmpty(cliKey)) break;
                }
            }

            // Automatically decrypt cliKey if it was stored with AES encryption
            if (!string.IsNullOrEmpty(cliKey) && cliKey.StartsWith("ENC::AES::"))
            {
                try
                {
                    cliKey = AuthService.DecryptOrPlain(cliKey);
                }
                catch (Exception decEx)
                {
                    Log($"[VK Clean Install CLI] DecryptKey warning: {decEx.Message}");
                }
            }

            // 1. Save Supabase config cleanly to LocalSettingsService (no local SQLite DB creation)
            if (!string.IsNullOrEmpty(cliUrl) && !string.IsNullOrEmpty(cliKey))
            {
                try
                {
                    Log($"[VK Clean Install CLI] Saving Supabase configuration for {cliUrl}...");
                    var settings = new LocalSettingsService();
                    var cfg = settings.GetCloudConfig();
                    cfg.BaseUrl = cliUrl.Trim().TrimEnd('/');
                    if (cfg.BaseUrl.EndsWith("/rest/v1", StringComparison.OrdinalIgnoreCase))
                        cfg.BaseUrl = cfg.BaseUrl[..^"/rest/v1".Length].TrimEnd('/');
                    cfg.AuthSecret = cliKey.Trim();
                    cfg.IsActive = true;
                    cfg.IsAutoSyncEnabled = true;
                    settings.SaveCloudConfig(cfg);
                    if (!string.IsNullOrWhiteSpace(cliTenant))
                    {
                        settings.SaveTenantId(cliTenant);
                    }

                    // In first_install mode or clean install, soft-delete all previous operational tables & users
                    var supa = new SupabaseDataClient(httpClient: null, settingsService: settings);
                    supa.Configure(cfg.BaseUrl, cfg.AuthSecret, string.IsNullOrWhiteSpace(cliTenant) ? Data.Constants.DefaultEnterpriseTenant : cliTenant);
                    supa.ClearDiskCache();

                    bool isFirstInstall = string.Equals(cliMode, "first_install", StringComparison.OrdinalIgnoreCase);

                    // KRİTİK GÜVENLİK KİLİDİ: Yalnızca 'first_install' (İlk Kurulum / Yeni Şirket) modunda bulut tabloları sıfırlanır.
                    // 'existing_company' (2. Bilgisayar / İş PC) modunda buluttaki (Supabase) mali yıl, cari, portföy vb. veriler ASLA silinmez!
                    if (isFirstInstall)
                    {
                        try
                        {
                            supa.RpcAsync("factory_reset_tenant_atomic", new
                            {
                                p_tenant_id = supa.CurrentTenantId,
                                p_factory_reset_password = string.Empty,
                                p_keep_users = false
                            }, idempotentRetry: false).GetAwaiter().GetResult();
                            Log("[VK Clean Install CLI] factory_reset_tenant_atomic RPC completed.");
                        }
                        catch
                        {
                            // Fallback if 08_MIGRATION RPC is not yet in schema cache
                        }

                        string[] operationalTables =
                        {
                            "fatura_detaylar", "fatura_kalemleri", "faturalar",
                            "cari_hareketler", "stok_hareketler", "kasa_hareketler", "banka_hareketler",
                            "siparis_detaylar", "siparisler", "teklif_detaylar", "teklifler",
                            "stok_sayim_detaylari", "stok_sayim_fisileri",
                            "cekler", "senetler", "kredi_karti_islemler", "eft_islemler",
                            "musteri_takip_detaylar", "musteri_takip_klasorler",
                            "portfoy_kartlar", "notlar", "gorevler", "belge_arsiv",
                            "satis_hedefleri", "haftalik_satis_hedefleri", "yillik_satis_hedefleri",
                            "stok_gruplar", "cariler", "stoklar", "bankalar", "kasalar", "mali_yillar"
                        };

                        foreach (var tbl in operationalTables)
                        {
                            try
                            {
                                supa.SoftDeleteWhereAsync(tbl, "id=not.is.null").GetAwaiter().GetResult();
                                Log($"[VK Clean Install CLI] Soft-deleted rows in {tbl}.");
                            }
                            catch { }
                        }

                        Log("[VK Clean Install CLI] Mode is first_install: soft-deleting all previous users from kullanicilar...");
                        try
                        {
                            supa.SoftDeleteWhereAsync("kullanicilar", "is_deleted=is.false").GetAwaiter().GetResult();
                            Log("[VK Clean Install CLI] All previous users in kullanicilar successfully deactivated.");
                        }
                        catch (Exception delEx)
                        {
                            Log($"[VK Clean Install CLI] Soft-delete error: {delEx.Message}");
                        }
                    }
                    else
                    {
                        Log("[VK Clean Install CLI] Mode is existing_company: cloud data & registered users preserved (only local cache cleared).");
                    }

                    supa.ClearDiskCache();
                }
                catch (Exception ex)
                {
                    Log($"[VK Clean Install CLI] Supabase config error: {ex.Message}");
                }
            }
            else
            {
                Log("[VK Clean Install CLI] No Supabase credentials found.");
            }

            // 2. Clean any legacy SQLite files & session caches from disk
            GC.Collect();
            GC.WaitForPendingFinalizers();

            if (Directory.Exists(appDir))
            {
                var files = Directory.GetFiles(appDir);
                foreach (var f in files)
                {
                    var name = Path.GetFileName(f).ToLowerInvariant();
                    if (name.Contains(".db") || name.EndsWith(".wal") || name.EndsWith(".shm") ||
                        name == "login_settings.txt" || name == "theme_settings.json" || name == "ermay_local_settings.json" ||
                        name.StartsWith("notifications_") || name.StartsWith("dismissed_alerts_") ||
                        name == "clean_install_pending.flag")
                    {
                        try
                        {
                            File.Delete(f);
                            Log($"[VK Clean Install CLI] Deleted local cache/legacy file: {name}");
                        }
                        catch (Exception delEx)
                        {
                            Log($"[VK Clean Install CLI] Failed to delete {name}: {delEx.Message}");
                        }
                    }
                }

                string roCacheDir = Path.Combine(appDir, "readonly_cache");
                if (Directory.Exists(roCacheDir))
                {
                    try
                    {
                        Directory.Delete(roCacheDir, recursive: true);
                        Log("[VK Clean Install CLI] Deleted readonly_cache directory.");
                    }
                    catch { }
                }
            }

            string legacyThemePath = Path.Combine(localAppData, "theme_settings.json");
            if (File.Exists(legacyThemePath))
            {
                try { File.Delete(legacyThemePath); } catch { }
            }

            Log("[VK Clean Install CLI] Direct PostgreSQL clean setup completed successfully.");
        }
        catch (Exception ex)
        {
            Log($"[VK Clean Install CLI] Error: {ex}");
        }
        finally
        {
            AppLifecycleState.IsResetting = false;
        }
    }

    // Avalonia configuration, don't remove; also used by visual designer.
    public static AppBuilder BuildAvaloniaApp()
        => AppBuilder.Configure<App>()
            .UsePlatformDetect()
            .WithInterFont()
            .LogToTrace();
}
