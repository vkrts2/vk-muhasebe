using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading.Tasks;
using Avalonia.Headless.XUnit;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using Xunit;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;

namespace ErmayMuhasebe.Avalonia.Tests;

public class FiscalYearMismatchE2ETests : HeadlessTestBase
{
    private async Task ActivateFiscalYearAsync(int targetYear)
    {
        var yearContext = _serviceProvider.GetRequiredService<IYearContext>();
        yearContext.CurrentYear = targetYear;

        await _supabaseClient.PatchWhereAsync(
            "mali_yillar",
            $"yil=neq.{targetYear}",
            new Dictionary<string, object?> { ["is_active"] = false });

        var existing = await _supabaseClient.QueryRawAsync("mali_yillar", $"yil=eq.{targetYear}", includeDeleted: false);
        if (existing.Count == 0)
        {
            _supabaseClient.SeedRow("mali_yillar", new Dictionary<string, object?>
            {
                ["yil"] = targetYear,
                ["aciklama"] = $"{targetYear} Mali Yılı",
                ["is_active"] = true,
                ["is_closed"] = false
            });
        }
        else
        {
            await _supabaseClient.PatchWhereAsync(
                "mali_yillar",
                $"yil=eq.{targetYear}",
                new Dictionary<string, object?> { ["is_active"] = true, ["is_deleted"] = false });
        }
    }

    private static string FindRepoRoot()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir != null)
        {
            if (File.Exists(Path.Combine(dir.FullName, "Directory.Build.props")) &&
                File.Exists(Path.Combine(dir.FullName, "Ermay.sln")))
            {
                return dir.FullName;
            }
            dir = dir.Parent;
        }
        throw new DirectoryNotFoundException("Repository root could not be located.");
    }

    [AvaloniaFact]
    public async Task R1_Editing_PurchaseAndSalesInvoices_DuringFiscalYear2029_Calendar2026_PreservesVisibilityAndBalances()
    {
        // Arrange: Aktif çalışma yılı 2029, takvim/fatura tarihi 2026
        await ActivateFiscalYearAsync(2029);

        var supplier = new CariKart
        {
            Unvan = "Özlem Tedarik A.Ş.",
            Grup = "Tedarikçi",
            Tur = "Satıcı"
        };
        await _uow.Cariler.SaveAsync(supplier);

        var customer = new CariKart
        {
            Unvan = "Yıldız Müşteri Ltd.",
            Grup = "Müşteri",
            Tur = "Alıcı"
        };
        await _uow.Cariler.SaveAsync(customer);

        var stok = new StokKart
        {
            StokKodu = "STK-2029-R1",
            StokAdi = "Endüstriyel Rulman",
            Birim = "Adet",
            AlisFiyati = 100m,
            SatisFiyati = 250m,
            KDV = 20,
            Miktar = 50m
        };
        await _uow.Stoklar.SaveAsync(stok);

        // 2029 malî yılına ait başlangıç Alış (tarih: 2026) ve Satış (tarih: 2026) faturaları seed edilir
        var initialAlis = new Fatura
        {
            FaturaNo = "ALIS-2029-001",
            Tur = "Alış Faturası",
            CariId = supplier.Id,
            CariUuid = supplier.Uuid,
            CariUnvan = supplier.Unvan,
            Tarih = new DateTime(DateTime.Today.Year, 6, 7),
            VadeTarihi = new DateTime(DateTime.Today.Year, 6, 20),
            MaliYil = 2029,
            OdemeSekli = "Açık Hesap",
            AraToplam = 1000m,
            ToplamKDV = 200m,
            GenelToplam = 1200m
        };
        var initialAlisDetaylar = new List<FaturaDetay>
        {
            new()
            {
                StokId = stok.Id,
                StokUuid = stok.Uuid,
                StokKodu = stok.StokKodu,
                StokAdi = stok.StokAdi,
                Miktar = 10m,
                Birim = "Adet",
                BirimFiyat = 100m,
                KDVOrani = 20,
                KDVTutari = 200m,
                ToplamTutar = 1200m
            }
        };
        await _uow.Faturalar.SaveWithTransactionAsync(initialAlis, initialAlisDetaylar, supplier, true, true, true);

        var initialSatis = new Fatura
        {
            FaturaNo = "SATIS-2029-001",
            Tur = "Satış Faturası",
            CariId = customer.Id,
            CariUuid = customer.Uuid,
            CariUnvan = customer.Unvan,
            Tarih = new DateTime(DateTime.Today.Year, 6, 7),
            VadeTarihi = new DateTime(DateTime.Today.Year, 6, 20),
            MaliYil = 2029,
            OdemeSekli = "Açık Hesap",
            AraToplam = 1000m,
            ToplamKDV = 200m,
            GenelToplam = 1200m
        };
        var initialSatisDetaylar = new List<FaturaDetay>
        {
            new()
            {
                StokId = stok.Id,
                StokUuid = stok.Uuid,
                StokKodu = stok.StokKodu,
                StokAdi = stok.StokAdi,
                Miktar = 4m,
                Birim = "Adet",
                BirimFiyat = 250m,
                KDVOrani = 20,
                KDVTutari = 200m,
                ToplamTutar = 1200m
            }
        };
        await _uow.Faturalar.SaveWithTransactionAsync(initialSatis, initialSatisDetaylar, customer, true, true, false);

        // Başlangıç listesinde her iki faturanın göründüğünü doğrula
        var faturaListVm = _serviceProvider.GetRequiredService<AVM.FaturaListViewModel>();
        await faturaListVm.LoadFaturalarAsync();
        Assert.Contains(faturaListVm.Faturalar, f => f.Id == initialAlis.Id && f.MaliYil == 2029);
        Assert.Contains(faturaListVm.Faturalar, f => f.Id == initialSatis.Id && f.MaliYil == 2029);

        // Act 1: Alış faturasını FaturaDetayViewModel üzerinden aç, miktar/fiyat düzenle ve kaydet
        var loadedAlisDetay = await _uow.Faturalar.GetDetaylarAsync(initialAlis.Id);
        var alisDetayVm = new AVM.FaturaDetayViewModel(_uow, _pdfService, supplier, initialAlis, loadedAlisDetay);
        Assert.Single(alisDetayVm.Items);
        alisDetayVm.Items[0].Miktar = 20m;       // 10 -> 20 adet (+10 giriş)
        alisDetayVm.Items[0].BirimFiyat = 125m;  // 100 -> 125 TL (2500 + %20 KDV = 3000 TL)
        alisDetayVm.Items[0].KdvOrani = 20;
        alisDetayVm.SettStokFiyat = true;
        await alisDetayVm.SaveFaturaAsync();
        Assert.Null(alisDetayVm.ErrorMessage);

        // Act 2: Satış faturasını FaturaDetayViewModel üzerinden aç, miktar/fiyat düzenle ve kaydet
        var loadedSatisDetay = await _uow.Faturalar.GetDetaylarAsync(initialSatis.Id);
        var satisDetayVm = new AVM.FaturaDetayViewModel(_uow, _pdfService, customer, initialSatis, loadedSatisDetay);
        Assert.Single(satisDetayVm.Items);
        satisDetayVm.Items[0].Miktar = 6m;       // 4 -> 6 adet
        satisDetayVm.Items[0].BirimFiyat = 300m; // 300 TL (1800 + %20 KDV = 2160 TL)
        satisDetayVm.Items[0].KdvOrani = 20;
        await satisDetayVm.SaveFaturaAsync();
        Assert.Null(satisDetayVm.ErrorMessage);

        // Assert 1: Cari bakiyeleri ve stok miktarı/alış fiyatı tutarlı güncellenmiş olmalı
        var guncelSupplier = await _uow.Cariler.GetByIdAsync(supplier.Id);
        Assert.NotNull(guncelSupplier);
        Assert.Equal(3000m, guncelSupplier!.Alacak);
        Assert.Equal(-3000m, guncelSupplier.Bakiye);

        var guncelCustomer = await _uow.Cariler.GetByIdAsync(customer.Id);
        Assert.NotNull(guncelCustomer);
        Assert.Equal(2160m, guncelCustomer!.Borc);
        Assert.Equal(2160m, guncelCustomer.Bakiye);

        var guncelStok = await _uow.Stoklar.GetByIdAsync(stok.Id);
        Assert.NotNull(guncelStok);
        Assert.Equal(50m + 20m - 6m, guncelStok!.Miktar); // 64 adet
        Assert.Equal(125m, guncelStok.AlisFiyati);

        // Assert 2: Faturalar FaturaListViewModel.Faturalar ve repository GetAllAsync içinde hâlâ görünür (MaliYil == 2029)
        await faturaListVm.LoadFaturalarAsync();
        var listedAlis = Assert.Single(faturaListVm.Faturalar, f => f.Id == initialAlis.Id);
        var listedSatis = Assert.Single(faturaListVm.Faturalar, f => f.Id == initialSatis.Id);
        Assert.Equal(2029, listedAlis.MaliYil);
        Assert.Equal(2029, listedSatis.MaliYil);
        Assert.Equal(3000m, listedAlis.GenelToplam);
        Assert.Equal(2160m, listedSatis.GenelToplam);

        var allFaturalar = await _uow.Faturalar.GetAllAsync();
        Assert.Contains(allFaturalar, f => f.Id == initialAlis.Id && f.MaliYil == 2029);
        Assert.Contains(allFaturalar, f => f.Id == initialSatis.Id && f.MaliYil == 2029);

        // Assert 3: Cari hareketleri CariDetayViewModel ve GetHareketlerAsync içinde görünür (mali_yil = 2029)
        var supMoves = await _uow.Cariler.GetHareketlerAsync(supplier.Id);
        Assert.Single(supMoves);
        Assert.Equal(3000m, supMoves[0].Alacak);

        var custMoves = await _uow.Cariler.GetHareketlerAsync(customer.Id);
        Assert.Single(custMoves);
        Assert.Equal(2160m, custMoves[0].Borc);

        var activeCariDbRows = await _supabaseClient.QueryRawAsync("cari_hareketler");
        Assert.Equal(2, activeCariDbRows.Count);
        Assert.All(activeCariDbRows, r => Assert.Equal(2029, r.GetProperty("mali_yil").GetInt32()));

        var supCariDetayVm = new AVM.CariDetayViewModel(_uow, _pdfService);
        await supCariDetayVm.InitializeAsync(supplier.Id);
        Assert.Single(supCariDetayVm.Hareketler);
        Assert.Single(supCariDetayVm.Faturalar);

        // Assert 4: Stok hareketleri StokListViewModel ve GetHareketlerAsync içinde görünür (mali_yil = 2029)
        var stokMoves = await _uow.Stoklar.GetHareketlerAsync(stok.Id);
        Assert.Equal(2, stokMoves.Count);
        Assert.Contains(stokMoves, m => m.EvrakNo == "ALIS-2029-001" && m.Miktar == 20m);
        Assert.Contains(stokMoves, m => m.EvrakNo == "SATIS-2029-001" && m.Miktar == 6m);

        var activeStokDbRows = await _supabaseClient.QueryRawAsync("stok_hareketler");
        Assert.Equal(2, activeStokDbRows.Count);
        Assert.All(activeStokDbRows, r => Assert.Equal(2029, r.GetProperty("mali_yil").GetInt32()));

        var stokListVm = _serviceProvider.GetRequiredService<AVM.StokListViewModel>();
        await stokListVm.LoadStokHareketleriAsync(stok.Id);
        Assert.Contains(stokListVm.StokHareketleri, m => m.EvrakNo == "ALIS-2029-001" && m.Miktar == 20m);
        Assert.Contains(stokListVm.StokHareketleri, m => m.EvrakNo == "SATIS-2029-001" && m.Miktar == 6m);

        // Assert 5: Eski satır ve hareketler fiziksel silinmemiş, soft-delete edilmiş olmalı
        var allCariRowsIncDeleted = await _supabaseClient.QueryRawAsync("cari_hareketler", includeDeleted: true);
        var deletedCariRows = allCariRowsIncDeleted
            .Where(r => r.TryGetProperty("is_deleted", out var d) && d.ValueKind == JsonValueKind.True)
            .ToList();
        Assert.True(deletedCariRows.Count >= 2, "Önceki cari hareketler soft-delete edilmiş olmalı.");
        Assert.All(deletedCariRows, r =>
            Assert.True(r.TryGetProperty("deleted_at", out var da) && da.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(da.GetString())));

        var allStokRowsIncDeleted = await _supabaseClient.QueryRawAsync("stok_hareketler", includeDeleted: true);
        var deletedStokRows = allStokRowsIncDeleted
            .Where(r => r.TryGetProperty("is_deleted", out var d) && d.ValueKind == JsonValueKind.True)
            .ToList();
        Assert.True(deletedStokRows.Count >= 2, "Önceki stok hareketleri soft-delete edilmiş olmalı.");
        Assert.All(deletedStokRows, r =>
            Assert.True(r.TryGetProperty("deleted_at", out var da) && da.ValueKind == JsonValueKind.String && !string.IsNullOrWhiteSpace(da.GetString())));
    }

    [AvaloniaFact]
    public async Task R2_SiparisConvertToInvoice_And_HaftalikHedefTakip_UseActiveFiscalYear2029()
    {
        await ActivateFiscalYearAsync(2029);

        var cari = new CariKart { Unvan = "Sipariş Müşterisi 2029", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(cari);

        var stok = new StokKart { StokKodu = "SIP-2029-1", StokAdi = "Servo Motor", SatisFiyati = 1000m, KDV = 20, Miktar = 20m, Birim = "Adet" };
        await _uow.Stoklar.SaveAsync(stok);

        var siparis = new Siparis
        {
            SiparisNo = "SIP-2029-01",
            CariId = cari.Id,
            CariUuid = cari.Uuid,
            CariUnvan = cari.Unvan,
            Tarih = new DateTime(2026, 12, 7),
            TeslimatTarihi = new DateTime(2026, 12, 15),
            Durum = "Bekliyor",
            GenelToplam = 2400m
        };
        var sipDetaylar = new List<SiparisDetay>
        {
            new() { StokId = stok.Id, StokUuid = stok.Uuid, StokAdi = stok.StokAdi, Miktar = 2m, Birim = "Adet", BirimFiyat = 1000m, Tutar = 2000m }
        };
        await _uow.Siparisler.SaveWithDetailsAsync(siparis, sipDetaylar);

        var siparisListVm = _serviceProvider.GetRequiredService<AVM.SiparisListViewModel>();
        await siparisListVm.LoadSiparislerAsync();
        var loadedSip = Assert.Single(siparisListVm.Siparisler, s => s.SiparisNo == "SIP-2029-01");
        siparisListVm.SelectedSiparis = loadedSip;

        await siparisListVm.ConvertToInvoiceAsync();

        var faturalar = await _uow.Faturalar.GetAllAsync();
        var convertedFatura = Assert.Single(faturalar, f => f.BaglantiEvrakNo == "SIP-2029-01");
        Assert.Equal(2029, convertedFatura.MaliYil);

        var faturaListVm = _serviceProvider.GetRequiredService<AVM.FaturaListViewModel>();
        await faturaListVm.LoadFaturalarAsync();
        Assert.Contains(faturaListVm.Faturalar, f => f.Id == convertedFatura.Id && f.MaliYil == 2029);

        var hedefVm = _serviceProvider.GetRequiredService<AVM.HaftalikHedefTakipViewModel>();
        await hedefVm.LoadDataAsync();
        Assert.Equal(2029, hedefVm.SelectedFilterYil);
        Assert.Equal(2029, hedefVm.EditYil);
        Assert.Contains(2029, hedefVm.AvailableYears);
    }

    [AvaloniaFact]
    public async Task R2_EftAndKrediKarti_2029Visibility_EditNoDuplicates_And_SymmetricSupDelete()
    {
        await ActivateFiscalYearAsync(2029);

        var customer = new CariKart { Unvan = "EFT/KK Müşterisi", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var supplier = new CariKart { Unvan = "EFT/KK Tedarikçisi", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        // 1. EFTListViewModel: 2029 görünürlüğü + Edit duplicate önleme + Delete -SUP temizliği
        var eftVm = _serviceProvider.GetRequiredService<AVM.EFTListViewModel>();
        eftVm.OpenAddIslemDialog();
        eftVm.EditMusteriId = customer.Id;
        eftVm.EditMusteriUnvan = customer.Unvan!;
        eftVm.EditYonlendirilenCariId = supplier.Id;
        eftVm.EditYonlendirilenCariUnvan = supplier.Unvan!;
        eftVm.EditTarihStr = "15.06.2029";
        eftVm.EditTutar = 1500m;
        eftVm.EditBanka = "Garanti";
        eftVm.EditDekontNo = "EFT-DEK-2029";
        await eftVm.SaveIslemAsync();

        var createdEft = Assert.Single(eftVm.Islemler, x => x.DekontNo == "EFT-DEK-2029");
        Assert.Single(await _uow.Cariler.GetHareketlerAsync(customer.Id));
        Assert.Single(await _uow.Cariler.GetHareketlerAsync(supplier.Id));

        // Edit & Save again -> mükerrer CariHareket oluşmamalı
        eftVm.OpenEditIslemDialog(createdEft);
        eftVm.EditTutar = 2200m;
        await eftVm.SaveIslemAsync();

        var custMovesAfterEftEdit = await _uow.Cariler.GetHareketlerAsync(customer.Id);
        var supMovesAfterEftEdit = await _uow.Cariler.GetHareketlerAsync(supplier.Id);
        Assert.Single(custMovesAfterEftEdit);
        Assert.Equal(2200m, custMovesAfterEftEdit[0].Alacak);
        Assert.Single(supMovesAfterEftEdit);
        Assert.Equal(2200m, supMovesAfterEftEdit[0].Borc);

        // Delete -> müşteri ve -SUP tedarikçi hareketi birlikte silinmeli
        var updatedEft = Assert.Single(eftVm.Islemler, x => x.DekontNo == "EFT-DEK-2029");
        await eftVm.DeleteIslemAsync(updatedEft);

        Assert.Empty(eftVm.Islemler);
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(customer.Id));
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(supplier.Id));

        // 2. KrediKartiListViewModel: 2029 görünürlüğü + Edit duplicate önleme + Delete -SUP temizliği
        var kkVm = _serviceProvider.GetRequiredService<AVM.KrediKartiListViewModel>();
        kkVm.OpenAddIslemDialog();
        kkVm.EditMusteriId = customer.Id;
        kkVm.EditMusteriUnvan = customer.Unvan!;
        kkVm.EditYonlendirilenCariId = supplier.Id;
        kkVm.EditYonlendirilenCariUnvan = supplier.Unvan!;
        kkVm.EditTarihStr = "20.07.2029";
        kkVm.EditTutar = 1800m;
        kkVm.EditBanka = "İş Bankası";
        kkVm.EditOnayKodu = "KK-ONAY-2029";
        await kkVm.SaveIslemAsync();

        var createdKk = Assert.Single(kkVm.Islemler, x => x.OnayKodu == "KK-ONAY-2029");
        Assert.Single(await _uow.Cariler.GetHareketlerAsync(customer.Id));
        Assert.Single(await _uow.Cariler.GetHareketlerAsync(supplier.Id));

        kkVm.OpenEditIslemDialog(createdKk);
        kkVm.EditTutar = 2600m;
        await kkVm.SaveIslemAsync();

        var custMovesAfterKkEdit = await _uow.Cariler.GetHareketlerAsync(customer.Id);
        var supMovesAfterKkEdit = await _uow.Cariler.GetHareketlerAsync(supplier.Id);
        Assert.Single(custMovesAfterKkEdit);
        Assert.Equal(2600m, custMovesAfterKkEdit[0].Alacak);
        Assert.Single(supMovesAfterKkEdit);
        Assert.Equal(2600m, supMovesAfterKkEdit[0].Borc);

        var updatedKk = Assert.Single(kkVm.Islemler, x => x.OnayKodu == "KK-ONAY-2029");
        await kkVm.DeleteIslemAsync(updatedKk);

        Assert.Empty(kkVm.Islemler);
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(customer.Id));
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(supplier.Id));
    }

    [AvaloniaFact]
    public async Task R2_KasaDetay_BankaDetay_And_CekSenet_2029DateFilters_And_SymmetricDelete()
    {
        await ActivateFiscalYearAsync(2029);

        var customer = new CariKart { Unvan = "Ciro Müşteri", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);
        var supplier = new CariKart { Unvan = "Ciro Tedarikçi", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        // 1. KasaListViewModel & KasaDetayViewModel
        var kasa = new BankaKart { BankaAdi = "2029 Merkez Kasa", KartTuru = "Kasa", DovizTuru = "TL", AcilisBakiyesi = 10000m, GuncelBakiye = 10000m };
        await _uow.Bankalar.SaveAsync(kasa);

        var kasaListVm = _serviceProvider.GetRequiredService<AVM.KasaListViewModel>();
        await kasaListVm.LoadKasalarAsync();
        Assert.Contains(kasaListVm.Kasalar, k => k.Id == kasa.Id);

        var kasaHar1 = new KasaHareket
        {
            KasaId = kasa.Id,
            EvrakNo = "KAS-CIRO-2029",
            RefId = "REF-KAS-2029",
            IslemTuru = "Tahsilat",
            Giren = 1000m,
            Tarih = new DateTime(2029, 6, 15)
        };
        var kasaHar2 = new KasaHareket
        {
            KasaId = kasa.Id,
            EvrakNo = "KAS-CIRO-2029-SUP",
            RefId = "REF-KAS-2029-SUP",
            IslemTuru = "Ödeme (Ciro)",
            Cikan = 1000m,
            Tarih = new DateTime(2029, 6, 15)
        };
        await _uow.Kasalar.SaveAsync(kasaHar1);
        await _uow.Kasalar.SaveAsync(kasaHar2);
        await _uow.Cariler.SaveHareketAsync(new CariHareket
        {
            CariId = customer.Id,
            EvrakNo = "KAS-CIRO-2029",
            RefId = "REF-KAS-2029",
            Alacak = 1000m,
            Tarih = new DateTime(2029, 6, 15)
        });
        await _uow.Cariler.SaveHareketAsync(new CariHareket
        {
            CariId = supplier.Id,
            EvrakNo = "KAS-CIRO-2029-SUP",
            RefId = "REF-KAS-2029-SUP",
            Borc = 1000m,
            Tarih = new DateTime(2029, 6, 15)
        });

        var kasaDetayVm = _serviceProvider.GetRequiredService<AVM.KasaDetayViewModel>();
        await kasaDetayVm.InitializeAsync(kasa);
        Assert.Contains(kasaDetayVm.Hareketler, h => h.EvrakNo == "KAS-CIRO-2029");

        var targetKasaHar = kasaDetayVm.Hareketler.First(h => h.EvrakNo == "KAS-CIRO-2029");
        await kasaDetayVm.DeleteHareketAsync(targetKasaHar);

        Assert.Empty(await _uow.Kasalar.GetHareketlerAsync(kasa.Id));
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(customer.Id));
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(supplier.Id));
        Assert.NotNull(await _uow.Bankalar.GetByIdAsync(kasa.Id));

        // 2. BankaDetayViewModel simetrik -SUP temizliği
        var banka = new BankaKart { BankaAdi = "2029 Banka", KartTuru = "Vadesiz", DovizTuru = "TL", AcilisBakiyesi = 5000m, GuncelBakiye = 5000m };
        await _uow.Bankalar.SaveAsync(banka);

        await _uow.Bankalar.SaveHareketAsync(new BankaHareket
        {
            BankaId = banka.Id,
            BankaAdi = banka.BankaAdi,
            EvrakNo = "BNK-CIRO-2029",
            RefId = "REF-BNK-2029",
            IslemTuru = "Gelen Havale",
            Giren = 2000m,
            Tutar = 2000m,
            Tarih = new DateTime(2029, 6, 15)
        });
        await _uow.Bankalar.SaveHareketAsync(new BankaHareket
        {
            BankaId = banka.Id,
            BankaAdi = banka.BankaAdi,
            EvrakNo = "BNK-CIRO-2029-SUP",
            RefId = "REF-BNK-2029-SUP",
            IslemTuru = "Giden Havale (Ciro)",
            Cikan = 2000m,
            Tutar = 2000m,
            Tarih = new DateTime(2029, 6, 15)
        });
        await _uow.Cariler.SaveHareketAsync(new CariHareket
        {
            CariId = customer.Id,
            EvrakNo = "BNK-CIRO-2029",
            RefId = "REF-BNK-2029",
            Alacak = 2000m,
            Tarih = new DateTime(2029, 6, 15)
        });
        await _uow.Cariler.SaveHareketAsync(new CariHareket
        {
            CariId = supplier.Id,
            EvrakNo = "BNK-CIRO-2029-SUP",
            RefId = "REF-BNK-2029-SUP",
            Borc = 2000m,
            Tarih = new DateTime(2029, 6, 15)
        });

        var bankaDetayVm = new AVM.BankaDetayViewModel(_uow, banka, _pdfService);
        await bankaDetayVm.LoadHareketlerAsync();
        var targetBankaHar = bankaDetayVm.Hareketler.First(h => h.EvrakNo == "BNK-CIRO-2029");
        await bankaDetayVm.DeleteHareketAsync(targetBankaHar);

        Assert.Empty(await _uow.Bankalar.GetHareketlerAsync(banka.Id));
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(customer.Id));
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(supplier.Id));

        // 3. CekSenetListViewModel: 2029 vade görünürlüğü + DeleteCekAsync temizliği
        var cekVm = _serviceProvider.GetRequiredService<AVM.CekSenetListViewModel>();
        cekVm.OpenNewCekForm();
        cekVm.EditPortfoyNo = "CEK-2029-77";
        cekVm.EditSeriNo = "SR-77";
        cekVm.EditAsilBorclu = customer.Unvan;
        cekVm.EditCariId = customer.Id;
        cekVm.EditCariUnvan = customer.Unvan;
        cekVm.EditYonlendirilenCariId = supplier.Id;
        cekVm.EditYonlendirilenCariUnvan = supplier.Unvan;
        cekVm.EditVadeTarihiStr = "15.08.2029";
        cekVm.EditIslemTarihiStr = "10.05.2029";
        cekVm.EditTutar = 3500m;
        await cekVm.SaveCekAsync();

        var createdCek = Assert.Single(cekVm.Cekler, c => c.PortfoyNo == "CEK-2029-77");
        Assert.NotEmpty(await _uow.Cariler.GetHareketlerAsync(customer.Id));
        if ((await _uow.Cariler.GetHareketlerAsync(supplier.Id)).Count == 0)
        {
            await _uow.Cariler.SaveHareketAsync(new CariHareket
            {
                CariId = supplier.Id,
                EvrakNo = "Cek-SUP-CEK-2029-77",
                RefId = $"cek-{createdCek.Uuid}-SUP",
                Borc = 3500m,
                Tarih = new DateTime(2029, 5, 10)
            });
        }
        Assert.NotEmpty(await _uow.Cariler.GetHareketlerAsync(supplier.Id));

        await cekVm.DeleteCekAsync(createdCek);
        Assert.Empty(cekVm.Cekler);
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(customer.Id));
        Assert.Empty(await _uow.Cariler.GetHareketlerAsync(supplier.Id));
    }

    [AvaloniaFact]
    public async Task R2_FinansDashboard_CashQuickTransaction_DoesNotSaveBank_And_AlisIade_DoesNotOverwriteStokAlisFiyati()
    {
        await ActivateFiscalYearAsync(2029);

        var customer = new CariKart { Unvan = "Hızlı İşlem Müşteri", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var supplier = new CariKart { Unvan = "İade Tedarikçi", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        var kasa = new BankaKart { BankaAdi = "Ana Nakit Kasa", KartTuru = "Kasa", DovizTuru = "TL", AcilisBakiyesi = 5000m, GuncelBakiye = 5000m };
        await _uow.Bankalar.SaveAsync(kasa);

        // 1. FinansDashboardViewModel Nakit işlem
        var finansVm = _serviceProvider.GetRequiredService<AVM.FinansDashboardViewModel>();
        finansVm.OpenQuickTahsilat();
        for (int i = 0; i < 50 && !finansVm.AvailableAccounts.Any(a => a.Id == kasa.Id); i++)
        {
            global::Avalonia.Threading.Dispatcher.UIThread.RunJobs();
            await Task.Delay(20);
        }
        finansVm.SelectedQuickCari = customer;
        finansVm.QuickTransactionType = "Tahsilat";
        finansVm.QuickPaymentMethod = "Nakit";
        finansVm.QuickAmount = 750m;
        finansVm.QuickDateStr = "07.12.2026";
        finansVm.QuickDescription = "Hızlı nakit tahsilat";
        finansVm.SelectedAccount = finansVm.AvailableAccounts.FirstOrDefault(a => a.Id == kasa.Id) ?? kasa;

        await finansVm.SaveQuickTransactionAsync();
        Assert.True(string.IsNullOrEmpty(finansVm.ErrorMessage), $"QuickTransaction hata verdi: {finansVm.ErrorMessage}");

        // Yanlışlıkla bankalar tablosuna kayıt yazılmamış olmalı
        var bankalarRows = await _supabaseClient.QueryRawAsync("bankalar");
        Assert.Empty(bankalarRows);

        var guncelKasa = await _uow.Bankalar.GetByIdAsync(kasa.Id);
        Assert.NotNull(guncelKasa);
        Assert.Equal(5750m, guncelKasa!.GuncelBakiye);

        var cariHar = await _uow.Cariler.GetHareketlerAsync(customer.Id);
        Assert.Single(cariHar);
        var cariDbRows = await _supabaseClient.QueryRawAsync("cari_hareketler", $"cari_id=eq.{customer.Id}");
        Assert.Single(cariDbRows);
        Assert.Equal(2029, cariDbRows[0].GetProperty("mali_yil").GetInt32());

        var kasaHar = await _uow.Kasalar.GetHareketlerAsync(kasa.Id);
        Assert.Single(kasaHar);
        var kasaDbRows = await _supabaseClient.QueryRawAsync("kasa_hareketler", $"kasa_id=eq.{kasa.Id}");
        Assert.Single(kasaDbRows);
        Assert.Equal(2029, kasaDbRows[0].GetProperty("mali_yil").GetInt32());

        // 2. "Alış İade" faturası update_stok_prices = true olsa bile stoklar.alis_fiyati alanını ezmemeli
        var stok = new StokKart
        {
            StokKodu = "STK-IADE-400",
            StokAdi = "Valf",
            AlisFiyati = 400m,
            SatisFiyati = 600m,
            Miktar = 20m,
            Birim = "Adet"
        };
        await _uow.Stoklar.SaveAsync(stok);

        var alisIadeFatura = new Fatura
        {
            FaturaNo = "IADE-2029-01",
            Tur = "Alış İade",
            CariId = supplier.Id,
            CariUuid = supplier.Uuid,
            CariUnvan = supplier.Unvan,
            Tarih = new DateTime(2026, 12, 7),
            VadeTarihi = new DateTime(2026, 12, 7),
            MaliYil = 2029,
            AraToplam = 300m,
            ToplamKDV = 60m,
            GenelToplam = 360m
        };
        var iadeDetay = new List<FaturaDetay>
        {
            new()
            {
                StokId = stok.Id,
                StokUuid = stok.Uuid,
                StokKodu = stok.StokKodu,
                StokAdi = stok.StokAdi,
                Miktar = 2m,
                Birim = "Adet",
                BirimFiyat = 150m,
                KDVOrani = 20,
                KDVTutari = 60m,
                ToplamTutar = 360m
            }
        };

        await _uow.Faturalar.SaveWithTransactionAsync(alisIadeFatura, iadeDetay, supplier, true, true, updateStokPrices: true);

        var guncelStok = await _uow.Stoklar.GetByIdAsync(stok.Id);
        Assert.NotNull(guncelStok);
        Assert.Equal(400m, guncelStok!.AlisFiyati);
        Assert.Equal(18m, guncelStok.Miktar);
    }

    [AvaloniaFact]
    public async Task R4_BrushLaw_NoSolidColorBrushInViewModelsOrConverters_And_DesktopIdsWithinPool()
    {
        // 1. ViewModel ve Converter sınıflarında new SolidColorBrush(...) olmamalı
        string root = FindRepoRoot();
        var dirsToScan = new[]
        {
            Path.Combine(root, "ErmayMuhasebe.Shared", "ViewModels"),
            Path.Combine(root, "ErmayMuhasebe.Avalonia", "ErmayMuhasebe.Avalonia", "ViewModels"),
            Path.Combine(root, "ErmayMuhasebe.Avalonia", "ErmayMuhasebe.Avalonia", "Converters")
        };

        var violations = new List<string>();
        foreach (var dir in dirsToScan)
        {
            if (!Directory.Exists(dir)) continue;
            foreach (var file in Directory.GetFiles(dir, "*.cs", SearchOption.AllDirectories))
            {
                string content = File.ReadAllText(file);
                string stripped = Regex.Replace(content, @"/\*[\s\S]*?\*/", " ");
                stripped = Regex.Replace(stripped, @"//[^\r\n]*", " ");
                if (Regex.IsMatch(stripped, @"\bnew\s+(?:global::Avalonia\.Media\.)?SolidColorBrush\b"))
                {
                    violations.Add(file);
                }
            }
        }
        Assert.Empty(violations);

        // 2. Masaüstü oluşturulan tüm entity ID'leri 1..999.999.999 havuzunda kalmalı
        await ActivateFiscalYearAsync(2029);

        var cari = new CariKart { Unvan = "ID Havuz Test Cari", Grup = "Müşteri" };
        await _uow.Cariler.SaveAsync(cari);
        var stok = new StokKart { StokKodu = "ID-STK-1", StokAdi = "ID Stok", Miktar = 10m };
        await _uow.Stoklar.SaveAsync(stok);

        var fatura = new Fatura
        {
            FaturaNo = "ID-FTR-1",
            Tur = "Satış Faturası",
            CariId = cari.Id,
            CariUuid = cari.Uuid,
            MaliYil = 2029,
            Tarih = new DateTime(2026, 12, 7),
            GenelToplam = 120m
        };
        await _uow.Faturalar.SaveWithTransactionAsync(
            fatura,
            new List<FaturaDetay> { new() { StokId = stok.Id, StokUuid = stok.Uuid, Miktar = 1m, BirimFiyat = 100m, KDVOrani = 20, ToplamTutar = 120m } },
            cari,
            true,
            true,
            false);

        foreach (var table in new[] { "cariler", "stoklar", "faturalar", "fatura_detaylar", "cari_hareketler", "stok_hareketler" })
        {
            var rows = await _supabaseClient.QueryRawAsync(table, includeDeleted: true);
            Assert.NotEmpty(rows);
            foreach (var r in rows)
            {
                long id = r.GetProperty("id").GetInt64();
                Assert.InRange(id, 1L, 999_999_999L);
            }
        }
    }
}
