using System;
using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace ErmayMuhasebe.Models
{
    public class Cek : ITenantEntity, IBaseEntity, INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public string Uuid { get; set; } = Guid.NewGuid().ToString("D");
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public long Version { get; set; } = 1;
        private string? _cekNo;
        public string? CekNo { get => _cekNo; set { _cekNo = value; OnPropertyChanged(); } }
        private int? _cariId;
        public int? CariId { get => _cariId; set { _cariId = value; OnPropertyChanged(); } } 
        public string? CariUuid { get; set; }
        private string? _cariUnvan;
        public string? CariUnvan { get => _cariUnvan; set { _cariUnvan = value; OnPropertyChanged(); } }
        private DateTime _islemTarihi = DateTime.Now;
        public DateTime IslemTarihi { get => _islemTarihi; set { _islemTarihi = value; OnPropertyChanged(); } }

        private string? _portfoyNo;
        public string? PortfoyNo { get => _portfoyNo; set { _portfoyNo = value; OnPropertyChanged(); } }
        private string? _seriNo;
        public string? SeriNo { get => _seriNo; set { _seriNo = value; OnPropertyChanged(); } }
        private DateTime _vadeTarihi;
        public DateTime VadeTarihi { get => _vadeTarihi; set { _vadeTarihi = value; OnPropertyChanged(); } }
        private decimal _tutar;
        public decimal Tutar { get => _tutar; set { _tutar = value; OnPropertyChanged(); } }
        
        private string? _borclu;
        public string? Borclu { get => _borclu; set { _borclu = value; OnPropertyChanged(); OnPropertyChanged(nameof(AsilBorclu)); } }
        public string? AsilBorclu { get => Borclu; set => Borclu = value; } 

        private string? _banka;
        public string? Banka { get => _banka; set { _banka = value; OnPropertyChanged(); } }
        private string? _sube;
        public string? Sube { get => _sube; set { _sube = value; OnPropertyChanged(); } }
        private string? _hesapNo;
        public string? HesapNo { get => _hesapNo; set { _hesapNo = value; OnPropertyChanged(); } }
        
        private string? _cekTuru;
        public string? CekTuru { get => _cekTuru; set { _cekTuru = value; OnPropertyChanged(); } } 
        private string? _durum;
        public string? Durum { get => _durum; set { _durum = value; OnPropertyChanged(); } } 
        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); } }
        public string? IslemTuru { get; set; }

        private int? _yonlendirilenCariId;
        public int? YonlendirilenCariId { get => _yonlendirilenCariId; set { _yonlendirilenCariId = value; OnPropertyChanged(); } }
        public string? YonlendirilenCariUuid { get; set; }
        private string? _yonlendirilenCariUnvan;
        public string? YonlendirilenCariUnvan { get => _yonlendirilenCariUnvan; set { _yonlendirilenCariUnvan = value; OnPropertyChanged(); } }
        public DateTime? YonlendirmeTarihi { get; set; }

        public string? GorselYoluOn { get; set; }
        public string? GorselYoluArka { get; set; }
        public string? GorselYolu { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }

    public class Senet : ITenantEntity, IBaseEntity, INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public string Uuid { get; set; } = Guid.NewGuid().ToString("D");
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public long Version { get; set; } = 1;
        private string? _senetNo;
        public string? SenetNo { get => _senetNo; set { _senetNo = value; OnPropertyChanged(); } }
        private int? _cariId;
        public int? CariId { get => _cariId; set { _cariId = value; OnPropertyChanged(); } } 
        public string? CariUuid { get; set; }
        private string? _cariUnvan;
        public string? CariUnvan { get => _cariUnvan; set { _cariUnvan = value; OnPropertyChanged(); } }

        private string? _portfoyNo;
        public string? PortfoyNo { get => _portfoyNo; set { _portfoyNo = value; OnPropertyChanged(); } }
        private DateTime _vadeTarihi;
        public DateTime VadeTarihi { get => _vadeTarihi; set { _vadeTarihi = value; OnPropertyChanged(); } }
        private decimal _tutar;
        public decimal Tutar { get => _tutar; set { _tutar = value; OnPropertyChanged(); } }
        private string? _borclu;
        public string? Borclu { get => _borclu; set { _borclu = value; OnPropertyChanged(); OnPropertyChanged(nameof(AsilBorclu)); } }
        public string? AsilBorclu { get => Borclu; set => Borclu = value; }

        private string? _senetTuru;
        public string? SenetTuru { get => _senetTuru; set { _senetTuru = value; OnPropertyChanged(); } }
        private string? _durum;
        public string? Durum { get => _durum; set { _durum = value; OnPropertyChanged(); } }
        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); } }
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }
}
