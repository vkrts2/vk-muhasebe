using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using System.Collections.Generic;
using System;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Helpers;
using ErmayMuhasebe.Shared.Helpers;

namespace ErmayMuhasebe.Shared.ViewModels;

public abstract partial class CekSenetListViewModel : ViewModelBase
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

    [ObservableProperty]
    private ObservableCollection<Cek> _cekler = new();

    [ObservableProperty]
    private Cek? _selectedCek;

    // --- Edit Form Properties ---
    [ObservableProperty] private bool _isEditFormVisible;
    [ObservableProperty] private string _editTitle = "Yeni Çek Kaydı";
    [ObservableProperty] private int? _editingCekId;
    [ObservableProperty] private string? _editPortfoyNo;
    [ObservableProperty] private string? _editAsilBorclu;
    [ObservableProperty] private DateTime _editVadeTarihi = DateTime.Now;
    [ObservableProperty] private string _editVadeTarihiStr = DateTime.Now.ToString("dd.MM.yyyy");
    [ObservableProperty] private DateTime _editIslemTarihi = DateTime.Now;
    [ObservableProperty] private string _editIslemTarihiStr = DateTime.Now.ToString("dd.MM.yyyy");
    [ObservableProperty] private decimal? _editTutar;
    [ObservableProperty] private string? _editBanka;
    [ObservableProperty] private string? _editSube;
    [ObservableProperty] private string? _editCekTuru = "Alınan"; // Alınan / Verilen
    [ObservableProperty] private string? _editSeriNo;
    [ObservableProperty] private string? _editAciklama;
    [ObservableProperty] private int? _editCariId;
    [ObservableProperty] private string? _editCariUnvan;
    [ObservableProperty] private string? _editGorselYoluOn;
    [ObservableProperty] private string? _editGorselYoluArka;
    [ObservableProperty] private string? _editIslemTuru = "Tahsilat";
    [ObservableProperty] private string? _editTransactionMethod = "Çek";
    [ObservableProperty] private decimal _totalCekTutari;
    
    // Filtering
    [ObservableProperty] private DateTime _filterBaslangicTarihi = DateTime.Now.AddMonths(-3);
    [ObservableProperty] private DateTime _filterBitisTarihi = DateTime.Now.AddMonths(3);
    [ObservableProperty] private string _filterText = "";
    [ObservableProperty] private string _filterDurum = "Hepsi";

    private bool _isSyncingDates;

    partial void OnFilterBaslangicTarihiChanged(DateTime value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _ = LoadDataAsync();
    }

    partial void OnFilterBitisTarihiChanged(DateTime value)
    {
        if (_isSyncingDates) return;
        _hasUserModifiedDateFilter = true;
        _ = LoadDataAsync();
    }

    partial void OnFilterTextChanged(string value) => _ = LoadDataAsync();
    partial void OnFilterDurumChanged(string value) => _ = LoadDataAsync();

    partial void OnEditCekTuruChanged(string? value)
    {
        if (string.Equals(value, "Verilen", StringComparison.OrdinalIgnoreCase))
        {
            EditIslemTuru = "Ödeme";
        }
        else
        {
            EditIslemTuru = "Tahsilat";
        }
    }

    // --- Yönlendirilen Tedarikçi ---
    [ObservableProperty] private int? _editYonlendirilenCariId;
    [ObservableProperty] private string? _editYonlendirilenCariUnvan;
    [ObservableProperty] private bool _selectingForSupplier;
    [ObservableProperty] private string? _selectedCariGrup; // Müşteri veya Tedarikçi ayrımı için

    // --- Cari Selection ---
    [ObservableProperty] private bool _isCariSecimVisible;
    [ObservableProperty] private string _cariSearchText = "";
    [ObservableProperty] private ObservableCollection<CariKart> _cariListesi = new();
    [ObservableProperty] private CariKart? _selectedCariForAdd;

    public CekSenetListViewModel(IUnitOfWork uow, IPdfService pdfService, IYearContext? yearContext = null)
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
                    _ = LoadDataAsync();
                }
            };
        }

        _ = LoadDataAsync();
    }

    private void ApplyDefaultDateRangeForActiveYear()
    {
        int activeYear = ActiveYear;
        int nowYear = DateTime.Now.Year;
        _lastAppliedYear = activeYear;
        _isSyncingDates = true;
        if (activeYear != nowYear)
        {
            FilterBaslangicTarihi = new DateTime(Math.Min(nowYear, activeYear), 1, 1);
            FilterBitisTarihi = new DateTime(Math.Max(nowYear, activeYear), 12, 31);
        }
        else
        {
            FilterBaslangicTarihi = DateTime.Now.AddMonths(-3);
            FilterBitisTarihi = DateTime.Now.AddMonths(3);
        }
        _isSyncingDates = false;
    }

    public override void OnNavigatedTo()
    {
        _ = LoadDataAsync();
    }

    [RelayCommand]
    public async Task LoadDataAsync()
    {
        if (!_hasUserModifiedDateFilter && _lastAppliedYear != ActiveYear)
        {
            ApplyDefaultDateRangeForActiveYear();
        }

        var cekList = await _uow.Cekler.GetAllAsync();
        
        await InvokeOnUIThreadAsync(() => 
        {
            var filtered = cekList.Where(x => x.VadeTarihi.Date >= FilterBaslangicTarihi.Date && x.VadeTarihi.Date <= FilterBitisTarihi.Date);
            
            if (FilterDurum != "Hepsi")
            {
                filtered = filtered.Where(x => x.Durum == FilterDurum);
            }

            if (!string.IsNullOrWhiteSpace(FilterText))
            {
                filtered = filtered.Where(x => (x.AsilBorclu ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                             (x.PortfoyNo ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                             (x.SeriNo ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                             (x.YonlendirilenCariUnvan ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase) ||
                                             (x.Banka ?? "").Contains(FilterText, StringComparison.OrdinalIgnoreCase));
            }

            var orderedList = filtered.OrderByDescending(x => x.VadeTarihi).ToList();
            var selectedId = SelectedCek?.Id;

            Cekler.SyncWith(orderedList, c => c.Id, (target, src) =>
            {
                if (target.PortfoyNo != src.PortfoyNo) target.PortfoyNo = src.PortfoyNo;
                if (target.AsilBorclu != src.AsilBorclu) target.AsilBorclu = src.AsilBorclu;
                if (target.VadeTarihi != src.VadeTarihi) target.VadeTarihi = src.VadeTarihi;
                if (target.IslemTarihi != src.IslemTarihi) target.IslemTarihi = src.IslemTarihi;
                if (target.Tutar != src.Tutar) target.Tutar = src.Tutar;
                if (target.Banka != src.Banka) target.Banka = src.Banka;
                if (target.Sube != src.Sube) target.Sube = src.Sube;
                if (target.CekTuru != src.CekTuru) target.CekTuru = src.CekTuru;
                if (target.Durum != src.Durum) target.Durum = src.Durum;
                if (target.SeriNo != src.SeriNo) target.SeriNo = src.SeriNo;
                if (target.Aciklama != src.Aciklama) target.Aciklama = src.Aciklama;
                if (target.CariId != src.CariId) target.CariId = src.CariId;
                if (target.CariUnvan != src.CariUnvan) target.CariUnvan = src.CariUnvan;
                if (target.YonlendirilenCariId != src.YonlendirilenCariId) target.YonlendirilenCariId = src.YonlendirilenCariId;
                if (target.YonlendirilenCariUnvan != src.YonlendirilenCariUnvan) target.YonlendirilenCariUnvan = src.YonlendirilenCariUnvan;
            });

            if (selectedId.HasValue)
            {
                var reselected = Cekler.FirstOrDefault(c => c.Id == selectedId.Value);
                if (reselected != null && SelectedCek != reselected)
                {
                    SelectedCek = reselected;
                }
            }

            TotalCekTutari = Cekler.Sum(x => x.Tutar);
        });
    }

    [RelayCommand]
    public void OpenNewCekForm()
    {
        var alignedNow = AlignDateToActiveYear(DateTime.Now);
        ClearEditForm();
        EditingCekId = null;
        EditTitle = "Yeni Çek Kaydı";
        EditVadeTarihi = alignedNow;
        EditVadeTarihiStr = alignedNow.ToString("dd.MM.yyyy");
        EditIslemTarihi = alignedNow;
        EditIslemTarihiStr = alignedNow.ToString("dd.MM.yyyy");
        IsEditFormVisible = true;
    }

    [RelayCommand]
    public void OpenEditCekForm(Cek? cek)
    {
        if (cek == null) return;
        
        EditingCekId = cek.Id;
        EditTitle = "Çek Bilgilerini Düzenle";
        EditPortfoyNo = cek.PortfoyNo;
        EditAsilBorclu = cek.AsilBorclu;
        EditVadeTarihi = cek.VadeTarihi;
        EditVadeTarihiStr = cek.VadeTarihi.ToString("dd.MM.yyyy");
        EditIslemTarihi = cek.IslemTarihi;
        EditIslemTarihiStr = cek.IslemTarihi.ToString("dd.MM.yyyy");
        EditTutar = cek.Tutar;
        EditBanka = cek.Banka;
        EditSube = cek.Sube;
        EditCekTuru = cek.CekTuru;
        EditSeriNo = cek.SeriNo;
        EditAciklama = cek.Aciklama;
        EditCariId = cek.CariId;
        EditCariUnvan = cek.CariUnvan ?? "Cari Seçiniz...";
        EditGorselYoluOn = cek.GorselYoluOn ?? cek.GorselYolu; 
        EditGorselYoluArka = cek.GorselYoluArka;
        EditIslemTuru = cek.IslemTuru;
        EditTransactionMethod = "Çek";
        SelectedCariGrup = null;
        EditYonlendirilenCariId = cek.YonlendirilenCariId;
        EditYonlendirilenCariUnvan = cek.YonlendirilenCariUnvan;
        
        IsEditFormVisible = true;
    }

    [RelayCommand]
    public void CloseEditForm() => IsEditFormVisible = false;

    private void ClearEditForm()
    {
        var alignedNow = AlignDateToActiveYear(DateTime.Now);
        EditPortfoyNo = Guid.NewGuid().ToString().Substring(0, 8).ToUpper();
        EditAsilBorclu = "";
        EditVadeTarihi = alignedNow;
        EditIslemTarihi = alignedNow;
        EditIslemTarihiStr = alignedNow.ToString("dd.MM.yyyy");
        EditTutar = 0;
        EditBanka = "";
        EditSube = "";
        EditCekTuru = "Alınan";
        EditSeriNo = "";
        EditAciklama = "";
        EditCariId = null;
        EditCariUnvan = "Cari Seçiniz...";
        EditGorselYoluOn = null;
        EditGorselYoluArka = null;
        EditIslemTuru = "Tahsilat";
        EditTransactionMethod = "Çek";
        EditYonlendirilenCariId = null;
        EditYonlendirilenCariUnvan = null;
        SelectingForSupplier = false;
    }

    [RelayCommand]
    public async Task SaveCekAsync()
    {
        if (string.IsNullOrWhiteSpace(EditAsilBorclu) && string.IsNullOrWhiteSpace(EditCariUnvan)) return;

        var currentDurum = "Portföyde";
        int? oldSupplierId = null;
        string? existingUuid = null;
        long nextVersion = 1;
        if (EditingCekId.HasValue)
        {
            var existing = await _uow.Cekler.GetByIdAsync(EditingCekId.Value);
            if (existing != null)
            {
                currentDurum = existing.Durum;
                oldSupplierId = existing.YonlendirilenCariId;
                existingUuid = existing.Uuid;
                nextVersion = existing.Version + 1;
            }
        }

        bool hasDirectedSupplier = EditYonlendirilenCariId.HasValue && EditYonlendirilenCariId.Value > 0 && EditYonlendirilenCariId != EditCariId;
        string effectiveDurum;
        if (hasDirectedSupplier)
        {
            effectiveDurum = "Tedarikçide";
        }
        else if (string.Equals(currentDurum, "Tedarikçide", StringComparison.OrdinalIgnoreCase) ||
                 string.Equals(currentDurum, "Ciro Edildi", StringComparison.OrdinalIgnoreCase) ||
                 string.Equals(currentDurum, "Tedarikçiye Verildi", StringComparison.OrdinalIgnoreCase) ||
                 string.Equals(currentDurum, "Tedarikçiye Yönlendirildi", StringComparison.OrdinalIgnoreCase) ||
                 string.IsNullOrWhiteSpace(currentDurum))
        {
            effectiveDurum = "Portföyde";
        }
        else
        {
            effectiveDurum = currentDurum;
        }

        var cek = new Cek
        {
            Id = EditingCekId ?? 0,
            Uuid = !string.IsNullOrEmpty(existingUuid) ? existingUuid : Guid.NewGuid().ToString("D"),
            Version = nextVersion,
            UpdatedAt = DateTime.UtcNow,
            PortfoyNo = EditPortfoyNo,
            AsilBorclu = string.IsNullOrWhiteSpace(EditAsilBorclu) ? EditCariUnvan : EditAsilBorclu,
            VadeTarihi = GetParsedVadeTarihi(),
            IslemTarihi = GetParsedIslemTarihi(),
            Tutar = EditTutar ?? 0,
            Durum = effectiveDurum,
            Banka = EditBanka,
            Sube = EditSube,
            CekTuru = EditCekTuru,
            SeriNo = EditSeriNo,
            Aciklama = EditAciklama,
            CariId = EditCariId,
            CariUnvan = EditCariUnvan,
            GorselYoluOn = EditGorselYoluOn,
            GorselYoluArka = EditGorselYoluArka,
            GorselYolu = EditGorselYoluOn,
            IslemTuru = hasDirectedSupplier ? "Ciro" : EditIslemTuru,
            YonlendirilenCariId = hasDirectedSupplier ? EditYonlendirilenCariId : null,
            YonlendirilenCariUnvan = hasDirectedSupplier ? EditYonlendirilenCariUnvan : null,
            YonlendirmeTarihi = hasDirectedSupplier ? GetParsedIslemTarihi() : null
        };

        await _uow.Cekler.SaveWithTransactionAsync(cek);

        if (cek.CariId.HasValue)
        {
            await _uow.Cariler.RecalculateBalanceAsync(cek.CariId.Value);
        }
        if (cek.YonlendirilenCariId.HasValue)
        {
            await _uow.Cariler.RecalculateBalanceAsync(cek.YonlendirilenCariId.Value);
        }
        if (oldSupplierId.HasValue && oldSupplierId.Value != cek.YonlendirilenCariId)
        {
            await _uow.Cariler.RecalculateBalanceAsync(oldSupplierId.Value);
        }

        IsEditFormVisible = false;
        await LoadDataAsync();

        WeakReferenceMessenger.Default.Send(new TransactionSavedMessage(true));
        NotifyFinancialDataChanged(cek);
    }

    protected abstract void NotifyFinancialDataChanged(Cek? cek);

    [RelayCommand]
    public void DeleteCekConfirm(Cek? cek)
    {
        if (cek == null) return;
        ShowConfirm("Çek/Senet Sil", $"{cek.PortfoyNo} portföy numaralı kaydı silmek istediğinize emin misiniz?", () => DeleteCekAsync(cek));
    }

    public async Task DeleteCekAsync(Cek? cek)
    {
        if (cek == null) return;

        int? oldSupplierId = cek.YonlendirilenCariId;
        
        // Sync with Cari (CekNo / PortfoyNo / SeriNo / cek-{Uuid} ve -SUP çifti)
        var candidateNos = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        if (!string.IsNullOrWhiteSpace(cek.PortfoyNo)) candidateNos.Add(cek.PortfoyNo.Trim());
        if (!string.IsNullOrWhiteSpace(cek.CekNo)) candidateNos.Add(cek.CekNo.Trim());
        if (!string.IsNullOrWhiteSpace(cek.SeriNo)) candidateNos.Add(cek.SeriNo.Trim());

        var candidateEvraks = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
        foreach (var no in candidateNos)
        {
            string baseNo = no.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) ? no[..^4] : no;
            candidateEvraks.Add(baseNo);
            candidateEvraks.Add(baseNo + "-SUP");
            candidateEvraks.Add("Cek-SUP-" + baseNo);
        }

        string? cekRefId = !string.IsNullOrWhiteSpace(cek.Uuid) ? $"cek-{cek.Uuid}" : null;
        var candidateRefs = new HashSet<string>(candidateEvraks, StringComparer.OrdinalIgnoreCase);
        if (!string.IsNullOrEmpty(cekRefId))
        {
            candidateRefs.Add(cekRefId);
            candidateRefs.Add(cekRefId + "-SUP");
        }

        var candidateMoves = new List<CariHareket>();
        if (cek.CariId.HasValue && cek.CariId.Value > 0)
            candidateMoves.AddRange(await _uow.Cariler.GetHareketlerAsync(cek.CariId.Value));
        if (oldSupplierId.HasValue && oldSupplierId.Value > 0)
            candidateMoves.AddRange(await _uow.Cariler.GetHareketlerAsync(oldSupplierId.Value));
        if (candidateMoves.Count == 0)
            candidateMoves.AddRange(await _uow.Cariler.GetAllHareketlerAsync());

        foreach (var h in candidateMoves.Where(h => !h.IsDeleted &&
            ((!string.IsNullOrWhiteSpace(h.RefId) && candidateRefs.Contains(h.RefId)) ||
             (!string.IsNullOrWhiteSpace(h.EvrakNo) && candidateEvraks.Contains(h.EvrakNo)))).GroupBy(h => h.Id).Select(g => g.First()))
        {
            await _uow.Cariler.DeleteHareketAsync(h);
        }

        foreach (var evrak in candidateEvraks)
        {
            await _uow.Cariler.DeleteHareketByEvrakNoAsync(evrak);
        }

        await _uow.Cekler.DeleteAsync(cek.Id);

        if (cek.CariId.HasValue)
        {
            await _uow.Cariler.RecalculateBalanceAsync(cek.CariId.Value);
        }
        if (oldSupplierId.HasValue)
        {
            await _uow.Cariler.RecalculateBalanceAsync(oldSupplierId.Value);
        }

        WeakReferenceMessenger.Default.Send(new TransactionSavedMessage(true));
        NotifyFinancialDataChanged(null);
        await LoadDataAsync();
    }

    [RelayCommand]
    public async Task ViewCekPdfAsync(Cek? cek)
    {
        if (cek == null) return;
        try 
        {
            var pdfBytes = await _pdfService.GenerateCekPdfBytesAsync(cek);
            await HandleFileOpenAsync(pdfBytes, $"Cek_{cek.PortfoyNo}.pdf");
        }
        catch (Exception ex) 
        {
            System.Diagnostics.Debug.WriteLine($"PDF Error: {ex}");
            ErrorMessage = "PDF oluşturulurken hata!";
        }
    }

    [RelayCommand]
    public async Task GenerateFilteredReportAsync()
    {
        try 
        {
             // Note: Reusing StokListPdf logic if no specific CekListPdf exists, 
             // but ideally we should have a CekList report. 
             // For now assume _pdfService has a method or we export as Excel/Generic report.
             // If not, we can use a generic list report.
             var bytes = await _pdfService.GenerateCekListPdfBytesAsync(Cekler.ToList());
             await HandleFileOpenAsync(bytes, $"CekListesi_{DateTime.Now:ddMM}.pdf");
        }
        catch (Exception ex) { ErrorMessage = ex.Message; }
    }

    protected abstract Task HandleFileOpenAsync(byte[] content, string fileName);

    [RelayCommand]
    public async Task UpdateCekDurumAsync(string durum)
    {
        if (SelectedCek == null) return;
        SelectedCek.Durum = durum == "Tahsil" ? "Tahsil Edildi" : (durum == "Karsiliksiz" ? "Karşılıksız" : durum);
        await _uow.Cekler.SaveAsync(SelectedCek);
        await LoadDataAsync();
        NotifyFinancialDataChanged(SelectedCek);
    }

    // --- Cari Search Methods ---
    [RelayCommand]
    public void ClearSelectedTedarikci()
    {
        EditYonlendirilenCariId = null;
        EditYonlendirilenCariUnvan = null;
    }

    [RelayCommand]
    public void OpenCariSecim()
    {
        SelectingForSupplier = false;
        CariSearchText = "";
        SelectedCariForAdd = null;
        IsCariSecimVisible = true;
        _ = SearchCariAsync();
    }

    [RelayCommand]
    public void OpenTedarikciSecim()
    {
        SelectingForSupplier = true;
        CariSearchText = "";
        SelectedCariForAdd = null;
        IsCariSecimVisible = true;
        _ = SearchCariAsync();
    }

    [RelayCommand]
    public void CloseCariSecim() => IsCariSecimVisible = false;

    [RelayCommand]
    public async Task SearchCariAsync()
    {
        var all = await _uow.Cariler.GetAllAsync();
        var cariler = all.Where(c => !c.IsDeleted).ToList();
        
        if (SelectingForSupplier)
        {
            if (EditCariId.HasValue && EditCariId.Value > 0)
            {
                cariler = cariler.Where(c => c.Id != EditCariId.Value).ToList();
            }

            var suppliers = cariler.Where(c => 
                (c.Grup?.IndexOf("tedar", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Grup?.IndexOf("sat", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Tur?.IndexOf("tedar", StringComparison.OrdinalIgnoreCase) >= 0) ||
                (c.Tur?.IndexOf("sat", StringComparison.OrdinalIgnoreCase) >= 0)
            ).ToList();
            if (suppliers.Any()) cariler = suppliers;
        }

        if (!string.IsNullOrWhiteSpace(CariSearchText))
        {
            cariler = cariler.Where(c => 
                TurkishSearchHelper.MatchSearch(c.Unvan, CariSearchText) || 
                TurkishSearchHelper.MatchSearch(c.CariKod, CariSearchText)
            ).ToList();
        }

        await InvokeOnUIThreadAsync(() =>
        {
            CariListesi = new ObservableCollection<CariKart>(cariler);
        });
    }

    [RelayCommand]
    public void SelectCari()
    {
        if (SelectedCariForAdd != null)
        {
            if (SelectingForSupplier)
            {
                EditYonlendirilenCariId = SelectedCariForAdd.Id;
                EditYonlendirilenCariUnvan = SelectedCariForAdd.Unvan;
                // Tedarikçiye ciro edildiğini belirtmek için durumu güncelleyebiliriz:
                // EditDurum = "Ciro Edildi"; (Eğer Durum alanı formda gösteriliyorsa)
            }
            else
            {
                EditCariId = SelectedCariForAdd.Id;
                EditCariUnvan = SelectedCariForAdd.Unvan;
                if (string.IsNullOrWhiteSpace(EditAsilBorclu)) EditAsilBorclu = SelectedCariForAdd.Unvan;
            }
            IsCariSecimVisible = false;
        }
    }

    public async Task OpenCheckFromEvrakNoAsync(string? evrakNo)
    {
        if (string.IsNullOrWhiteSpace(evrakNo)) return;
        
        var allCeks = await _uow.Cekler.GetAllAsync();
        var cek = allCeks.FirstOrDefault(c => c.PortfoyNo == evrakNo || c.SeriNo == evrakNo);
        
        if (cek != null)
        {
            OpenEditCekForm(cek);
        }
    }

    protected DateTime GetParsedVadeTarihi()
    {
        if (DateTime.TryParseExact(EditVadeTarihiStr, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
            return dt;
        return AlignDateToActiveYear(DateTime.Now);
    }

    protected DateTime GetParsedIslemTarihi()
    {
        if (DateTime.TryParseExact(EditIslemTarihiStr, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
            return dt;
        return AlignDateToActiveYear(DateTime.Now);
    }

    partial void OnEditTransactionMethodChanged(string? value)
    {
        if (value != "Çek" && value != null && IsEditFormVisible)
        {
            CloseEditForm();
            // Notify parent to open the main transaction dialog with this new method
            WeakReferenceMessenger.Default.Send(new TransactionMethodChangedMessage(value));
        }
    }

    public class TransactionMethodChangedMessage : CommunityToolkit.Mvvm.Messaging.Messages.ValueChangedMessage<string>
    {
        public TransactionMethodChangedMessage(string value) : base(value) { }
    }

    public class TransactionSavedMessage : CommunityToolkit.Mvvm.Messaging.Messages.ValueChangedMessage<bool>
    {
        public TransactionSavedMessage(bool value) : base(value) { }
    }

    protected override Task InvokeOnUIThreadAsync(Action action)
    {
        action();
        return Task.CompletedTask;
    }
}
