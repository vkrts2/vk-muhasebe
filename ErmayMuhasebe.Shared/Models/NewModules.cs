using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Runtime.CompilerServices;

namespace ErmayMuhasebe.Models
{
    public class Teklif : ITenantEntity, IBaseEntity, INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.Now;
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        private string? _teklifNo;
        public string? TeklifNo { get => _teklifNo; set { _teklifNo = value; OnPropertyChanged(); } }
        public int CariId { get; set; }
        public string? CariUuid { get; set; }
        private string? _cariUnvan;
        public string? CariUnvan { get => _cariUnvan; set { _cariUnvan = value; OnPropertyChanged(); } }
        private DateTime _tarih = DateTime.Now;
        public DateTime Tarih { get => _tarih; set { _tarih = value; OnPropertyChanged(); } }
        public DateTime? GecerlilikTarihi { get; set; }
        public DateTime? VadeTarihi { get; set; }
        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); } }
        private decimal _genelToplam;
        public decimal GenelToplam { get => _genelToplam; set { _genelToplam = value; OnPropertyChanged(); } }
        private string? _durum;
        public string? Durum { get => _durum; set { _durum = value; OnPropertyChanged(); } } 
        public string? OdemeBilgisi { get; set; }
        public DateTime KayitTarihi { get; set; } = DateTime.Now;
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }

    public class TeklifDetay : IBaseEntity
    {
        public int Id { get; set; }
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.Now;
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
        public int TeklifId { get; set; }
        public string? TeklifUuid { get; set; }
        public int StokId { get; set; }
        public string? StokUuid { get; set; }
        public string? StokKodu { get; set; }
        public string? StokAdi { get; set; }
        public decimal Miktar { get; set; }
        public decimal TopMiktari { get; set; } 
        public string? Birim { get; set; }
        public decimal BirimFiyat { get; set; } 
        public decimal Fiyat { get => BirimFiyat; set => BirimFiyat = value; } 
        public decimal Tutar { get; set; }
        public double KdvOrani { get; set; }
        public string? Aciklama { get; set; } 
        public string? ParaBirimi { get; set; }
    }

    public class Siparis : ITenantEntity, IBaseEntity, INotifyPropertyChanged
    {
        public event PropertyChangedEventHandler? PropertyChanged;
        protected void OnPropertyChanged([CallerMemberName] string? name = null)
            => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.Now;
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        private string? _siparisNo;
        public string? SiparisNo { get => _siparisNo; set { _siparisNo = value; OnPropertyChanged(); } }
        public int CariId { get; set; }
        public string? CariUuid { get; set; }
        private string? _cariUnvan;
        public string? CariUnvan { get => _cariUnvan; set { _cariUnvan = value; OnPropertyChanged(); } }
        private DateTime _tarih = DateTime.Now;
        public DateTime Tarih { get => _tarih; set { _tarih = value; OnPropertyChanged(); } }
        public DateTime? TeslimatTarihi { get; set; }
        public DateTime? VadeTarihi { get; set; }
        private string? _aciklama;
        public string? Aciklama { get => _aciklama; set { _aciklama = value; OnPropertyChanged(); } }
        public string? PdfNotlar { get; set; }
        private decimal _genelToplam;
        public decimal GenelToplam { get => _genelToplam; set { _genelToplam = value; OnPropertyChanged(); } }
        private string? _durum;
        public string? Durum { get => _durum; set { _durum = value; OnPropertyChanged(); } }
        public string? OdemeBilgisi { get; set; }
        public string? Oncelik { get; set; } 
        public string? BaglantiEvrakNo { get; set; } 
        public DateTime KayitTarihi { get; set; } = DateTime.Now;
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }

    public class SiparisDetay : IBaseEntity
    {
        public int Id { get; set; }
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.Now;
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
        public int SiparisId { get; set; }
        public string? SiparisUuid { get; set; }
        public int StokId { get; set; }
        public string? StokUuid { get; set; }
        public string? StokKodu { get; set; }
        public string? StokAdi { get; set; }
        public decimal Miktar { get; set; }
        public decimal TopMiktari { get; set; } 
        public string? Birim { get; set; } 
        public decimal BirimFiyat { get; set; } 
        public decimal Fiyat { get => BirimFiyat; set => BirimFiyat = value; }
        public decimal Tutar { get; set; }
        public string? Aciklama { get; set; } 
        public string? MiktarAciklama { get; set; }
        public string? ParaBirimi { get; set; }
        public double KdvOrani { get; set; }
    }

    public class FirmaProfili : ITenantEntity
    {
        public int Id { get; set; } = 1;
        public string TenantId { get; set; } = "default";
        public string? FirmaAdi { get; set; }
        public string? Yetkili { get; set; }
        public string? Telefon { get; set; }
        public string? Eposta { get; set; }
        public string? VergiDairesi { get; set; }
        public string? VergiNo { get; set; }
        public string? Adres { get; set; }
        public string? WebSitesi { get; set; }
        public string? LogoUrl { get; set; }
        public string? LogoBase64 { get; set; }
        
        public int StartingYear { get; set; } = 2026;

        public bool LogoFatura { get; set; } = true;
        public bool LogoSiparis { get; set; } = true;
        public bool LogoTeklif { get; set; } = true;
        public bool LogoEkstre { get; set; } = true;
        public bool LogoRaporlar { get; set; } = true;
        public bool LogoTahsilat { get; set; } = true;
        public bool LogoOdeme { get; set; } = true;
        public bool LogoAcilisBakiye { get; set; } = true;

        public string FaturaSize { get; set; } = "A4";
        public string FaturaOrientation { get; set; } = "Dikey";
        
        public string SiparisSize { get; set; } = "A5";
        public string SiparisOrientation { get; set; } = "Dikey";
        
        public string TeklifSize { get; set; } = "A4";
        public string TeklifOrientation { get; set; } = "Dikey";
        
        public string EkstreSize { get; set; } = "A4";
        public string EkstreOrientation { get; set; } = "Dikey";
        
        public string RaporSize { get; set; } = "A4";
        public string RaporOrientation { get; set; } = "Dikey";
        
        public string TahsilatSize { get; set; } = "A5";
        public string TahsilatOrientation { get; set; } = "Dikey";
        
        public string OdemeSize { get; set; } = "A5";
        public string OdemeOrientation { get; set; } = "Dikey";

        public string AcilisBakiyeSize { get; set; } = "A5";
        public string AcilisBakiyeOrientation { get; set; } = "Dikey";

        public DateTime? LastBackupDate { get; set; }
        public string FactoryResetPassword { get; set; } = "";
        
        public bool LowPerformanceMode { get; set; } = false;
        public bool CloudBackupIntegration { get; set; } = false;
        
        public bool EnableLowStockAlert { get; set; } = true;
        public bool EnableOverdueAlert { get; set; } = true;
        public string CustomExcelTemplatePath { get; set; } = "";
        
        public int LowStockThreshold { get; set; } = 5;
        public int OverdueDaysThreshold { get; set; } = 3;
        public bool EnableBackupAlert { get; set; } = true;
        public bool EnableCloudSyncAlert { get; set; } = true;
        public bool EnableDailySummaryAlert { get; set; } = true;
        public bool EnableRiskLimitAlert { get; set; } = true;
        public bool EnableWindowsToastAlert { get; set; } = true;
        public bool EnableChequeSenetAlert { get; set; } = true;
        public bool EnableAgingDebtAlert { get; set; } = true;
        public bool EnableNegativeStockAlert { get; set; } = true;
        public bool EnableDeadStockAlert { get; set; } = true;
        
        public string ShortcutNewInvoice { get; set; } = "F2";
        public string ShortcutNewCari { get; set; } = "F3";
        public string ShortcutNewStok { get; set; } = "F4";
        public string ShortcutOpenRaporlar { get; set; } = "F10";
        public string ShortcutOpenFaturalar { get; set; } = "F6";
        public string ShortcutOpenCariler { get; set; } = "F7";

        public string BackupFolderPath { get; set; } = "";

        public string SmtpHost { get; set; } = "";
        public int SmtpPort { get; set; } = 587;
        public string SmtpUser { get; set; } = "";
        public string SmtpPass { get; set; } = "";
        public bool SmtpSsl { get; set; } = true;

        public string ImapHost { get; set; } = "";
        public int ImapPort { get; set; } = 993;
        public bool ImapSsl { get; set; } = true;

        public string TelegramBotToken { get; set; } = "";
        public string TelegramChatId { get; set; } = "";

        public bool IsFirebaseAuthEnabled { get; set; } = false;
        public string? FirebaseAuthApiKey { get; set; } = "";
        public string? FirebaseAuthDomain { get; set; } = "";
        public string? GoogleClientId { get; set; } = "";
        public string? GoogleClientSecret { get; set; } = "";

        public string? CloudPdfApiUrl { get; set; } = "";
        public string? CloudPdfApiKey { get; set; } = "";
    }


    public class BelgeArsiv : ITenantEntity, IBaseEntity
    {
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public string Uuid { get; set; } = Guid.NewGuid().ToString("D");
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public long Version { get; set; } = 1;
        public string? Ad { get; set; }
        public string? Kategori { get; set; }
        public string? Tur { get; set; }
        public string? Boyut { get; set; }
        public DateTime Tarih { get; set; } = DateTime.Now;
        public string? Veri { get; set; }
        public string? Yol { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }

    public class Note : ITenantEntity, IBaseEntity
    {
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public string Uuid { get; set; } = Guid.NewGuid().ToString("D");
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public long Version { get; set; } = 1;
        public string Title { get; set; } = string.Empty;
        public string Content { get; set; } = string.Empty;
        public string Color { get; set; } = "#FBBF24"; 
        public DateTime CreatedAt { get; set; } = DateTime.Now;
        public int? RelatedId { get; set; } 
        public string? RelatedType { get; set; } 
        public bool IsPinned { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }
}
