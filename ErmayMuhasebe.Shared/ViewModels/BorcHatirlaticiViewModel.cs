using CommunityToolkit.Mvvm.ComponentModel;
using CommunityToolkit.Mvvm.Input;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories;
using System;
using System.Collections.ObjectModel;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

namespace ErmayMuhasebe.Shared.ViewModels;

public record BorcHatirlatitmaItem(string CariUnvan, decimal Tutar, DateTime Vade, int GecikmeGunu, string Durum, string Telefon);

public abstract partial class BorcHatirlaticiViewModel : ViewModelBase
{
    protected readonly IUnitOfWork _uow;

    [ObservableProperty] private ObservableCollection<BorcHatirlatitmaItem> _hatirlatmalar = new();
    [ObservableProperty] private int _toplamGecikenCount;
    [ObservableProperty] private decimal _toplamGecikenTutar;
    [ObservableProperty] private bool _isLoading;
    [ObservableProperty] private string _errorMessage = "";
    [ObservableProperty] private string _successMessage = "";

    public BorcHatirlaticiViewModel(IUnitOfWork uow)
    {
        _uow = uow;
    }

    public virtual async Task LoadDataAsync()
    {
        try
        {
            IsLoading = true;
            var cariler = await _uow.Cariler.GetAllAsync();
            var faturalar = await _uow.Faturalar.GetAllAsync();

            var acikFaturalar = faturalar
                .Where(f => !f.IsDeleted && !f.IptalMi && (f.GenelToplam - f.Odenen) > 0.01m)
                .ToList();

            var list = new List<BorcHatirlatitmaItem>();
            DateTime today = DateTime.Today;

            foreach (var c in cariler.Where(x => !x.IsDeleted && (x.Borc - x.Alacak) > 0.01m))
            {
                var bakiye = c.Borc - c.Alacak;
                var cariFaturalari = acikFaturalar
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
                string durum = gecikme > 0 ? "VADESİ GEÇTİ" : "VADESİ YAKLAŞIYOR";

                list.Add(new BorcHatirlatitmaItem(
                    c.Unvan ?? "İsimsiz Cari",
                    bakiye,
                    enEskiVade,
                    gecikme,
                    durum,
                    c.Telefon ?? "Girilmemiş"));
            }

            await InvokeOnUIThreadAsync(() =>
            {
                Hatirlatmalar = new ObservableCollection<BorcHatirlatitmaItem>(
                    list.OrderByDescending(x => x.GecikmeGunu).ThenByDescending(x => x.Tutar));
                ToplamGecikenCount = list.Count(x => x.GecikmeGunu > 0);
                ToplamGecikenTutar = list.Sum(x => x.Tutar);
            });
        }
        catch (Exception ex)
        {
            ErrorMessage = $"Veri yükleme hatası: {ex.Message}";
        }
        finally
        {
            IsLoading = false;
        }
    }

    [RelayCommand]
    public abstract Task SendSmsAsync(BorcHatirlatitmaItem item);

    [RelayCommand]
    public abstract Task SendEmailAsync(BorcHatirlatitmaItem item);
}
