using System;
using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace ErmayMuhasebe.Models
{
    public class KrediKartiIslem : ITenantEntity, IBaseEntity, INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public string Uuid { get; set; } = Guid.NewGuid().ToString("D");
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public long Version { get; set; } = 1;
        
        private int _musteriId;
        public int MusteriId { get => _musteriId; set { _musteriId = value; OnPropertyChanged(); } }
        public string? MusteriUuid { get; set; }
        private string? _musteriUnvan;
        public string? MusteriUnvan { get => _musteriUnvan; set { _musteriUnvan = value; OnPropertyChanged(); } }
        
        private DateTime _tarih = DateTime.Now;
        public DateTime Tarih { get => _tarih; set { _tarih = value; OnPropertyChanged(); } }
        public DateTime? VadeTarihi { get; set; }
        private decimal _tutar;
        public decimal Tutar { get => _tutar; set { _tutar = value; OnPropertyChanged(); } }
        
        private string? _banka;
        public string? Banka { get => _banka; set { _banka = value; OnPropertyChanged(); } }
        private string? _kartNo;
        public string? KartNo { get => _kartNo; set { _kartNo = value; OnPropertyChanged(); } }
        private string? _onayKodu;
        public string? OnayKodu { get => _onayKodu; set { _onayKodu = value; OnPropertyChanged(); } }
        
        private string? _durum = "Portföyde";
        public string? Durum { get => _durum; set { _durum = value; OnPropertyChanged(); } }
        
        private int? _yonlendirilenCariId;
        public int? YonlendirilenCariId { get => _yonlendirilenCariId; set { _yonlendirilenCariId = value; OnPropertyChanged(); } }
        public string? YonlendirilenCariUuid { get; set; }
        private string? _yonlendirilenCariUnvan;
        public string? YonlendirilenCariUnvan { get => _yonlendirilenCariUnvan; set { _yonlendirilenCariUnvan = value; OnPropertyChanged(); } }
        public DateTime? YonlendirmeTarihi { get; set; }
        
        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); } }
        public string? IslemTuru { get; set; }
        public string? SlipDosyaYolu { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }
}
