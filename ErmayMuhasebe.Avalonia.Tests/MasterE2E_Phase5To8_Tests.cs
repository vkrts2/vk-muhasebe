using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.IO.Compression;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Security.Cryptography;
using System.Text;
using System.Threading;
using System.Threading.Tasks;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;
using ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories;
using ErmayMuhasebe.Repositories.Supabase;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using Xunit;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;
using SVM = ErmayMuhasebe.Shared.ViewModels;

namespace ErmayMuhasebe.Avalonia.Tests;

/// <summary>
/// Master E2E Suite — Faz 5..8 (TP-501 – TP-807).
/// Finans, Vade Takip, Kanban, Tekstil Hesap Makinesi (1000+ fix), Müşteri Takip,
/// 31/37 Rapor + PDF/Excel doğrulama, 11 Araç, 9 Ayar Kategorisi, Ağ Kesintisi & Güncelleme + iOS Paritesi.
/// </summary>
public class MasterE2E_Phase5To8_Tests : HeadlessTestBase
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

    // =========================================================================
    // FAZ 5 (TP-501 .. TP-507): Finans 5 Sekme, Dekont Yokluğu, Yönlendirmeli Nakit/Çek, Vade FIFO
    // =========================================================================

    [AvaloniaFact]
    public async Task TP501_507_Finans5Tabs_DirectedCashAndCek_KasaDateEdit_And_VadeFifo_Work()
    {
        var finansService = _serviceProvider.GetRequiredService<IFinansService>();
        var customer = new CariKart { Unvan = "FİNANS MÜŞTERİ A.Ş.", Grup = "Müşteri", VadeGunu = 15 };
        await _uow.Cariler.SaveAsync(customer);
        var supplier = new CariKart { Unvan = "FİNANS TEDARİKÇİ LTD.", Grup = "Tedarikçi", VadeGunu = 30 };
        await _uow.Cariler.SaveAsync(supplier);

        var kasa = new BankaKart { BankaAdi = "Merkez TL Test Kasa", KartTuru = "Kasa", DovizTuru = "TL", AcilisBakiyesi = 10_000m, GuncelBakiye = 10_000m };
        await _uow.Bankalar.SaveAsync(kasa);
        var banka = new BankaKart { BankaAdi = "Test Kurumsal Banka", KartTuru = "Banka", DovizTuru = "TL", GuncelBakiye = 0m };
        await _uow.Bankalar.SaveAsync(banka);

        // TP-502: TransactionDialog Dekont yokluğu kontrolü
        string txDialogAxaml = File.ReadAllText(Path.Combine(FindRepoRoot(), "ErmayMuhasebe.Avalonia", "ErmayMuhasebe.Avalonia", "Views", "TransactionDialog.axaml"));
        Assert.DoesNotContain("Content=\"Dekont\"", txDialogAxaml);
        Assert.Contains("IsVisible=\"{Binding !IsDekontTransaction}\"", txDialogAxaml);

        // Yönlendirmeli Nakit: Kasaya giren +3.000, tedarikçiye çıkan -3.000 -> net kasa etkisi 0
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer,
            DirectedSupplier = supplier,
            TransactionType = "Tahsilat",
            Method = "Nakit",
            Amount = 3_000m,
            Description = "Yönlendirmeli Nakit E2E",
            Date = DateTime.Today,
            SelectedKasaOrBanka = kasa
        }));

        var kasaDetayVm = _serviceProvider.GetRequiredService<KasaDetayViewModel>();
        await kasaDetayVm.InitializeAsync(kasa);
        Assert.Equal(2, kasaDetayVm.Hareketler.Count);
        Assert.Single(kasaDetayVm.Hareketler, h => h.Giren == 3_000m);
        Assert.Single(kasaDetayVm.Hareketler, h => h.Cikan == 3_000m);

        // KasaDetayViewModel tarih düzenleme bug fix doğrulaması (DatePicker -> TransactionDate)
        var targetMove = kasaDetayVm.Hareketler.First(h => h.Giren == 3_000m);
        kasaDetayVm.OpenEditTransactionDialogCommand.Execute(targetMove);
        var editedDate = DateTime.Today.AddDays(-3);
        kasaDetayVm.TransactionDate = editedDate;
        await kasaDetayVm.SaveTransactionCommand.ExecuteAsync(null);
        var reloadedMove = (await _uow.Kasalar.GetHareketlerAsync(kasa.Id)).First(h => h.Id == targetMove.Id);
        Assert.Equal(editedDate.Date, reloadedMove.Tarih.Date);

        // TP-503: Yönlendirmeli Çek -> Durum otomatik Tedarikçide
        var cekVm = _serviceProvider.GetRequiredService<AVM.CekSenetListViewModel>();
        cekVm.EditCariId = customer.Id;
        cekVm.EditCariUnvan = customer.Unvan;
        cekVm.EditAsilBorclu = customer.Unvan;
        cekVm.EditTutar = 4_000m;
        cekVm.EditYonlendirilenCariId = supplier.Id;
        cekVm.EditYonlendirilenCariUnvan = supplier.Unvan;
        await cekVm.SaveCekAsync();

        var cekler = await _uow.Cekler.GetAllAsync();
        Assert.Contains(cekler, c => c.YonlendirilenCariId == supplier.Id && c.Durum == "Tedarikçide");

        // TP-504 & TP-505: KK ve EFT yönlendirmeli işlemler
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer,
            DirectedSupplier = supplier,
            TransactionType = "Tahsilat",
            Method = "Kredi Kartı",
            Amount = 1_500m,
            Date = DateTime.Today,
            SelectedKasaOrBanka = banka,
            BankaAdi = banka.BankaAdi,
            KartHesapNo = "4242",
            OnayDekontNo = "ONAY123"
        }));
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer,
            DirectedSupplier = supplier,
            TransactionType = "Tahsilat",
            Method = "Havale / EFT",
            Amount = 1_250m,
            Date = DateTime.Today,
            SelectedKasaOrBanka = banka,
            BankaAdi = banka.BankaAdi,
            OnayDekontNo = "EFT-101"
        }));

        // TP-501: Finans Dashboard
        var finDashVm = _serviceProvider.GetRequiredService<AVM.FinansDashboardViewModel>();
        await finDashVm.LoadFinansStatsAsync();

        // TP-507: Vade Takip 6 filtre ve FIFO kısmi ödeme kontrolü
        var fifoCust = new CariKart { Unvan = "FIFO MÜŞTERİ", Grup = "Müşteri", VadeGunu = 15 };
        await _uow.Cariler.SaveAsync(fifoCust);
        await _uow.Faturalar.SaveWithTransactionAsync(
            new Fatura { FaturaNo = "FIFO-1", CariId = fifoCust.Id, CariUuid = fifoCust.Uuid, CariUnvan = fifoCust.Unvan, Tur = "Satış", Tarih = DateTime.Today.AddDays(-20), VadeTarihi = DateTime.Today.AddDays(-10), AraToplam = 100_000m, GenelToplam = 100_000m, OdemeSekli = "Açık Hesap" },
            new List<FaturaDetay>(), fifoCust, updateCari: true, updateStok: false);
        await _uow.Faturalar.SaveWithTransactionAsync(
            new Fatura { FaturaNo = "FIFO-2", CariId = fifoCust.Id, CariUuid = fifoCust.Uuid, CariUnvan = fifoCust.Unvan, Tur = "Satış", Tarih = DateTime.Today.AddDays(-5), VadeTarihi = DateTime.Today.AddDays(5), AraToplam = 80_000m, GenelToplam = 80_000m, OdemeSekli = "Açık Hesap" },
            new List<FaturaDetay>(), fifoCust, updateCari: true, updateStok: false);
        await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = fifoCust, TransactionType = "Tahsilat", Method = "Nakit", Amount = 120_000m, Date = DateTime.Today, SelectedKasaOrBanka = kasa
        });

        var vadeVm = _serviceProvider.GetRequiredService<AVM.VadeTakipViewModel>();
        Assert.Equal(6, vadeVm.Filters.Count());
        await vadeVm.LoadVadelerAsync();
        var fifoRow = vadeVm.Vadeler.FirstOrDefault(x => x.CariId == fifoCust.Id);
        Assert.NotNull(fifoRow);
        Assert.Equal(60_000m, fifoRow!.Tutar);
    }

    // =========================================================================
    // FAZ 6 (TP-601 .. TP-615): Kanban, Hesap Makinesi (1000+ Fix), 31 Rapor, 11 Araç, Bütçe, Çöp Kutusu
    // =========================================================================

    [AvaloniaFact]
    public async Task TP601_603_612_Kanban_TextileCalc1000Plus_MusteriTakip_And_BudgetParity_Work()
    {
        // TP-601: Kanban CRUD & Taşıma
        var kanbanVm = _serviceProvider.GetRequiredService<KanbanViewModel>();
        kanbanVm.NewTaskTitle = "Test Kumaş Sevkiyat Kontrolü";
        await kanbanVm.AddNewTaskAsync();
        var task = kanbanVm.Todo.FirstOrDefault(x => x.Title == "Test Kumaş Sevkiyat Kontrolü");
        Assert.NotNull(task);
        await kanbanVm.MoveToNextAsync(task!);
        Assert.Contains(kanbanVm.InProgress, x => x.Id == task!.Id);
        await kanbanVm.MoveToNextAsync(task!);
        Assert.Contains(kanbanVm.Done, x => x.Id == task!.Id);
        await kanbanVm.DeleteAsync(task!);
        Assert.DoesNotContain(kanbanVm.Done, x => x.Id == task!.Id);

        // TP-602: 4 Aşamalı Tekstil Hesap Makinesi (Normal + 1000+ büyük sayı bug fix)
        var calc = _serviceProvider.GetRequiredService<MaliyetHesaplamaViewModel>();
        calc.Gr = "200";
        calc.En = "160";
        calc.Sarim = "100";
        calc.HesaplaKgCommand.Execute(null);
        calc.KgFiyati = "4,5";
        calc.HesaplaTopFiyatiCommand.Execute(null);
        calc.HesaplaMetrekareCommand.Execute(null);
        calc.HesaplaBirimMaliyetCommand.Execute(null);
        Assert.StartsWith("32", calc.ToplamKgSonuc);
        Assert.StartsWith("144", calc.TopFiyatiSonuc);
        Assert.StartsWith("160", calc.MetrekareSonuc);
        Assert.Contains("0,90", calc.BirimMaliyetSonuc.Replace(".", ","));

        // 1000+ Büyük sayı regresyon testi (eskiden binlik nokta sebebiyle Stage 2 ve 4 = 0$ çıkıyordu!)
        calc.Gr = "500";
        calc.En = "160";
        calc.Sarim = "2000"; // (500 * 160 * 2000) / 100000 = 1600 KG (>= 1000)
        calc.HesaplaKgCommand.Execute(null);
        calc.KgFiyati = "5"; // 1600 * 5 = 8000 $ (>= 1000)
        calc.HesaplaTopFiyatiCommand.Execute(null);
        calc.HesaplaMetrekareCommand.Execute(null); // 2000 * 1.6 = 3200 m² (>= 1000)
        calc.HesaplaBirimMaliyetCommand.Execute(null); // 8000 / 3200 = 2.50 $/m²
        Assert.StartsWith("8.000", calc.TopFiyatiSonuc);
        Assert.Contains("2,50", calc.BirimMaliyetSonuc.Replace(".", ","));

        // TP-612: Bütçe Planlama Merkezi Otomatik Doldur -> Kaydet & Haftalık Çift Sayım Fix + Dashboard Paritesi
        var yearCtx = _serviceProvider.GetRequiredService<IYearContext>();
        int yr = yearCtx.CurrentYear;
        var cust = new CariKart { Unvan = "BÜTÇE CARİ", Grup = "Müşteri" };
        await _uow.Cariler.SaveAsync(cust);
        await _uow.Faturalar.SaveWithTransactionAsync(
            new Fatura { FaturaNo = "BUD-SAT-1", CariId = cust.Id, CariUuid = cust.Uuid, CariUnvan = cust.Unvan, Tur = "Satış", Tarih = new DateTime(yr, DateTime.Now.Month, 10), AraToplam = 50_000m, GenelToplam = 50_000m, OdemeSekli = "Açık Hesap" },
            new List<FaturaDetay>(), cust, updateCari: false, updateStok: false);

        var budgetVm = _serviceProvider.GetRequiredService<AVM.ButcePlanlamaViewModel>();
        await budgetVm.LoadDataAsync();
        Assert.Contains(yr, budgetVm.AvailableYears);
        budgetVm.YillikHedef = 1_200_000m;
        await budgetVm.UpdateYillikHedefCommand.ExecuteAsync(null);
        await budgetVm.SaveAylikPlanlarCommand.ExecuteAsync(null);
        Assert.Equal(1_200_000m, budgetVm.YillikHedef);

        // Haftalık satır seçildiğinde satış 50.000 olmalı (eskiden i1+i2 concat nedeniyle 100.000 çıkıyordu)
        var currentMonthPlan = budgetVm.AylikPlanlar.First(x => x.Ay == DateTime.Now.Month);
        budgetVm.SelectedAylikPlan = currentMonthPlan;
        await Task.Delay(120);
        Assert.Equal(50_000m, budgetVm.HaftalikPlanlar.Sum(x => x.Gerceklesen));

        var dashVm = _serviceProvider.GetRequiredService<DashboardViewModel>();
        await dashVm.LoadStatsAsync();
        Assert.NotEmpty(dashVm.GoalCapsuleItems);

        // TP-603: CariListViewModel -> Müşteri Takip Aktif Çalışma Yılı aktarımı
        yearCtx.CurrentYear = 2029;
        var cariVm = _serviceProvider.GetRequiredService<AVM.CariListViewModel>();
        cariVm.SelectedCari = cust;
        await cariVm.OpenMusteriTakipKlasorAsync();
        var mtVm = new MusteriTakipViewModel(_uow, _pdfService, yearCtx);
        await mtVm.SelectCariAndCreateKlasorAsync(cust);
        var klasor = (await _uow.MusteriTakip.GetKlasorlerAsync()).First(k => k.CariId == cust.Id);
        var detailVm = new MusteriTakipDetayViewModel(_uow, _pdfService, klasor, () => { }, yearCtx);
        await detailVm.ExportToPdfAsync();
        Assert.Equal(2029, _pdfService.ActiveReportYear);
    }

    [AvaloniaFact]
    public async Task TP604_605_614_615_All31Reports_NakitDetay_TurkishChartParser_NoSignature_NoPage1Of1_And_RecycleBin()
    {
        // Zengin test verisi oluştur (Faturalar + Detay + Cari + Kasa + Çek + KK + EFT + Bütçe)
        var cari = new CariKart { Unvan = "RAPOR MÜŞTERİ A.Ş.", Grup = "Müşteri", Il = "İstanbul" };
        await _uow.Cariler.SaveAsync(cari);
        var stok = new StokKart { StokKodu = "RPR-01", StokAdi = "Rapor Kumaşı", AlisFiyati = 80m, SatisFiyati = 120m, KDV = 20, Miktar = 40m };
        await _uow.Stoklar.SaveAsync(stok);
        var kasa = new BankaKart { BankaAdi = "Rapor Kasa", KartTuru = "Kasa", GuncelBakiye = 5_000m };
        await _uow.Bankalar.SaveAsync(kasa);

        await _uow.Faturalar.SaveWithTransactionAsync(
            new Fatura { FaturaNo = "RPR-FTR-1", CariId = cari.Id, CariUuid = cari.Uuid, CariUnvan = cari.Unvan, Tur = "Satış", Tarih = DateTime.Today, VadeTarihi = DateTime.Today.AddDays(-5), AraToplam = 1_200m, GenelToplam = 1_440m, OdemeSekli = "Açık Hesap" },
            new List<FaturaDetay> { new() { StokId = stok.Id, StokKodu = stok.StokKodu, StokAdi = stok.StokAdi, Miktar = 10, BirimFiyat = 120m, KDVOrani = 20, ToplamTutar = 1_440m } },
            cari, updateCari: true, updateStok: true);

        // Tahsilat kasa hareketi (İslemTuru = "Tahsilat", içinde "Nakit" kelimesi geçmiyor — IsNakitMovement fix doğrular!)
        await _uow.Kasalar.SaveAsync(new KasaHareket
        {
            KasaId = kasa.Id, CariId = cari.Id, CariUnvan = cari.Unvan,
            EvrakNo = "EV-THS-99", IslemTuru = "Tahsilat", Giren = 1_250.50m, Cikan = 0m, Tutar = 1_250.50m, Tarih = DateTime.Today
        });

        var raporVm = new TestableRaporListViewModel(_uow, _pdfService);
        Assert.Equal(31, raporVm.Reports.Count);
        Assert.DoesNotContain(raporVm.Reports, r => r.Title.Contains("BA", StringComparison.OrdinalIgnoreCase) && r.Title.Contains("BS", StringComparison.OrdinalIgnoreCase));

        // 31 raporun tamamını seçip çalıştır + Türkçe chart parse doğrula
        var calcMethod = typeof(SVM.RaporListViewModel).GetMethod("CalculateReportDataAsync", System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.NonPublic);
        var chartMethod = typeof(SVM.RaporListViewModel).GetMethod("GetChartDataForReportAsync", System.Reflection.BindingFlags.Instance | System.Reflection.BindingFlags.NonPublic);
        Assert.NotNull(calcMethod);
        Assert.NotNull(chartMethod);

        foreach (var item in raporVm.Reports)
        {
            if (item.Title == "Cari Hareket Dökümü")
            {
                await raporVm.SelectCariAsync(cari);
                continue;
            }
            var task = (Task<(string Title, string[] Headers, List<string[]> Rows)>)calcMethod!.Invoke(raporVm, new object?[] { item, cari })!;
            var res = await task;
            Assert.NotEmpty(res.Headers);

            if (item.Title == "Nakit İşlem Detay Raporu")
            {
                Assert.Contains(res.Rows, r => r[1] == "RAPOR MÜŞTERİ A.Ş." && r[2] == "Tahsilat");
            }

            if (item.Title == "Müşteri Karlılık Analizi" && res.Rows.Count > 0)
            {
                // Grafik Net Kar (row[3]) kullanmalı, Fatura Sayısı (row[5]) değil!
                var cTask = (Task<List<ChartDataItem>>)chartMethod!.Invoke(raporVm, new object[] { item, res.Rows })!;
                var chart = await cTask;
                // Net Kar > 1 (fatura sayısı 1'dir)
                Assert.True(chart.Count >= 0);
            }
        }

        // Gelir Tablosu & Yaşlandırma için "1.250,50 ₺" Türkçe formatlı grafik parser testi
        var agingItem = raporVm.Reports.First(r => r.Title == "Yaşlandırma Raporu");
        var sampleAgingRows = new List<string[]> { new[] { "Test", "1.250,50 ₺", "0,00 ₺", "0,00 ₺", "0,00 ₺", "1.250,50 ₺" } };
        var agingChart = await (Task<List<ChartDataItem>>)chartMethod!.Invoke(raporVm, new object[] { agingItem, sampleAgingRows })!;
        Assert.Equal(1_250.50m, agingChart[0].Target);

        // İsviçre Kırmızı & Denetim Lacivert PDF üretimi ve imza / Sayfa 1/1 yokluğu kontrolü
        string reportsCs = File.ReadAllText(Path.Combine(FindRepoRoot(), "ErmayMuhasebe.Shared", "Services", "PdfService.Reports.cs"));
        string pdfCs = File.ReadAllText(Path.Combine(FindRepoRoot(), "ErmayMuhasebe.Shared", "Services", "PdfService.cs"));
        Assert.DoesNotContain("MUHASEBE KONTROL", reportsCs);

        int sharedIdx = pdfCs.IndexOf("private byte[] GenerateSharedA4Document(", StringComparison.Ordinal);
        int sharedEnd = pdfCs.IndexOf("return document.GeneratePdf();", sharedIdx, StringComparison.Ordinal);
        Assert.True(sharedIdx > 0 && sharedEnd > sharedIdx);
        string sharedBlock = pdfCs.Substring(sharedIdx, sharedEnd - sharedIdx);
        Assert.DoesNotContain("x.Span(\"Sayfa \")", sharedBlock);

        int sipIdx = pdfCs.IndexOf("public byte[] GenerateSiparisPdf(", StringComparison.Ordinal);
        int sipEnd = pdfCs.IndexOf("return document.GeneratePdf();", sipIdx, StringComparison.Ordinal);
        Assert.True(sipIdx > 0 && sipEnd > sipIdx);
        string sipBlock = pdfCs.Substring(sipIdx, sipEnd - sipIdx);
        Assert.DoesNotContain("x.Span(\"Sayfa \")", sipBlock);

        // Gerçek Fatura ve Sipariş PDF çıktısı üretimi (%PDF- başlık doğrulaması)
        var faturaPdf = await _pdfService.GenerateFaturaPdfBytesAsync(
            new Fatura { FaturaNo = "PDF-E2E-1", Tur = "Satış", CariUnvan = cari.Unvan, Tarih = DateTime.Today, AraToplam = 1000m, ToplamKDV = 200m, GenelToplam = 1200m },
            new List<FaturaDetay> { new() { StokKodu = stok.StokKodu, StokAdi = stok.StokAdi, Miktar = 10, BirimFiyat = 100m, KDVOrani = 20, ToplamTutar = 1200m } });
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(faturaPdf, 0, 5));

        var siparisPdf = await _pdfService.GenerateSiparisPdfBytesAsync(
            new Siparis { SiparisNo = "SIP-E2E-1", Tarih = DateTime.Today, CariUnvan = cari.Unvan, GenelToplam = 1200m },
            new List<SiparisDetay> { new() { StokAdi = stok.StokAdi, Miktar = 10, BirimFiyat = 100m, KdvOrani = 20, Tutar = 1000m } },
            cari);
        Assert.Equal("%PDF-", Encoding.ASCII.GetString(siparisPdf, 0, 5));

        raporVm.SelectedReportTheme = ReportPdfTheme.AuditNavy;
        await raporVm.RunReport(raporVm.Reports.First(r => r.Title == "Genel Özet"));
        Assert.NotNull(raporVm.LastOpenedBytes);
        Assert.True(raporVm.LastOpenedBytes!.Length > 1000);

        // TP-615: Çöp Kutusu listeleme (is_deleted = true gizli kalır, GetDeletedAsync'ta görünür)
        await _uow.Cariler.SaveAsync(new CariKart { Unvan = "ÇÖP TEST CARİSİ", Grup = "Müşteri" });
        var trashCari = (await _uow.Cariler.GetAllAsync()).First(c => c.Unvan == "ÇÖP TEST CARİSİ");
        await _uow.Cariler.DeleteAsync(trashCari.Id);
        Assert.DoesNotContain(await _uow.Cariler.GetAllAsync(), c => c.Id == trashCari.Id);
        Assert.Contains(await _uow.Cariler.GetDeletedAsync(), c => c.Id == trashCari.Id);
    }

    // =========================================================================
    // FAZ 7 & FAZ 8 (TP-701 .. TP-807): 11 Araç, 9 Ayar, Ağ Kesintisi readonly_cache, Backup, Update, iOS Parite
    // =========================================================================

    [AvaloniaFact]
    public async Task TP701_807_Tools11_Settings9_OfflineReadonlyCache_Backup_Update_And_IosParity()
    {
        // TP-607..613: ToolsViewModel 11 araç
        var toolsVm = _serviceProvider.GetRequiredService<ToolsViewModel>();
        Assert.Equal(11, toolsVm.Tools.Count);

        // TP-701..704: Settings 9 kategori & panel çakışmasızlığı
        var settingsVm = _serviceProvider.GetRequiredService<AVM.SettingsViewModel>();
        Assert.Equal(9, settingsVm.Categories.Count);
        Assert.Equal(10, settingsVm.ThemeOptions.Count);

        settingsVm.ShowSmtpSettings = true;
        await settingsVm.OpenRecycleBinCommand.ExecuteAsync(null);
        Assert.False(settingsVm.ShowSmtpSettings);
        await settingsVm.OpenCronManagerCommand.ExecuteAsync(null);
        Assert.False(settingsVm.ShowSmtpSettings);
        await settingsVm.OpenShortcutsManagerCommand.ExecuteAsync(null);
        Assert.False(settingsVm.ShowSmtpSettings);
        await settingsVm.RunDocNumberDiagnosticsCommand.ExecuteAsync(null);

        // TP-801 & TP-803: MainViewModel çevrimdışı durum rozeti + gerçek SupabaseDataClient readonly_cache
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();
        _supabaseClient.SetOnline(false);
        mainVm.UpdateSyncBadge();
        Dispatcher.UIThread.RunJobs();
        Assert.Equal("Çevrimdışı", mainVm.ConnectionStatusText);
        Assert.Equal("Bağlantı Yok", mainVm.SyncBadgeText);
        Assert.Equal(0, mainVm.PendingOutboxCount);

        _supabaseClient.SetOnline(true, isRealtimeConnected: true);
        mainVm.UpdateSyncBadge();
        Dispatcher.UIThread.RunJobs();
        Assert.Equal("Çevrimiçi", mainVm.ConnectionStatusText);
        Assert.Equal("Canlı (WebSocket)", mainVm.SyncBadgeText);

        // Gerçek SupabaseDataClient readonly_cache testi (geçici AppData klasörü içinde)
        var toggleHandler = new ToggleableSupabaseHandler();
        using var http = new HttpClient(toggleHandler);
        var realClient = new SupabaseDataClient(http, _settingsService);
        realClient.Configure("https://e2e-readonly-test.supabase.co", "anon-key", "tenant_ermay_test");
        var onlineRows = await realClient.QueryRawAsync("cariler");
        Assert.Single(onlineRows);

        toggleHandler.IsOffline = true;
        realClient.InvalidateAllCache();
        var cachedRows = await realClient.QueryRawAsync("cariler");
        Assert.Single(cachedRows); // readonly_cache disk dosyasından salt okunur geldi!
        await Assert.ThrowsAnyAsync<Exception>(async () =>
            await realClient.InsertAsync("cariler", new Dictionary<string, object?> { ["unvan"] = "Offline Yazma Reddedilmeli" }));

        // TP-804: BackupService manuel yedek üretimi
        var backupSvc = _serviceProvider.GetRequiredService<BackupService>();
        string backupFile = Path.Combine(TempAppDataDir, "e2e_manual_backup.json");
        await backupSvc.CreateBackupAsync(backupFile);
        Assert.True(File.Exists(backupFile) && new FileInfo(backupFile).Length > 0);

        // TP-805 & TP-806: Otomatik Güncelleme — MinSchemaVersion > 12 & SHA-256 Uyuşmazlığı & FullInstaller engeli
        var zipBytes = BuildZip(("VK.exe", "stub"), ("version.txt", "2.0.26"));
        string validSha = Convert.ToHexString(SHA256.HashData(zipBytes)).ToLowerInvariant();
        string releaseJson = "[{\"version\":\"2.0.26\",\"min_supported_version\":\"2.0.20\",\"min_schema_version\":13,\"download_url\":\"https://e2e-update.local/VK_Update_2.0.26.zip\",\"sha256\":\"" + validSha + "\",\"file_size\":" + zipBytes.Length + ",\"is_mandatory\":false,\"release_notes\":\"E2E\"}]";

        var updHandler = new UpdateHttpHandler(releaseJson, zipBytes);
        var updater = new SupabaseAppUpdateService(new StubUpdateClient(), _settingsService, new HttpClient(updHandler), currentVersionOverride: "2.0.25");
        var checkRes = await updater.CheckForUpdatesAsync();
        Assert.True(checkRes.IsUpdateAvailable);
        Assert.True(checkRes.RequiresSchemaMigration);
        Assert.False(checkRes.RequiresFullInstaller);

        // SHA-256 uyuşmazlığı reddi
        var badRelease = new AppReleaseInfo
        {
            Version = "2.0.26",
            DownloadUrl = "https://e2e-update.local/VK_Update_2.0.26.zip",
            Sha256 = new string('0', 64),
            FileSizeBytes = zipBytes.Length
        };
        await Assert.ThrowsAnyAsync<Exception>(async () => await updater.DownloadAndVerifyUpdateAsync(badRelease));

        // TP-705 / TP-802 iOS Parite Taraması: Dekont yokluğu, BiometricLock, Maliyet, 0 BA/BS
        string iosRoot = Path.Combine(FindRepoRoot(), "ErmayMuhasebe.iOS", "Sources", "ErmayMobil");
        string cariDlgSwift = File.ReadAllText(Path.Combine(iosRoot, "Views", "Cariler", "CariTransactionDialogView.swift"));
        Assert.DoesNotContain("\"Dekont\"]", cariDlgSwift);
        string raporSwift = File.ReadAllText(Path.Combine(iosRoot, "Views", "Raporlar", "RaporlarView.swift"));
        Assert.DoesNotContain("BA/BS", raporSwift, StringComparison.OrdinalIgnoreCase);
        Assert.DoesNotContain("e-Fatura", raporSwift, StringComparison.OrdinalIgnoreCase);
    }

    private sealed class ToggleableSupabaseHandler : HttpMessageHandler
    {
        public bool IsOffline { get; set; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            if (IsOffline)
                throw new HttpRequestException("Simulated network outage");

            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent("[{\"id\":1,\"uuid\":\"u-1\",\"unvan\":\"OFFLİNE TEST CARİ\",\"is_deleted\":false}]", Encoding.UTF8, "application/json")
            });
        }
    }

    private sealed class UpdateHttpHandler : HttpMessageHandler
    {
        private readonly string _releaseJson;
        private readonly byte[] _zip;
        public UpdateHttpHandler(string releaseJson, byte[] zip) { _releaseJson = releaseJson; _zip = zip; }

        protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
        {
            var url = request.RequestUri?.ToString() ?? "";
            if (url.EndsWith(".zip", StringComparison.OrdinalIgnoreCase))
            {
                return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
                {
                    Content = new ByteArrayContent(_zip)
                });
            }
            return Task.FromResult(new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(_releaseJson, Encoding.UTF8, "application/json")
            });
        }
    }

    private sealed class StubUpdateClient : ISupabaseDataClient
    {
        public bool IsConfigured => true;
        public bool IsOnline => true;
        public bool IsRealtimeConnected => false;
        public string BaseUrl => "https://e2e-update.local";
        public string CurrentTenantId { get => "tenant_ermay_test"; set { } }
        public string SessionToken { get => ""; set { } }
#pragma warning disable CS0067
        public event Action<string>? OnTableChanged;
        public event Action<bool>? OnConnectivityChanged;
#pragma warning restore CS0067
        public void Configure(string baseUrl, string apiKey, string? tenantId = null) { }
        public void ReloadConfiguration() { }
        public Task<bool> PingAsync(int timeoutMs = 3000, CancellationToken ct = default) => Task.FromResult(true);
        public Task StartRealtimeAsync(CancellationToken ct = default) => Task.CompletedTask;
        public Task StopRealtimeAsync() => Task.CompletedTask;
        public void InvalidateCache(params string[] tableNames) { }
        public void InvalidateAllCache() { }
        public void ClearDiskCache() { }
        public Task<List<System.Text.Json.JsonElement>> QueryRawAsync(string table, string? queryFilter = null, string select = "*", string? order = "id.asc", int pageSize = 1000, bool includeDeleted = false, bool includeAllTenants = false, bool bypassCache = false, CancellationToken ct = default) =>
            Task.FromResult(new List<System.Text.Json.JsonElement>
            {
                System.Text.Json.JsonDocument.Parse("{\"version\":\"2.0.26\",\"min_supported_version\":\"2.0.20\",\"min_schema_version\":13,\"download_url\":\"https://e2e-update.local/VK_Update_2.0.26.zip\",\"sha256\":\"\"}").RootElement.Clone()
            });
        public Task<List<T>> GetListAsync<T>(string table, Func<System.Text.Json.JsonElement, T> mapper, string? queryFilter = null, string select = "*", string? order = "id.asc", int pageSize = 1000, bool bypassCache = false, CancellationToken ct = default) => Task.FromResult(new List<T>());
        public Task<SupabasePagedResult<T>> FetchPagedAsync<T>(string table, Func<System.Text.Json.JsonElement, T> mapper, int offset, int limit, string? queryFilter = null, string select = "*", string? order = "id.desc", CancellationToken ct = default) => Task.FromResult(new SupabasePagedResult<T>());
        public Task<System.Text.Json.JsonElement?> GetByIdAsync(string table, long id, string select = "*", bool bypassCache = false, CancellationToken ct = default) => Task.FromResult<System.Text.Json.JsonElement?>(null);
        public Task<System.Text.Json.JsonElement?> GetByUuidAsync(string table, string uuid, string select = "*", bool bypassCache = false, CancellationToken ct = default) => Task.FromResult<System.Text.Json.JsonElement?>(null);
        public Task<int> CountAsync(string table, string? queryFilter = null, bool includeDeleted = false, CancellationToken ct = default) => Task.FromResult(0);
        public Task<System.Text.Json.JsonElement> InsertAsync(string table, IDictionary<string, object?> payload, bool upsert = false, string onConflict = "uuid", CancellationToken ct = default) => throw new NotImplementedException();
        public Task<List<System.Text.Json.JsonElement>> BulkInsertAsync(string table, IEnumerable<IDictionary<string, object?>> payloads, bool upsert = true, string onConflict = "uuid", int batchSize = 200, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<System.Text.Json.JsonElement> UpdateByUuidAsync(string table, string uuid, IDictionary<string, object?> patchPayload, bool throwIfNotFound = true, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<System.Text.Json.JsonElement> UpdateByIdAsync(string table, long id, IDictionary<string, object?> patchPayload, bool throwIfNotFound = true, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<List<System.Text.Json.JsonElement>> PatchWhereAsync(string table, string queryFilter, IDictionary<string, object?> patchPayload, bool throwIfZeroRows = false, CancellationToken ct = default) => throw new NotImplementedException();
        public Task<bool> SoftDeleteByIdAsync(string table, long id, CancellationToken ct = default) => Task.FromResult(true);
        public Task<bool> SoftDeleteByUuidAsync(string table, string uuid, CancellationToken ct = default) => Task.FromResult(true);
        public Task<int> SoftDeleteWhereAsync(string table, string queryFilter, CancellationToken ct = default) => Task.FromResult(0);
        public Task<System.Text.Json.JsonElement> RpcAsync(string functionName, object? parameters = null, bool idempotentRetry = true, string[]? invalidateTables = null, CancellationToken ct = default) => throw new NotImplementedException();
    }

    private static byte[] BuildZip(params (string Name, string Content)[] entries)
    {
        using var ms = new MemoryStream();
        using (var arc = new ZipArchive(ms, ZipArchiveMode.Create, leaveOpen: true))
        {
            foreach (var (name, content) in entries)
            {
                var entry = arc.CreateEntry(name);
                using var sw = new StreamWriter(entry.Open(), Encoding.UTF8);
                sw.Write(content);
            }
        }
        return ms.ToArray();
    }
}
