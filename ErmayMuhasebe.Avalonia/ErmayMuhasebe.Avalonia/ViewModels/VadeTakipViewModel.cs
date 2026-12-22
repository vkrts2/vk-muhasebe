using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Avalonia.Messages;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System.Collections.ObjectModel;
using System.Linq;
using System.Threading.Tasks;
using System;
using System.Collections.Generic;
using System.IO;
using ErmayMuhasebe.Helpers;
using ErmayMuhasebe.Shared.Helpers;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class VadeTakipViewModel : ViewModelBase
{
    private readonly IUnitOfWork _uow;
    private readonly IExcelService _excelService;
    private readonly IPdfService _pdfService;
    private readonly IFileService _fileService;

    private List<VadeItem> _allVadeler = new();

    [ObservableProperty] private ObservableCollection<VadeItem> _vadeler = new();
    [ObservableProperty] private decimal _toplamAlacak;
    [ObservableProperty] private decimal _toplamBorc;
    [ObservableProperty] private int _gecikmisAdet;
    [ObservableProperty] private int _musteriSayisi;
    [ObservableProperty] private int _tedarikciSayisi;
    [ObservableProperty] private decimal _gecikenAlacak;
    [ObservableProperty] private decimal _gecikenBorc;
    [ObservableProperty] private int _maxGecikmeGunu;
    [ObservableProperty] private string _alacakOzetText = "0 borçlu müşteri";
    [ObservableProperty] private string _borcOzetText = "0 borçlu olunan tedarikçi";
    [ObservableProperty] private string _gecikmeOzetText = "Vadesi geçmiş cari yok";
    [ObservableProperty] private VadeItem? _selectedBreakdownItem;
    [ObservableProperty] private bool _isBreakdownVisible;

    [ObservableProperty] private string? _searchText;
    [ObservableProperty] private string _selectedFilter = "Tümü";
    public string[] Filters { get; } =
    {
        "Tümü",
        "Müşteriler (Alacak)",
        "Tedarikçiler (Borç)",
        "Vadesi Geçmişler",
        "Vadesi Yaklaşanlar (0-30 Gün)",
        "Avans / Ters Bakiye"
    };

    public bool DisableAutoRefresh { get; set; } = false;

    public VadeTakipViewModel(IUnitOfWork uow, IExcelService excelService, IPdfService pdfService, IFileService fileService, bool disableAutoRefresh = false)
    {
        DisableAutoRefresh = disableAutoRefresh;
        _uow = uow;
        _excelService = excelService;
        _pdfService = pdfService;
        _fileService = fileService;
        if (!DisableAutoRefresh)
            _ = LoadVadelerAsync();

        WeakReferenceMessenger.Default.Register<FinancialDataChangedMessage>(this, (r, m) =>
        {
            if (!DisableAutoRefresh)
                _ = LoadVadelerAsync(isSilent: true);
        });

        WeakReferenceMessenger.Default.Register<CekSavedMessage>(this, (r, m) =>
        {
            if (!DisableAutoRefresh)
                _ = LoadVadelerAsync(isSilent: true);
        });
    }

    partial void OnSearchTextChanged(string? value) => ApplyFilters();
    partial void OnSelectedFilterChanged(string value) => ApplyFilters();

    [RelayCommand]
    public async Task LoadVadelerAsync(bool isSilent = false)
    {
        if (!isSilent && IsLoading) return;
        try
        {
            if (!isSilent && Vadeler.Count == 0) IsLoading = true;
            ErrorMessage = null;

            var carilerTask = _uow.Cariler.GetAllAsync();
            var hareketlerTask = _uow.Cariler.GetAllHareketlerAsync();
            var faturalarTask = _uow.Faturalar.GetAllAsync();

            await Task.WhenAll(carilerTask, hareketlerTask, faturalarTask);

            var summaries = CariVadeAgingCalculator.Calculate(
                await carilerTask,
                await hareketlerTask,
                await faturalarTask);

            _allVadeler = summaries.Select(s => new VadeItem
            {
                Type = "Cari",
                SourceId = s.CariId,
                EvrakNo = !string.IsNullOrWhiteSpace(s.CariKod) ? s.CariKod : $"CARİ-{s.CariId}",
                CariId = s.CariId,
                CariKod = s.CariKod,
                Tur = s.Tur,
                BadgeKind = s.BadgeKind,
                StatusKind = s.StatusKind,
                CariAdi = s.CariAdi,
                VadeTarihi = s.EnEskiAcikVadeTarihi,
                SonOdemeTahsilatTarihi = s.SonOdemeTahsilatTarihi,
                ToplamOlusanTutar = s.ToplamOlusanTutar,
                ToplamKapananTutar = s.ToplamKapananTutar,
                Tutar = s.AcikBakiye,
                VadesiGecmisTutar = s.VadesiGecmisTutar,
                AcikKalemSayisi = s.AcikKalemSayisi,
                GecikmeGunu = s.GecikmeGunu,
                OrtalamaVadeGunu = s.OrtalamaVadeGunu,
                IsIncoming = s.IsIncoming,
                IsReverseBalance = s.IsReverseBalance,
                DurumText = s.DurumText,
                AltBilgiText = s.AltBilgiText,
                KirilimOzetText = s.KirilimOzetText,
                AcikKalemler = s.AcikKalemler
            }).ToList();

            ApplyFilters();
        }
        catch (Exception ex)
        {
            ErrorMessage = "Veriler yüklenirken hata oluştu: " + ex.Message;
        }
        finally
        {
            if (!isSilent) IsLoading = false;
        }
    }

    private void ApplyFilters()
    {
        var result = _allVadeler.AsEnumerable();

        if (!string.IsNullOrWhiteSpace(SearchText))
        {
            result = result.Where(x =>
                TurkishSearchHelper.MatchSearch(x.CariAdi, SearchText) ||
                TurkishSearchHelper.MatchSearch(x.CariKod, SearchText) ||
                TurkishSearchHelper.MatchSearch(x.Tur, SearchText));
        }

        switch (SelectedFilter)
        {
            case "Müşteriler (Alacak)":
                result = result.Where(x => x.BadgeKind == "CustomerReceivable");
                break;
            case "Tedarikçiler (Borç)":
                result = result.Where(x => x.BadgeKind == "SupplierDebt");
                break;
            case "Vadesi Geçmişler":
                result = result.Where(x => x.IsOverdue);
                break;
            case "Vadesi Yaklaşanlar (0-30 Gün)":
                result = result.Where(x => !x.IsReverseBalance && x.GecikmeGunu <= 0 && x.GecikmeGunu >= -30);
                break;
            case "Avans / Ters Bakiye":
                result = result.Where(x => x.IsReverseBalance);
                break;
        }

        Vadeler.SyncWith(result, x => x.CariId.ToString(), (target, src) =>
        {
            if (target.EvrakNo != src.EvrakNo) target.EvrakNo = src.EvrakNo;
            if (target.CariKod != src.CariKod) target.CariKod = src.CariKod;
            if (target.VadeTarihi != src.VadeTarihi) target.VadeTarihi = src.VadeTarihi;
            if (target.SonOdemeTahsilatTarihi != src.SonOdemeTahsilatTarihi) target.SonOdemeTahsilatTarihi = src.SonOdemeTahsilatTarihi;
            if (target.ToplamOlusanTutar != src.ToplamOlusanTutar) target.ToplamOlusanTutar = src.ToplamOlusanTutar;
            if (target.ToplamKapananTutar != src.ToplamKapananTutar) target.ToplamKapananTutar = src.ToplamKapananTutar;
            if (target.Tutar != src.Tutar) target.Tutar = src.Tutar;
            if (target.VadesiGecmisTutar != src.VadesiGecmisTutar) target.VadesiGecmisTutar = src.VadesiGecmisTutar;
            if (target.AcikKalemSayisi != src.AcikKalemSayisi) target.AcikKalemSayisi = src.AcikKalemSayisi;
            if (target.GecikmeGunu != src.GecikmeGunu) target.GecikmeGunu = src.GecikmeGunu;
            if (target.OrtalamaVadeGunu != src.OrtalamaVadeGunu) target.OrtalamaVadeGunu = src.OrtalamaVadeGunu;
            if (target.Tur != src.Tur) target.Tur = src.Tur;
            if (target.BadgeKind != src.BadgeKind) target.BadgeKind = src.BadgeKind;
            if (target.StatusKind != src.StatusKind) target.StatusKind = src.StatusKind;
            if (target.CariAdi != src.CariAdi) target.CariAdi = src.CariAdi;
            if (target.IsIncoming != src.IsIncoming) target.IsIncoming = src.IsIncoming;
            if (target.IsReverseBalance != src.IsReverseBalance) target.IsReverseBalance = src.IsReverseBalance;
            if (target.CariId != src.CariId) target.CariId = src.CariId;
            if (target.DurumText != src.DurumText) target.DurumText = src.DurumText;
            if (target.AltBilgiText != src.AltBilgiText) target.AltBilgiText = src.AltBilgiText;
            if (target.KirilimOzetText != src.KirilimOzetText) target.KirilimOzetText = src.KirilimOzetText;
            target.AcikKalemler = src.AcikKalemler;
        });

        var musteriItems = Vadeler.Where(x => x.BadgeKind == "CustomerReceivable").ToList();
        var tedarikciItems = Vadeler.Where(x => x.BadgeKind == "SupplierDebt").ToList();
        var gecikmisItems = Vadeler.Where(x => x.IsOverdue).ToList();

        MusteriSayisi = musteriItems.Count;
        TedarikciSayisi = tedarikciItems.Count;
        ToplamAlacak = musteriItems.Sum(x => x.Tutar);
        ToplamBorc = tedarikciItems.Sum(x => x.Tutar);
        GecikmisAdet = gecikmisItems.Count;
        GecikenAlacak = musteriItems.Where(x => x.VadesiGecmisTutar > 0).Sum(x => x.VadesiGecmisTutar);
        GecikenBorc = tedarikciItems.Where(x => x.VadesiGecmisTutar > 0).Sum(x => x.VadesiGecmisTutar);
        MaxGecikmeGunu = gecikmisItems.Any() ? gecikmisItems.Max(x => x.GecikmeGunu) : 0;

        AlacakOzetText = MusteriSayisi > 0
            ? (GecikenAlacak > 0 ? $"{MusteriSayisi} müşteri · Vadesi Geçen: {GecikenAlacak:N2} ₺" : $"{MusteriSayisi} müşteri · Vadesi geçmiş yok")
            : "Borçlu müşteri yok";
        BorcOzetText = TedarikciSayisi > 0
            ? (GecikenBorc > 0 ? $"{TedarikciSayisi} tedarikçi · Vadesi Geçen: {GecikenBorc:N2} ₺" : $"{TedarikciSayisi} tedarikçi · Vadesi geçmiş yok")
            : "Borçlu olunan tedarikçi yok";
        GecikmeOzetText = GecikmisAdet > 0
            ? $"En yüksek: {MaxGecikmeGunu} gün geride"
            : "Vadesi geçmiş cari yok";
    }

    [RelayCommand]
    private void GoToCari(VadeItem? item)
    {
        if (item == null || item.CariId <= 0) return;
        IsBreakdownVisible = false;
        WeakReferenceMessenger.Default.Send(new ShowCariDetailMessage(item.CariId));
    }

    [RelayCommand]
    private void OpenBreakdown(VadeItem? item)
    {
        if (item == null) return;
        SelectedBreakdownItem = item;
        IsBreakdownVisible = true;
    }

    [RelayCommand]
    private void CloseBreakdown()
    {
        IsBreakdownVisible = false;
        SelectedBreakdownItem = null;
    }

    [RelayCommand]
    private async Task ExportToExcel()
    {
        var targetList = Vadeler.Where(x => x.IsChecked).ToList();
        if (!targetList.Any()) targetList = Vadeler.ToList();

        var desktopPath = Environment.GetFolderPath(Environment.SpecialFolder.Desktop);
        var fileName = $"CariVadeTakip_{DateTime.Now:yyyyMMdd_HHmm}.xlsx";
        var fullPath = Path.Combine(desktopPath, fileName);

        var data = targetList.Select(x => new
        {
            x.Tur,
            x.CariKod,
            x.CariAdi,
            EnEskiAcikVade = x.VadeTarihi.ToString("dd.MM.yyyy"),
            SonOdemeTahsilat = x.SonOdemeText,
            ToplamKalan = x.Tutar,
            VadesiGecmisTutar = x.VadesiGecmisTutar,
            VadeDurumu = x.DurumText,
            TarihDagilimi = x.KirilimOzetText,
            Detay = x.AltBilgiText
        }).ToList();
        await _excelService.ExportListToExcelAsync(data, fullPath);
    }

    [RelayCommand]
    private async Task Print()
    {
        var targetList = Vadeler.Where(x => x.IsChecked).ToList();
        if (!targetList.Any()) targetList = Vadeler.ToList();

        var fileName = $"CariVadeRaporu_{DateTime.Now:yyyyMMdd_HHmm}.pdf";

        var reportData = targetList.Select(x => new VadeReportItem
        {
            EvrakNo = x.CariKod,
            Tur = x.Tur,
            CariAdi = x.CariAdi,
            VadeTarihi = x.VadeTarihi,
            Tutar = x.Tutar,
            Durum = x.DurumText,
            SonOdemeText = x.SonOdemeText,
            VadesiGecmisTutar = x.VadesiGecmisTutar,
            AltBilgi = !string.IsNullOrWhiteSpace(x.KirilimOzetText) ? x.KirilimOzetText : x.AltBilgiText
        }).ToList();

        var pdfBytes = await _pdfService.GenerateVadeRaporuPdfBytesAsync(reportData);
        if (_fileService != null)
        {
            await _fileService.SaveAndOpenFileAsync(fileName, pdfBytes, "application/pdf");
        }
        else
        {
            var desktopPath = Environment.GetFolderPath(Environment.SpecialFolder.Desktop);
            var fullPath = Path.Combine(desktopPath, fileName);
            await File.WriteAllBytesAsync(fullPath, pdfBytes);
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(fullPath) { UseShellExecute = true });
        }
    }
}

public partial class VadeItem : ObservableObject
{
    [ObservableProperty] private bool _isChecked;
    [ObservableProperty] private string _type = "Cari";
    [ObservableProperty] private int _sourceId;
    [ObservableProperty] private string _evrakNo = "";
    [ObservableProperty] private int _cariId;
    [ObservableProperty] private string _cariKod = "";
    [ObservableProperty] private string _tur = "";
    [ObservableProperty] private string _badgeKind = "CustomerReceivable";
    [ObservableProperty] private string _statusKind = "Upcoming";
    [ObservableProperty] private string _cariAdi = "";

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(KalanGun))]
    [NotifyPropertyChangedFor(nameof(KalanGunText))]
    private DateTime _vadeTarihi;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(SonOdemeText))]
    private DateTime? _sonOdemeTahsilatTarihi;

    [ObservableProperty] private decimal _toplamOlusanTutar;
    [ObservableProperty] private decimal _toplamKapananTutar;
    [ObservableProperty] private decimal _tutar;
    [ObservableProperty] private decimal _vadesiGecmisTutar;
    [ObservableProperty] private int _acikKalemSayisi;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(IsOverdue))]
    [NotifyPropertyChangedFor(nameof(RenkliUyari))]
    private int _gecikmeGunu;

    [ObservableProperty] private int _ortalamaVadeGunu;
    [ObservableProperty] private bool _isIncoming;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(IsOverdue))]
    [NotifyPropertyChangedFor(nameof(RenkliUyari))]
    private bool _isReverseBalance;

    [ObservableProperty]
    [NotifyPropertyChangedFor(nameof(KalanGunText))]
    private string _durumText = "";

    [ObservableProperty] private string _altBilgiText = "";
    [ObservableProperty] private string _kirilimOzetText = "";
    [ObservableProperty] private List<CariVadeOpenSlice> _acikKalemler = new();

    public bool IsOverdue => !IsReverseBalance && GecikmeGunu > 0;
    public bool RenkliUyari => IsOverdue;
    public string SonOdemeText => SonOdemeTahsilatTarihi.HasValue ? SonOdemeTahsilatTarihi.Value.ToString("dd.MM.yyyy") : "—";

    public int KalanGun => (VadeTarihi.Date - DateTime.Today).Days;
    public string KalanGunText => !string.IsNullOrWhiteSpace(DurumText)
        ? DurumText
        : (KalanGun < 0 ? $"{Math.Abs(KalanGun)} GÜN GERİDE" : (KalanGun == 0 ? "VADESİ BUGÜN" : $"{KalanGun} Gün Var"));
}
