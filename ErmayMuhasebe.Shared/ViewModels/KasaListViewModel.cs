using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using ErmayMuhasebe.Helpers;

namespace ErmayMuhasebe.Shared.ViewModels;

public abstract partial class KasaListViewModel : ViewModelBase
{
    public event Action<BankaKart>? KasaSelected;
    protected readonly IUnitOfWork _uow;
    protected readonly IPdfService _pdfService;
    protected readonly IYearContext? _yearContext;
    private int _lastAppliedYear;

    protected int ActiveYear => (_yearContext?.CurrentYear is >= 2000 and <= 2100) ? _yearContext.CurrentYear : DateTime.Now.Year;

    [ObservableProperty] private bool _isEditDialogVisible;
    [ObservableProperty] private string _dialogTitle = "Yeni Kasa Tanımla";
    
    [ObservableProperty] private int _editId;
    [ObservableProperty] private string _editKasaAdi = "";
    [ObservableProperty] private string _editDovizTuru = "TL";
    [ObservableProperty] private string _editYetkili = "";
    [ObservableProperty] private decimal _editAcilisBakiyesi;

    [ObservableProperty] private ObservableCollection<BankaKart> _kasalar = new();
    [ObservableProperty] private BankaKart? _selectedKasa;

    // Filtering
    [ObservableProperty] private string _filterText = "";
    [ObservableProperty] private DateTime _filterBaslangicTarihi = DateTime.Now.AddMonths(-1);
    [ObservableProperty] private DateTime _filterBitisTarihi = DateTime.Now;

    partial void OnFilterTextChanged(string value) => _ = LoadKasalarAsync();

    public KasaListViewModel(IUnitOfWork uow, IPdfService pdfService, IYearContext? yearContext = null)
    {
        _uow = uow;
        _pdfService = pdfService;
        _yearContext = yearContext ?? (uow as ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider)?.YearContext;

        ApplyDefaultDateRangeForActiveYear();
        if (_yearContext != null)
        {
            _yearContext.YearChanged += newYear =>
            {
                ApplyDefaultDateRangeForActiveYear();
            };
        }

        _ = LoadKasalarAsync();
    }

    private void ApplyDefaultDateRangeForActiveYear()
    {
        int activeYear = ActiveYear;
        int nowYear = DateTime.Now.Year;
        _lastAppliedYear = activeYear;
        if (activeYear != nowYear)
        {
            FilterBaslangicTarihi = new DateTime(Math.Min(nowYear, activeYear), 1, 1);
            FilterBitisTarihi = new DateTime(Math.Max(nowYear, activeYear), 12, 31);
        }
        else
        {
            FilterBaslangicTarihi = DateTime.Now.AddMonths(-1);
            FilterBitisTarihi = DateTime.Now;
        }
    }

    public override void OnNavigatedTo()
    {
        base.OnNavigatedTo();
        _ = LoadKasalarAsync();
    }

    protected string GetCleanDoviz(string? val)
    {
        if (string.IsNullOrEmpty(val)) return "TL";
        string s = val.ToString();
        if (s.Contains(":")) s = s.Split(':').Last();
        if (s.Contains(".")) s = s.Split('.').Last();
        return s.Trim();
    }

    [RelayCommand]
    public async Task LoadKasalarAsync()
    {
        if (_lastAppliedYear != ActiveYear)
        {
            ApplyDefaultDateRangeForActiveYear();
        }

        try 
        {
            IsLoading = true;
            
            var list = await _uow.Bankalar.GetAllAsync();
            var filtered = list.Where(k => k.KartTuru == "Kasa").ToList();
            
            foreach (var k in filtered)
            {
                k.DovizTuru = GetCleanDoviz(k.DovizTuru);
            }

            if (!string.IsNullOrWhiteSpace(FilterText))
            {
                filtered = filtered.Where(k => (k.BankaAdi ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) || 
                                             (k.Yetkili ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase)).ToList();
            }

            await InvokeOnUIThreadAsync(() => 
            {
                var selectedId = SelectedKasa?.Id;
                Kasalar.SyncWith(filtered, k => k.Id, (target, src) =>
                {
                    if (target.BankaAdi != src.BankaAdi) target.BankaAdi = src.BankaAdi;
                    if (target.Yetkili != src.Yetkili) target.Yetkili = src.Yetkili;
                    if (target.DovizTuru != src.DovizTuru) target.DovizTuru = src.DovizTuru;
                    if (target.GuncelBakiye != src.GuncelBakiye) target.GuncelBakiye = src.GuncelBakiye;
                    if (target.Bakiye != src.Bakiye) target.Bakiye = src.Bakiye;
                    if (target.AcilisBakiyesi != src.AcilisBakiyesi) target.AcilisBakiyesi = src.AcilisBakiyesi;
                });

                if (selectedId.HasValue)
                {
                    var reselected = Kasalar.FirstOrDefault(k => k.Id == selectedId.Value);
                    if (reselected != null && SelectedKasa != reselected)
                    {
                        SelectedKasa = reselected;
                    }
                }
            });
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Kasa listesi yükleme hatası: {ex.Message}";
        }
        finally
        {
            IsLoading = false;
        }
    }

    [RelayCommand]
    public void OpenAddKasaDialog()
    {
        EditId = 0;
        EditKasaAdi = "";
        EditDovizTuru = "TL";
        EditYetkili = "";
        EditAcilisBakiyesi = 0;
        DialogTitle = "Yeni Kasa Tanımla";
        IsEditDialogVisible = true;
    }

    [RelayCommand]
    public void OpenEditKasaDialog(BankaKart? kasa)
    {
        if (kasa == null) kasa = SelectedKasa;
        if (kasa == null) return;
        
        EditId = kasa.Id;
        EditKasaAdi = kasa.BankaAdi ?? "";
        EditDovizTuru = GetCleanDoviz(kasa.DovizTuru);
        EditYetkili = kasa.Yetkili ?? "";
        EditAcilisBakiyesi = kasa.AcilisBakiyesi;
        DialogTitle = "Kasa Bilgilerini Düzenle";
        IsEditDialogVisible = true;
    }

    [RelayCommand]
    public async Task SaveKasaAsync()
    {
        if (string.IsNullOrWhiteSpace(EditKasaAdi)) return;

        IsLoading = true;
        try
        {
            var existingKasa = EditId != 0
                ? (await _uow.Bankalar.GetAllAsync()).FirstOrDefault(b => b.Id == EditId && string.Equals(b.KartTuru, "Kasa", StringComparison.OrdinalIgnoreCase))
                : null;
            var existingMoves = EditId != 0 ? await _uow.Kasalar.GetHareketlerAsync(EditId) : new List<KasaHareket>();
            decimal guncel = EditAcilisBakiyesi + existingMoves.Sum(h => h.Giren - h.Cikan);

            var kasa = new BankaKart
            {
                Id = EditId,
                TenantId = existingKasa?.TenantId ?? "default",
                Uuid = !string.IsNullOrEmpty(existingKasa?.Uuid) ? existingKasa.Uuid : Guid.NewGuid().ToString("D"),
                UpdatedAt = DateTime.UtcNow,
                Version = (existingKasa?.Version ?? 0) + 1,
                BankaAdi = EditKasaAdi,
                DovizTuru = GetCleanDoviz(EditDovizTuru),
                Yetkili = EditYetkili,
                AcilisBakiyesi = EditAcilisBakiyesi,
                GuncelBakiye = guncel, 
                KartTuru = "Kasa"
            };

            await _uow.Bankalar.SaveAsync(kasa);
            IsEditDialogVisible = false;
            await LoadKasalarAsync();
            NotifyFinancialDataChanged();
            SuccessMessage = "Kasa kaydedildi.";
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Kaydetme hatası: {ex.Message}";
        }
        finally
        {
            IsLoading = false;
        }
    }

    protected abstract void NotifyFinancialDataChanged();

    [RelayCommand]
    public void CloseDialog() => IsEditDialogVisible = false;

    [RelayCommand]
    public virtual void NavigateToDetay(BankaKart? kasa) 
    {
        if (kasa != null) KasaSelected?.Invoke(kasa);
    }

    [RelayCommand]
    public void DeleteKasaConfirm(BankaKart? kasa)
    {
        if (kasa == null) kasa = SelectedKasa;
        if (kasa == null) return;
        ShowConfirm("Kasayı Sil", $"{kasa.BankaAdi} adlı kasayı silmek istediğinize emin misiniz?", () => DeleteKasaAsync(kasa));
    }

    public async Task DeleteKasaAsync(BankaKart? kasa)
    {
        if (kasa == null) return;
        try 
        {
            kasa.KartTuru = "Kasa";
            await _uow.Bankalar.DeleteAsync(kasa);
            await LoadKasalarAsync();
            NotifyFinancialDataChanged();
            SuccessMessage = "Kasa silindi.";
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Silme hatası: {ex.Message}";
        }
    }

    [RelayCommand]
    public async Task GenerateReportAsync(BankaKart? kasa)
    {
        if (kasa == null) kasa = SelectedKasa;
        if (kasa == null) return;

        try
        {
            var hareketler = await _uow.Kasalar.GetHareketlerAsync(kasa.Id);
            var pdfBytes = await _pdfService.GenerateKasaEkstrePdfBytesAsync(kasa, hareketler.ToList());
            await HandleFileOpenAsync(pdfBytes, $"KasaEkstre_{kasa.BankaAdi}_{DateTime.Now:ddMMyyyy}.pdf");
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Rapor hatası: {ex.Message}";
        }
    }

    [RelayCommand]
    public async Task GenerateFilteredReportAsync()
    {
        try 
        {
            var pdfBytes = await _pdfService.GenerateKasaListesiPdfBytesAsync(Kasalar.ToList());
            await HandleFileOpenAsync(pdfBytes, "KasaListesi.pdf");
        }
        catch (Exception ex) { ErrorMessage = ex.Message; }
    }

    protected abstract Task HandleFileOpenAsync(byte[] content, string fileName);

    protected override Task InvokeOnUIThreadAsync(Action action)
    {
        action();
        return Task.CompletedTask;
    }
}
