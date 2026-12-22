using System;
using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace ErmayMuhasebe.Models
{
    public class BankaKart : ITenantEntity, IBaseEntity, INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.Now;
        public string Uuid { get; set; } = Guid.NewGuid().ToString();

        private string? _bankaAdi;
        public string? BankaAdi { get => _bankaAdi; set { _bankaAdi = value; OnPropertyChanged(); } }
        private string? _subeAdi;
        public string? SubeAdi { get => _subeAdi; set { _subeAdi = value; OnPropertyChanged(); } }
        private string? _subeKodu;
        public string? SubeKodu { get => _subeKodu; set { _subeKodu = value; OnPropertyChanged(); } }
        private string? _hesapNo;
        public string? HesapNo { get => _hesapNo; set { _hesapNo = value; OnPropertyChanged(); } }
        private string? _iban;
        public string? IBAN { get => _iban; set { _iban = value; OnPropertyChanged(); } }
        
        private string? _dovizTuru = "TL";
        public string? DovizTuru { get => _dovizTuru; set { _dovizTuru = value; OnPropertyChanged(); } }
        private string? _yetkili;
        public string? Yetkili { get => _yetkili; set { _yetkili = value; OnPropertyChanged(); } }
        private string? _telefon;
        public string? Telefon { get => _telefon; set { _telefon = value; OnPropertyChanged(); } }
        
        private string? _kartTuru;
        public string? KartTuru { get => _kartTuru; set { _kartTuru = value; OnPropertyChanged(); } }
        
        private decimal _acilisBakiyesi;
        public decimal AcilisBakiyesi { get => _acilisBakiyesi; set { _acilisBakiyesi = value; OnPropertyChanged(); } }
        private decimal _guncelBakiye;
        public decimal GuncelBakiye { get => _guncelBakiye; set { _guncelBakiye = value; OnPropertyChanged(); OnPropertyChanged(nameof(Bakiye)); OnPropertyChanged(nameof(MevcutBakiye)); } } 
        public decimal Bakiye { get => GuncelBakiye; set => GuncelBakiye = value; } 
        public decimal MevcutBakiye { get => GuncelBakiye; set => GuncelBakiye = value; } 
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }
}
