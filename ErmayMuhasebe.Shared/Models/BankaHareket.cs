using System;
using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace ErmayMuhasebe.Models
{
    public class BankaHareket : ITenantEntity, IBaseEntity, INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.Now;
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
        public int BankaId { get; set; }
        public string? BankaUuid { get; set; }
        private string? _bankaAdi;
        public string? BankaAdi { get => _bankaAdi; set { _bankaAdi = value; OnPropertyChanged(); } } 
        public string? IBAN { get; set; } 
        
        private DateTime _tarih = DateTime.Now;
        public DateTime Tarih { get => _tarih; set { _tarih = value; OnPropertyChanged(); } }
        private string? _evrakNo;
        public string? EvrakNo { get => _evrakNo; set { _evrakNo = value; OnPropertyChanged(); } }
        private string? _islemTuru;
        public string? IslemTuru { get => _islemTuru; set { _islemTuru = value; OnPropertyChanged(); } }

        private int? _yonlendirilenCariId;
        public int? YonlendirilenCariId { get => _yonlendirilenCariId; set { _yonlendirilenCariId = value; OnPropertyChanged(); } }
        public string? YonlendirilenCariUuid { get; set; }
        private string? _yonlendirilenCariUnvan;
        public string? YonlendirilenCariUnvan { get => _yonlendirilenCariUnvan; set { _yonlendirilenCariUnvan = value; OnPropertyChanged(); } }
        public DateTime? YonlendirmeTarihi { get; set; }
        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); } }
        private string? _cariUnvan;
        public string? CariUnvan { get => _cariUnvan; set { _cariUnvan = value; OnPropertyChanged(); } }
        private int? _cariId;
        public int? CariId { get => _cariId; set { _cariId = value; OnPropertyChanged(); } }
        public string? CariUuid { get; set; }
        public int? FaturaId { get; set; }
        public string? FaturaUuid { get; set; }
        public string? RefId { get; set; }
        
        private decimal _giren;
        public decimal Giren { get => _giren; set { _giren = value; OnPropertyChanged(); } }
        private decimal _cikan;
        public decimal Cikan { get => _cikan; set { _cikan = value; OnPropertyChanged(); } }
        private decimal _tutar;
        public decimal Tutar { get => _tutar; set { _tutar = value; OnPropertyChanged(); } }
        public int BankaKartId { get => BankaId; set => BankaId = value; } 

        public string? DekontPath { get; set; }
        private string? _durum = "Tamamlandı";
        public string? Durum { get => _durum; set { _durum = value; OnPropertyChanged(); } }
    }
}
