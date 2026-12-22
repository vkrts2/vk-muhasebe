using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using System;
using System.Collections.ObjectModel;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Threading.Tasks;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public record DurakItem(string Isim, string Adres, string Saat, bool ZiyaretEdildi);

public partial class RotaPlanlamaViewModel : ViewModelBase
{
    private readonly IFileService? _fileService;

    [ObservableProperty] private ObservableCollection<DurakItem> _duraklar = new();
    [ObservableProperty] private string _ekipAdi = "Batı Dağıtım Ekibi";
    
    // Inputs
    [ObservableProperty] private string _yeniDurakIsim = "";
    [ObservableProperty] private string _yeniDurakAdres = "";
    [ObservableProperty] private string _yeniDurakSaat = "09:00";

    private readonly string _filePath;

    public RotaPlanlamaViewModel() : this(null) { }

    [ActivatorUtilitiesConstructor]
    public RotaPlanlamaViewModel(IFileService? fileService = null)
    {
        _fileService = fileService;
        _filePath = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayRoutes.json");
        LoadData();
    }

    private void LoadData()
    {
        if (System.IO.File.Exists(_filePath))
        {
            try
            {
                var json = System.IO.File.ReadAllText(_filePath);
                var items = System.Text.Json.JsonSerializer.Deserialize<List<DurakItem>>(json);
                if (items != null)
                {
                    Duraklar = new ObservableCollection<DurakItem>(items);
                    return;
                }
            }
            catch { }
        }

        // Default Data if no file
        Duraklar = new ObservableCollection<DurakItem>
        {
            new("Merkez Depo", "İkitelli Org. San.", "09:00", true),
            new("ABC Market", "Başakşehir 4. Etap", "10:30", false)
        };
    }

    private void SaveData()
    {
        try
        {
            var json = System.Text.Json.JsonSerializer.Serialize(Duraklar);
            System.IO.File.WriteAllText(_filePath, json);
        }
        catch { }
    }

    [RelayCommand]
    public void Ekle()
    {
        if (string.IsNullOrWhiteSpace(YeniDurakIsim)) return;

        Duraklar.Add(new DurakItem(YeniDurakIsim, YeniDurakAdres, YeniDurakSaat, false));
        YeniDurakIsim = "";
        YeniDurakAdres = "";
        SaveData();
    }

    [RelayCommand]
    public void Sil(DurakItem item)
    {
        Duraklar.Remove(item);
        SaveData();
    }

    [RelayCommand]
    public async Task PaylasAsync()
    {
        ErrorMessage = null;
        SuccessMessage = null;

        try
        {
            var sb = new StringBuilder();
            sb.AppendLine("ERMAY MUHASEBE - DAĞITIM ROTA PLANI");
            sb.AppendLine($"Tarih: {DateTime.Now:dd.MM.yyyy HH:mm}");
            sb.AppendLine($"Ekip: {EkipAdi}");
            sb.AppendLine($"Toplam Durak: {Duraklar.Count}");
            sb.AppendLine(new string('-', 45));

            if (Duraklar.Count == 0)
            {
                sb.AppendLine("Henüz durak eklenmemiş.");
            }
            else
            {
                int index = 1;
                foreach (var durak in Duraklar)
                {
                    var durum = durak.ZiyaretEdildi ? "Ziyaret Edildi" : "Bekliyor";
                    sb.AppendLine($"{index++}. [{durak.Saat}] {durak.Isim} - {durak.Adres} ({durum})");
                }
            }

            var contentBytes = Encoding.UTF8.GetBytes(sb.ToString());
            if (_fileService != null)
            {
                await _fileService.SaveAndOpenFileAsync("Rota_Plani.txt", contentBytes, "text/plain");
            }
            else
            {
                var appDir = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe");
                if (!Directory.Exists(appDir)) Directory.CreateDirectory(appDir);
                var exportPath = Path.Combine(appDir, "Rota_Plani.txt");
                await File.WriteAllBytesAsync(exportPath, contentBytes);
            }

            SuccessMessage = "Rota özeti oluşturuldu ve paylaşıma hazırlandı.";
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Rota paylaşılamadı: {ex.Message}";
        }
    }
}
