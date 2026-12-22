using CommunityToolkit.Mvvm.Input;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Avalonia.Messages;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Avalonia.Threading;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public partial class CariListViewModel : ErmayMuhasebe.Shared.ViewModels.CariListViewModel, IHandleBack
{
    private bool _pendingFinancialRefresh;
    private readonly IYearContext? _yearContext;

    public CariListViewModel(IUnitOfWork uow, IPdfService pdfService, IExcelService excelService, ExternalApiService externalApi, IFinansService finansService, IYearContext? yearContext = null) 
        : base(uow, pdfService, excelService, new CekSenetListViewModel(uow, pdfService), externalApi, finansService)
    {
        _yearContext = yearContext ?? (uow as ErmayMuhasebe.Repositories.Supabase.SupabaseDataProvider)?.YearContext;
        WeakReferenceMessenger.Default.Register<CekSavedMessage>(this, async (r, m) => 
        {
            await LoadCarilerAsync();
            if (SelectedCari != null) await LoadHareketlerAsync(SelectedCari.Id);
        });

        WeakReferenceMessenger.Default.Register<FinancialDataChangedMessage>(this, async (r, m) => 
        {
            if (m.Sender == this) return;
            if (IsTransactionDialogVisible || IsCariEkleVisible || IsEkstreOptionVisible)
            {
                _pendingFinancialRefresh = true;
                return;
            }
            System.Diagnostics.Debug.WriteLine("[CariListViewModel] FinancialDataChangedMessage received. Reloading cariler silently...");
            await LoadCarilerAsync(isSilent: true);
            if (SelectedCari != null) await LoadHareketlerAsync(SelectedCari.Id);
        });

        PropertyChanged += async (s, e) =>
        {
            if (e.PropertyName is nameof(IsTransactionDialogVisible) or nameof(IsCariEkleVisible) or nameof(IsEkstreOptionVisible))
            {
                if (!IsTransactionDialogVisible && !IsCariEkleVisible && !IsEkstreOptionVisible)
                {
                    await CheckPendingRefreshAsync();
                }
            }
        };
    }

    public async Task CheckPendingRefreshAsync()
    {
        if (_pendingFinancialRefresh)
        {
            _pendingFinancialRefresh = false;
            System.Diagnostics.Debug.WriteLine("[CariListViewModel] Performing deferred financial refresh...");
            await LoadCarilerAsync(isSilent: true);
            if (SelectedCari != null) await LoadHareketlerAsync(SelectedCari.Id);
        }
    }

    protected override void NotifyFinancialDataChanged()
    {
        WeakReferenceMessenger.Default.Send(new FinancialDataChangedMessage(this));
    }

    protected override async Task InvokeOnUIThreadAsync(Action action)
    {
        await Dispatcher.UIThread.InvokeAsync(action);
    }

    protected override async Task HandleFileOpenAsync(byte[] content, string fileName)
    {
        try 
        {
            string tempDir = System.IO.Path.Combine(System.IO.Path.GetTempPath(), "ErmayFiles");
            if (!System.IO.Directory.Exists(tempDir)) System.IO.Directory.CreateDirectory(tempDir);
            
            // Add timestamp to prevent locking
            string safeName = System.IO.Path.GetFileNameWithoutExtension(fileName) + "_" + DateTime.Now.ToString("HHmmss") + System.IO.Path.GetExtension(fileName);
            string path = System.IO.Path.Combine(tempDir, safeName);
            
            await System.IO.File.WriteAllBytesAsync(path, content);
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(path) { UseShellExecute = true });
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"File Open Error: {ex.Message}");
        }
    }


    public override async Task DownloadEkstreAsync(object? root)
    {
        if (_pendingPdfBytes == null || SelectedCari == null) return;
        IsEkstreOptionVisible = false;
        if (root is not global::Avalonia.Controls.Control control) return;
        var topLevel = global::Avalonia.Controls.TopLevel.GetTopLevel(control);
        if (topLevel == null) return;

        var file = await topLevel.StorageProvider.SaveFilePickerAsync(new global::Avalonia.Platform.Storage.FilePickerSaveOptions
        {
            Title = "Hesap Ekstresini Kaydet",
            DefaultExtension = "pdf",
            SuggestedFileName = $"Ekstre_{SelectedCari.Unvan}_{DateTime.Now:ddMMyyyy}.pdf",
            FileTypeChoices = new[] { global::Avalonia.Platform.Storage.FilePickerFileTypes.Pdf }
        });

        if (file != null)
        {
            await using var stream = await file.OpenWriteAsync();
            await stream.WriteAsync(_pendingPdfBytes);
        }
    }


    public override void OpenSatisFaturasi() => OpenFaturaEkrani("Satış");


    public override void OpenAlisFaturasi() => OpenFaturaEkrani("Alış");

    private void OpenFaturaEkrani(string tur)
    {
        if (SelectedCari == null) return;
        var vm = new FaturaDetayViewModel(_uow, _pdfService, SelectedCari, tur);
        vm.RequestClose += () => 
        {
            WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(this));
             _ = LoadCarilerAsync();
        };
        WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(vm));
    }


    public override async Task EditTransactionAsync()
    {
        if (SelectedHareket == null || SelectedCari == null) return;

        // 1. Faturalar (Alış, Satış, Kapalı, Açık Fatura)
        var fatura = await FindLinkedFaturaAsync(SelectedHareket);
        if (fatura != null)
        {
            var detaylar = await _uow.Faturalar.GetDetaylarAsync(fatura.Id);
            var vm = new FaturaDetayViewModel(_uow, _pdfService, SelectedCari, fatura, detaylar);
            vm.RequestClose += () => 
            {
                WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(this));
                _ = LoadCarilerAsync();
                if (SelectedCari != null) _ = LoadHareketlerAsync(SelectedCari.Id);
            };
            WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(vm));
            return;
        }

        string rawTur = SelectedHareket.IslemTuru ?? "";
        string rawEvrak = (SelectedHareket.EvrakNo ?? "").Trim();
        string baseEvrak = rawEvrak.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && rawEvrak.Length > 4 ? rawEvrak[..^4] : rawEvrak;
        string rawRef = (SelectedHareket.RefId ?? "").Trim();
        string baseRef = rawRef.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase) && rawRef.Length > 4 ? rawRef[..^4] : rawRef;
        string rawOdeme = SelectedHareket.OdemeSekli ?? "";

        // 2. Çek İşlemleri -> doğrudan Çek Düzenleme Formuna yönlendir
        bool looksLikeCek = baseRef.StartsWith("cek-", StringComparison.OrdinalIgnoreCase) ||
                            rawTur.Contains("Çek", StringComparison.OrdinalIgnoreCase) ||
                            rawTur.Contains("Cek", StringComparison.OrdinalIgnoreCase) ||
                            rawOdeme.Contains("Çek", StringComparison.OrdinalIgnoreCase) ||
                            rawOdeme.Contains("Cek", StringComparison.OrdinalIgnoreCase) ||
                            baseEvrak.StartsWith("CK-", StringComparison.OrdinalIgnoreCase) ||
                            baseEvrak.Contains("CEK-", StringComparison.OrdinalIgnoreCase);
        if (looksLikeCek && CheckHelper != null)
        {
            try
            {
                var allCeks = await _uow.Cekler.GetAllAsync();
                string? cekUuidFromRef = baseRef.StartsWith("cek-", StringComparison.OrdinalIgnoreCase) && baseRef.Length > 4
                    ? baseRef[4..]
                    : null;
                var matchedCek = allCeks.FirstOrDefault(c => !c.IsDeleted && (
                    (!string.IsNullOrWhiteSpace(cekUuidFromRef) && string.Equals(c.Uuid, cekUuidFromRef, StringComparison.OrdinalIgnoreCase)) ||
                    (!string.IsNullOrWhiteSpace(baseEvrak) && (
                        string.Equals(c.PortfoyNo, baseEvrak, StringComparison.OrdinalIgnoreCase) ||
                        string.Equals(c.CekNo, baseEvrak, StringComparison.OrdinalIgnoreCase) ||
                        string.Equals(c.SeriNo, baseEvrak, StringComparison.OrdinalIgnoreCase)))));
                if (matchedCek != null)
                {
                    CheckHelper.OpenEditCekForm(matchedCek);
                    return;
                }
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine($"[EditTransactionAsync] Çek eşleştirme: {ex.Message}");
            }
        }

        // 3. Yönlendirmeli tedarikçi satırı düzenleniyorsa asıl müşteri kaydını ve tedarikçiyi koru
        var targetHareket = SelectedHareket;
        _editingPrimaryCari = null;
        _editingLinkedFinancialUuid = null;

        bool isRedirectedSupplierRow = (rawTur.Contains("Yönlendirme", StringComparison.OrdinalIgnoreCase) ||
                                        rawTur.Contains("Ciro", StringComparison.OrdinalIgnoreCase)) &&
                                       SelectedHareket.YonlendirilenCariId.HasValue &&
                                       SelectedHareket.YonlendirilenCariId.Value > 0 &&
                                       SelectedHareket.YonlendirilenCariId.Value != SelectedCari.Id;

        if (isRedirectedSupplierRow)
        {
            var primaryCari = await _uow.Cariler.GetByIdAsync(SelectedHareket.YonlendirilenCariId!.Value);
            if (primaryCari != null)
            {
                var primaryMoves = await _uow.Cariler.GetHareketlerAsync(primaryCari.Id);
                var matchedPrimaryMove = primaryMoves.FirstOrDefault(m => !m.IsDeleted && m.Id != SelectedHareket.Id && (
                    (!string.IsNullOrWhiteSpace(baseRef) && string.Equals((m.RefId ?? "").Trim(), baseRef, StringComparison.OrdinalIgnoreCase)) ||
                    (!string.IsNullOrWhiteSpace(baseEvrak) && string.Equals((m.EvrakNo ?? "").Trim(), baseEvrak, StringComparison.OrdinalIgnoreCase))));
                if (matchedPrimaryMove != null)
                {
                    targetHareket = matchedPrimaryMove;
                    rawTur = targetHareket.IslemTuru ?? rawTur;
                    rawOdeme = targetHareket.OdemeSekli ?? rawOdeme;
                }
                _editingPrimaryCari = primaryCari;
            }
        }

        // 4. Finansal İşlemler (Tahsilat, Ödeme, Borç Dekontu / Borçlandır, Alacak Dekontu / Alacaklandır)
        _editingHareket = targetHareket;
        if (rawTur.Contains("Tahsilat", StringComparison.OrdinalIgnoreCase))
            TransactionType = "Tahsilat";
        else if (rawTur.Contains("Ödeme", StringComparison.OrdinalIgnoreCase) || rawTur.Contains("Odeme", StringComparison.OrdinalIgnoreCase))
            TransactionType = "Ödeme";
        else if (rawTur.Contains("Borç", StringComparison.OrdinalIgnoreCase) || rawTur.Contains("Borc", StringComparison.OrdinalIgnoreCase))
            TransactionType = "Borç Dekontu";
        else if (rawTur.Contains("Alacak", StringComparison.OrdinalIgnoreCase))
            TransactionType = "Alacak Dekontu";
        else
            TransactionType = targetHareket.Borc > 0 ? "Borç Dekontu" : "Tahsilat";

        bool isAcilis = (targetHareket.IslemTuru?.Contains("Açılış", StringComparison.OrdinalIgnoreCase) == true) || 
                        (targetHareket.IslemTuru?.Contains("Devir", StringComparison.OrdinalIgnoreCase) == true) ||
                        (targetHareket.Aciklama?.Contains("Açılış", StringComparison.OrdinalIgnoreCase) == true);
        IsAcilisFisi = isAcilis;

        string acilisSuffix = isAcilis ? " (Açılış Fişi)" : "";
        string displayCariUnvan = (_editingPrimaryCari ?? SelectedCari).Unvan ?? "";
        TransactionTitle = $"{TransactionType}{acilisSuffix} Düzenle - {displayCariUnvan}";
        TransactionAmount = targetHareket.Borc > 0 ? targetHareket.Borc : targetHareket.Alacak;
        
        KkBanka = "";
        KkKartNo = "";
        KkOnayKodu = "";
        KkSlipPath = "";
        KkDurum = "Portföyde";

        string desc = targetHareket.Aciklama ?? "";
        string? detectedMethod = null;
        if (desc.StartsWith("[") && desc.Contains("]"))
        {
            int endIdx = desc.IndexOf("]");
            var parsedMethod = desc.Substring(1, endIdx - 1).Trim();
            detectedMethod = parsedMethod.Equals("Dekont", StringComparison.OrdinalIgnoreCase) && (TransactionType == "Tahsilat" || TransactionType == "Ödeme")
                ? "Nakit"
                : parsedMethod;
            TransactionDescription = desc.Substring(endIdx + 1).Trim();
        }
        else
        {
            TransactionDescription = desc;
        }

        if (isRedirectedSupplierRow)
        {
            KkYonlendirilenTedarikciId = SelectedCari.Id;
            KkYonlendirilenTedarikci = SelectedCari.Unvan ?? "";
        }
        else if (targetHareket.YonlendirilenCariId.HasValue)
        {
            KkYonlendirilenTedarikciId = targetHareket.YonlendirilenCariId;
            KkYonlendirilenTedarikci = targetHareket.YonlendirilenCariUnvan ?? "";
        }
        else
        {
            KkYonlendirilenTedarikciId = null;
            KkYonlendirilenTedarikci = "";
        }

        bool isDekontType = TransactionType == "Borç Dekontu" || TransactionType == "Alacak Dekontu" || isAcilis;
        if (!isDekontType)
        {
            int ownerCariId = (_editingPrimaryCari ?? SelectedCari).Id;
            // Bağlı Havale/EFT kaydını tara
            try
            {
                var allEft = await _uow.EftIslemleri.GetAllAsync();
                bool hintEft = string.Equals(rawOdeme, "Havale/EFT", StringComparison.OrdinalIgnoreCase) ||
                               string.Equals(rawOdeme, "Havale / EFT", StringComparison.OrdinalIgnoreCase) ||
                               rawTur.Contains("EFT", StringComparison.OrdinalIgnoreCase) ||
                               rawTur.Contains("Havale", StringComparison.OrdinalIgnoreCase) ||
                               baseEvrak.StartsWith("EFT-", StringComparison.OrdinalIgnoreCase) ||
                               baseEvrak.StartsWith("HVL-", StringComparison.OrdinalIgnoreCase) ||
                               baseEvrak.Contains("-HVL-", StringComparison.OrdinalIgnoreCase);

                var matchedEft = allEft.FirstOrDefault(x => !x.IsDeleted && (
                    (!string.IsNullOrWhiteSpace(baseEvrak) && (string.Equals(x.EvrakNo, baseEvrak, StringComparison.OrdinalIgnoreCase) || string.Equals(x.DekontNo, baseEvrak, StringComparison.OrdinalIgnoreCase))) ||
                    (!string.IsNullOrWhiteSpace(baseRef) && (string.Equals(x.EvrakNo, baseRef, StringComparison.OrdinalIgnoreCase) || string.Equals(x.DekontNo, baseRef, StringComparison.OrdinalIgnoreCase)))))
                    ?? (hintEft ? allEft.FirstOrDefault(x => !x.IsDeleted && x.MusteriId == ownerCariId && x.Tutar == TransactionAmount && x.Tarih.Date == targetHareket.Tarih.Date) : null);

                if (matchedEft != null)
                {
                    detectedMethod = "Havale/EFT";
                    _editingLinkedFinancialUuid = matchedEft.Uuid;
                    KkBanka = matchedEft.Banka ?? "";
                    KkKartNo = matchedEft.HesapNo ?? "";
                    KkOnayKodu = matchedEft.DekontNo ?? "";
                    KkSlipPath = matchedEft.DekontPath ?? "";
                    KkDurum = string.IsNullOrWhiteSpace(matchedEft.Durum) ? "Tamamlandı" : matchedEft.Durum;
                    if (!string.IsNullOrWhiteSpace(matchedEft.Aciklama)) TransactionDescription = matchedEft.Aciklama;
                    if (matchedEft.YonlendirilenCariId.HasValue)
                    {
                        KkYonlendirilenTedarikciId = matchedEft.YonlendirilenCariId;
                        KkYonlendirilenTedarikci = matchedEft.YonlendirilenCariUnvan ?? KkYonlendirilenTedarikci;
                    }
                }
            }
            catch { }

            // Bağlı Kredi Kartı kaydını tara
            if (string.IsNullOrEmpty(_editingLinkedFinancialUuid))
            {
                try
                {
                    var allKk = await _uow.KrediKartlari.GetAllAsync();
                    bool hintKk = string.Equals(rawOdeme, "Kredi Kartı", StringComparison.OrdinalIgnoreCase) ||
                                  rawTur.Contains("Kredi", StringComparison.OrdinalIgnoreCase) ||
                                  rawTur.Contains("KK", StringComparison.OrdinalIgnoreCase) ||
                                  baseEvrak.StartsWith("KK-", StringComparison.OrdinalIgnoreCase) ||
                                  baseEvrak.Contains("-KK-", StringComparison.OrdinalIgnoreCase);

                    var matchedKk = allKk.FirstOrDefault(x => !x.IsDeleted && (
                        (!string.IsNullOrWhiteSpace(baseEvrak) && string.Equals(x.OnayKodu, baseEvrak, StringComparison.OrdinalIgnoreCase)) ||
                        (!string.IsNullOrWhiteSpace(baseRef) && string.Equals(x.OnayKodu, baseRef, StringComparison.OrdinalIgnoreCase))))
                        ?? (hintKk ? allKk.FirstOrDefault(x => !x.IsDeleted && x.MusteriId == ownerCariId && x.Tutar == TransactionAmount && x.Tarih.Date == targetHareket.Tarih.Date) : null);

                    if (matchedKk != null)
                    {
                        detectedMethod = "Kredi Kartı";
                        _editingLinkedFinancialUuid = matchedKk.Uuid;
                        KkBanka = matchedKk.Banka ?? "";
                        KkKartNo = matchedKk.KartNo ?? "";
                        KkOnayKodu = matchedKk.OnayKodu ?? "";
                        KkSlipPath = matchedKk.SlipDosyaYolu ?? "";
                        KkDurum = string.IsNullOrWhiteSpace(matchedKk.Durum) ? "Portföyde" : matchedKk.Durum;
                        if (!string.IsNullOrWhiteSpace(matchedKk.Aciklama)) TransactionDescription = matchedKk.Aciklama;
                        if (matchedKk.YonlendirilenCariId.HasValue)
                        {
                            KkYonlendirilenTedarikciId = matchedKk.YonlendirilenCariId;
                            KkYonlendirilenTedarikci = matchedKk.YonlendirilenCariUnvan ?? KkYonlendirilenTedarikci;
                        }
                    }
                }
                catch { }
            }

            if (string.IsNullOrWhiteSpace(detectedMethod))
            {
                if (rawOdeme.Contains("Kredi", StringComparison.OrdinalIgnoreCase) || rawTur.Contains("Kredi", StringComparison.OrdinalIgnoreCase) || rawTur.Contains("KK", StringComparison.OrdinalIgnoreCase))
                    detectedMethod = "Kredi Kartı";
                else if (rawOdeme.Contains("EFT", StringComparison.OrdinalIgnoreCase) || rawOdeme.Contains("Havale", StringComparison.OrdinalIgnoreCase) || rawTur.Contains("EFT", StringComparison.OrdinalIgnoreCase) || rawTur.Contains("Havale", StringComparison.OrdinalIgnoreCase))
                    detectedMethod = "Havale/EFT";
                else
                    detectedMethod = "Nakit";
            }
        }
        else if (string.IsNullOrWhiteSpace(detectedMethod))
        {
            detectedMethod = "Nakit";
        }

        if (detectedMethod.Equals("Havale / EFT", StringComparison.OrdinalIgnoreCase))
            detectedMethod = "Havale/EFT";

        _suppressMethodSideEffects = true;
        TransactionMethod = detectedMethod;
        _suppressMethodSideEffects = false;

        UpdateTransactionMethodFlags();

        TransactionDate = targetHareket.Tarih;
        TransactionDateStr = targetHareket.Tarih.ToString("dd.MM.yyyy");
        if (!IsDekontTransaction)
        {
            await LoadAvailableKasalarAsync(TransactionMethod);
        }

        // Bağlı Kasa hesabını tespit et ve seç
        if (TransactionMethod == "Nakit" && (!string.IsNullOrEmpty(baseRef) || !string.IsNullOrEmpty(baseEvrak)))
        {
            try
            {
                var allKh = await _uow.Kasalar.GetAllAsync();
                var kh = allKh.FirstOrDefault(k =>
                    (!string.IsNullOrEmpty(baseRef) && string.Equals(k.RefId, baseRef, StringComparison.OrdinalIgnoreCase)) ||
                    (!string.IsNullOrEmpty(baseEvrak) && string.Equals(k.EvrakNo, baseEvrak, StringComparison.OrdinalIgnoreCase)));
                if (kh != null)
                {
                    var matchedKasa = AvailableKasalar.FirstOrDefault(k => k.Id == kh.KasaId);
                    if (matchedKasa != null)
                    {
                        SelectedKasaForTransaction = matchedKasa;
                        SelectedKasaId = matchedKasa.Id;
                    }
                }
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine($"[EditTransactionAsync] Kasa eşleştirme: {ex.Message}");
            }
        }

        IsTransactionDialogVisible = true;
    }

    [RelayCommand]
    public void OpenBelgeArsiv()
    {
        if (SelectedCari == null) return;
        var vm = new BelgeArsivViewModel();
        vm.SetCategory($"CARI_{SelectedCari.Id}");
        WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(vm));
    }

    [RelayCommand]
    public async Task OpenMusteriTakipKlasorAsync()
    {
        if (SelectedCari == null) return;
        var resolvedYearContext = _yearContext ?? (global::Avalonia.Application.Current as App)?.Services?.GetService(typeof(IYearContext)) as IYearContext;
        var musteriTakipVm = new MusteriTakipViewModel(_uow, _pdfService, resolvedYearContext);
        await musteriTakipVm.SelectCariAndCreateKlasorAsync(SelectedCari);
        WeakReferenceMessenger.Default.Send(new NavigateViewModelMessage(musteriTakipVm));
    }

    public override Task HesapEkstresiAsync(CariKart? cari = null) => base.HesapEkstresiAsync(cari);

    public override Task DetayliHesapEkstresiAsync(CariKart? cari = null) => base.DetayliHesapEkstresiAsync(cari);


    [RelayCommand]
    public async Task OpenSlipSecAsync(object? root)
    {
        if (root is not global::Avalonia.Controls.Control control) return;
        var topLevel = global::Avalonia.Controls.TopLevel.GetTopLevel(control);
        if (topLevel == null) return;

        var files = await topLevel.StorageProvider.OpenFilePickerAsync(new global::Avalonia.Platform.Storage.FilePickerOpenOptions
        {
            Title = TransactionMethod == "Kredi Kartı" ? "Slip Görseli Seç" : "Dekont Görseli Seç",
            AllowMultiple = false,
            FileTypeFilter = new[] { global::Avalonia.Platform.Storage.FilePickerFileTypes.ImageAll, global::Avalonia.Platform.Storage.FilePickerFileTypes.Pdf }
        });

        if (files != null && files.Count > 0)
        {
            KkSlipPath = files[0].Path.LocalPath;
        }
    }

    public bool HandleBack()
    {
        if (IsEkstreOptionVisible) { IsEkstreOptionVisible = false; _ = CheckPendingRefreshAsync(); return true; }
        if (IsCariEkleVisible) { CloseDialog(); _ = CheckPendingRefreshAsync(); return true; }
        if (IsTransactionDialogVisible) { CloseTransactionDialog(); _ = CheckPendingRefreshAsync(); return true; }
        if (IsCariSelected) { SelectedCari = null; return true; }
        return false;
    }
}
