using System;
using System.Collections.Generic;

namespace ErmayMuhasebe.Models
{
    public class StokSayimFisi : ITenantEntity, IBaseEntity
    {
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public string Uuid { get; set; } = Guid.NewGuid().ToString("D");
        public string? FisNo { get; set; }
        public DateTime Tarih { get; set; } = DateTime.Now;
        public string? Aciklama { get; set; }
        public string? SayimYapan { get; set; }
        public bool IsApplied { get; set; } // Stoklara işlendi mi?
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
        public List<StokSayimDetay> Detaylar { get; set; } = new();
    }

    public class StokSayimDetay : IBaseEntity
    {
        public int Id { get; set; }
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public string Uuid { get; set; } = Guid.NewGuid().ToString("D");
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
        public int FisId { get; set; }
        public string? FisUuid { get; set; }
        public int StokId { get; set; }
        public string? StokUuid { get; set; }
        public string? StokKodu { get; set; }
        public string? StokAdi { get; set; }
        
        public decimal MevcutMiktar { get; set; } // Sistemdeki
        public decimal SayilanMiktar { get; set; } // Gerçek
        public decimal Fark { get => SayilanMiktar - MevcutMiktar; }
        
        public string? Aciklama { get; set; }
    }
}
