using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Repositories;

namespace ErmayMuhasebe.Services
{
    public class BackupService
    {
        private readonly IUnitOfWork _uow;
        private readonly ISupabaseDataClient _supabaseClient;
        private readonly ILocalSettingsService _settings;
        private readonly IYearContext _yearContext;
        private readonly string _backupFolder;

        private static readonly JsonSerializerOptions JsonOptions = new()
        {
            WriteIndented = true
        };

        public BackupService(
            IUnitOfWork uow,
            ISupabaseDataClient supabaseClient,
            ILocalSettingsService settings,
            IYearContext yearContext)
        {
            _uow = uow ?? throw new ArgumentNullException(nameof(uow));
            _supabaseClient = supabaseClient ?? throw new ArgumentNullException(nameof(supabaseClient));
            _settings = settings ?? throw new ArgumentNullException(nameof(settings));
            _yearContext = yearContext ?? throw new ArgumentNullException(nameof(yearContext));

            _backupFolder = Path.Combine(_settings.AppDataDirectory, "Backups");
            if (!Directory.Exists(_backupFolder))
                Directory.CreateDirectory(_backupFolder);
        }

        public async Task CreateBackupAsync(string destinationPath)
        {
            if (string.IsNullOrWhiteSpace(destinationPath))
                throw new ArgumentException("Hedef yedek dosya yolu boş olamaz.", nameof(destinationPath));

            var parentDir = Path.GetDirectoryName(destinationPath);
            if (!string.IsNullOrWhiteSpace(parentDir) && !Directory.Exists(parentDir))
                Directory.CreateDirectory(parentDir);

            _supabaseClient.InvalidateAllCache();

            var snapshot = new Dictionary<string, object?>
            {
                ["BackupFormat"] = "ErmayDirectPostgresJsonV1",
                ["ExportedAtUtc"] = DateTime.UtcNow.ToString("o"),
                ["TenantId"] = _supabaseClient.CurrentTenantId,
                ["FiscalYear"] = _yearContext.CurrentYear,
                ["FirmaProfili"] = await _uow.GetFirmaProfiliAsync().ConfigureAwait(false),
                ["Cariler"] = await _uow.Cariler.GetAllAsync().ConfigureAwait(false),
                ["Stoklar"] = await _uow.Stoklar.GetAllAsync().ConfigureAwait(false),
                ["Faturalar"] = await _uow.Faturalar.GetAllAsync().ConfigureAwait(false),
                ["Bankalar"] = await _uow.Bankalar.GetAllAsync().ConfigureAwait(false),
                ["Kasalar"] = await _uow.Kasalar.GetAllAsync().ConfigureAwait(false),
                ["Siparisler"] = await _uow.Siparisler.GetAllAsync().ConfigureAwait(false),
                ["Teklifler"] = await _uow.Teklifler.GetAllAsync().ConfigureAwait(false),
                ["Cekler"] = await _uow.Cekler.GetAllAsync().ConfigureAwait(false),
                ["Senetler"] = await _uow.Senetler.GetAllAsync().ConfigureAwait(false),
                ["KrediKartlari"] = await _uow.KrediKartlari.GetAllAsync().ConfigureAwait(false),
                ["EftIslemleri"] = await _uow.EftIslemleri.GetAllAsync().ConfigureAwait(false),
                ["StokSayimlar"] = await _uow.StokSayimlar.GetAllAsync().ConfigureAwait(false),
                ["Portfolyo"] = await _uow.Portfolyo.GetAllAsync().ConfigureAwait(false),
                ["AylikHedefler"] = await _uow.Hedefler.GetAllAylikHedeflerAsync().ConfigureAwait(false),
                ["HaftalikHedefler"] = await _uow.Hedefler.GetAllHaftalikHedeflerAsync().ConfigureAwait(false),
                ["YillikHedefler"] = await _uow.Hedefler.GetAllYillikHedeflerAsync().ConfigureAwait(false),
                ["DovizKurlari"] = await _uow.DovizKurlari.GetAllAsync().ConfigureAwait(false),
                ["BelgeArsiv"] = await _uow.BelgeArsiv.GetAllAsync().ConfigureAwait(false),
                ["Notes"] = await _uow.Notes.GetAllAsync().ConfigureAwait(false),
                ["MusteriTakip"] = await _uow.MusteriTakip.GetAllAsync().ConfigureAwait(false),
                ["CariHareketler"] = await _uow.Cariler.GetAllHareketlerAsync().ConfigureAwait(false),
                ["StokHareketler"] = await _uow.Stoklar.GetAllHareketlerAsync().ConfigureAwait(false),
                ["FaturaDetaylar"] = await _uow.Faturalar.GetAllDetaylarAsync().ConfigureAwait(false),
                ["KasaHareketler"] = await _uow.Kasalar.GetAllAsync().ConfigureAwait(false),
                ["BankaHareketler"] = await _uow.Bankalar.GetAllHareketlerAsync().ConfigureAwait(false),
                ["SiparisDetaylar"] = await _uow.Siparisler.GetAllDetaylarAsync().ConfigureAwait(false),
                ["TeklifDetaylar"] = await _uow.Teklifler.GetAllDetaylarAsync().ConfigureAwait(false),
                ["StokSayimDetaylari"] = await _uow.StokSayimlar.GetAllDetaylarAsync().ConfigureAwait(false)
            };

            string json = JsonSerializer.Serialize(snapshot, JsonOptions);
            string tempPath = destinationPath + ".tmp";
            await File.WriteAllTextAsync(tempPath, json).ConfigureAwait(false);
            File.Move(tempPath, destinationPath, overwrite: true);
        }

        public async Task<bool?> RunAutoBackupAsync()
        {
            try
            {
                string backupDir = _backupFolder;
                try
                {
                    var profil = await _uow.GetFirmaProfiliAsync().ConfigureAwait(false);
                    if (profil != null && !string.IsNullOrWhiteSpace(profil.BackupFolderPath) && Directory.Exists(profil.BackupFolderPath))
                    {
                        backupDir = profil.BackupFolderPath;
                    }
                }
                catch { }

                string today = DateTime.Now.ToString("yyyyMMdd");
                string backupFileName = $"Ermay_AutoBackup_{today}.json";
                string backupPath = Path.Combine(backupDir, backupFileName);

                if (!File.Exists(backupPath))
                {
                    await CreateBackupAsync(backupPath).ConfigureAwait(false);
                    System.Diagnostics.Debug.WriteLine($"[BackupService] Günlük otomatik yedekleme oluşturuldu: {backupFileName}");

                    CleanupOldBackupsInFolder(backupDir, 30);
                    MirrorBackupToCloudFolders(backupPath, backupFileName, backupDir);
                    return true;
                }

                MirrorBackupToCloudFolders(backupPath, backupFileName, backupDir, overwriteExisting: false);
                return null;
            }
            catch (Exception ex)
            {
                AppLogger.Error("BackupService", "Günlük otomatik yedekleme hatası", ex);
                throw;
            }
        }

        private void CleanupOldBackupsInFolder(string folder, int days)
        {
            try
            {
                var patterns = new[] { "Ermay_AutoBackup_*.*", "VK_Yedek_*.*" };
                foreach (var pattern in patterns)
                {
                    var files = Directory.GetFiles(folder, pattern);
                    foreach (var file in files)
                    {
                        var info = new FileInfo(file);
                        if (info.CreationTime < DateTime.Now.AddDays(-days))
                        {
                            File.Delete(file);
                        }
                    }
                }
            }
            catch { }
        }

        public async Task RunClosingBackupAsync()
        {
            try
            {
                if (AppLifecycleState.IsResetting || _yearContext.CurrentYear <= 0 || !_supabaseClient.IsOnline)
                {
                    return;
                }

                string today = DateTime.Now.ToString("yyyy-MM-dd");
                string todayFileName = $"VK_Yedek_{today}.json";

                try
                {
                    var profil = await _uow.GetFirmaProfiliAsync().ConfigureAwait(false);
                    if (profil != null && !string.IsNullOrWhiteSpace(profil.BackupFolderPath))
                    {
                        if (!Directory.Exists(profil.BackupFolderPath))
                        {
                            Directory.CreateDirectory(profil.BackupFolderPath);
                        }
                        string customPath = Path.Combine(profil.BackupFolderPath, todayFileName);
                        await CreateBackupAsync(customPath).ConfigureAwait(false);
                        CleanupOldBackupsInFolder(profil.BackupFolderPath, 30);
                        System.Diagnostics.Debug.WriteLine($"[BackupService] Program kapanışı: Özel klasör yedeği tamamlandı -> {customPath}");
                    }
                }
                catch (Exception ex)
                {
                    System.Diagnostics.Debug.WriteLine($"[BackupService] Özel klasör kapanış yedeği uyarısı: {ex.Message}");
                }

                string desktopFolder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Desktop), "VK_Muhasebe_Yedek");
                if (!Directory.Exists(desktopFolder)) Directory.CreateDirectory(desktopFolder);

                string todayPath = Path.Combine(desktopFolder, todayFileName);

                try
                {
                    var existingFiles = Directory.GetFiles(desktopFolder, "VK_Yedek_*.*");
                    foreach (var file in existingFiles)
                    {
                        if (!string.Equals(file, todayPath, StringComparison.OrdinalIgnoreCase))
                        {
                            try { File.Delete(file); } catch { }
                        }
                    }
                }
                catch { }

                await CreateBackupAsync(todayPath).ConfigureAwait(false);
                System.Diagnostics.Debug.WriteLine($"[BackupService] Program kapanışı: Masaüstü yedeği tamamlandı -> {todayPath}");

                MirrorBackupToCloudFolders(todayPath, todayFileName, desktopFolder, overwriteExisting: true);
            }
            catch (Exception ex)
            {
                AppLogger.Error("BackupService", "Kapanış yedeği genel hatası", ex);
            }
        }

        public static List<string> DetectCloudBackupFolders()
        {
            var result = new List<string>();
            var seen = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            void TryAddRoot(string? rootPath)
            {
                if (string.IsNullOrWhiteSpace(rootPath)) return;
                try
                {
                    if (Directory.Exists(rootPath))
                    {
                        string target = Path.Combine(rootPath, "ErmayMuhasebe_Yedekler");
                        if (seen.Add(target))
                        {
                            result.Add(target);
                        }
                    }
                }
                catch { }
            }

            TryAddRoot(Environment.GetEnvironmentVariable("OneDriveCommercial"));
            TryAddRoot(Environment.GetEnvironmentVariable("OneDriveConsumer"));
            TryAddRoot(Environment.GetEnvironmentVariable("OneDrive"));

            string userProfile = Environment.GetFolderPath(Environment.SpecialFolder.UserProfile);
            if (!string.IsNullOrWhiteSpace(userProfile))
            {
                TryAddRoot(Path.Combine(userProfile, "OneDrive"));
                TryAddRoot(Path.Combine(userProfile, "Google Drive", "My Drive"));
                TryAddRoot(Path.Combine(userProfile, "Google Drive"));
                TryAddRoot(Path.Combine(userProfile, "My Drive"));
            }

            try
            {
                foreach (var drive in DriveInfo.GetDrives().Where(d => d.IsReady && (d.DriveType == DriveType.Fixed || d.DriveType == DriveType.Network)))
                {
                    if (string.Equals(drive.Name, @"C:\", StringComparison.OrdinalIgnoreCase)) continue;
                    string myDrive = Path.Combine(drive.Name, "My Drive");
                    if (Directory.Exists(myDrive)) TryAddRoot(myDrive);
                    string trDrive = Path.Combine(drive.Name, "Drive'ım");
                    if (Directory.Exists(trDrive)) TryAddRoot(trDrive);
                }
            }
            catch { }

            return result;
        }

        private void MirrorBackupToCloudFolders(string sourceBackupPath, string fileName, string? excludeDir, bool overwriteExisting = true)
        {
            if (string.IsNullOrWhiteSpace(sourceBackupPath) || !File.Exists(sourceBackupPath)) return;

            foreach (var cloudDir in DetectCloudBackupFolders())
            {
                try
                {
                    if (!string.IsNullOrWhiteSpace(excludeDir) &&
                        string.Equals(Path.GetFullPath(cloudDir).TrimEnd('\\'), Path.GetFullPath(excludeDir).TrimEnd('\\'), StringComparison.OrdinalIgnoreCase))
                    {
                        continue;
                    }

                    if (!Directory.Exists(cloudDir))
                    {
                        Directory.CreateDirectory(cloudDir);
                    }

                    string destPath = Path.Combine(cloudDir, fileName);
                    if (!overwriteExisting && File.Exists(destPath))
                    {
                        continue;
                    }

                    string tempPath = destPath + ".tmp";
                    try
                    {
                        File.Copy(sourceBackupPath, tempPath, overwrite: true);
                        File.Move(tempPath, destPath, overwrite: true);
                    }
                    catch
                    {
                        try { if (File.Exists(tempPath)) File.Delete(tempPath); } catch { }
                        throw;
                    }

                    CleanupOldBackupsInFolder(cloudDir, 30);
                    System.Diagnostics.Debug.WriteLine($"[BackupService] Bulut klasörü yedeği oluşturuldu -> {destPath}");
                }
                catch (Exception ex)
                {
                    System.Diagnostics.Debug.WriteLine($"[BackupService] Bulut klasörü yedekleme uyarısı ({cloudDir}): {ex.Message}");
                }
            }
        }
    }
}
