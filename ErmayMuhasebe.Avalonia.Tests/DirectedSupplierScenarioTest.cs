using System;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Threading.Tasks;
using Avalonia.Headless.XUnit;
using ErmayMuhasebe.Avalonia.Converters;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories.DataProviders;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using Xunit;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;

namespace ErmayMuhasebe.Avalonia.Tests;

public class DirectedSupplierScenarioTest : HeadlessTestBase
{
    [Fact]
    public async Task Test_SaveTransactionWithDirectedSupplier()
    {
        var finansService = _serviceProvider.GetRequiredService<IFinansService>();

        // 1. Create Customer and Supplier
        var customer = new CariKart { Unvan = "MÜŞTERİ ALİ", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var supplier = new CariKart { Unvan = "TEDARİKÇİ VELİ", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        var kasa = new BankaKart { BankaAdi = "Merkez Kasa", KartTuru = "Kasa", GuncelBakiye = 10000 };
        await _uow.Bankalar.SaveAsync(kasa);

        // 2. Perform Transaction: Tahsilat from Customer, directed to Supplier
        var request = new FinancialTransactionRequest
        {
            Cari = customer,
            TransactionType = "Tahsilat",
            Amount = 4400,
            Method = "Kredi Kartı",
            Description = "Test Tahsilat Ciro",
            Date = DateTime.Now,
            SelectedKasaOrBanka = kasa,
            DirectedSupplier = supplier,
            YonlendirmeTarihi = DateTime.Now,
            BankaAdi = "Garanti",
            KartHesapNo = "1234",
            OnayDekontNo = "TEST-ONAY-1"
        };

        bool ok = await finansService.SaveTransactionAsync(request);
        Assert.True(ok, "SaveTransactionAsync failed!");

        // 3. Inspect Movements
        var custMoves = await _uow.Cariler.GetHareketlerAsync(customer.Id);
        var supMoves = await _uow.Cariler.GetHareketlerAsync(supplier.Id);

        Console.WriteLine($"[TEST RESULT] Customer Move Count: {custMoves.Count}");
        foreach (var m in custMoves)
            Console.WriteLine($"  CustMove: ID={m.Id}, CariId={m.CariId}, Borc={m.Borc}, Alacak={m.Alacak}, Islem={m.IslemTuru}, Yonl={m.YonlendirilenCariId}");

        Console.WriteLine($"[TEST RESULT] Supplier Move Count: {supMoves.Count}");
        foreach (var m in supMoves)
            Console.WriteLine($"  SupMove: ID={m.Id}, CariId={m.CariId}, Borc={m.Borc}, Alacak={m.Alacak}, Islem={m.IslemTuru}, Yonl={m.YonlendirilenCariId}");

        // Assertions
        Assert.Single(custMoves);
        Assert.Equal(4400, custMoves[0].Alacak);
        Assert.Equal(supplier.Id, custMoves[0].YonlendirilenCariId);

        Assert.Single(supMoves);
        Assert.Equal(4400, supMoves[0].Borc);
        Assert.Equal(customer.Id, supMoves[0].YonlendirilenCariId);
    }

    [AvaloniaFact]
    public async Task Test_DirectedCashTransaction_CreatesDualKasaMovements_AndCleansUpOnDelete()
    {
        var finansService = _serviceProvider.GetRequiredService<IFinansService>();

        var customer = new CariKart { Unvan = "NAKİT MÜŞTERİ", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var supplier = new CariKart { Unvan = "NAKİT TEDARİKÇİ", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        var kasa = new BankaKart { BankaAdi = "VK Kasa", KartTuru = "Kasa", GuncelBakiye = 0m };
        await _uow.Bankalar.SaveAsync(kasa);

        var request = new FinancialTransactionRequest
        {
            Cari = customer,
            DirectedSupplier = supplier,
            TransactionType = "Tahsilat",
            Method = "Nakit",
            Amount = 5000m,
            Description = "Elden ciro",
            Date = DateTime.Now,
            SelectedKasaOrBanka = kasa,
            YonlendirmeTarihi = DateTime.Now
        };

        Assert.True(await finansService.SaveTransactionAsync(request));

        var kasaHareketler = await _uow.Kasalar.GetHareketlerAsync(kasa.Id);
        Assert.Equal(2, kasaHareketler.Count);

        var giris = Assert.Single(kasaHareketler, k => k.Giren > 0);
        Assert.Equal(5000m, giris.Giren);
        Assert.Equal(0m, giris.Cikan);
        Assert.Equal(customer.Id, giris.CariId);
        Assert.Equal(supplier.Id, giris.YonlendirilenCariId);
        Assert.Equal("Tahsilat", giris.IslemTuru);

        var cikis = Assert.Single(kasaHareketler, k => k.Cikan > 0);
        Assert.Equal(0m, cikis.Giren);
        Assert.Equal(5000m, cikis.Cikan);
        Assert.Equal(supplier.Id, cikis.CariId);
        Assert.Equal(customer.Id, cikis.YonlendirilenCariId);
        Assert.Equal("Ödeme (Yönlendirme)", cikis.IslemTuru);

        Assert.Equal(0m, kasaHareketler.Sum(k => k.Giren - k.Cikan));

        var custMoves = await _uow.Cariler.GetHareketlerAsync(customer.Id);
        var supMoves = await _uow.Cariler.GetHareketlerAsync(supplier.Id);
        Assert.Single(custMoves);
        Assert.Equal(5000m, custMoves[0].Alacak);
        Assert.Single(supMoves);
        Assert.Equal(5000m, supMoves[0].Borc);

        Assert.True(await finansService.DeleteTransactionAsync(custMoves[0]));
        Assert.Empty(await _uow.Kasalar.GetHareketlerAsync(kasa.Id));
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(customer.Id));
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(supplier.Id));
    }

    [AvaloniaFact]
    public async Task Test_DirectedCek_SetsTedarikcideStatus_CreatesSupplierCariHareket_AndPreservesSelectionFromCariDialog()
    {
        var customer = new CariKart { Unvan = "ÇEK MÜŞTERİ", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var supplier = new CariKart { Unvan = "ÇEK TEDARİKÇİ", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        var cariVm = _serviceProvider.GetRequiredService<AVM.CariListViewModel>();
        cariVm.SelectedCari = customer;
        cariVm.OpenTransactionDialog("Tahsilat");
        Assert.False(cariVm.IsDekontTransaction);
        Assert.Equal("Nakit", cariVm.TransactionMethod);

        cariVm.TransactionAmount = 3000m;
        cariVm.KkYonlendirilenTedarikciId = supplier.Id;
        cariVm.KkYonlendirilenTedarikci = supplier.Unvan ?? string.Empty;
        cariVm.TransactionMethod = "Çek";

        Assert.True(cariVm.CheckHelper.IsEditFormVisible);
        Assert.Equal(supplier.Id, cariVm.CheckHelper.EditYonlendirilenCariId);
        Assert.Equal(supplier.Unvan, cariVm.CheckHelper.EditYonlendirilenCariUnvan);

        cariVm.CheckHelper.EditBanka = "Akbank";
        cariVm.CheckHelper.EditSeriNo = "CHK-2026-99";
        await cariVm.CheckHelper.SaveCekAsync();

        var cekler = await _uow.Cekler.GetAllAsync();
        var cek = Assert.Single(cekler, c => c.SeriNo == "CHK-2026-99");
        Assert.Equal("Tedarikçide", cek.Durum);
        Assert.Equal(supplier.Id, cek.YonlendirilenCariId);
        Assert.Equal("Tedarikçide", CekDurumToTextConverter.Instance.Convert(cek, typeof(string), null, CultureInfo.CurrentCulture));

        var custMoves = await _uow.Cariler.GetHareketlerAsync(customer.Id);
        var supMoves = await _uow.Cariler.GetHareketlerAsync(supplier.Id);
        Assert.Single(custMoves);
        Assert.Equal(3000m, custMoves[0].Alacak);
        Assert.Equal(supplier.Id, custMoves[0].YonlendirilenCariId);

        Assert.Single(supMoves);
        Assert.Equal(3000m, supMoves[0].Borc);
        Assert.Equal("Çek Cirosu (Yönlendirme)", supMoves[0].IslemTuru);
        Assert.Equal(customer.Id, supMoves[0].YonlendirilenCariId);
    }

    [AvaloniaFact]
    public async Task Test_TransactionDialog_HasNoDekontMethod_AndAlacakBorcStillWork()
    {
        var xamlPath = Path.GetFullPath(Path.Combine(AppContext.BaseDirectory, "..", "..", "..", "..", "ErmayMuhasebe.Avalonia", "ErmayMuhasebe.Avalonia", "Views", "TransactionDialog.axaml"));
        if (!File.Exists(xamlPath))
        {
            xamlPath = @"E:\avalonia yedek\ermaymuhasebe\ErmayMuhasebe.Avalonia\ErmayMuhasebe.Avalonia\Views\TransactionDialog.axaml";
        }
        string xaml = File.ReadAllText(xamlPath);
        Assert.DoesNotContain("<sys:String>Dekont</sys:String>", xaml, StringComparison.OrdinalIgnoreCase);

        var customer = new CariKart { Unvan = "DEKONT TEST CARİ", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var cariVm = _serviceProvider.GetRequiredService<AVM.CariListViewModel>();
        cariVm.SelectedCari = customer;

        cariVm.OpenTransactionDialog("Tahsilat");
        Assert.False(cariVm.IsDekontTransaction);
        Assert.Equal("Nakit", cariVm.TransactionMethod);

        cariVm.OpenTransactionDialog("Ödeme");
        Assert.False(cariVm.IsDekontTransaction);
        Assert.Equal("Nakit", cariVm.TransactionMethod);

        cariVm.OpenTransactionDialog("Alacak Dekontu");
        Assert.True(cariVm.IsDekontTransaction);

        cariVm.OpenTransactionDialog("Borç Dekontu");
        Assert.True(cariVm.IsDekontTransaction);
    }

    [AvaloniaFact]
    public async Task Test_FinansDashboard_LiveStats_IncludesSameDayDirectedAndFifoClosure()
    {
        var finansService = _serviceProvider.GetRequiredService<IFinansService>();

        var customer = new CariKart { Unvan = "DASHBOARD MÜŞTERİ", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var supplier = new CariKart { Unvan = "DASHBOARD TEDARİKÇİ", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        var supplierInvoiceVendor = new CariKart { Unvan = "FATURA TEDARİKÇİ", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplierInvoiceVendor);

        var kasa = new BankaKart { BankaAdi = "Dashboard Kasa", KartTuru = "Kasa", GuncelBakiye = 0 };
        await _uow.Bankalar.SaveAsync(kasa);

        var banka = new BankaKart { BankaAdi = "Dashboard Banka", KartTuru = "Vadesiz", GuncelBakiye = 0 };
        await _uow.Bankalar.SaveAsync(banka);

        // Purchase invoice (Alış Faturası) of 5000 TL on supplierInvoiceVendor, with 2000 TL paid today -> 40% closure
        await _uow.Faturalar.SaveAsync(new Fatura
        {
            FaturaNo = "ALIS-DASH-001",
            CariId = supplierInvoiceVendor.Id,
            CariUnvan = supplierInvoiceVendor.Unvan,
            Tur = "Alış",
            Tarih = DateTime.Today.AddDays(-5).AddHours(10),
            VadeTarihi = DateTime.Today.AddDays(10),
            AraToplam = 5000m,
            GenelToplam = 5000m,
            Odenen = 0m,
            OdemeSekli = "Açık Hesap"
        });

        // Same-day timed transactions (14:30) — previously excluded by DateTime.Today (00:00) end boundary
        var todayTimed = DateTime.Today.AddHours(14).AddMinutes(30);

        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 1000m, Method = "Nakit",
            Description = "Kendi Nakit", Date = todayTimed, SelectedKasaOrBanka = kasa
        }));
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 2000m, Method = "Nakit",
            Description = "Ciro Nakit", Date = todayTimed, SelectedKasaOrBanka = kasa,
            DirectedSupplier = supplier, YonlendirmeTarihi = todayTimed
        }));

        // Payment toward purchase invoice vendor (EFT Odeme) -> closes 2000 of 5000 = 40%
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = supplierInvoiceVendor, TransactionType = "Ödeme", Amount = 2000m, Method = "Nakit",
            Description = "Alış Fatura Kısmi Ödeme", Date = todayTimed, SelectedKasaOrBanka = kasa
        }));

        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 3000m, Method = "Kredi Kartı",
            Description = "Kendi KK", Date = todayTimed, BankaAdi = "Garanti", KartHesapNo = "1111", OnayDekontNo = "KK-1"
        }));
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 4000m, Method = "Kredi Kartı",
            Description = "Ciro KK", Date = todayTimed, DirectedSupplier = supplier, YonlendirmeTarihi = todayTimed,
            BankaAdi = "Garanti", KartHesapNo = "2222", OnayDekontNo = "KK-2"
        }));

        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 1500m, Method = "Havale/EFT",
            Description = "Kendi EFT", Date = todayTimed, SelectedKasaOrBanka = banka,
            BankaAdi = "İş Bankası", KartHesapNo = "TR01", OnayDekontNo = "EFT-1"
        }));
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 2500m, Method = "Havale/EFT",
            Description = "Ciro EFT", Date = todayTimed, DirectedSupplier = supplier, YonlendirmeTarihi = todayTimed,
            BankaAdi = "İş Bankası", KartHesapNo = "TR02", OnayDekontNo = "EFT-2"
        }));

        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 6000m, Method = "Çek",
            Description = "Portföy Çek", Date = todayTimed,
            OnayDekontNo = "CK-PORTFOY-1", BankaAdi = "Akbank"
        }));
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 7000m, Method = "Çek",
            Description = "Ciro Çek", Date = todayTimed,
            OnayDekontNo = "CK-CIRO-1", BankaAdi = "Akbank",
            DirectedSupplier = supplier, YonlendirmeTarihi = todayTimed
        }));

        var dashVm = _serviceProvider.GetRequiredService<AVM.FinansDashboardViewModel>();
        await dashVm.LoadFinansStatsAsync();

        // Own cash collection (Giren > 0 and non-redirected): 1000m (directed 2000m goes to YonlendirilenNakit; Odeme is outgoing)
        Assert.Equal(1000m, dashVm.KendiNakit);
        Assert.Equal(2000m, dashVm.YonlendirilenNakit);
        Assert.Equal(3000m, dashVm.KendiKK);
        Assert.Equal(4000m, dashVm.YonlendirilenKK);
        Assert.Equal(1500m, dashVm.KendiEFT);
        Assert.Equal(2500m, dashVm.YonlendirilenEFT);
        Assert.Equal(6000m, dashVm.KendiCek);
        Assert.Equal(7000m, dashVm.YonlendirilenCek);

        // FIFO invoice closure
        Assert.Equal(5000m, dashVm.AlisFaturaToplam);
        Assert.Equal(2000m, dashVm.AlisFaturaOdenen);
        Assert.Equal(3000m, dashVm.AlisFaturaKalan);
        Assert.Equal(40.0, dashVm.AlisFaturaKapatmaOrani, 1);

        // 30-day projection includes portfolio check (6000) and excludes redirected check (7000)
        Assert.Contains(dashVm.GelecekHareketiListesi, g => g.Tutar == 6000m);
        Assert.DoesNotContain(dashVm.GelecekHareketiListesi, g => g.Tutar == 7000m);

        // Trend charts support Daily/Weekly/Monthly/Yearly and compute real Redirected amounts
        foreach (var p in new[] { "Daily", "Weekly", "Monthly", "Yearly" })
        {
            var pts = await _uow.GetFinanceTrendAsync(p);
            Assert.NotEmpty(pts);
            Assert.True(pts.Sum(x => x.Redirected) > 0m, $"Period {p} should report redirected amounts.");
        }
    }

    [AvaloniaFact]
    public async Task Test_Cari_EditAndDeleteTransaction_SyncsWithFinansAndCleansUp()
    {
        var finansService = _serviceProvider.GetRequiredService<IFinansService>();

        var customer = new CariKart { Unvan = "EDIT CARİ MÜŞTERİ", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var supplier = new CariKart { Unvan = "EDIT CARİ TEDARİKÇİ", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        var kasa = new BankaKart { BankaAdi = "Edit Test Kasa", KartTuru = "Kasa", GuncelBakiye = 0 };
        await _uow.Bankalar.SaveAsync(kasa);

        var banka = new BankaKart { BankaAdi = "Edit Test Banka", KartTuru = "Vadesiz", GuncelBakiye = 0 };
        await _uow.Bankalar.SaveAsync(banka);

        var cariVm = _serviceProvider.GetRequiredService<AVM.CariListViewModel>();
        await cariVm.LoadCarilerAsync();
        cariVm.SelectedCari = customer;

        // 1. Save directed Nakit (1000) via CariListViewModel, edit via EditTransactionAsync -> 1500, then delete
        cariVm.OpenTransactionDialog("Tahsilat");
        cariVm.TransactionMethod = "Nakit";
        cariVm.TransactionAmount = 1000m;
        cariVm.SelectedKasaForTransaction = kasa;
        cariVm.KkYonlendirilenTedarikciId = supplier.Id;
        cariVm.KkYonlendirilenTedarikci = supplier.Unvan;
        cariVm.TransactionDescription = "İlk Nakit Yönlendirme";
        await cariVm.SaveTransactionAsync();

        var custMoves = (await _uow.Cariler.GetHareketlerAsync(customer.Id)).Where(h => !h.IsDeleted).ToList();
        Assert.Single(custMoves);

        // Also test opening edit from the supplier's directed row!
        cariVm.SelectedCari = supplier;
        var supMoves = (await _uow.Cariler.GetHareketlerAsync(supplier.Id)).Where(h => !h.IsDeleted).ToList();
        var supNakitMove = Assert.Single(supMoves);
        cariVm.SelectedHareket = supNakitMove;
        await cariVm.EditTransactionAsync();

        Assert.True(cariVm.IsTransactionDialogVisible);
        Assert.Equal("Nakit", cariVm.TransactionMethod);
        Assert.Equal(1000m, cariVm.TransactionAmount);
        Assert.Equal(supplier.Id, cariVm.KkYonlendirilenTedarikciId);

        cariVm.TransactionAmount = 1500m;
        await cariVm.SaveTransactionAsync();

        custMoves = (await _uow.Cariler.GetHareketlerAsync(customer.Id)).Where(h => !h.IsDeleted).ToList();
        supMoves = (await _uow.Cariler.GetHareketlerAsync(supplier.Id)).Where(h => !h.IsDeleted).ToList();
        Assert.Equal(1500m, Assert.Single(custMoves).Alacak);
        Assert.Equal(1500m, Assert.Single(supMoves).Borc);

        var kasaMoves = (await _uow.Kasalar.GetHareketlerAsync(kasa.Id)).Where(k => !k.IsDeleted).ToList();
        Assert.Equal(2, kasaMoves.Count);
        Assert.Equal(1500m, kasaMoves.Single(k => k.Giren > 0).Giren);
        Assert.Equal(1500m, kasaMoves.Single(k => k.Cikan > 0).Cikan);

        Assert.True(await finansService.DeleteTransactionAsync(custMoves[0]));
        Assert.DoesNotContain(await _uow.Cariler.GetHareketlerAsync(customer.Id), h => !h.IsDeleted);
        Assert.DoesNotContain(await _uow.Cariler.GetHareketlerAsync(supplier.Id), h => !h.IsDeleted);
        Assert.DoesNotContain(await _uow.Kasalar.GetHareketlerAsync(kasa.Id), k => !k.IsDeleted);

        // 2. Kredi Kartı edit via CariListViewModel (2200 -> 2750): must update/replace single KK row
        cariVm.SelectedCari = customer;
        cariVm.OpenTransactionDialog("Tahsilat");
        cariVm.TransactionMethod = "Kredi Kartı";
        cariVm.TransactionAmount = 2200m;
        cariVm.KkBanka = "Akbank";
        cariVm.KkKartNo = "4321";
        cariVm.KkOnayKodu = "ONAY-KK-1";
        await cariVm.SaveTransactionAsync();

        var kkMove = Assert.Single(await _uow.Cariler.GetHareketlerAsync(customer.Id), h => !h.IsDeleted);
        cariVm.SelectedHareket = kkMove;
        await cariVm.EditTransactionAsync();
        Assert.Equal("Kredi Kartı", cariVm.TransactionMethod);
        Assert.Equal("Akbank", cariVm.KkBanka);
        Assert.Equal("ONAY-KK-1", cariVm.KkOnayKodu);

        cariVm.TransactionAmount = 2750m;
        await cariVm.SaveTransactionAsync();

        var kkItems = await _uow.KrediKartlari.GetAllAsync();
        Assert.Equal(2750m, Assert.Single(kkItems, x => !x.IsDeleted && x.MusteriId == customer.Id).Tutar);

        // 3. Havale/EFT edit via CariListViewModel (3300 -> 3850): must update/replace single EFT row
        cariVm.OpenTransactionDialog("Tahsilat");
        cariVm.TransactionMethod = "Havale/EFT";
        cariVm.TransactionAmount = 3300m;
        cariVm.SelectedKasaForTransaction = banka;
        cariVm.KkBanka = "İş Bankası";
        cariVm.KkKartNo = "TR11";
        cariVm.KkOnayKodu = "DEK-1";
        await cariVm.SaveTransactionAsync();

        var eftMove = Assert.Single(await _uow.Cariler.GetHareketlerAsync(customer.Id), h => !h.IsDeleted && h.Alacak == 3300m);
        cariVm.SelectedHareket = eftMove;
        await cariVm.EditTransactionAsync();
        Assert.Equal("Havale/EFT", cariVm.TransactionMethod);
        Assert.Equal("DEK-1", cariVm.KkOnayKodu);

        cariVm.TransactionAmount = 3850m;
        await cariVm.SaveTransactionAsync();

        var eftItems = await _uow.EftIslemleri.GetAllAsync();
        Assert.Equal(3850m, Assert.Single(eftItems, x => !x.IsDeleted && x.MusteriId == customer.Id).Tutar);
    }

    [AvaloniaFact]
    public async Task Test_FinansViewModels_EditAndDelete_SyncsCariMovementsWithoutDuplicates()
    {
        var finansService = _serviceProvider.GetRequiredService<IFinansService>();

        var customer = new CariKart { Unvan = "TERS SYNC MÜŞTERİ", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var supplier = new CariKart { Unvan = "TERS SYNC TEDARİKÇİ", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        var kasa = new BankaKart { BankaAdi = "Ters Sync Kasa", KartTuru = "Kasa", GuncelBakiye = 0 };
        await _uow.Bankalar.SaveAsync(kasa);

        var banka = new BankaKart { BankaAdi = "Ters Sync Banka", KartTuru = "Vadesiz", GuncelBakiye = 0 };
        await _uow.Bankalar.SaveAsync(banka);

        // 1. Directed Nakit created via IFinansService -> edited in KasaDetayViewModel
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 500m, Method = "Nakit",
            Description = "Kasa Ters Sync", Date = DateTime.Now, SelectedKasaOrBanka = kasa,
            DirectedSupplier = supplier, YonlendirmeTarihi = DateTime.Now
        }));

        var kasaVm = _serviceProvider.GetRequiredService<AVM.KasaDetayViewModel>();
        await kasaVm.InitializeAsync(kasa);
        var girisMove = kasaVm.Hareketler.First(h => h.Giren == 500m);
        kasaVm.OpenEditTransactionDialog(girisMove);
        kasaVm.TransactionAmount = 800m;
        await kasaVm.SaveTransactionAsync();

        var kasaRows = (await _uow.Kasalar.GetHareketlerAsync(kasa.Id)).Where(k => !k.IsDeleted).ToList();
        Assert.Equal(800m, kasaRows.Single(k => k.Giren > 0).Giren);
        Assert.Equal(800m, kasaRows.Single(k => k.Cikan > 0).Cikan);

        var custNakit = Assert.Single(await _uow.Cariler.GetHareketlerAsync(customer.Id), h => !h.IsDeleted);
        var supNakit = Assert.Single(await _uow.Cariler.GetHareketlerAsync(supplier.Id), h => !h.IsDeleted);
        Assert.Equal(800m, custNakit.Alacak);
        Assert.Equal(800m, supNakit.Borc);

        // 2. Directed EFT created via IFinansService -> edited & deleted in EFTListViewModel (without -SUP suffix duplicates)
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 1200m, Method = "Havale/EFT",
            Description = "EFT Ters Sync", Date = DateTime.Now, SelectedKasaOrBanka = banka,
            DirectedSupplier = supplier, YonlendirmeTarihi = DateTime.Now,
            BankaAdi = "Garanti", KartHesapNo = "TR55", OnayDekontNo = "EFT-REV-1",
            ExistingEvrakNo = "EFT-REV-EVR-1"
        }));

        var eftVm = _serviceProvider.GetRequiredService<AVM.EFTListViewModel>();
        await eftVm.LoadIslemlerAsync();
        var eftItem = Assert.Single(eftVm.Islemler, x => x.MusteriId == customer.Id);
        eftVm.OpenEditIslemDialog(eftItem);
        eftVm.EditTutar = 1750m;
        await eftVm.SaveIslemAsync();

        var custMovesAfterEftEdit = (await _uow.Cariler.GetHareketlerAsync(customer.Id)).Where(h => !h.IsDeleted).ToList();
        var supMovesAfterEftEdit = (await _uow.Cariler.GetHareketlerAsync(supplier.Id)).Where(h => !h.IsDeleted).ToList();
        Assert.Equal(2, custMovesAfterEftEdit.Count); // Only Kasa (800) + edited EFT (1750)
        Assert.Equal(2, supMovesAfterEftEdit.Count);  // Only Kasa (800) + edited EFT (1750)
        var custEft = Assert.Single(custMovesAfterEftEdit, h => h.EvrakNo == "EFT-REV-EVR-1");
        var supEft = Assert.Single(supMovesAfterEftEdit, h => h.EvrakNo == "EFT-REV-EVR-1");
        Assert.Equal(1750m, custEft.Alacak);
        Assert.Equal(1750m, supEft.Borc);

        await eftVm.DeleteIslemAsync(eftItem);
        Assert.DoesNotContain(await _uow.Cariler.GetHareketlerAsync(customer.Id), h => !h.IsDeleted && h.EvrakNo == "EFT-REV-EVR-1");
        Assert.DoesNotContain(await _uow.Cariler.GetHareketlerAsync(supplier.Id), h => !h.IsDeleted && h.EvrakNo == "EFT-REV-EVR-1");

        // 3. Directed KK created via IFinansService -> edited & deleted in KrediKartiListViewModel
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer, TransactionType = "Tahsilat", Amount = 2400m, Method = "Kredi Kartı",
            Description = "KK Ters Sync", Date = DateTime.Now,
            DirectedSupplier = supplier, YonlendirmeTarihi = DateTime.Now,
            BankaAdi = "Yapı Kredi", KartHesapNo = "9999", OnayDekontNo = "KK-REV-1",
            ExistingEvrakNo = "KK-REV-EVR-1"
        }));

        var kkVm = _serviceProvider.GetRequiredService<AVM.KrediKartiListViewModel>();
        await kkVm.LoadIslemlerAsync();
        var kkItem = Assert.Single(kkVm.Islemler, x => x.MusteriId == customer.Id);
        kkVm.OpenEditIslemDialog(kkItem);
        kkVm.EditTutar = 2900m;
        await kkVm.SaveIslemAsync();

        var custKk = Assert.Single(await _uow.Cariler.GetHareketlerAsync(customer.Id), h => !h.IsDeleted && h.EvrakNo == "KK-REV-EVR-1");
        var supKk = Assert.Single(await _uow.Cariler.GetHareketlerAsync(supplier.Id), h => !h.IsDeleted && h.EvrakNo == "KK-REV-EVR-1");
        Assert.Equal(2900m, custKk.Alacak);
        Assert.Equal(2900m, supKk.Borc);
        Assert.Equal("Tedarikçiye Verildi", kkItem.Durum);

        await kkVm.DeleteIslemAsync(kkItem);
        Assert.DoesNotContain(await _uow.Cariler.GetHareketlerAsync(customer.Id), h => !h.IsDeleted && h.EvrakNo == "KK-REV-EVR-1");
        Assert.DoesNotContain(await _uow.Cariler.GetHareketlerAsync(supplier.Id), h => !h.IsDeleted && h.EvrakNo == "KK-REV-EVR-1");
    }
}
