using System;
using System.Linq;
using System.Net.Http;
using System.Reflection;
using System.Text.Json;
using System.Threading.Tasks;
using Avalonia.Headless.XUnit;
using ErmayMuhasebe.Avalonia.ViewModels;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories;
using Microsoft.Extensions.DependencyInjection;
using Xunit;

namespace ErmayMuhasebe.Avalonia.Tests;

public class MusteriTakipGorevTests : HeadlessTestBase
{
    [Fact]
    public void MusteriTakipGorev_ModelDefaults_JsonSerialization_AndComputedProperties()
    {
        var defaultGorev = new MusteriTakipGorev();
        Assert.Equal("tenant_ermay_master", defaultGorev.TenantId);
        Assert.Equal("desktop", defaultGorev.DeviceId);
        Assert.False(defaultGorev.Tamamlandi);
        Assert.False(defaultGorev.IsDeleted);
        Assert.Equal(DateTime.Today, defaultGorev.GorevTarihi.Date);

        var overdue = new MusteriTakipGorev
        {
            Id = 55,
            KlasorId = 12,
            KlasorUuid = "klasor-uuid-12",
            CariId = 8,
            Baslik = "Fiyat revizyonu gönder",
            Aciklama = "Müşteri dönüş bekliyor",
            GorevTarihi = DateTime.Today.AddDays(-2),
            Tamamlandi = false,
            IsDeleted = false
        };
        Assert.True(overdue.IsGecikmis);
        Assert.False(overdue.IsBugun);

        var todayTask = new MusteriTakipGorev
        {
            Baslik = "Bugün ara",
            GorevTarihi = DateTime.Today,
            Tamamlandi = false
        };
        Assert.False(todayTask.IsGecikmis);
        Assert.True(todayTask.IsBugun);

        var completedOverdue = new MusteriTakipGorev
        {
            Baslik = "Tamamlanan",
            GorevTarihi = DateTime.Today.AddDays(-5),
            Tamamlandi = true
        };
        Assert.False(completedOverdue.IsGecikmis);
        Assert.False(completedOverdue.IsBugun);

        var json = JsonSerializer.Serialize(overdue);
        using (var doc = JsonDocument.Parse(json))
        {
            var root = doc.RootElement;
            Assert.Equal(55, root.GetProperty("id").GetInt32());
            Assert.Equal(12, root.GetProperty("klasor_id").GetInt32());
            Assert.Equal("klasor-uuid-12", root.GetProperty("klasor_uuid").GetString());
            Assert.True(root.TryGetProperty("gorev_tarihi", out _));
            Assert.False(root.GetProperty("tamamlandi").GetBoolean());
            Assert.False(root.GetProperty("is_deleted").GetBoolean());
        }

        var deserialized = JsonSerializer.Deserialize<MusteriTakipGorev>(json);
        Assert.NotNull(deserialized);
        Assert.Equal(55, deserialized!.Id);
        Assert.Equal(12, deserialized.KlasorId);
        Assert.Equal("klasor-uuid-12", deserialized.KlasorUuid);
        Assert.Equal("Fiyat revizyonu gönder", deserialized.Baslik);
        Assert.Equal(overdue.GorevTarihi.Date, deserialized.GorevTarihi.ToLocalTime().Date);
        Assert.False(deserialized.Tamamlandi);
        Assert.False(deserialized.IsDeleted);
    }

    [AvaloniaFact]
    public async Task MusteriTakipDetayAndListViewModel_AddToggleDeleteGorev_UpdatesAcikGorevSayisi()
    {
        var cari = new CariKart { Unvan = "GÖREV TEST CARİ A.Ş.", Grup = "Müşteri", CariKod = "CR-GRV-1" };
        await _uow.Cariler.SaveAsync(cari);

        var klasor = new MusteriTakipKlasor
        {
            CariId = cari.Id,
            CariUnvan = cari.Unvan,
            CariKod = cari.CariKod,
            Etiket = "Takipte"
        };
        await _uow.MusteriTakip.SaveAsync(klasor);
        Assert.True(klasor.Id > 0);

        var detayVm = new MusteriTakipDetayViewModel(_uow, _pdfService, klasor, () => { });
        await detayVm.LoadDetaylarAsync();
        Assert.Equal(0, detayVm.AcikGorevSayisi);
        Assert.False(detayVm.HasGorevler);

        var targetDate = DateTime.Today.AddDays(1);
        detayVm.NewGorevBaslik = "Numune teslimatı";
        detayVm.NewGorevAciklama = "Saat 14:00 randevu";
        detayVm.NewGorevTarih = targetDate;
        await detayVm.AddGorevAsync();

        Assert.True(detayVm.HasGorevler);
        Assert.Equal(1, detayVm.AcikGorevSayisi);
        var added = Assert.Single(detayVm.Gorevler);
        Assert.Equal("Numune teslimatı", added.Baslik);
        Assert.Equal(targetDate.Date, added.GorevTarihi.ToLocalTime().Date);

        // Klasör kartı görünümünde AcikGorevSayisi senkronize olmalı
        var listVm = _serviceProvider.GetRequiredService<MusteriTakipViewModel>();
        await listVm.LoadKlasorlerAsync();
        var card = Assert.Single(listVm.Klasorler, k => k.Id == klasor.Id);
        Assert.Equal(1, card.AcikGorevSayisi);

        // Tamamlandı toggle -> AcikGorevSayisi = 0
        await detayVm.ToggleGorevTamamlandiAsync(added);
        Assert.Equal(0, detayVm.AcikGorevSayisi);
        Assert.True(detayVm.Gorevler.Single().Tamamlandi);

        await listVm.LoadKlasorlerAsync();
        card = Assert.Single(listVm.Klasorler, k => k.Id == klasor.Id);
        Assert.Equal(0, card.AcikGorevSayisi);

        // Tekrar aç ve soft-delete yap
        await detayVm.ToggleGorevTamamlandiAsync(detayVm.Gorevler.Single());
        Assert.Equal(1, detayVm.AcikGorevSayisi);

        await detayVm.DeleteGorevAsync(detayVm.Gorevler.Single());
        Assert.Empty(detayVm.Gorevler);
        Assert.Equal(0, detayVm.AcikGorevSayisi);

        var remaining = await _uow.MusteriTakip.GetAllActiveGorevlerAsync();
        Assert.DoesNotContain(remaining, g => g.Id == added.Id);
    }

    [AvaloniaFact]
    public async Task MainViewModel_RunAlertChecks_TriggersMusteriTakipGorevNotification_OnlyForDueOrOverdueOpenTasks()
    {
        var mainVm = _serviceProvider.GetRequiredService<MainViewModel>();
        await LoginAsAdminAsync(mainVm);

        var cari = new CariKart { Unvan = "BİLDİRİM TEST CARİ", Grup = "Müşteri", CariKod = "CR-BLD-1" };
        await _uow.Cariler.SaveAsync(cari);

        var klasor = new MusteriTakipKlasor
        {
            CariId = cari.Id,
            CariUnvan = cari.Unvan,
            CariKod = cari.CariKod,
            Etiket = "Önemli"
        };
        await _uow.MusteriTakip.SaveAsync(klasor);

        // 1. Tamamlanmış, gelecek tarihli ve silinmiş görevler bildirim üretmemeli
        await _uow.MusteriTakip.SaveGorevAsync(new MusteriTakipGorev
        {
            KlasorId = klasor.Id,
            KlasorUuid = klasor.Uuid,
            CariId = cari.Id,
            Baslik = "Tamamlanmış geçmiş görev",
            GorevTarihi = DateTime.Today.AddDays(-2),
            Tamamlandi = true
        });
        await _uow.MusteriTakip.SaveGorevAsync(new MusteriTakipGorev
        {
            KlasorId = klasor.Id,
            KlasorUuid = klasor.Uuid,
            CariId = cari.Id,
            Baslik = "Gelecek görev",
            GorevTarihi = DateTime.Today.AddDays(5),
            Tamamlandi = false
        });
        var toDelete = new MusteriTakipGorev
        {
            KlasorId = klasor.Id,
            KlasorUuid = klasor.Uuid,
            CariId = cari.Id,
            Baslik = "Silinecek görev",
            GorevTarihi = DateTime.Today.AddDays(-1),
            Tamamlandi = false
        };
        await _uow.MusteriTakip.SaveGorevAsync(toDelete);
        await _uow.MusteriTakip.DeleteGorevAsync(toDelete.Id);

        mainVm.Notifications.Clear();
        await InvokeRunAlertChecksAsync(mainVm);
        Assert.DoesNotContain(mainVm.Notifications, n => n.Title == "Müşteri Takip Görevi");

        // 2. Vadesi gelmiş/gecikmiş açık görev bildirim üretmeli
        await _uow.MusteriTakip.SaveGorevAsync(new MusteriTakipGorev
        {
            KlasorId = klasor.Id,
            KlasorUuid = klasor.Uuid,
            CariId = cari.Id,
            Baslik = "Tahsilat görüşmesi yap",
            GorevTarihi = DateTime.Today.AddDays(-1),
            Tamamlandi = false
        });

        await InvokeRunAlertChecksAsync(mainVm);

        var notification = Assert.Single(mainVm.Notifications, n => n.Title == "Müşteri Takip Görevi");
        Assert.Equal(klasor.Id, notification.TargetEntityId);
        Assert.Equal("Gorevler", notification.TargetTab);
        Assert.Equal(typeof(MusteriTakipViewModel), notification.TargetPageType);
        Assert.Contains("BİLDİRİM TEST CARİ", notification.Message);
        Assert.Contains("Tahsilat görüşmesi yap", notification.Message);
    }

    private static async Task InvokeRunAlertChecksAsync(MainViewModel mainVm)
    {
        var method = typeof(MainViewModel).GetMethod("RunAlertChecksAsync", BindingFlags.Instance | BindingFlags.NonPublic);
        Assert.NotNull(method);
        var task = (Task?)method!.Invoke(mainVm, null);
        Assert.NotNull(task);
        await task!;
    }

    [AvaloniaFact]
    public async Task MusteriTakip_MissingGorevTableException_DoesNotBreakFoldersOrDetailsLoading()
    {
        var cari = new CariKart { Unvan = "TABLO EKSİK TEST CARİ", Grup = "Müşteri", CariKod = "CR-PGRST-1" };
        await _uow.Cariler.SaveAsync(cari);

        var klasor = new MusteriTakipKlasor
        {
            CariId = cari.Id,
            CariUnvan = cari.Unvan,
            CariKod = cari.CariKod,
            Etiket = "Takipte"
        };
        await _uow.MusteriTakip.SaveAsync(klasor);

        await _uow.MusteriTakip.SaveDetayAsync(new MusteriTakipDetay
        {
            KlasorId = klasor.Id,
            CariId = cari.Id,
            Tip = "Gorusme",
            Baslik = "İlk Görüşme",
            Icerik = "Klasör ve görüşmeler görev tablosu olmadan da yüklenmeli."
        });

        var failingRepo = DispatchProxy.Create<IMusteriTakipRepository, FailingGorevMusteriTakipProxy>();
        ((FailingGorevMusteriTakipProxy)(object)failingRepo).Inner = _uow.MusteriTakip;

        var wrappedUow = DispatchProxy.Create<IUnitOfWork, SwappedMusteriTakipUnitOfWorkProxy>();
        var uowProxy = (SwappedMusteriTakipUnitOfWorkProxy)(object)wrappedUow;
        uowProxy.Inner = _uow;
        uowProxy.MusteriTakipOverride = failingRepo;

        var listVm = new MusteriTakipViewModel(wrappedUow, _pdfService);
        await listVm.LoadKlasorlerAsync();

        var loadedCard = Assert.Single(listVm.Klasorler, k => k.Id == klasor.Id);
        Assert.Equal("TABLO EKSİK TEST CARİ", loadedCard.CariUnvan);
        Assert.Equal(1, loadedCard.GorusmeSayisi);
        Assert.Equal(0, loadedCard.AcikGorevSayisi);

        var detayVm = new MusteriTakipDetayViewModel(wrappedUow, _pdfService, klasor, () => { });
        await detayVm.LoadDetaylarAsync();

        Assert.True(detayVm.HasGorusmeler);
        Assert.Single(detayVm.Gorusmeler);
        Assert.Equal("İlk Görüşme", detayVm.Gorusmeler[0].Baslik);
        Assert.False(detayVm.HasGorevler);
        Assert.Equal(0, detayVm.AcikGorevSayisi);
    }

    private class SwappedMusteriTakipUnitOfWorkProxy : DispatchProxy
    {
        public IUnitOfWork Inner { get; set; } = null!;
        public IMusteriTakipRepository MusteriTakipOverride { get; set; } = null!;

        protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
        {
            if (targetMethod?.Name == $"get_{nameof(IUnitOfWork.MusteriTakip)}")
                return MusteriTakipOverride;

            try
            {
                return targetMethod?.Invoke(Inner, args);
            }
            catch (TargetInvocationException tie)
            {
                throw tie.InnerException ?? tie;
            }
        }
    }

    private class FailingGorevMusteriTakipProxy : DispatchProxy
    {
        public IMusteriTakipRepository Inner { get; set; } = null!;

        protected override object? Invoke(MethodInfo? targetMethod, object?[]? args)
        {
            if (targetMethod?.Name == nameof(IMusteriTakipRepository.GetAllActiveGorevlerAsync))
            {
                return Task.FromException<System.Collections.Generic.List<MusteriTakipGorev>>(
                    new HttpRequestException("PGRST205: Could not find the table 'public.musteri_takip_gorevler' (404)"));
            }

            if (targetMethod?.Name == nameof(IMusteriTakipRepository.GetGorevlerByKlasorIdAsync))
            {
                return Task.FromException<System.Collections.Generic.List<MusteriTakipGorev>>(
                    new HttpRequestException("PGRST205: Could not find the table 'public.musteri_takip_gorevler' (404)"));
            }

            try
            {
                return targetMethod?.Invoke(Inner, args);
            }
            catch (TargetInvocationException tie)
            {
                throw tie.InnerException ?? tie;
            }
        }
    }
}
