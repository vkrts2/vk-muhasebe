using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using System;
using System.Collections.Generic;
using ErmayMuhasebe.Helpers;
using ErmayMuhasebe.Shared.Helpers;

namespace ErmayMuhasebe.Shared.ViewModels;

public abstract partial class EFTListViewModel : ViewModelBase
{
    protected readonly IUnitOfWork _uow;
    protected readonly IPdfService _pdfService;
    protected readonly IYearContext? _yearContext;
    private int _lastAppliedYear;
    private bool _hasUserModifiedDateFilter;

    protected int ActiveYear => (_yearContext?.CurrentYear is >= 2000 and <= 2100) ? _yearContext.CurrentYear : DateTime.Now.Year;

    protected DateTime AlignDateToActiveYear(DateTime source)
    {
        int targetYear = ActiveYear;
        if (source.Year == targetYear) return source;
        int day = Math.Min(source.Day, DateTime.DaysInMonth(targetYear, source.Month));
        return new DateTime(targetYear, source.Month, day, source.Hour, source.Minute, source.Second, source.Millisecond, source.Kind);
    }

    [ObservableProperty] private bool _isEditDialogVisible;
    [ObservableProperty] private string _dialogTitle = "Yeni Havale / EFT İşlemi";
    
    [ObservableProperty] private int _editId;
    [ObservableProperty] private string _editTarihStr = DateTime.Now.ToString("dd.MM.yyyy");
    [ObservableProperty] private decimal _editTutar;
    [ObservableProperty] private string _editBanka = "";
    [ObservableProperty] private string _editHesapNo = "";
    [ObservableProperty] private string _editDekontNo = "";
    [ObservableProperty] private string _editDurum = "Portföyde";
    [ObservableProperty] private string _editAciklama = "";
    [ObservableProperty] private string _editDekontPath = ""; 
    
    [ObservableProperty] private int _editMusteriId;
    [ObservableProperty] private string _editMusteriUnvan = "Müşteri Seçiniz...";
    
    [ObservableProperty] private int? _editYonlendirilenCariId;
    [ObservableProperty] private string _editYonlendirilenCariUnvan = "Tedarikçi Seçiniz (Opsiyonel)";

    [ObservableProperty] private bool _isSaving;

    [ObservableProperty]
    private ObservableCollection<EftIslem> _islemler = new();

    [ObservableProperty]
    private EftIslem? _selectedIslem;

    // Filtering
    [ObservableProperty] private DateTime? _filterBaslangicTarihi = new DateTime(DateTime.Now.Year, 1, 1);
    [ObservableProperty] private DateTime? _filterBitisTarihi = new DateTime(DateTime.Now.Year + 1, 12, 31);
    [ObservableProperty] private string _filterText = "";
    [ObservableProperty] private string _filterDurum = "Hepsi";

    private bool _isSyncingDates;

    partial void OnFilterBaslangicTarihiChanged(DateTime? value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _ = LoadIslemlerAsync();
    }

    partial void OnFilterBitisTarihiChanged(DateTime? value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _ = LoadIslemlerAsync();
    }

    partial void OnFilterTextChanged(string value) => _ = LoadIslemlerAsync();
    partial void OnFilterDurumChanged(string value) => _ = LoadIslemlerAsync();

    // Cari Seçim Penceresi Kontrolleri
    [ObservableProperty] private bool _isCariSecimVisible;
    [ObservableProperty] private string _cariSearchText = "";
    [ObservableProperty] private ObservableCollection<CariKart> _cariListesi = new();
    [ObservableProperty] private CariKart? _selectedCariInList;
    [ObservableProperty] private bool _selectingForSupplier; // true if selecting supplier, false if customer

    public EFTListViewModel(IUnitOfWork uow, IPdfService pdfService, IYearContext? yearContext = null)
    {
        _uow = uow;
        _pdfService = pdfService;
        _yearContext = yearContext ?? (uow as ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider)?.YearContext;

        ApplyDefaultDateRangeForActiveYear();
        if (_yearContext != null)
        {
            _yearContext.YearChanged += newYear =>
            {
                if (!_hasUserModifiedDateFilter)
                {
                    ApplyDefaultDateRangeForActiveYear();
                    _ = LoadIslemlerAsync();
                }
            };
        }

        _ = LoadIslemlerAsync();
    }

    private void ApplyDefaultDateRangeForActiveYear()
    {
        int activeYear = ActiveYear;
        int nowYear = DateTime.Now.Year;
        int minYear = Math.Min(nowYear, activeYear);
        int maxYear = Math.Max(nowYear, activeYear);

        _lastAppliedYear = activeYear;
        _isSyncingDates = true;
        FilterBaslangicTarihi = new DateTime(minYear, 1, 1);
        FilterBitisTarihi = new DateTime(maxYear + 1, 12, 31);
        _isSyncingDates = false;
    }

    public override void OnNavigatedTo()
    {
        base.OnNavigatedTo();
        _ = LoadIslemlerAsync();
    }

    [RelayCommand]
    public async Task LoadIslemlerAsync()
    {
        if (!_hasUserModifiedDateFilter && _lastAppliedYear != ActiveYear)
        {
            ApplyDefaultDateRangeForActiveYear();
        }

        var list = await _uow.EftIslemleri.GetAllAsync();
        await InvokeOnUIThreadAsync(() => 
        {
            var filtered = list.Where(x => !x.IsDeleted);
            if (FilterBaslangicTarihi.HasValue)
                filtered = filtered.Where(x => x.Tarih.Date >= FilterBaslangicTarihi.Value.Date);
            if (FilterBitisTarihi.HasValue)
                filtered = filtered.Where(x => x.Tarih.Date <= FilterBitisTarihi.Value.Date);
            
            if (!string.IsNullOrEmpty(FilterDurum) && FilterDurum != "Hepsi")
            {
                filtered = filtered.Where(x => string.Equals(x.Durum, FilterDurum, StringComparison.OrdinalIgnoreCase));
            }

            if (!string.IsNullOrWhiteSpace(FilterText))
            {
                filtered = filtered.Where(x => (x.MusteriUnvan ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) || 
                                             (x.Banka ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                             (x.HesapNo ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                             (x.DekontNo ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                             (x.YonlendirilenCariUnvan ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase));
            }

            var ordered = filtered.OrderByDescending(x => x.Tarih).ToList();
            var selectedId = SelectedIslem?.Id;

            Islemler.SyncWith(ordered, x => x.Id, (target, src) =>
            {
                if (target.Tarih != src.Tarih) target.Tarih = src.Tarih;
                if (target.Tutar != src.Tutar) target.Tutar = src.Tutar;
                if (target.Banka != src.Banka) target.Banka = src.Banka;
                if (target.HesapNo != src.HesapNo) target.HesapNo = src.HesapNo;
                if (target.DekontNo != src.DekontNo) target.DekontNo = src.DekontNo;
                if (target.Durum != src.Durum) target.Durum = src.Durum;
                if (target.Aciklama != src.Aciklama) target.Aciklama = src.Aciklama;
                if (target.MusteriId != src.MusteriId) target.MusteriId = src.MusteriId;
                if (target.MusteriUnvan != src.MusteriUnvan) target.MusteriUnvan = src.MusteriUnvan;
                if (target.YonlendirilenCariId != src.YonlendirilenCariId) target.YonlendirilenCariId = src.YonlendirilenCariId;
                if (target.YonlendirilenCariUnvan != src.YonlendirilenCariUnvan) target.YonlendirilenCariUnvan = src.YonlendirilenCariUnvan;
            });

            if (selectedId.HasValue)
            {
                var reselected = Islemler.FirstOrDefault(x => x.Id == selectedId.Value);
                if (reselected != null && SelectedIslem != reselected)
                {
                    SelectedIslem = reselected;
                }
            }
        });
    }

    [RelayCommand]
    public void OpenAddIslemDialog()
    {
        EditId = 0;
        EditTarihStr = AlignDateToActiveYear(DateTime.Now).ToString("dd.MM.yyyy");
        EditTutar = 0;
        EditBanka = "";
        EditHesapNo = "";
        EditDekontNo = "";
        EditDurum = "Portföyde";
        EditAciklama = "";
        EditDekontPath = "";
        EditMusteriId = 0;
        EditMusteriUnvan = "Seçiniz...";
        EditYonlendirilenCariId = null;
        EditYonlendirilenCariUnvan = "Seçiniz (Opsiyonel)...";
        
        DialogTitle = "Yeni Havale / EFT İşlemi";
        IsEditDialogVisible = true;
    }

    [RelayCommand]
    public void OpenEditIslemDialog(EftIslem? islem)
    {
        if (islem == null) return;
        
        EditId = islem.Id;
        EditTarihStr = islem.Tarih.ToString("dd.MM.yyyy");
        EditTutar = islem.Tutar;
        EditBanka = islem.Banka ?? "";
        EditHesapNo = islem.HesapNo ?? "";
        EditDekontNo = islem.DekontNo ?? "";
        EditDurum = islem.Durum ?? "Portföyde";
        EditAciklama = islem.Aciklama ?? "";
        EditDekontPath = islem.DekontPath ?? "";
        EditMusteriId = islem.MusteriId;
        EditMusteriUnvan = islem.MusteriUnvan ?? "Seçiniz...";
        EditYonlendirilenCariId = islem.YonlendirilenCariId;
        EditYonlendirilenCariUnvan = islem.YonlendirilenCariUnvan ?? "Seçiniz (Opsiyonel)...";
        
        DialogTitle = "İşlem Bilgilerini Düzenle";
        IsEditDialogVisible = true;
    }

    [RelayCommand]
    public async Task SaveIslemAsync()
    {
        if (EditMusteriId == 0 || EditTutar <= 0) return;
        if (IsSaving) return;

        IsSaving = true;
        try
        {
            int oldMusteriId = 0;
            int? oldSupplierId = null;
            string? existingUuid = null;
            string? oldRef = null;
            string? oldEvrakNo = null;
            int existingBankaId = 0;
            string? existingBankaUuid = null;
            long nextVersion = 1;
            if (EditId != 0)
            {
                var existing = await _uow.EftIslemleri.GetByIdAsync(EditId);
                if (existing != null)
                {
                    oldMusteriId = existing.MusteriId;
                    oldSupplierId = existing.YonlendirilenCariId;
                    existingUuid = existing.Uuid;
                    oldRef = existing.DekontNo?.Trim();
                    oldEvrakNo = existing.EvrakNo?.Trim();
                    existingBankaId = existing.BankaId;
                    existingBankaUuid = existing.BankaUuid;
                    nextVersion = existing.Version + 1;
                }
            }

            var islem = new EftIslem
            {
                Id = EditId,
                Uuid = !string.IsNullOrEmpty(existingUuid) ? existingUuid : Guid.NewGuid().ToString("D"),
                Version = nextVersion,
                UpdatedAt = DateTime.UtcNow,
                MusteriId = EditMusteriId,
                MusteriUnvan = EditMusteriUnvan,
                Tarih = GetParsedDate(),
                Tutar = EditTutar,
                Banka = EditBanka,
                BankaId = existingBankaId,
                BankaUuid = existingBankaUuid,
                HesapNo = EditHesapNo,
                DekontNo = EditDekontNo,
                EvrakNo = !string.IsNullOrWhiteSpace(oldEvrakNo) ? oldEvrakNo : ("EFT-" + GetParsedDate().ToString("yyMMddHHmmss")),
                Durum = EditYonlendirilenCariId.HasValue ? "Tedarikçiye Yönlendirildi" : (EditDurum == "Tedarikçiye Yönlendirildi" || EditDurum == "Tedarikçiye Verildi" ? "Tamamlandı" : EditDurum),
                Aciklama = EditAciklama,
                DekontPath = EditDekontPath,
                YonlendirilenCariId = EditYonlendirilenCariId,
                YonlendirilenCariUnvan = (EditYonlendirilenCariUnvan == "Tedarikçi Seçiniz (Opsiyonel)" || EditYonlendirilenCariUnvan == "Seçiniz (Opsiyonel)..." || EditYonlendirilenCariUnvan == "Seçiniz (Opsiyonel)...") ? null : EditYonlendirilenCariUnvan
            };

            if (EditYonlendirilenCariId.HasValue)
            {
                islem.YonlendirmeTarihi = islem.Tarih;
            }

            // Sync with Cari (Müşteri ve Yönlendirilen Tedarikçi Hareketleri)
            string refId = !string.IsNullOrEmpty(islem.DekontNo) ? islem.DekontNo.Trim() : islem.EvrakNo;
            islem.DekontNo = refId;

            var custRefs = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { refId, $"FIN-{islem.Uuid}", $"FIN-{refId}" };
            if (!string.IsNullOrWhiteSpace(oldRef))
            {
                custRefs.Add(oldRef);
                custRefs.Add($"FIN-{oldRef}");
            }
            if (!string.IsNullOrWhiteSpace(oldEvrakNo))
            {
                custRefs.Add(oldEvrakNo);
                custRefs.Add($"FIN-{oldEvrakNo}");
            }
            if (!string.IsNullOrWhiteSpace(islem.EvrakNo)) custRefs.Add(islem.EvrakNo.Trim());

            // 1. Müşteri Cari Hareketi
            CariHareket? cariHareket = null;
            if (islem.MusteriId > 0 && islem.Tutar > 0)
            {
                var custSearchIds = new HashSet<int>();
                if (oldMusteriId > 0) custSearchIds.Add(oldMusteriId);
                custSearchIds.Add(islem.MusteriId);
                foreach (var cid in custSearchIds)
                {
                    var moves = await _uow.Cariler.GetHareketlerAsync(cid);
                    cariHareket = moves.FirstOrDefault(h => !h.IsDeleted &&
                        !(h.IslemTuru ?? "").Contains("Yönlendirme", StringComparison.OrdinalIgnoreCase) &&
                        !(h.IslemTuru ?? "").Contains("Ciro", StringComparison.OrdinalIgnoreCase) &&
                        ((!string.IsNullOrWhiteSpace(h.RefId) && custRefs.Contains(h.RefId)) ||
                         (!string.IsNullOrWhiteSpace(h.EvrakNo) && custRefs.Contains(h.EvrakNo))));
                    if (cariHareket != null) break;
                }

                if (cariHareket == null)
                {
                    cariHareket = await _uow.Cariler.GetHareketByEvrakNoAsync(refId);
                    if (cariHareket == null && !string.IsNullOrWhiteSpace(oldRef))
                        cariHareket = await _uow.Cariler.GetHareketByEvrakNoAsync(oldRef);
                }

                if (cariHareket != null)
                {
                    if (cariHareket.CariId != islem.MusteriId)
                    {
                        cariHareket.CariId = islem.MusteriId;
                        cariHareket.CariUuid = null;
                    }
                    cariHareket.CariUnvan = islem.MusteriUnvan ?? "";
                    if (string.IsNullOrWhiteSpace(cariHareket.RefId))
                        cariHareket.RefId = refId;
                    if (string.IsNullOrWhiteSpace(cariHareket.EvrakNo))
                        cariHareket.EvrakNo = "EFT-" + islem.Tarih.ToString("yyMMddHHmmss");
                    cariHareket.Tarih = islem.Tarih;
                    cariHareket.OdemeSekli = "Havale/EFT";
                    cariHareket.Aciklama = string.IsNullOrWhiteSpace(islem.Aciklama) ? "[EFT/Havale] Tahsilat" : (islem.Aciklama.StartsWith("[") ? islem.Aciklama : $"[EFT/Havale] {islem.Aciklama}".Trim());
                    cariHareket.Alacak = islem.Tutar;
                    cariHareket.Borc = 0;
                    cariHareket.YonlendirilenCariId = islem.YonlendirilenCariId;
                    cariHareket.YonlendirilenCariUnvan = islem.YonlendirilenCariUnvan;
                    await _uow.Cariler.SaveHareketAsync(cariHareket);
                }
                else
                {
                    cariHareket = new CariHareket
                    {
                        TenantId = islem.TenantId,
                        Uuid = Guid.NewGuid().ToString("D"),
                        UpdatedAt = DateTime.UtcNow,
                        Version = 1,
                        CariId = islem.MusteriId,
                        CariUnvan = islem.MusteriUnvan ?? "",
                        Tarih = islem.Tarih,
                        EvrakNo = "EFT-" + islem.Tarih.ToString("yyMMddHHmmss"),
                        RefId = refId,
                        IslemTuru = "Tahsilat (EFT)",
                        OdemeSekli = "Havale/EFT",
                        Aciklama = string.IsNullOrWhiteSpace(islem.Aciklama) ? "[EFT/Havale] Tahsilat" : (islem.Aciklama.StartsWith("[") ? islem.Aciklama : $"[EFT/Havale] {islem.Aciklama}".Trim()),
                        Borc = 0,
                        Alacak = islem.Tutar,
                        YonlendirilenCariId = islem.YonlendirilenCariId,
                        YonlendirilenCariUnvan = islem.YonlendirilenCariUnvan
                    };
                    await _uow.Cariler.SaveHareketAsync(cariHareket);
                }
            }

            // 2. Yönlendirilen Tedarikçi Cari Hareketi (Ciro) — hem -SUP hem FIN ref_id formatını destekle
            string linkedBaseRef = !string.IsNullOrWhiteSpace(cariHareket?.RefId) ? cariHareket!.RefId! : refId;
            string supRef = linkedBaseRef.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) ? linkedBaseRef : (linkedBaseRef + "-SUP");
            var supRefs = new HashSet<string>(StringComparer.OrdinalIgnoreCase) { refId, refId + "-SUP", supRef };
            if (!string.IsNullOrWhiteSpace(linkedBaseRef)) supRefs.Add(linkedBaseRef);
            if (!string.IsNullOrWhiteSpace(oldRef))
            {
                supRefs.Add(oldRef);
                supRefs.Add(oldRef + "-SUP");
            }
            if (!string.IsNullOrWhiteSpace(cariHareket?.EvrakNo))
            {
                supRefs.Add(cariHareket!.EvrakNo!);
                supRefs.Add(cariHareket!.EvrakNo! + "-SUP");
            }

            var supSearchIds = new HashSet<int>();
            if (oldSupplierId.HasValue && oldSupplierId.Value > 0) supSearchIds.Add(oldSupplierId.Value);
            if (islem.YonlendirilenCariId.HasValue && islem.YonlendirilenCariId.Value > 0) supSearchIds.Add(islem.YonlendirilenCariId.Value);
            var existingSupHareketler = new List<CariHareket>();
            foreach (var sid in supSearchIds)
            {
                var moves = await _uow.Cariler.GetHareketlerAsync(sid);
                existingSupHareketler.AddRange(moves.Where(h => !h.IsDeleted &&
                    (cariHareket == null || h.Id != cariHareket.Id) &&
                    ((!string.IsNullOrWhiteSpace(h.RefId) && supRefs.Contains(h.RefId)) ||
                     (!string.IsNullOrWhiteSpace(h.EvrakNo) && supRefs.Contains(h.EvrakNo)))));
            }
            var supHareket = existingSupHareketler.FirstOrDefault();
            if (supHareket == null)
            {
                var byEvrak = await _uow.Cariler.GetHareketByEvrakNoAsync(supRef);
                if (byEvrak != null && (cariHareket == null || byEvrak.Id != cariHareket.Id))
                    supHareket = byEvrak;
                if (supHareket == null && !string.IsNullOrWhiteSpace(oldRef))
                {
                    byEvrak = await _uow.Cariler.GetHareketByEvrakNoAsync(oldRef + "-SUP");
                    if (byEvrak != null && (cariHareket == null || byEvrak.Id != cariHareket.Id))
                        supHareket = byEvrak;
                }
            }

            if (islem.YonlendirilenCariId.HasValue && islem.YonlendirilenCariId.Value > 0 && islem.Tutar > 0)
            {
                if (supHareket != null)
                {
                    if (supHareket.CariId != islem.YonlendirilenCariId.Value)
                    {
                        supHareket.CariId = islem.YonlendirilenCariId.Value;
                        supHareket.CariUuid = null;
                    }
                    supHareket.CariUnvan = islem.YonlendirilenCariUnvan ?? "";
                    if (string.IsNullOrWhiteSpace(supHareket.RefId))
                        supHareket.RefId = supRef;
                    if (string.IsNullOrWhiteSpace(supHareket.EvrakNo))
                        supHareket.EvrakNo = "EFT-" + islem.Tarih.ToString("yyMMddHHmmss") + "-SUP";
                    supHareket.Tarih = islem.YonlendirmeTarihi ?? islem.Tarih;
                    supHareket.OdemeSekli = "Havale/EFT";
                    supHareket.Aciklama = $"[Ciro] {islem.MusteriUnvan} üzerinden ciro edilen EFT/Havale tahsilatı.";
                    supHareket.Borc = islem.Tutar;
                    supHareket.Alacak = 0;
                    supHareket.YonlendirilenCariId = islem.MusteriId;
                    supHareket.YonlendirilenCariUnvan = islem.MusteriUnvan;
                    await _uow.Cariler.SaveHareketAsync(supHareket);
                }
                else
                {
                    supHareket = new CariHareket
                    {
                        TenantId = islem.TenantId,
                        Uuid = Guid.NewGuid().ToString("D"),
                        UpdatedAt = DateTime.UtcNow,
                        Version = 1,
                        CariId = islem.YonlendirilenCariId.Value,
                        CariUnvan = islem.YonlendirilenCariUnvan ?? "",
                        Tarih = islem.YonlendirmeTarihi ?? islem.Tarih,
                        EvrakNo = "EFT-" + islem.Tarih.ToString("yyMMddHHmmss") + "-SUP",
                        RefId = supRef,
                        IslemTuru = "Ödeme (EFT Ciro)",
                        OdemeSekli = "Havale/EFT",
                        Aciklama = $"[Ciro] {islem.MusteriUnvan} üzerinden ciro edilen EFT/Havale tahsilatı.",
                        Borc = islem.Tutar,
                        Alacak = 0,
                        YonlendirilenCariId = islem.MusteriId,
                        YonlendirilenCariUnvan = islem.MusteriUnvan
                    };
                    await _uow.Cariler.SaveHareketAsync(supHareket);
                }
            }
            else
            {
                var toRemove = existingSupHareketler.Count > 0
                    ? existingSupHareketler
                    : (supHareket != null ? new List<CariHareket> { supHareket } : new List<CariHareket>());
                foreach (var sh in toRemove)
                {
                    await _uow.Cariler.DeleteHareketAsync(sh);
                }
            }

            await _uow.EftIslemleri.SaveAsync(islem);

            if (oldMusteriId > 0 && oldMusteriId != islem.MusteriId)
            {
                await _uow.Cariler.RecalculateBalanceAsync(oldMusteriId);
            }
            await _uow.Cariler.RecalculateBalanceAsync(islem.MusteriId);
            if (islem.YonlendirilenCariId.HasValue)
            {
                await _uow.Cariler.RecalculateBalanceAsync(islem.YonlendirilenCariId.Value);
            }
            if (oldSupplierId.HasValue && oldSupplierId.Value != islem.YonlendirilenCariId)
            {
                await _uow.Cariler.RecalculateBalanceAsync(oldSupplierId.Value);
            }

            IsEditDialogVisible = false;
            await LoadIslemlerAsync();
            NotifyFinancialDataChanged();
        }
        finally
        {
            IsSaving = false;
        }
    }

    protected abstract void NotifyFinancialDataChanged();

    [RelayCommand]
    public void CloseDialog() => IsEditDialogVisible = false;

    [RelayCommand]
    public void CloseCariSecim() => IsCariSecimVisible = false;

    [RelayCommand]
    public void DeleteIslemConfirm(EftIslem islem)
    {
        if (islem == null) return;
        ShowConfirm("İşlemi Sil", "Seçili Havale/EFT işlemini silmek istediğinize emin misiniz?", () => DeleteIslemAsync(islem));
    }

    public async Task DeleteIslemAsync(EftIslem islem)
    {
        if (islem == null) return;

        int? oldSupplierId = islem.YonlendirilenCariId;
        
        // Sync with Cari (müşteri + -SUP tedarikçi hareketleri ve RefId/EvrakNo eşleşmeleri)
        var rawKeys = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (!string.IsNullOrWhiteSpace(islem.Uuid))
        {
            rawKeys.Add($"FIN-{islem.Uuid.Trim()}");
            rawKeys.Add($"FIN-{islem.Uuid.Trim()}-SUP");
        }
        if (!string.IsNullOrWhiteSpace(islem.DekontNo))
        {
            string b = islem.DekontNo.Trim().EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && islem.DekontNo.Trim().Length > 4
                ? islem.DekontNo.Trim()[..^4] : islem.DekontNo.Trim();
            rawKeys.Add(b);
            rawKeys.Add(b + "-SUP");
        }
        if (!string.IsNullOrWhiteSpace(islem.EvrakNo))
        {
            string b = islem.EvrakNo.Trim().EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && islem.EvrakNo.Trim().Length > 4
                ? islem.EvrakNo.Trim()[..^4] : islem.EvrakNo.Trim();
            rawKeys.Add(b);
            rawKeys.Add(b + "-SUP");
        }

        if (rawKeys.Count > 0)
        {
            var candidateMoves = new List<CariHareket>();
            if (islem.MusteriId > 0)
                candidateMoves.AddRange(await _uow.Cariler.GetHareketlerAsync(islem.MusteriId));
            if (oldSupplierId.HasValue && oldSupplierId.Value > 0)
                candidateMoves.AddRange(await _uow.Cariler.GetHareketlerAsync(oldSupplierId.Value));
            if (candidateMoves.Count == 0)
                candidateMoves.AddRange(await _uow.Cariler.GetAllHareketlerAsync());

            var matched = candidateMoves.Where(h => !h.IsDeleted &&
                ((!string.IsNullOrWhiteSpace(h.RefId) && rawKeys.Contains(h.RefId)) ||
                 (!string.IsNullOrWhiteSpace(h.EvrakNo) && rawKeys.Contains(h.EvrakNo))))
                .GroupBy(h => h.Id).Select(g => g.First()).ToList();

            foreach (var m in matched)
            {
                if (!string.IsNullOrWhiteSpace(m.RefId)) rawKeys.Add(m.RefId);
            }

            foreach (var h in candidateMoves.Where(h => !h.IsDeleted &&
                ((!string.IsNullOrWhiteSpace(h.RefId) && rawKeys.Contains(h.RefId)) ||
                 (!string.IsNullOrWhiteSpace(h.EvrakNo) && rawKeys.Contains(h.EvrakNo))))
                .GroupBy(h => h.Id).Select(g => g.First()))
            {
                await _uow.Cariler.DeleteHareketAsync(h);
            }

            foreach (var k in rawKeys)
                await _uow.Cariler.DeleteHareketByEvrakNoAsync(k);
        }

        await _uow.EftIslemleri.DeleteAsync(islem.Id);

        await _uow.Cariler.RecalculateBalanceAsync(islem.MusteriId);
        if (oldSupplierId.HasValue)
        {
            await _uow.Cariler.RecalculateBalanceAsync(oldSupplierId.Value);
        }

        NotifyFinancialDataChanged();
        await LoadIslemlerAsync();
    }

    [RelayCommand]
    public async Task ViewIslemPdfAsync(EftIslem? islem)
    {
        if (islem == null) return;
        try 
        {
            var pdfBytes = await _pdfService.GenerateEftSlipPdfBytesAsync(islem);
            await HandleFileOpenAsync(pdfBytes, $"EftSlip_{islem.Id}.pdf");
        }
        catch { }
    }

    [RelayCommand]
    public async Task ViewIslemAsync(EftIslem? islem) => await ViewIslemPdfAsync(islem);

    [RelayCommand]
    public async Task GenerateFilteredReportAsync()
    {
        try 
        {
             var bytes = await _pdfService.GenerateEftListPdfBytesAsync(Islemler.ToList());
             await HandleFileOpenAsync(bytes, $"EftListesi_{DateTime.Now:ddMM}.pdf");
        }
        catch (Exception ex) { ErrorMessage = ex.Message; }
    }

    protected abstract Task HandleFileOpenAsync(byte[] content, string fileName);

    [RelayCommand]
    public void ViewIslemDetail(EftIslem? islem)
    {
        if (islem == null) return;
        OpenEditIslemDialog(islem);
        DialogTitle = "İşlem Detayı";
    }

    [RelayCommand]
    public void OpenMusteriSecim()
    {
        SelectingForSupplier = false;
        IsCariSecimVisible = true;
        _ = SearchCariAsync();
    }

    [RelayCommand]
    public void OpenTedarikciSecim()
    {
        SelectingForSupplier = true;
        IsCariSecimVisible = true;
        _ = SearchCariAsync();
    }

    [RelayCommand]
    public async Task SearchCariAsync()
    {
        var all = await _uow.Cariler.GetAllAsync();
        var list = all.Where(x => !x.IsDeleted).ToList();
        if (SelectingForSupplier)
        {
            var suppliers = list.Where(x => 
                (x.Grup?.IndexOf("tedar", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (x.Grup?.IndexOf("sat", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (x.Tur?.IndexOf("tedar", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (x.Tur?.IndexOf("sat", StringComparison.OrdinalIgnoreCase) >= 0)
            ).ToList();
            if (suppliers.Any()) list = suppliers;
        }
        else
        {
            var customers = list.Where(x => 
                (x.Grup?.IndexOf("müş", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (x.Grup?.IndexOf("mus", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (x.Grup?.IndexOf("al", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (x.Tur?.IndexOf("müş", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (x.Tur?.IndexOf("mus", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (x.Tur?.IndexOf("al", StringComparison.OrdinalIgnoreCase) >= 0)
            ).ToList();
            if (customers.Any()) list = customers;
        }

        if (!string.IsNullOrWhiteSpace(CariSearchText))
            list = list.Where(x => TurkishSearchHelper.MatchSearch(x.Unvan, CariSearchText) || TurkishSearchHelper.MatchSearch(x.CariKod, CariSearchText)).ToList();
        
        CariListesi = new ObservableCollection<CariKart>(list);
    }

    [RelayCommand]
    public void SelectCari(CariKart? cari)
    {
        if (cari == null) return;
        if (SelectingForSupplier)
        {
            EditYonlendirilenCariId = cari.Id;
            EditYonlendirilenCariUnvan = cari.Unvan ?? "";
            EditDurum = "Tedarikçiye Yönlendirildi";
        }
        else
        {
            EditMusteriId = cari.Id;
            EditMusteriUnvan = cari.Unvan ?? "";
        }
        IsCariSecimVisible = false;
    }

    private DateTime GetParsedDate()
    {
        if (DateTime.TryParseExact(EditTarihStr, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
            return dt;
        return AlignDateToActiveYear(DateTime.Now);
    }

    protected override Task InvokeOnUIThreadAsync(Action action)
    {
        action();
        return Task.CompletedTask;
    }
}
