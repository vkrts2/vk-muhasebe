using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace ErmayMuhasebe.Models
{
    public class Fatura : INotifyPropertyChanged, ITenantEntity, IBaseEntity
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));

        private int _id;
        public int Id { get => _id; set { _id = value; OnPropertyChanged(); } }

        private string _tenantId = "default";
        public string TenantId { get => _tenantId; set { _tenantId = value; OnPropertyChanged(); } }

        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.Now;
        public string Uuid { get; set; } = Guid.NewGuid().ToString();

        private string? _faturaNo;
        public string? FaturaNo { get => _faturaNo; set { _faturaNo = value; OnPropertyChanged(); } }

        private DateTime _tarih = DateTime.Now;
        public DateTime Tarih { get => _tarih; set { _tarih = value; OnPropertyChanged(); } }

        public int MaliYil { get; set; } = 0;

        private DateTime _vadeTarihi = DateTime.Now;
        public DateTime VadeTarihi { get => _vadeTarihi; set { _vadeTarihi = value; OnPropertyChanged(); } }
        
        private int _cariId;
        public int CariId { get => _cariId; set { _cariId = value; OnPropertyChanged(); } }
        public string? CariUuid { get; set; }

        private string? _cariUnvan;
        public string? CariUnvan { get => _cariUnvan; set { _cariUnvan = value; OnPropertyChanged(); } }

        private string? _vergiDairesi;
        public string? VergiDairesi { get => _vergiDairesi; set { _vergiDairesi = value; OnPropertyChanged(); } }
        private string? _vergiNo;
        public string? VergiNo { get => _vergiNo; set { _vergiNo = value; OnPropertyChanged(); } }
        private string? _adres;
        public string? Adres { get => _adres; set { _adres = value; OnPropertyChanged(); } }

        private string? _tur;
        public string? Tur { get => _tur; set { _tur = value; OnPropertyChanged(); } }

        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); } }
        
        public string? DovizTuru { get; set; } 
        public decimal DovizKuru { get; set; } 

        private decimal _araToplam;
        public decimal AraToplam { get => _araToplam; set { _araToplam = value; OnPropertyChanged(); } }

        private decimal _toplamKDV;
        public decimal ToplamKDV { get => _toplamKDV; set { _toplamKDV = value; OnPropertyChanged(); OnPropertyChanged(nameof(KdvToplam)); } }
        public decimal KdvToplam { get => ToplamKDV; set => ToplamKDV = value; }

        private decimal _iskontoToplam;
        public decimal IskontoToplam { get => _iskontoToplam; set { _iskontoToplam = value; OnPropertyChanged(); } }

        private decimal _genelToplam;
        public decimal GenelToplam { get => _genelToplam; set { _genelToplam = value; OnPropertyChanged(); OnPropertyChanged(nameof(Kalan)); OnPropertyChanged(nameof(Bakiye)); } }

        private decimal _odenen;
        public decimal Odenen { get => _odenen; set { _odenen = value; OnPropertyChanged(); OnPropertyChanged(nameof(Kalan)); OnPropertyChanged(nameof(Bakiye)); } }

        public decimal Kalan => GenelToplam - Odenen; 
        public decimal Bakiye => Kalan; 

        private bool _iptalMi;
        public bool IptalMi { get => _iptalMi; set { _iptalMi = value; OnPropertyChanged(); } }

        public DateTime KayitTarihi { get; set; } = DateTime.Now;

        private string? _odemeSekli = "Açık Hesap";
        public string? OdemeSekli { get => _odemeSekli; set { _odemeSekli = value; OnPropertyChanged(); } }

        public int? KasaId { get; set; }
        public int? BankaId { get; set; }
        
        public string? BaglantiEvrakNo { get; set; }
        public bool IsEArsiv { get; set; }
        public List<FaturaDetay> Detaylar { get; set; } = new();

        private bool _isDeleted;
        public bool IsDeleted { get => _isDeleted; set { _isDeleted = value; OnPropertyChanged(); } }
        public DateTime? DeletedAt { get; set; }
    }
}
