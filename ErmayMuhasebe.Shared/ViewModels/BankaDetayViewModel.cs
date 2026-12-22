using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories;
using ErmayMuhasebe.Services;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using System;
using ErmayMuhasebe.Helpers;

namespace ErmayMuhasebe.Shared.ViewModels;

public abstract partial class BankaDetayViewModel : ViewModelBase
{
    protected readonly IUnitOfWork _uow;
    protected readonly IPdfService _pdfService;
    protected readonly IYearContext? _yearContext;
    protected BankaKart? _banka;

    protected int ActiveYear => (_yearContext?.CurrentYear is >= 2000 and <= 2100) ? _yearContext.CurrentYear : DateTime.Now.Year;

    protected DateTime AlignDateToActiveYear(DateTime source)
    {
        int targetYear = ActiveYear;
        if (source.Year == targetYear) return source;
        int day = Math.Min(source.Day, DateTime.DaysInMonth(targetYear, source.Month));
        return new DateTime(targetYear, source.Month, day, source.Hour, source.Minute, source.Second, source.Millisecond, source.Kind);
    }

    [ObservableProperty] private string _bankaAdi = "İsimsiz Banka";
    [ObservableProperty] private decimal _guncelBakiye;
    [ObservableProperty] private string _dovizTuru = "TL";
    [ObservableProperty] private ObservableCollection<BankaHareket> _hareketler = new();
    [ObservableProperty] private BankaHareket? _selectedHareket;
    [ObservableProperty] private ObservableCollection<CariKart> _cariler = new(); // For ComboBox selection

    // Transaction Edit Dialog Properties
    [ObservableProperty] private bool _isTransactionDialogVisible;
    [ObservableProperty] private BankaHareket? _editingHareket;
    [ObservableProperty] private string _transactionTitle = "İşlem Düzenle";
    [ObservableProperty] private decimal _transactionAmount;
    [ObservableProperty] private DateTime _transactionDate = DateTime.Now;
    [ObservableProperty] private string _transactionDateStr = DateTime.Now.ToString("dd.MM.yyyy");
    [ObservableProperty] private string _transactionDescription = "";
    [ObservableProperty] private string _transactionType = "";
    [ObservableProperty] private bool _isReadOnly;
    [ObservableProperty] private bool _isEditMode;
    [ObservableProperty] private bool _isDetailMode;

    public BankaDetayViewModel(IUnitOfWork uow, IPdfService pdfService, IYearContext? yearContext = null)
    {
        _uow = uow;
        _pdfService = pdfService;
        _yearContext = yearContext ?? (uow as ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider)?.YearContext;
        var alignedNow = AlignDateToActiveYear(DateTime.Now);
        _transactionDate = alignedNow;
        _transactionDateStr = alignedNow.ToString("dd.MM.yyyy");
    }

    public async Task InitializeAsync(int bankaId)
    {
        var banka = await _uow.Bankalar.GetByIdAsync(bankaId);
        if (banka == null) return;
        await InitializeAsync(banka);
    }

    public async Task InitializeAsync(BankaKart banka)
    {
        _banka = banka;
        BankaAdi = banka.BankaAdi ?? "İsimsiz Banka";
        GuncelBakiye = banka.AcilisBakiyesi;
        DovizTuru = GetCleanDoviz(banka.DovizTuru);
        
        if (_uow != null)
        {
             var caris = await _uow.Cariler.GetAllAsync();
             Cariler = new ObservableCollection<CariKart>(caris.OrderBy(c => c.Unvan));
        }

        await LoadHareketlerAsync();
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
    public virtual async Task LoadHareketlerAsync()
    {
        if (_banka == null) return;
        try 
        {
            IsLoading = true;
            var list = await _uow.Bankalar.GetHareketlerAsync(_banka.Id);
            
            await InvokeOnUIThreadAsync(() => 
            {
                var ordered = list.OrderByDescending(h => h.Tarih).ToList();
                var selectedId = SelectedHareket?.Id;

                Hareketler.SyncWith(ordered, h => h.Id, (target, src) =>
                {
                    if (target.Tarih != src.Tarih) target.Tarih = src.Tarih;
                    if (target.IslemTuru != src.IslemTuru) target.IslemTuru = src.IslemTuru;
                    if (target.EvrakNo != src.EvrakNo) target.EvrakNo = src.EvrakNo;
                    if (target.Aciklama != src.Aciklama) target.Aciklama = src.Aciklama;
                    if (target.Giren != src.Giren) target.Giren = src.Giren;
                    if (target.Cikan != src.Cikan) target.Cikan = src.Cikan;
                    if (target.Tutar != src.Tutar) target.Tutar = src.Tutar;
                    if (target.CariId != src.CariId) target.CariId = src.CariId;
                });

                if (selectedId.HasValue)
                {
                    var reselected = Hareketler.FirstOrDefault(h => h.Id == selectedId.Value);
                    if (reselected != null && SelectedHareket != reselected)
                    {
                        SelectedHareket = reselected;
                    }
                }
                
                decimal bakiye = _banka.AcilisBakiyesi;
                foreach (var h in list)
                {
                    bakiye += (h.Giren - h.Cikan);
                }
                GuncelBakiye = bakiye;
            });
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Hareket yükleme hatası: {ex.Message}";
        }
        finally
        {
            IsLoading = false;
        }
    }

    [RelayCommand]
    public async Task DeleteHareketAsync(BankaHareket? hareket)
    {
        try 
        {
            BankaHareket? target = hareket ?? SelectedHareket;
            if (target == null || target.Id == 0) return;

            string evrak = target.EvrakNo ?? "";
            string baseEvrak = evrak.EndsWith("-SUP") ? evrak.Substring(0, evrak.Length - 4) : evrak;
            string supEvrak = !string.IsNullOrEmpty(baseEvrak) ? baseEvrak + "-SUP" : "";
            string refId = target.RefId ?? "";
            string baseRef = refId.EndsWith("-SUP") ? refId.Substring(0, refId.Length - 4) : refId;
            string supRef = !string.IsNullOrEmpty(baseRef) ? baseRef + "-SUP" : "";

            int deletedCari = 0;
            if (!string.IsNullOrEmpty(baseEvrak))
            {
                deletedCari += await _uow.Cariler.DeleteHareketByEvrakNoAsync(baseEvrak);
                if (!string.IsNullOrEmpty(supEvrak))
                    deletedCari += await _uow.Cariler.DeleteHareketByEvrakNoAsync(supEvrak);
            }

            var affectedCariIds = new System.Collections.Generic.HashSet<int>();
            if (target.YonlendirilenCariId.HasValue && target.YonlendirilenCariId.Value > 0)
                affectedCariIds.Add(target.YonlendirilenCariId.Value);

            var allCariHareketler = await _uow.Cariler.GetAllHareketlerAsync();
            var matchingCariMoves = allCariHareketler.Where(c => !c.IsDeleted && (
                (!string.IsNullOrEmpty(baseEvrak) && (string.Equals(c.EvrakNo, baseEvrak, StringComparison.OrdinalIgnoreCase) || string.Equals(c.EvrakNo, supEvrak, StringComparison.OrdinalIgnoreCase))) ||
                (!string.IsNullOrEmpty(baseRef) && (string.Equals(c.RefId, baseRef, StringComparison.OrdinalIgnoreCase) || string.Equals(c.RefId, supRef, StringComparison.OrdinalIgnoreCase)))
            )).ToList();

            foreach (var cm in matchingCariMoves)
            {
                if (cm.CariId > 0) affectedCariIds.Add(cm.CariId);
                deletedCari += await _uow.Cariler.DeleteHareketAsync(cm);
            }

            // İkiz ciro banka hareketini de bul ve sil
            var allBankalar = await _uow.Bankalar.GetAllHareketlerAsync();
            var siblings = allBankalar.Where(b => b.Id != target.Id && (
                (!string.IsNullOrEmpty(baseEvrak) && (b.EvrakNo == baseEvrak || b.EvrakNo == supEvrak)) ||
                (!string.IsNullOrEmpty(baseRef) && (b.RefId == baseRef || b.RefId == supRef))
            )).ToList();

            foreach (var s in siblings)
            {
                if (s.YonlendirilenCariId.HasValue && s.YonlendirilenCariId.Value > 0)
                    affectedCariIds.Add(s.YonlendirilenCariId.Value);
                await _uow.Bankalar.DeleteHareketAsync(s);
            }

            int deletedRows = await _uow.Bankalar.DeleteHareketAsync(target);

            foreach (var cid in affectedCariIds)
            {
                await _uow.Cariler.RecalculateBalanceAsync(cid);
            }
            
            if (deletedRows > 0 || deletedCari > 0 || target != null)
            {
                if (SelectedHareket == target) SelectedHareket = null;
                await LoadHareketlerAsync();
                NotifyFinancialDataChanged();
                SuccessMessage = "İşlem silindi.";
            }
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Silme hatası: {ex.Message}";
        }
    }

    protected abstract void NotifyFinancialDataChanged();

    [RelayCommand]
    public void OpenEditTransactionDialog(BankaHareket? hareket)
    {
        if (hareket == null) hareket = SelectedHareket;
        if (hareket == null) return;

        IsReadOnly = false;
        IsEditMode = true;
        IsDetailMode = false;
        SetupTransactionDialog(hareket, "İŞLEMİ DÜZENLE");
    }

    [RelayCommand]
    public void ViewTransactionDetail(BankaHareket? hareket)
    {
        if (hareket == null) hareket = SelectedHareket;
        if (hareket == null) return;

        IsReadOnly = true;
        IsEditMode = false;
        IsDetailMode = true;
        SetupTransactionDialog(hareket, "İŞLEM DETAYLARI");
    }

    [ObservableProperty] private string _transactionCariUnvan = "";
    [ObservableProperty] private int? _transactionCariId;
    [ObservableProperty] private string _transactionDekontPath = "";
    
    public bool IsTransferPossible => SelectedHareket != null && 
                                      SelectedHareket.Giren > 0 && 
                                      SelectedHareket.YonlendirilenCariId == null;

    [RelayCommand]
    public abstract Task SelectCariForTransactionAsync();

    [RelayCommand]
    public abstract Task UploadDekontForTransactionAsync();

    [RelayCommand]
    public abstract Task TransferTransactionAsync();

    protected void SetupTransactionDialog(BankaHareket hareket, string title)
    {
        EditingHareket = hareket;
        TransactionAmount = hareket.Giren > 0 ? hareket.Giren : hareket.Cikan;
        TransactionDate = hareket.Tarih;
        TransactionDateStr = hareket.Tarih.ToString("dd.MM.yyyy");
        TransactionDescription = hareket.Aciklama ?? "";
        TransactionType = hareket.IslemTuru ?? "";
        TransactionCariUnvan = hareket.CariUnvan ?? "";
        TransactionCariId = null; // Can't easily recover ID from Unvan unless we store it. Hareket doesn't have CariId for direct transaction yet? Wait, BankaHareket HAS NO CariId field in original model, I added CariUnvan. I should rely on CariUnvan.
        // Actually I should verify logic. In `BankaIslemDialog` (Blazor) I return CariId.
        // BankaHareket model (updated in Step 53) DOES NOT have CariId. It has YonlendirilenCariId.
        // It has `CariUnvan`. 
        // Ideally I should add `CariId` to BankaHareket if I want strong link.
        // But for now Unvan is used.
        TransactionDekontPath = hareket.DekontPath ?? "";
        
        TransactionTitle = $"{title}: {hareket.EvrakNo}";
        IsTransactionDialogVisible = true;
        OnPropertyChanged(nameof(IsTransferPossible));
    }

    [RelayCommand]
    public void OpenAddTransactionDialog(string tur)
    {
        if (_banka == null) return;
        
        IsReadOnly = false;
        IsEditMode = true;
        IsDetailMode = false;
        
        var yeniHareket = new BankaHareket
        {
            BankaId = _banka.Id,
            Tarih = AlignDateToActiveYear(DateTime.Now),
            IslemTuru = tur.ToUpper() == "TAHSİLAT" ? "GİRİŞ" : "ÇIKIŞ",
            EvrakNo = $"BNK-{DateTime.Now:yyyyMMddHHmmssfff}",
            Aciklama = ""
        };
        
        SetupTransactionDialog(yeniHareket, tur.ToUpper() + " EKLE");
    }

    [RelayCommand]
    public async Task SaveTransactionAsync()
    {
        if (EditingHareket == null) return;

        DateTime parsedDate = GetParsedTransactionDate();
        EditingHareket.Tarih = parsedDate;
        EditingHareket.Aciklama = TransactionDescription;
        
        // Islem türüne göre Giren/Cikan ayarla (GİRİŞ / Tahsilat / Yatan / Giriş)
        var turNorm = (EditingHareket.IslemTuru ?? string.Empty).Trim();
        bool isIncoming = turNorm.Equals("GİRİŞ", StringComparison.OrdinalIgnoreCase) ||
                          turNorm.Equals("Giriş", StringComparison.OrdinalIgnoreCase) ||
                          turNorm.Contains("Tahsilat", StringComparison.OrdinalIgnoreCase) ||
                          turNorm.Contains("Yatan", StringComparison.OrdinalIgnoreCase) ||
                          turNorm.Contains("Gelen", StringComparison.OrdinalIgnoreCase);
        if (isIncoming)
        {
            EditingHareket.Giren = TransactionAmount;
            EditingHareket.Cikan = 0;
        }
        else
        {
            EditingHareket.Cikan = TransactionAmount;
            EditingHareket.Giren = 0;
        }
        
        EditingHareket.Tutar = TransactionAmount;
        EditingHareket.CariUnvan = TransactionCariUnvan;
        EditingHareket.DekontPath = TransactionDekontPath;

        await _uow.Bankalar.SaveHareketAsync(EditingHareket);

        string evrak = (EditingHareket.EvrakNo ?? "").Trim();
        string baseEvrak = evrak.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && evrak.Length > 4 ? evrak[..^4] : evrak;
        string supEvrak = !string.IsNullOrEmpty(baseEvrak) ? baseEvrak + "-SUP" : "";
        string refId = (EditingHareket.RefId ?? "").Trim();
        string baseRef = refId.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && refId.Length > 4 ? refId[..^4] : refId;
        string supRef = !string.IsNullOrEmpty(baseRef) ? baseRef + "-SUP" : "";

        var allBankaMoves = await _uow.Bankalar.GetAllHareketlerAsync();
        var siblingBankas = allBankaMoves.Where(b => !b.IsDeleted && b.Id != EditingHareket.Id && (
            (!string.IsNullOrEmpty(baseRef) && (string.Equals(b.RefId, baseRef, StringComparison.OrdinalIgnoreCase) || string.Equals(b.RefId, supRef, StringComparison.OrdinalIgnoreCase))) ||
            (!string.IsNullOrEmpty(baseEvrak) && (string.Equals(b.EvrakNo, baseEvrak, StringComparison.OrdinalIgnoreCase) || string.Equals(b.EvrakNo, supEvrak, StringComparison.OrdinalIgnoreCase))))).ToList();

        foreach (var sb in siblingBankas)
        {
            sb.Tarih = EditingHareket.Tarih;
            if (sb.Giren > 0) sb.Giren = TransactionAmount;
            else sb.Cikan = TransactionAmount;
            sb.Tutar = TransactionAmount;
            await _uow.Bankalar.SaveHareketAsync(sb);
        }

        // Bağlı tüm Cari hareketlerini (RefId veya EvrakNo ile) güncelle
        var affectedCariIds = new System.Collections.Generic.HashSet<int>();
        var allCariMoves = await _uow.Cariler.GetAllHareketlerAsync();
        var matchingCariMoves = allCariMoves.Where(c => !c.IsDeleted && (
            (!string.IsNullOrEmpty(baseRef) && (string.Equals(c.RefId, baseRef, StringComparison.OrdinalIgnoreCase) || string.Equals(c.RefId, supRef, StringComparison.OrdinalIgnoreCase))) ||
            (!string.IsNullOrEmpty(baseEvrak) && (string.Equals(c.EvrakNo, baseEvrak, StringComparison.OrdinalIgnoreCase) || string.Equals(c.EvrakNo, supEvrak, StringComparison.OrdinalIgnoreCase))))).ToList();

        foreach (var cm in matchingCariMoves)
        {
            cm.Tarih = EditingHareket.Tarih;
            if (siblingBankas.Count == 0 && !string.Equals(cm.IslemTuru, "Tahsilat (Yönlendirme)", StringComparison.OrdinalIgnoreCase) && !string.Equals(cm.IslemTuru, "Ödeme (Yönlendirme)", StringComparison.OrdinalIgnoreCase))
            {
                cm.Aciklama = EditingHareket.Aciklama;
            }
            if (cm.Alacak > 0) cm.Alacak = TransactionAmount;
            else cm.Borc = TransactionAmount;
            cm.KalanBakiye = TransactionAmount;

            await _uow.Cariler.SaveHareketAsync(cm);
            if (cm.CariId > 0) affectedCariIds.Add(cm.CariId);
        }

        foreach (var cid in affectedCariIds)
        {
            await _uow.Cariler.RecalculateBalanceAsync(cid);
        }

        IsTransactionDialogVisible = false;
        await LoadHareketlerAsync();
        NotifyFinancialDataChanged();
        SuccessMessage = EditingHareket.Id == 0 ? "Yeni işlem eklendi." : "İşlem güncellendi.";
    }

    [RelayCommand]
    public void CloseTransactionDialog()
    {
        IsTransactionDialogVisible = false;
        EditingHareket = null;
    }

    [RelayCommand]
    public async Task ViewMakbuzAsync(BankaHareket? hareket)
    {
        if (hareket == null) hareket = EditingHareket ?? SelectedHareket;
        if (hareket == null) return;

        try
        {
            var pdfBytes = await _pdfService.GenerateMakbuzFromKasaPdfBytesAsync(new KasaHareket { 
                Id = hareket.Id, 
                EvrakNo = hareket.EvrakNo, 
                Aciklama = hareket.Aciklama, 
                Tarih = hareket.Tarih, 
                IslemTuru = hareket.IslemTuru, 
                Giren = hareket.Giren, 
                Cikan = hareket.Cikan 
            });
            await HandleFileOpenAsync(pdfBytes, $"BankaMakbuz_{hareket.Id}.pdf");
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Makbuz hatası: {ex.Message}";
        }
    }

    [RelayCommand]
    public async Task PrintMakbuzAsync(BankaHareket? hareket)
    {
        await ViewMakbuzAsync(hareket);
    }

    protected abstract Task HandleFileOpenAsync(byte[] content, string fileName);

    [RelayCommand]
    public virtual void GoBack() { }

    protected DateTime GetParsedTransactionDate()
    {
        if (DateTime.TryParseExact(TransactionDateStr, "dd.MM.yyyy", null, System.Globalization.DateTimeStyles.None, out var dt))
            return dt;
        return AlignDateToActiveYear(DateTime.Now);
    }

}
