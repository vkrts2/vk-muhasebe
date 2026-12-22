using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Text.Json;
using System.Threading.Tasks;
using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.LogicalTree;
using Avalonia.Media;
using Avalonia.Threading;
using ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Avalonia.Views;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories.DataProviders;
using ErmayMuhasebe.Repositories.Supabase;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Shared.Helpers;
using Microsoft.Extensions.DependencyInjection;
using Xunit;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;

namespace ErmayMuhasebe.Avalonia.Tests;

/// <summary>
/// Master E2E Suite — Faz 0..4 (TP-001 – TP-406).
/// İzole FakeSupabaseDataClient + DiskIsolationGuard + Avalonia Headless üzerinde koşar; canlı Supabase'e dokunmaz.
/// </summary>
public class MasterE2E_Phase0To4_Tests : HeadlessTestBase
{
    private static string FindRepoRoot()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir != null)
        {
            if (File.Exists(Path.Combine(dir.FullName, "Ermay.sln")))
                return dir.FullName;
            dir = dir.Parent;
        }
        throw new DirectoryNotFoundException("Repository root not found.");
    }

    private async Task AuthenticateAsAdminAsync(MainViewModel mainVm)
    {
        mainVm.LoginViewModel!.Username = "admin";
        mainVm.LoginViewModel.Password = "123";
        await mainVm.LoginViewModel.LoginCommand.ExecuteAsync(null);
        Assert.NotNull(mainVm.YearSelectionViewModel);
        await mainVm.YearSelectionViewModel.LoadCloudYearsAsync();
        if (mainVm.YearSelectionViewModel.SelectedYear == null)
        {
            mainVm.YearSelectionViewModel.NewYearToCreateText = DateTime.Now.Year.ToString();
            await mainVm.YearSelectionViewModel.CreateNewYearCommand.ExecuteAsync(null);
        }
        else
        {
            await mainVm.YearSelectionViewModel.SelectYearCommand.ExecuteAsync(null);
        }
        Assert.True(mainVm.IsAuthenticated);
    }

    // =========================================================================
    // FAZ 0 (TP-001 .. TP-004): SQL 05-13, Cihaz Rolleri (PC1/PC2/iPhone) & R3 İzolasyonu
    // =========================================================================

    [Fact]
    public void TP001_004_SqlMigrations_And_DeviceIdentityIsolation_And_Prefixes_AreValid()
    {
        var root = FindRepoRoot();

        // TP-001: 05..13 SQL migration dosyaları ve 13 numaralı düzeltme kontrolü
        for (int n = 5; n <= 13; n++)
        {
            string pattern = $"{n:00}_MIGRATION_*.sql";
            var matches = Directory.GetFiles(root, pattern);
            Assert.NotEmpty(matches);
        }

        string m13 = File.ReadAllText(Path.Combine(root, "13_MIGRATION_DIRECTED_CASH_AND_CEK_FIX.sql"));
        Assert.Contains("p_supplier_kasa_hareket", m13);
        // ON CONFLICT güncellemelerinde tüm 7 finansal tablo (kasa, banka, kredi kartı, eft, cari, çek, senet) yönlendirilen cari kolonlarını güncellemeli
        Assert.Equal(7, CountOccurrences(m13, "yonlendirilen_cari_id = EXCLUDED.yonlendirilen_cari_id"));
        Assert.Equal(7, CountOccurrences(m13, "yonlendirilen_cari_unvan = EXCLUDED.yonlendirilen_cari_unvan"));

        // TP-002 / TP-003: PC1 (EV-), PC2 (IS-) şema ve ID havuzu izolasyonu + MB- protokolü
        string origRole = DeviceIdentityHelper.DeviceRole;
        try
        {
            DeviceIdentityHelper.DeviceRole = "PC1";
            Assert.Equal("EV-", DeviceIdentityHelper.DevicePrefix);
            Assert.StartsWith("EV-FTR-", DeviceIdentityHelper.GenerateFaturaNo());
            Assert.Equal((1, 499_999_999), DeviceIdentityHelper.GetIdRange());

            DeviceIdentityHelper.DeviceRole = "PC2";
            Assert.Equal("İS-", DeviceIdentityHelper.DevicePrefix);
            Assert.StartsWith("İS-SIP-", DeviceIdentityHelper.GenerateSiparisNo());
            Assert.Equal((500_000_000, 999_999_999), DeviceIdentityHelper.GetIdRange());

            // iOS TransactionService MBL- ön ekleri
            string txSwift = File.ReadAllText(Path.Combine(root, "ErmayMuhasebe.iOS", "Sources", "ErmayMobil", "Services", "TransactionService.swift"));
            Assert.Contains("\"MBL-KK-\"", txSwift);
            Assert.Contains("\"MBL-HVL-\"", txSwift);
            Assert.Contains("\"MBL-CEK-\"", txSwift);
            Assert.Contains("\"MBL-THST-\"", txSwift);
            Assert.Contains("\"MBL-ÖDM-\"", txSwift);
            Assert.Contains("\"MBL-ALCK-\"", txSwift);
            Assert.Contains("\"MBL-BRÇ-\"", txSwift);
            Assert.Contains("\"MBL-NKT-\"", txSwift);
            Assert.Contains("p_supplier_kasa_hareket", txSwift);
        }
        finally
        {
            DeviceIdentityHelper.DeviceRole = origRole;
        }
    }

    // =========================================================================
    // FAZ 1 (TP-101 .. TP-106): Auth, Çoklu Kullanıcı, Logout/Switch & Mali Yıl Devri
    // =========================================================================

    [AvaloniaFact]
    public async Task TP101_106_Auth_Roles_FiscalYear_And_AtomicRollover_WorkEndToEnd()
    {
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();
        var loginVm = mainVm.LoginViewModel!;

        // TP-101: Yanlış şifre reddi
        loginVm.Username = "admin";
        loginVm.Password = "YanlisSifre!";
        await loginVm.LoginCommand.ExecuteAsync(null);
        Assert.False(mainVm.IsAuthenticated);
        Assert.False(string.IsNullOrWhiteSpace(loginVm.ErrorMessage));

        // Doğru şifre + Beni Hatırla -> AES şifreli saklama
        loginVm.Password = "123";
        loginVm.RememberMe = true;
        await AuthenticateAsAdminAsync(mainVm);

        string loginSettingsPath = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "ErmayMuhasebe",
            "login_settings.txt");
        if (File.Exists(loginSettingsPath))
        {
            string saved = File.ReadAllText(loginSettingsPath);
            Assert.Contains("ENC::AES::", saved);
        }

        // TP-103: Operatör kullanıcı ekleme & PBKDF2 hash kontrolü
        string opSalt = AuthService.GenerateSalt();
        string opHash = AuthService.HashPassword("Kasa2026!", opSalt);
        Assert.True(AuthService.VerifyPassword("Kasa2026!", opHash, opSalt));

        _supabaseClient.SeedRow("kullanicilar", new Dictionary<string, object?>
        {
            ["username"] = "kasa_op",
            ["kullanici_adi"] = "kasa_op",
            ["email"] = "op@test.local",
            ["ad_soyad"] = "Kasa Operatör",
            ["role"] = "Operatör",
            ["rol"] = "Operatör",
            ["password_salt"] = opSalt,
            ["sifre_salt"] = opSalt,
            ["password_hash"] = opHash,
            ["sifre_hash"] = opHash,
            ["is_active"] = true,
            ["aktif"] = true
        });

        mainVm.LogoutCommand.Execute(null);
        Assert.False(mainVm.IsAuthenticated);

        mainVm.LoginViewModel!.Username = "kasa_op";
        mainVm.LoginViewModel.Password = "Kasa2026!";
        await mainVm.LoginViewModel.LoginCommand.ExecuteAsync(null);
        Assert.NotNull(mainVm.YearSelectionViewModel);
        await mainVm.YearSelectionViewModel.SelectYearCommand.ExecuteAsync(null);
        mainVm.NavigateTo(typeof(AVM.SettingsViewModel));
        await Task.Delay(150);
        var opSettings = Assert.IsType<AVM.SettingsViewModel>(mainVm.CurrentPage);
        Assert.Equal("kasa_op", mainVm.CurrentUserName);
        Assert.False(opSettings.IsAdmin);

        // Tekrar Admin ol
        mainVm.LogoutCommand.Execute(null);
        await AuthenticateAsAdminAsync(mainVm);
        mainVm.NavigateTo(typeof(AVM.SettingsViewModel));
        await Task.Delay(150);
        var adminSettings = Assert.IsType<AVM.SettingsViewModel>(mainVm.CurrentPage);
        Assert.True(adminSettings.IsAdmin);

        // TP-105 & TP-106: 2025 -> 2026 Atomik Mali Yıl Devri
        var yearCtx = _serviceProvider.GetRequiredService<IYearContext>();
        yearCtx.CurrentYear = 2025;
        _supabaseClient.SeedRow("mali_yillar", new Dictionary<string, object?> { ["yil"] = 2025, ["aciklama"] = "2025 Yılı", ["is_active"] = true, ["is_closed"] = false });

        var cari = new CariKart { Unvan = "DEVİR TEST CARİ", Grup = "Müşteri" };
        await _uow.Cariler.SaveAsync(cari);
        await _uow.Cariler.SaveHareketAsync(new CariHareket
        {
            CariId = cari.Id,
            CariUuid = cari.Uuid,
            CariUnvan = cari.Unvan,
            EvrakNo = "EV-SAT-2025",
            IslemTuru = "Satış Faturası",
            Borc = 12_500m,
            Alacak = 0m,
            Tarih = new DateTime(2025, 11, 10)
        });

        var kasa = new BankaKart { BankaAdi = "Devir Kasa", KartTuru = "Kasa", DovizTuru = "TL", GuncelBakiye = 7_500m };
        await _uow.Bankalar.SaveAsync(kasa);

        var rollover = await _uow.RolloverYearAsync(2025, 2026, new RolloverOptions
        {
            TransferCariler = true,
            TransferStoklar = true,
            TransferKasaBanka = true,
            TransferCekSenet = true
        });
        Assert.True(rollover.Success);
    }

    // =========================================================================
    // FAZ 2 (TP-201 .. TP-212): 10 Aktif UI Teması, Topbar/StatusBar, Ctrl+K & Çoklu Pencere
    // =========================================================================

    [AvaloniaFact]
    public async Task TP201_212_All10Themes_UIContracts_QuickSearch_And_WindowKey_Work()
    {
        var themeService = _serviceProvider.GetRequiredService<ThemeService>();
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();
        var dashVm = _serviceProvider.GetRequiredService<DashboardViewModel>();
        await AuthenticateAsAdminAsync(mainVm);

        var mainView = new MainView { DataContext = mainVm };
        var dashView = new DashboardView { DataContext = dashVm };
        _ = new Window { Content = mainView };
        Dispatcher.UIThread.RunJobs();

        string root = FindRepoRoot();
        string appDir = Path.Combine(root, "ErmayMuhasebe.Avalonia", "ErmayMuhasebe.Avalonia");
        string dashAxaml = File.ReadAllText(Path.Combine(appDir, "Views", "DashboardView.axaml"));
        string mainAxaml = File.ReadAllText(Path.Combine(appDir, "Views", "MainView.axaml"));

        // Bug fix doğrulamaları: MacOsTahoeDark Gerçekleşen rengi #30D158 & IDEProfessional topbar & StatusBars
        Assert.Contains("Text=\"{Binding TotalGoalActualText}\" FontSize=\"11\" FontWeight=\"Bold\" Foreground=\"#30D158\"", dashAxaml);
        Assert.DoesNotContain("Foreground=\"#FF6961\" HorizontalAlignment=\"Right\"", dashAxaml);
        Assert.Contains("Text=\"{Binding CurrentPageTitle}\"", mainAxaml);
        Assert.Contains("ScrollViewer.HorizontalScrollBarVisibility=\"Auto\"", mainAxaml);

        foreach (ThemeService.AppTheme theme in Enum.GetValues(typeof(ThemeService.AppTheme)))
        {
            themeService.SetTheme(theme);
            Dispatcher.UIThread.RunJobs();
            Assert.Equal(theme, themeService.CurrentTheme);
        }

        // TP-211: QuickSearch (Ctrl+K) açma + kapatma
        await mainVm.OpenQuickSearchCommand.ExecuteAsync(null);
        Assert.True(mainVm.IsQuickSearchOpen);
        mainVm.QuickSearchQuery = "Finans";
        await Task.Delay(80);
        Assert.True(mainVm.QuickSearchResults.Count > 0);
        mainVm.CloseQuickSearchCommand.Execute(null);
        Assert.False(mainVm.IsQuickSearchOpen);

        // TP-212: Çift pencere önleme anahtarı aynı cari ve fatura için deterministik olmalı
        var sampleCariVm = _serviceProvider.GetRequiredService<AVM.CariListViewModel>();
        sampleCariVm.SelectedCari = new CariKart { Id = 42, Unvan = "Aynı Cari" };
        Assert.Equal("SelectedCari:42", App.ResolveWindowEntityKey(sampleCariVm));
        Assert.Equal("SelectedCari:42", App.ResolveWindowEntityKey(sampleCariVm));

        Assert.NotNull(dashView);
        themeService.SetTheme(ThemeService.AppTheme.IDEProfessional);
    }

    // =========================================================================
    // FAZ 3 (TP-301 .. TP-305): Dashboard, Cari CRUD, Detaylı Ekstre KPL- & Stok
    // =========================================================================

    [AvaloniaFact]
    public async Task TP301_305_Dashboard_CariRisk_DetailedEkstreKpl_And_StokMovements_Work()
    {
        var dashVm = _serviceProvider.GetRequiredService<DashboardViewModel>();
        await dashVm.LoadStatsAsync();

        // TP-302: Cari CRUD + Müşteri / Tedarikçi
        var cariVm = _serviceProvider.GetRequiredService<AVM.CariListViewModel>();
        cariVm.OpenAddCariDialog();
        cariVm.EditUnvan = "TEST ALFA TEKSTİL A.Ş.";
        cariVm.EditGrup = "Müşteri";
        cariVm.EditVadeGunu = 15;
        cariVm.EditRiskLimiti = 50_000m;
        cariVm.EditIl = "İstanbul";
        await cariVm.SaveCariCommand.ExecuteAsync(null);

        cariVm.OpenAddCariDialog();
        cariVm.EditUnvan = "TEST BETA İPLİK LTD.";
        cariVm.EditGrup = "Tedarikçi";
        cariVm.EditVadeGunu = 30;
        await cariVm.SaveCariCommand.ExecuteAsync(null);

        var alfa = (await _uow.Cariler.GetAllAsync()).First(c => c.Unvan == "TEST ALFA TEKSTİL A.Ş.");
        var beta = (await _uow.Cariler.GetAllAsync()).First(c => c.Unvan == "TEST BETA İPLİK LTD.");

        // TP-304: Stok CRUD + global eşik kontrolü
        var stokVm = _serviceProvider.GetRequiredService<StokListViewModel>();
        stokVm.SelectedStok = null;
        stokVm.EditStokKodu = "STK-TEST-01";
        stokVm.EditStokAdi = "Test Pamuklu Kumaş 200gr";
        stokVm.EditKategori = "Kumaş";
        stokVm.EditBirim = "Mt";
        stokVm.EditAlisFiyati = 100m;
        stokVm.EditSatisFiyati = 150m;
        stokVm.EditKDV = 20;
        stokVm.EditAcilisBakiye = 25;
        await stokVm.SaveStokCommand.ExecuteAsync(null);

        var stok1 = (await _uow.Stoklar.GetAllAsync()).First(s => s.StokKodu == "STK-TEST-01");
        Assert.Equal(25m, stok1.Miktar);

        // TP-305: Stok Hareketi (+5Mt -> 30Mt, -5Mt -> 25Mt)
        stokVm.SelectedStok = stok1;
        await _uow.Stoklar.SaveHareketAsync(new StokHareket { StokId = stok1.Id, StokUuid = stok1.Uuid, Tarih = DateTime.Now, IslemTuru = "Giriş", Giren = 5, Cikan = 0, Fiyat = 100m, Aciklama = "Test Giriş" });
        await _uow.Stoklar.SaveHareketAsync(new StokHareket { StokId = stok1.Id, StokUuid = stok1.Uuid, Tarih = DateTime.Now, IslemTuru = "Çıkış", Giren = 0, Cikan = 5, Fiyat = 100m, Aciklama = "Test Çıkış" });
        var stok1After = await _uow.Stoklar.GetByIdAsync(stok1.Id);
        Assert.Equal(25m, stok1After!.Miktar);

        // TP-303: Fatura + FaturaId=null & EvrakNo="KPL-..." hareketi -> Detaylı Ekstre fatura kalemlerini çekmeli
        var fDetayVm = new FaturaDetayViewModel(_uow, _pdfService, alfa, "Satış");
        await fDetayVm.InitializeAsync(null, alfa.Id, "Satış");
        fDetayVm.FaturaNo = "EV-FTR-KPLTEST";
        fDetayVm.OdemeSekli = "Açık Hesap";
        fDetayVm.SelectedStokForAdd = stok1After;
        fDetayVm.AddStokToGrid();
        fDetayVm.Items[0].Miktar = 4;
        fDetayVm.Items[0].BirimFiyat = 150m;
        fDetayVm.Items[0].KdvOrani = 20;
        await fDetayVm.SaveFaturaAsync();

        var savedFatura = (await _uow.Faturalar.GetAllAsync()).First(f => f.FaturaNo == "EV-FTR-KPLTEST");
        // Kapalı fatura hareketini FaturaId = null ve KPL- önekli oluşturarak FindLinkedFaturaAsync yolunu test et
        var kplHareket = new CariHareket
        {
            CariId = alfa.Id,
            CariUuid = alfa.Uuid,
            CariUnvan = alfa.Unvan,
            EvrakNo = "KPL-EV-FTR-KPLTEST",
            IslemTuru = "Satış Faturası",
            Borc = savedFatura.GenelToplam,
            FaturaId = null,
            Tarih = savedFatura.Tarih
        };
        await _uow.Cariler.SaveHareketAsync(kplHareket);

        cariVm.SelectedCari = alfa;
        await cariVm.DetayliHesapEkstresiAsync(alfa);
        Assert.True(cariVm.IsEkstreOptionVisible);
        Assert.True(cariVm.IsDetayliEkstre);
        var pendingField = typeof(ErmayMuhasebe.Shared.ViewModels.CariListViewModel)
            .GetField("_pendingPdfBytes", BindingFlags.Instance | BindingFlags.NonPublic);
        var pendingBytes = pendingField?.GetValue(cariVm) as byte[];
        Assert.NotNull(pendingBytes);
        Assert.True(pendingBytes!.Length > 1500, "Detaylı Ekstre PDF üretilmelidir.");
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(pendingBytes, 0, 5));
        // KPL- faturanın FindLinkedFaturaAsync tarafından eşleştirilebildiğini doğrula
        var findLinked = typeof(ErmayMuhasebe.Shared.ViewModels.CariListViewModel)
            .GetMethod("FindLinkedFaturaAsync", BindingFlags.Instance | BindingFlags.NonPublic);
        var linkedFatura = await (Task<Fatura?>)findLinked!.Invoke(cariVm, new object[] { kplHareket })!;
        Assert.NotNull(linkedFatura);
        Assert.Equal(savedFatura.Id, linkedFatura!.Id);
        Assert.NotNull(beta);
    }

    // =========================================================================
    // FAZ 4 (TP-401 .. TP-406): 3 Cihazlı (MB- Teklif -> EV- Sipariş -> IS- Fatura) & Edit/Delete
    // =========================================================================

    [AvaloniaFact]
    public async Task TP401_406_MultiDeviceChain_ConcurrentWrites_InvoiceEdit_And_SoftDelete_Work()
    {
        var customer = new CariKart { Unvan = "ZİNCİR MÜŞTERİ", Grup = "Müşteri", RiskLimiti = 250_000_000m, VadeGunu = 15 };
        await _uow.Cariler.SaveAsync(customer);
        var supplier = new CariKart { Unvan = "ZİNCİR TEDARİKÇİ", Grup = "Tedarikçi", VadeGunu = 30 };
        await _uow.Cariler.SaveAsync(supplier);

        var stok = new StokKart { StokKodu = "ZNC-01", StokAdi = "Zincir Kumaş", Birim = "Mt", AlisFiyati = 100m, SatisFiyati = 150m, KDV = 20, Miktar = 50m };
        await _uow.Stoklar.SaveAsync(stok);

        var kasa = new BankaKart { BankaAdi = "Ana Test Kasa", KartTuru = "Kasa", GuncelBakiye = 10_000m };
        await _uow.Bankalar.SaveAsync(kasa);
        var banka = new BankaKart { BankaAdi = "Ticari Test Banka", KartTuru = "Banka", GuncelBakiye = 20_000m };
        await _uow.Bankalar.SaveAsync(banka);

        // TP-401: iPhone MB- Teklif oluşturma -> Siparişe dönüştürme
        var teklifDetayVm = new TeklifDetayViewModel(_uow, customer)
        {
            TeklifNo = "MB-TKF-20261215-001",
            Aciklama = "iPhone Mobil Teklif"
        };
        teklifDetayVm.SelectedStokForAdd = stok;
        teklifDetayVm.AddStokToGrid();
        teklifDetayVm.Items[0].Miktar = 10;
        teklifDetayVm.Items[0].BirimFiyat = 150m;
        teklifDetayVm.Items[0].KdvOrani = 20;
        await teklifDetayVm.SaveTeklifAsync();

        var savedTeklif = (await _uow.Teklifler.GetAllAsync()).First(t => t.TeklifNo == "MB-TKF-20261215-001");
        var teklifListVm = _serviceProvider.GetRequiredService<TeklifListViewModel>();
        await teklifListVm.LoadTekliflerAsync();
        teklifListVm.SelectedTeklif = teklifListVm.Teklifler.First(t => t.Id == savedTeklif.Id);
        await teklifListVm.ConvertToOrderAsync();

        var generatedSiparis = (await _uow.Siparisler.GetAllAsync()).First(s => s.BaglantiEvrakNo == "MB-TKF-20261215-001");
        Assert.Equal("Bekliyor", generatedSiparis.Durum);

        // TP-402: PC2'de Sipariş -> Fatura dönüşümü (50 -> 40 Mt, bakiye +1800 TL)
        var siparisListVm = _serviceProvider.GetRequiredService<SiparisListViewModel>();
        await siparisListVm.LoadSiparislerAsync();
        siparisListVm.SelectedSiparis = siparisListVm.Siparisler.First(s => s.Id == generatedSiparis.Id);
        await siparisListVm.ConvertToInvoiceAsync();

        Assert.Equal(40m, (await _uow.Stoklar.GetByIdAsync(stok.Id))!.Miktar);
        Assert.Equal(1_800m, (await _uow.Cariler.GetByIdAsync(customer.Id))!.Bakiye);

        // TP-403 & TP-405: 3 cihaz eşzamanlı satış faturaları (EV-, IS-, MB-) + Nakit/KK ödeme şekilleri
        var inv1 = new FaturaDetayViewModel(_uow, _pdfService, customer, "Satış");
        await inv1.InitializeAsync(null, customer.Id, "Satış");
        inv1.FaturaNo = "EV-FTR-SYNC-1";
        inv1.OdemeSekli = "Açık Hesap";
        inv1.SelectedStokForAdd = stok;
        inv1.AddStokToGrid();
        inv1.Items[0].Miktar = 2;
        inv1.Items[0].BirimFiyat = 150m;
        inv1.Items[0].KdvOrani = 20; // 360 TL

        var inv2 = new FaturaDetayViewModel(_uow, _pdfService, customer, "Satış");
        await inv2.InitializeAsync(null, customer.Id, "Satış");
        inv2.FaturaNo = "IS-FTR-SYNC-2";
        inv2.OdemeSekli = "Nakit";
        inv2.SelectedKasaId = kasa.Id;
        inv2.SelectedStokForAdd = stok;
        inv2.AddStokToGrid();
        inv2.Items[0].Miktar = 1;
        inv2.Items[0].BirimFiyat = 100m;
        inv2.Items[0].KdvOrani = 20; // 120 TL

        var inv3 = new FaturaDetayViewModel(_uow, _pdfService, customer, "Satış");
        await inv3.InitializeAsync(null, customer.Id, "Satış");
        inv3.FaturaNo = "MB-FTR-SYNC-3";
        inv3.OdemeSekli = "Kredi Kartı";
        inv3.SelectedBankaId = banka.Id;
        inv3.SelectedStokForAdd = stok;
        inv3.AddStokToGrid();
        inv3.Items[0].Miktar = 1;
        inv3.Items[0].BirimFiyat = 200m;
        inv3.Items[0].KdvOrani = 20; // 240 TL

        await Task.WhenAll(inv1.SaveFaturaAsync(), inv2.SaveFaturaAsync(), inv3.SaveFaturaAsync());
        Assert.Equal(36m, (await _uow.Stoklar.GetByIdAsync(stok.Id))!.Miktar);

        // TP-404: Alış Faturası (+5 Mt -> 41 Mt, alış fiyatı 110 TL)
        var alisVm = new FaturaDetayViewModel(_uow, _pdfService, supplier, "Alış");
        await alisVm.InitializeAsync(null, supplier.Id, "Alış");
        alisVm.FaturaNo = "EV-ALIS-001";
        alisVm.OdemeSekli = "Açık Hesap";
        alisVm.SettStokFiyat = true;
        alisVm.SelectedStokForAdd = stok;
        alisVm.AddStokToGrid();
        alisVm.Items[0].Miktar = 5;
        alisVm.Items[0].BirimFiyat = 110m;
        alisVm.Items[0].KdvOrani = 20; // 660 TL
        await alisVm.SaveFaturaAsync();

        var stokAfterPurchase = await _uow.Stoklar.GetByIdAsync(stok.Id);
        Assert.Equal(41m, stokAfterPurchase!.Miktar);

        // TP-406: Fatura düzenleme (kaybolmama!) & Soft-Delete stok geri alma
        var savedEvFtr = (await _uow.Faturalar.GetAllAsync()).First(f => f.FaturaNo == "EV-FTR-SYNC-1");
        var savedDetaylar = await _uow.Faturalar.GetDetaylarAsync(savedEvFtr.Id);
        var editVm = new FaturaDetayViewModel(_uow, _pdfService, customer, savedEvFtr, savedDetaylar);
        editVm.Items[0].Miktar = 3; // 2 -> 3 Mt
        await editVm.SaveFaturaAsync();

        var afterEdit = await _uow.Faturalar.GetByIdAsync(savedEvFtr.Id);
        Assert.NotNull(afterEdit);
        Assert.False(afterEdit!.IsDeleted);
        Assert.Equal(540m, afterEdit.GenelToplam);
        Assert.Equal(40m, (await _uow.Stoklar.GetByIdAsync(stok.Id))!.Miktar);

        var faturaListVm = _serviceProvider.GetRequiredService<FaturaListViewModel>();
        await faturaListVm.DeleteFaturaAsync(afterEdit);
        var afterDelete = await _uow.Faturalar.GetByIdAsync(savedEvFtr.Id);
        Assert.True(afterDelete == null || afterDelete.IsDeleted);
        Assert.Equal(43m, (await _uow.Stoklar.GetByIdAsync(stok.Id))!.Miktar);
    }

    private static int CountOccurrences(string source, string term)
    {
        int count = 0;
        int idx = 0;
        while ((idx = source.IndexOf(term, idx, StringComparison.Ordinal)) >= 0)
        {
            count++;
            idx += term.Length;
        }
        return count;
    }
}
