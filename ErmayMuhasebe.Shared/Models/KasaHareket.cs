using System;
using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace ErmayMuhasebe.Models
{
    public class KasaHareket : ITenantEntity, IBaseEntity, INotifyPropertyChanged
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
        public int KasaId { get; set; }
        public string? KasaUuid { get; set; }
        private DateTime _tarih = DateTime.Now;
        public DateTime Tarih { get => _tarih; set { _tarih = value; OnPropertyChanged(); } }
        private string? _evrakNo;
        public string? EvrakNo { get => _evrakNo; set { _evrakNo = value; OnPropertyChanged(); } }
        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); OnPropertyChanged(nameof(DisplayAciklama)); } }
        private string? _cariUnvan;
        public string? CariUnvan { get => _cariUnvan; set { _cariUnvan = value; OnPropertyChanged(); OnPropertyChanged(nameof(DisplayAciklama)); } }

        public string DisplayAciklama
        {
            get
            {
                bool hasCari = !string.IsNullOrWhiteSpace(CariUnvan);
                bool hasAciklama = !string.IsNullOrWhiteSpace(Aciklama);
                if (hasCari && !hasAciklama) return CariUnvan!;
                if (hasCari && hasAciklama && !Aciklama!.Contains(CariUnvan!, StringComparison.OrdinalIgnoreCase))
                    return $"{CariUnvan} - {Aciklama}";
                return Aciklama ?? string.Empty;
            }
        }
        private int? _cariId;
        public int? CariId { get => _cariId; set { _cariId = value; OnPropertyChanged(); } }
        public string? CariUuid { get; set; }
        private string? _islemTuru;
        public string? IslemTuru { get => _islemTuru; set { _islemTuru = value; OnPropertyChanged(); } } 
        public int? FaturaId { get; set; }
        public string? FaturaUuid { get; set; }
        public string? RefId { get; set; }
        private int? _yonlendirilenCariId;
        public int? YonlendirilenCariId { get => _yonlendirilenCariId; set { _yonlendirilenCariId = value; OnPropertyChanged(); } }
        public string? YonlendirilenCariUuid { get; set; }
        private string? _yonlendirilenCariUnvan;
        public string? YonlendirilenCariUnvan { get => _yonlendirilenCariUnvan; set { _yonlendirilenCariUnvan = value; OnPropertyChanged(); } }
        public DateTime? YonlendirmeTarihi { get; set; }

        private decimal _giren;
        public decimal Giren { get => _giren; set { _giren = value; OnPropertyChanged(); OnPropertyChanged(nameof(Tutar)); } }
        private decimal _cikan;
        public decimal Cikan { get => _cikan; set { _cikan = value; OnPropertyChanged(); OnPropertyChanged(nameof(Tutar)); } }
        
        private decimal _tutar;
        public decimal Tutar 
        { 
            get => _tutar != 0 ? _tutar : (Giren > 0 ? Giren : Cikan); 
            set { _tutar = value; OnPropertyChanged(); }
        }
    }
}
