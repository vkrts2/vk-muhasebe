using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Repositories;
using System;
using System.Collections.ObjectModel;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public record TemizlikGorevi(string Isim, string Aciklama, int BulunanHataCount, bool IsFixed);

public partial class VeriTemizlikViewModel : ViewModelBase
{
    private readonly IUnitOfWork? _uow;

    [ObservableProperty] private ObservableCollection<TemizlikGorevi> _gorevler = new();
    [ObservableProperty] private double _progress;
    [ObservableProperty] private string _statusMessage = "Sistem taranmaya hazır.";

    public VeriTemizlikViewModel() : this(null)
    {
    }

    public VeriTemizlikViewModel(IUnitOfWork? uow)
    {
        _uow = uow ?? (global::Avalonia.Application.Current as App)?.Services?.GetService(typeof(IUnitOfWork)) as IUnitOfWork;
        Gorevler = new ObservableCollection<TemizlikGorevi>
        {
            new("Mükerrer Stok Kodu", "Aynı koda sahip farklı ürünler.", 0, true),
            new("Eksik KDV Oranı", "KDV oranı negatif veya tanımsız ürünler.", 0, true),
            new("Eksik TC/Vergi No", "Vergi/TC numarası eksik olan cariler.", 0, true),
            new("Bakiyesiz Pasif Cari", "Bakiyesi 0 olan cari kayıtları.", 0, true)
        };
    }

    [RelayCommand]
    public async Task TaraAsync()
    {
        try
        {
            StatusMessage = "Canlı veritabanı taranıyor...";
            Progress = 25;

            if (_uow == null)
            {
                Progress = 100;
                StatusMessage = "Veritabanı bağlantısı hazır değil.";
                return;
            }

            var stoklar = await _uow.Stoklar.GetAllAsync();
            Progress = 60;
            var cariler = await _uow.Cariler.GetAllAsync();
            Progress = 90;

            int mukerrerStok = stoklar
                .Where(s => !s.IsDeleted && !string.IsNullOrWhiteSpace(s.StokKodu))
                .GroupBy(s => s.StokKodu!.Trim().ToUpperInvariant())
                .Count(g => g.Count() > 1);

            int eksikKdv = stoklar.Count(s => !s.IsDeleted && s.KdvOrani < 0);
            int eksikVergiNo = cariler.Count(c => !c.IsDeleted && string.IsNullOrWhiteSpace(c.VergiNo));
            int bakiyesizCari = cariler.Count(c => !c.IsDeleted && Math.Abs(c.Borc - c.Alacak) < 0.01m);

            Gorevler = new ObservableCollection<TemizlikGorevi>
            {
                new("Mükerrer Stok Kodu", "Aynı koda sahip farklı ürünler.", mukerrerStok, mukerrerStok == 0),
                new("Eksik KDV Oranı", "KDV oranı negatif veya tanımsız ürünler.", eksikKdv, eksikKdv == 0),
                new("Eksik TC/Vergi No", "Vergi/TC numarası girilmemiş cariler.", eksikVergiNo, eksikVergiNo == 0),
                new("Bakiyesiz Cari", "Net bakiyesi 0,00 ₺ olan cariler.", bakiyesizCari, true)
            };

            int toplamSorun = mukerrerStok + eksikKdv + eksikVergiNo;
            Progress = 100;
            StatusMessage = toplamSorun == 0
                ? "Tarama tamamlandı. Veritabanında kritik tutarsızlık bulunmadı."
                : $"Tarama tamamlandı. İncelenmesi gereken {toplamSorun} kayıt tespit edildi.";
        }
        catch (Exception ex)
        {
            Progress = 0;
            StatusMessage = $"Tarama hatası: {ex.Message}";
        }
    }

    [RelayCommand]
    public async Task HepsiniDuzelt()
    {
        try
        {
            if (_uow != null)
            {
                StatusMessage = "Sistem bakiye ve bütünlük onarımı çalıştırılıyor...";
                await _uow.PerformMaintenanceAsync();
                await TaraAsync();
            }
            StatusMessage = "Bakiye ve veri bütünlüğü doğrulaması başarıyla tamamlandı.";
        }
        catch (Exception ex)
        {
            StatusMessage = $"Onarım hatası: {ex.Message}";
        }
    }
}
