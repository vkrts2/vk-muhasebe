using System;
using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace ErmayMuhasebe.Models
{
    public class StokHareket : INotifyPropertyChanged, ITenantEntity, IBaseEntity
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));

        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.Now;
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }

        private string _tenantId = "default";
        public string TenantId { get => _tenantId; set { _tenantId = value; OnPropertyChanged(); } }

        private int _id;
        public int Id { get => _id; set { _id = value; OnPropertyChanged(); } }

        private int _stokId;
        public int StokId { get => _stokId; set { _stokId = value; OnPropertyChanged(); } }
        public string? StokUuid { get; set; }

        private string? _evrakNo;
        public string? EvrakNo { get => _evrakNo; set { _evrakNo = value; OnPropertyChanged(); } }
        private string? _islemTuru;
        public string? IslemTuru { get => _islemTuru; set { _islemTuru = value; OnPropertyChanged(); OnPropertyChanged(nameof(IsGiris)); } } 
        private DateTime _tarih = DateTime.Now;
        public DateTime Tarih { get => _tarih; set { _tarih = value; OnPropertyChanged(); } }
        private decimal _giren;
        public decimal Giren { get => _giren; set { _giren = value; OnPropertyChanged(); OnPropertyChanged(nameof(IsGiris)); } }
        private decimal _cikan;
        public decimal Cikan { get => _cikan; set { _cikan = value; OnPropertyChanged(); OnPropertyChanged(nameof(IsGiris)); } }
        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); } }
        private decimal _fiyat;
        public decimal Fiyat { get => _fiyat; set { _fiyat = value; OnPropertyChanged(); } }
        private string? _birim;
        public string? Birim { get => _birim; set { _birim = value; OnPropertyChanged(); } }
        public string? EvrakTuru { get; set; }
        private string? _stokKodu;
        public string? StokKodu { get => _stokKodu; set { _stokKodu = value; OnPropertyChanged(); } }
        private string? _stokAdi;
        public string? StokAdi { get => _stokAdi; set { _stokAdi = value; OnPropertyChanged(); } }
        private decimal _miktar;
        public decimal Miktar { get => _miktar; set { _miktar = value; OnPropertyChanged(); } }

        private decimal _kalanMiktar;
        public decimal KalanMiktar { get => _kalanMiktar; set { _kalanMiktar = value; OnPropertyChanged(); } }
        public int? FaturaId { get; set; }
        public string? FaturaUuid { get; set; }
        public int StokKartId { get => StokId; set => StokId = value; }
        public bool IsGiris
        {
            get
            {
                if (Giren > 0 && Cikan == 0) return true;
                if (Cikan > 0 && Giren == 0) return false;
                return IsStockInflow(IslemTuru);
            }
        }

        private static string NormalizeTurkish(string text)
        {
            if (string.IsNullOrWhiteSpace(text)) return string.Empty;
            return text
                .Replace('İ', 'i')
                .Replace('I', 'i')
                .Replace('ı', 'i')
                .Replace('i', 'i')
                .Replace('Ş', 's')
                .Replace('ş', 's')
                .Replace('Ğ', 'g')
                .Replace('ğ', 'g')
                .Replace('Ü', 'u')
                .Replace('ü', 'u')
                .Replace('Ö', 'o')
                .Replace('ö', 'o')
                .Replace('Ç', 'c')
                .Replace('ç', 'c')
                .Trim()
                .ToLowerInvariant();
        }

        public static bool IsStockInflow(string? islemTuru)
        {
            if (string.IsNullOrWhiteSpace(islemTuru)) return false;
            string norm = NormalizeTurkish(islemTuru);

            if (norm.Contains("satis iade"))
                return true;

            if (norm.Contains("alis iade"))
                return false;

            if (norm.Contains("alis") ||
                norm.Contains("giris") ||
                norm.Contains("giren") ||
                norm.Contains("acilis") ||
                norm.Contains("devir") ||
                norm.Contains("sayim fazlasi"))
            {
                return true;
            }

            return false;
        }
    }
}
