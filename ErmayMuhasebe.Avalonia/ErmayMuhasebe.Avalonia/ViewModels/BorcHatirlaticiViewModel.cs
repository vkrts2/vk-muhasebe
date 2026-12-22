using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;
using ErmayMuhasebe.Repositories;
using System.Collections.ObjectModel;
using System.Threading.Tasks;
using System.Linq;
using System;
using System.Collections.Generic;
using CommunityToolkit.Mvvm.Messaging;
using ErmayMuhasebe.Avalonia.Messages;

namespace ErmayMuhasebe.Avalonia.ViewModels;

public record BorcHatirlatmaItem(string CariUnvan, decimal Tutar, DateTime Vade, int GecikmeGunu, string Durum);

public partial class BorcHatirlaticiViewModel : ViewModelBase
{
    private readonly IUnitOfWork _uow;
    [ObservableProperty] private ObservableCollection<BorcHatirlatmaItem> _hatirlatmalar = new();
    [ObservableProperty] private int _toplamGecikenCount;

    public BorcHatirlaticiViewModel(IUnitOfWork uow)
    {
        _uow = uow;

        WeakReferenceMessenger.Default.Register<FinancialDataChangedMessage>(this, (r, m) =>
        {
            global::Avalonia.Threading.Dispatcher.UIThread.Post(async () => await LoadDataAsync());
        });

        _ = LoadDataAsync();
    }

    public async Task LoadDataAsync()
    {
        try
        {
            var cariler = await _uow.Cariler.GetAllAsync();
            var faturalar = await _uow.Faturalar.GetAllAsync();

            var acikSatisFaturalari = faturalar
                .Where(f => !f.IsDeleted && !f.IptalMi && (f.GenelToplam - f.Odenen) > 0.01m)
                .ToList();

            var list = new List<BorcHatirlatmaItem>();
            DateTime today = DateTime.Today;

            foreach (var c in cariler.Where(x => !x.IsDeleted && (x.Borc - x.Alacak) > 0.01m))
            {
                decimal netBorc = c.Borc - c.Alacak;
                var cariFaturalari = acikSatisFaturalari
                    .Where(f => (c.Id > 0 && f.CariId == c.Id) ||
                                (!string.IsNullOrWhiteSpace(c.Uuid) && string.Equals(f.CariUuid, c.Uuid, StringComparison.OrdinalIgnoreCase)))
                    .OrderBy(f => f.VadeTarihi)
                    .ToList();

                DateTime enEskiVade;
                if (cariFaturalari.Count > 0)
                {
                    enEskiVade = cariFaturalari[0].VadeTarihi.Year >= 2000
                        ? cariFaturalari[0].VadeTarihi.Date
                        : cariFaturalari[0].Tarih.AddDays(c.VadeGunu > 0 ? c.VadeGunu : 30).Date;
                }
                else
                {
                    int vadeGun = c.VadeGunu > 0 ? c.VadeGunu : 15;
                    enEskiVade = (c.UpdatedAt.Year >= 2000 ? c.UpdatedAt.Date : today).AddDays(-vadeGun);
                }

                int gecikme = Math.Max(0, (today - enEskiVade).Days);
                string durum = gecikme > 0 ? $"Vadesi {gecikme} Gün Geçti" : "Vadesi Yaklaşıyor";

                list.Add(new BorcHatirlatmaItem(
                    c.Unvan ?? "Adsız Cari",
                    netBorc,
                    enEskiVade,
                    gecikme,
                    durum));
            }

            Hatirlatmalar = new ObservableCollection<BorcHatirlatmaItem>(
                list.OrderByDescending(x => x.GecikmeGunu).ThenByDescending(x => x.Tutar));
            ToplamGecikenCount = list.Count(x => x.GecikmeGunu > 0);
        }
        catch (Exception ex)
        {
            System.Diagnostics.Debug.WriteLine($"[BorcHatirlaticiViewModel] LoadDataAsync Error: {ex.Message}");
        }
    }

    [RelayCommand]
    public void SmsGonder(BorcHatirlatmaItem item)
    {
        if (item == null) return;
        System.Diagnostics.Debug.WriteLine($"[BorcHatirlatici] SMS Bildirimi: {item.CariUnvan} - Tutar: {item.Tutar:N2}");
    }

    [RelayCommand]
    public void EmailGonder(BorcHatirlatmaItem item)
    {
        if (item == null) return;
        System.Diagnostics.Debug.WriteLine($"[BorcHatirlatici] E-Posta Bildirimi: {item.CariUnvan} - Tutar: {item.Tutar:N2}");
    }
}
