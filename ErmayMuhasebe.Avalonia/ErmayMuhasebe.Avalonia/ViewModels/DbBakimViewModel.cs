using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System.Collections.Generic;
using System.Diagnostics;
using System.Threading;
using System.Threading.Tasks;
using System.IO;
using System;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class DbBakimViewModel : ViewModelBase, IDisposable
{
    private readonly IUnitOfWork _uow;
    private readonly BackupService _backupService;
    private readonly IFileService _fileService;
    private readonly CancellationTokenSource _cts = new();
    private bool _disposed;

    [ObservableProperty] private string _status = "Sistem Hazır";
    [ObservableProperty] private double _progress;
    [ObservableProperty] private string _dbSize = "Hesaplanıyor...";
    [ObservableProperty] private string _dbPath = "";

    // Sistem Sağlığı Verileri
    [ObservableProperty] private double _cpuUsage;
    [ObservableProperty] private double _ramUsage;
    [ObservableProperty] private string _uptime = "00:00:00";
    private readonly DateTime _startTime = DateTime.Now;

    public DbBakimViewModel(IUnitOfWork uow, BackupService backupService, IFileService fileService)
    {
        _uow = uow;
        _backupService = backupService;
        _fileService = fileService;
        _ = UpdateSizeAsync();
        _ = UpdateStatsAsync(_cts.Token);
    }

    private async Task UpdateStatsAsync(CancellationToken token)
    {
        try
        {
            using var proc = Process.GetCurrentProcess();
            TimeSpan lastCpuTime = proc.TotalProcessorTime;
            DateTime lastSampleTime = DateTime.UtcNow;
            int coreCount = Math.Max(1, Environment.ProcessorCount);

            while (!token.IsCancellationRequested)
            {
                proc.Refresh();
                DateTime now = DateTime.UtcNow;
                TimeSpan currentCpuTime = proc.TotalProcessorTime;

                double elapsedMs = Math.Max(1.0, (now - lastSampleTime).TotalMilliseconds);
                double cpuMs = (currentCpuTime - lastCpuTime).TotalMilliseconds;
                double cpuPercent = Math.Clamp((cpuMs / (elapsedMs * coreCount)) * 100.0, 0.5, 100.0);

                lastCpuTime = currentCpuTime;
                lastSampleTime = now;

                CpuUsage = Math.Round(cpuPercent, 1);
                RamUsage = Math.Round(proc.WorkingSet64 / (1024.0 * 1024.0), 1);
                Uptime = (DateTime.Now - _startTime).ToString(@"hh\:mm\:ss");

                await Task.Delay(2500, token);
            }
        }
        catch (OperationCanceledException)
        {
        }
        catch (Exception ex)
        {
            Debug.WriteLine($"[DbBakimViewModel] Stats error: {ex.Message}");
        }
    }

    private async Task UpdateSizeAsync()
    {
        try
        {
            DbPath = await _uow.GetDatabasePathAsync();
            var size = await _uow.GetDatabaseSizeAsync();
            DbSize = size > 0 ? $"{(size / 1024.0 / 1024.0):N2} MB" : "Bulut PostgreSQL (Aktif)";
        }
        catch
        {
            DbSize = "Bulut PostgreSQL (Aktif)";
        }
    }

    [RelayCommand]
    public async Task BakimYapAsync()
    {
        try
        {
            Status = "Bulut veritabanı bakiye tutarlılığı doğrulanıyor...";
            Progress = 20;

            await _uow.PerformMaintenanceAsync();

            Progress = 80;
            Status = "Bağlantı durumu yenileniyor...";
            await UpdateSizeAsync();

            Progress = 100;
            Status = "Bakım başarıyla tamamlandı. Tüm bakiyeler ve bağlantılar doğrulandı.";
        }
        catch (Exception ex)
        {
            Status = $"Bakım sırasında hata: {ex.Message}";
            Progress = 0;
        }
    }

    [RelayCommand]
    public async Task SqlYedekAlAsync()
    {
        try
        {
            Status = "Kayıt yeri seçiliyor (.json)...";
            string defaultName = $"Ermay_Yedek_{DateTime.Now:yyyyMMdd_HHmmss}.json";

            var destPath = await _fileService.SaveFilePickerAsync("Bulut Veritabanı Yedeği Kaydet", defaultName, "json");

            if (string.IsNullOrEmpty(destPath))
            {
                Status = "Yedekleme iptal edildi.";
                return;
            }

            Status = "Bulut yedekleme başlatılıyor...";
            Progress = 20;

            Status = "Veriler Supabase üzerinden dışa aktarılıyor...";
            Progress = 60;

            await _backupService.CreateBackupAsync(destPath);

            Progress = 100;
            Status = $"Bulut JSON yedeği başarıyla kaydedildi: {Path.GetFileName(destPath)}";

            if (File.Exists(destPath))
            {
                Process.Start("explorer.exe", $"/select,\"{destPath}\"");
            }
        }
        catch (Exception ex)
        {
            Status = $"Hata: {ex.Message}";
            Progress = 0;
        }
    }

    [RelayCommand]
    public async Task JsonYedekAlAsync()
    {
        try
        {
            Status = "Veriler toplanıyor (.json)...";
            Progress = 10;

            var backupData = new Dictionary<string, object>();

            Status = "Temel kayıtlar alınıyor...";
            backupData["Cariler"] = await _uow.Cariler.GetAllAsync();
            backupData["Stoklar"] = await _uow.Stoklar.GetAllAsync();
            backupData["Faturalar"] = await _uow.Faturalar.GetAllAsync();
            backupData["Bankalar"] = await _uow.Bankalar.GetAllAsync();
            backupData["Kasalar"] = await _uow.Kasalar.GetAllAsync();
            backupData["Cekler"] = await _uow.Cekler.GetAllAsync();
            backupData["Senetler"] = await _uow.Senetler.GetAllAsync();
            backupData["Siparisler"] = await _uow.Siparisler.GetAllAsync();
            backupData["Teklifler"] = await _uow.Teklifler.GetAllAsync();
            backupData["KrediKartlari"] = await _uow.KrediKartlari.GetAllAsync();
            backupData["EftIslemleri"] = await _uow.EftIslemleri.GetAllAsync();
            backupData["StokSayimlar"] = await _uow.StokSayimlar.GetAllAsync();
            backupData["Portfolyo"] = await _uow.Portfolyo.GetAllAsync();
            backupData["DovizKurlari"] = await _uow.DovizKurlari.GetAllAsync();

            // Hedefler (Multiple tables)
            backupData["AylikHedefler"] = await _uow.Hedefler.GetAllAylikHedeflerAsync();
            backupData["HaftalikHedefler"] = await _uow.Hedefler.GetAllHaftalikHedeflerAsync();
            backupData["YillikHedefler"] = await _uow.Hedefler.GetAllYillikHedeflerAsync();
            Progress = 50;

            Status = "Detay veriler ve hareketler alınıyor...";
            backupData["CariHareketler"] = await _uow.Cariler.GetAllHareketlerAsync();
            backupData["StokHareketler"] = await _uow.Stoklar.GetAllHareketlerAsync();
            backupData["FaturaDetaylar"] = await _uow.Faturalar.GetAllDetaylarAsync();
            backupData["BankaHareketler"] = await _uow.Bankalar.GetAllHareketlerAsync();
            backupData["KasaHareketler"] = await _uow.Kasalar.GetAllHareketlerAsync();
            backupData["SiparisDetaylar"] = await _uow.Siparisler.GetAllDetaylarAsync();
            backupData["TeklifDetaylar"] = await _uow.Teklifler.GetAllDetaylarAsync();
            backupData["StokSayimDetaylar"] = await _uow.StokSayimlar.GetAllDetaylarAsync();
            Progress = 90;

            Status = "JSON dosyası oluşturuluyor...";
            var json = System.Text.Json.JsonSerializer.Serialize(backupData, new System.Text.Json.JsonSerializerOptions { WriteIndented = true });

            string defaultName = $"Ermay_Veri_Yedek_{DateTime.Now:yyyyMMdd_HHmm}.json";
            var destPath = await _fileService.SaveFilePickerAsync("JSON Veri Yedeği Kaydet", defaultName, "json");

            if (!string.IsNullOrEmpty(destPath))
            {
                await File.WriteAllTextAsync(destPath, json);
                Progress = 100;
                Status = $"JSON yedeği başarıyla kaydedildi: {Path.GetFileName(destPath)}";

                if (File.Exists(destPath))
                {
                    Process.Start("explorer.exe", $"/select,\"{destPath}\"");
                }
            }
            else
            {
                Status = "İşlem iptal edildi.";
                Progress = 0;
            }
        }
        catch (Exception ex)
        {
            Status = $"Hata: {ex.Message}";
            Progress = 0;
        }
    }

    [RelayCommand]
    public async Task YedekYukleAsync()
    {
        try
        {
            Status = "Geri yüklenecek dosya seçiliyor...";
            var pickedFile = await _fileService.OpenFilePickerAsync("Geri Yüklenecek Yedek Dosyası", new[] { "json" });

            if (pickedFile == null)
            {
                Status = "İşlem iptal edildi.";
                return;
            }

            // Onay adımı
            bool confirm = await _fileService.ShowConfirmationAsync("Yedeği Geri Yükle", "Yedeği geri yüklediğinizde mevcut tüm verileriniz silinecek ve yedek dosyasındaki veriler yüklenecektir. Devam etmek istiyor musunuz?");
            if (!confirm)
            {
                Status = "Geri yükleme kullanıcı tarafından iptal edildi.";
                return;
            }

            Status = "Yedek dosyası okunuyor...";
            Progress = 10;

            using var stream = await pickedFile.OpenReadAsync();
            using var reader = new StreamReader(stream);
            var json = await reader.ReadToEndAsync();

            Status = "Veritabanına geri yükleniyor (Sistem temizleniyor)...";
            Progress = 40;

            await _uow.RestoreBackupAsync(json);

            Progress = 100;
            Status = "Yedek başarıyla geri yüklendi ve veritabanı güncellendi.";
            await UpdateSizeAsync();
        }
        catch (Exception ex)
        {
            Status = $"Hata: {ex.Message}";
            Progress = 0;
            Debug.WriteLine($"Restore Error: {ex}");
        }
    }

    public void Dispose()
    {
        if (_disposed) return;
        _disposed = true;
        _cts.Cancel();
        _cts.Dispose();
    }
}
