using System;
using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace ErmayMuhasebe.Models
{
    public class CariHareket : ITenantEntity, INotifyPropertyChanged, IBaseEntity
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));

        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.Now;
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }

        private int _id;
        public int Id { get => _id; set { _id = value; OnPropertyChanged(); } }

        public string TenantId { get; set; } = "default";
        
        private int _cariId;
        public int CariId { get => _cariId; set { _cariId = value; OnPropertyChanged(); } }
        public string? CariUuid { get; set; }
        
        private string? _cariUnvan;
        public string? CariUnvan { get => _cariUnvan; set { _cariUnvan = value; OnPropertyChanged(); } }
        
        private DateTime _tarih = DateTime.Now;
        public DateTime Tarih { get => _tarih; set { _tarih = value; OnPropertyChanged(); } }
        private DateTime? _vade;
        public DateTime? Vade { get => _vade; set { _vade = value; OnPropertyChanged(); } } 
        
        private string? _evrakNo;
        public string? EvrakNo { get => _evrakNo; set { _evrakNo = value; OnPropertyChanged(); } }
        private string? _islemTuru;
        public string? IslemTuru { get => _islemTuru; set { _islemTuru = value; OnPropertyChanged(); } }
        private string? _odemeSekli;
        public string? OdemeSekli { get => _odemeSekli; set { _odemeSekli = value; OnPropertyChanged(); } }
        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); } }
        
        private decimal _borc;
        public decimal Borc { get => _borc; set { _borc = value; OnPropertyChanged(); } }
        private decimal _alacak;
        public decimal Alacak { get => _alacak; set { _alacak = value; OnPropertyChanged(); } }
        
        private decimal _kalanBakiye;
        public decimal KalanBakiye { get => _kalanBakiye; set { _kalanBakiye = value; OnPropertyChanged(); } }
        
        public string? SlipImage { get; set; } 
        private int? _faturaId;
        public int? FaturaId { get => _faturaId; set { _faturaId = value; OnPropertyChanged(); } }
        public string? FaturaUuid { get; set; }
        public string? RefId { get; set; }
        private int? _yonlendirilenCariId;
        public int? YonlendirilenCariId { get => _yonlendirilenCariId; set { _yonlendirilenCariId = value; OnPropertyChanged(); } }
        public string? YonlendirilenCariUuid { get; set; }
        private string? _yonlendirilenCariUnvan;
        public string? YonlendirilenCariUnvan { get => _yonlendirilenCariUnvan; set { _yonlendirilenCariUnvan = value; OnPropertyChanged(); } }

        private bool _isSelected;
        public bool IsSelected { get => _isSelected; set { _isSelected = value; OnPropertyChanged(); } }
    }
}
