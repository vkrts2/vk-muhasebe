using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;
using Avalonia.Headless.XUnit;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Avalonia.Messages;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using Microsoft.Extensions.DependencyInjection;
using Xunit;
using AVM = ErmayMuhasebe.Avalonia.ViewModels;

namespace ErmayMuhasebe.Avalonia.Tests;

public class VadeTakipScenarioTests : HeadlessTestBase
{
    [AvaloniaFact]
    public async Task VadeTakipViewModel_ShowsOneRowPerOpenCari_IncludesPaymentsAndDirectedCiro_AndAutoRefreshes()
    {
        var finansService = _serviceProvider.GetRequiredService<IFinansService>();

        var customer = new CariKart { Unvan = "VADE TEST MÜŞTERİ", CariKod = "MUS-01", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(customer);

        var supplier = new CariKart { Unvan = "VADE TEST TEDARİKÇİ", CariKod = "TED-01", Grup = "Tedarikçi", Tur = "Satıcı" };
        await _uow.Cariler.SaveAsync(supplier);

        var advanceCustomer = new CariKart { Unvan = "AVANS TEST MÜŞTERİ", CariKod = "MUS-02", Grup = "Müşteri", Tur = "Alıcı" };
        await _uow.Cariler.SaveAsync(advanceCustomer);

        var kasa = new BankaKart { BankaAdi = "Merkez Kasa", KartTuru = "Kasa", GuncelBakiye = 50_000m };
        await _uow.Bankalar.SaveAsync(kasa);

        // Two open sales invoices on customer (one overdue, one upcoming) + partial Nakit collection
        await _uow.Faturalar.SaveWithTransactionAsync(
            new Fatura
            {
                FaturaNo = "SAT-VADE-1",
                CariId = customer.Id,
                CariUuid = customer.Uuid,
                CariUnvan = customer.Unvan,
                Tur = "Satış",
                Tarih = DateTime.Today.AddDays(-40),
                VadeTarihi = DateTime.Today.AddDays(-10),
                AraToplam = 10_000m,
                GenelToplam = 10_000m,
                OdemeSekli = "Açık Hesap"
            },
            new List<FaturaDetay>(),
            customer,
            updateCari: true,
            updateStok: false);

        await _uow.Faturalar.SaveWithTransactionAsync(
            new Fatura
            {
                FaturaNo = "SAT-VADE-2",
                CariId = customer.Id,
                CariUuid = customer.Uuid,
                CariUnvan = customer.Unvan,
                Tur = "Satış",
                Tarih = DateTime.Today.AddDays(-5),
                VadeTarihi = DateTime.Today.AddDays(15),
                AraToplam = 8_000m,
                GenelToplam = 8_000m,
                OdemeSekli = "Açık Hesap"
            },
            new List<FaturaDetay>(),
            customer,
            updateCari: true,
            updateStok: false);

        // Purchase invoice on supplier (overdue by 15 days)
        await _uow.Faturalar.SaveWithTransactionAsync(
            new Fatura
            {
                FaturaNo = "ALIS-VADE-1",
                CariId = supplier.Id,
                CariUuid = supplier.Uuid,
                CariUnvan = supplier.Unvan,
                Tur = "Alış",
                Tarih = DateTime.Today.AddDays(-45),
                VadeTarihi = DateTime.Today.AddDays(-15),
                AraToplam = 20_000m,
                GenelToplam = 20_000m,
                OdemeSekli = "Açık Hesap"
            },
            new List<FaturaDetay>(),
            supplier,
            updateCari: true,
            updateStok: false);

        // Directed payment from customer (5,000) -> reduces customer receivable to 13,000 AND supplier debt to 15,000
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer,
            TransactionType = "Tahsilat",
            Amount = 5_000m,
            Method = "Nakit",
            Description = "Yönlendirmeli Tahsilat",
            Date = DateTime.Today,
            SelectedKasaOrBanka = kasa,
            DirectedSupplier = supplier,
            YonlendirmeTarihi = DateTime.Today
        }));

        // Advance payment from advanceCustomer (4,000) -> reverse balance
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = advanceCustomer,
            TransactionType = "Tahsilat",
            Amount = 4_000m,
            Method = "Nakit",
            Description = "Peşin Avans",
            Date = DateTime.Today,
            SelectedKasaOrBanka = kasa
        }));

        var vm = _serviceProvider.GetRequiredService<AVM.VadeTakipViewModel>();
        await vm.LoadVadelerAsync();

        // Only 1 row per open Cari (3 rows total, NOT per invoice)
        Assert.Equal(3, vm.Vadeler.Count);
        Assert.Equal(13_000m, vm.ToplamAlacak);
        Assert.Equal(15_000m, vm.ToplamBorc);
        Assert.Equal(2, vm.GecikmisAdet); // customer + supplier (advanceCustomer is excluded from overdue count)

        var custRow = Assert.Single(vm.Vadeler, x => x.CariId == customer.Id);
        Assert.Equal("Müşteri Alacağı", custRow.Tur);
        Assert.Equal(10, custRow.GecikmeGunu);
        Assert.Equal(5_000m, custRow.VadesiGecmisTutar);
        Assert.Equal(18_000m, custRow.ToplamOlusanTutar);
        Assert.Equal(5_000m, custRow.ToplamKapananTutar);
        Assert.Equal(2, custRow.AcikKalemler.Count);
        Assert.Equal(5_000m, custRow.AcikKalemler[0].KalanTutar);
        Assert.Equal(5_000m, custRow.AcikKalemler[0].KapananTutar);
        Assert.Equal(8_000m, custRow.AcikKalemler[1].KalanTutar);
        Assert.Equal(0m, custRow.AcikKalemler[1].KapananTutar);

        // Breakdown modal open/close
        vm.OpenBreakdownCommand.Execute(custRow);
        Assert.True(vm.IsBreakdownVisible);
        Assert.Same(custRow, vm.SelectedBreakdownItem);
        vm.CloseBreakdownCommand.Execute(null);
        Assert.False(vm.IsBreakdownVisible);
        Assert.Null(vm.SelectedBreakdownItem);

        var supRow = Assert.Single(vm.Vadeler, x => x.CariId == supplier.Id);
        Assert.Equal("Tedarikçi Borcu", supRow.Tur);
        Assert.Equal(15, supRow.GecikmeGunu);
        Assert.Equal(15_000m, supRow.Tutar);

        var advRow = Assert.Single(vm.Vadeler, x => x.CariId == advanceCustomer.Id);
        Assert.Equal("Müşteri Avansı", advRow.Tur);
        Assert.True(advRow.IsReverseBalance);
        Assert.False(advRow.IsOverdue);

        // Verify filter options
        vm.SelectedFilter = "Tedarikçiler (Borç)";
        Assert.Equal(supplier.Id, Assert.Single(vm.Vadeler).CariId);

        vm.SelectedFilter = "Avans / Ters Bakiye";
        Assert.Equal(advanceCustomer.Id, Assert.Single(vm.Vadeler).CariId);

        vm.SelectedFilter = "Tümü";
        Assert.Equal(3, vm.Vadeler.Count);

        // Verify auto-refresh via FinancialDataChangedMessage when extra payment settles overdue customer invoice
        vm.DisableAutoRefresh = false;
        Assert.True(await finansService.SaveTransactionAsync(new FinancialTransactionRequest
        {
            Cari = customer,
            TransactionType = "Tahsilat",
            Amount = 5_000m,
            Method = "Nakit",
            Description = "Kalan Vadesi Geçen Tahsilat",
            Date = DateTime.Today,
            SelectedKasaOrBanka = kasa
        }));
        WeakReferenceMessenger.Default.Send(new FinancialDataChangedMessage());
        await vm.LoadVadelerAsync();

        var refreshedCust = Assert.Single(vm.Vadeler, x => x.CariId == customer.Id);
        Assert.Equal(8_000m, refreshedCust.Tutar);
        Assert.False(refreshedCust.IsOverdue); // Only SAT-VADE-2 (+15 days) remains!
        Assert.Equal(1, vm.GecikmisAdet); // Only supplier remains overdue
    }
}
