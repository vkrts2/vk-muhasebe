using System;

namespace ErmayMuhasebe.Models
{
    public class Gorev : ITenantEntity, IBaseEntity
    {
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public string? Baslik { get; set; }
        public string? Aciklama { get; set; }
        public int AtananPersonelId { get; set; }
        public string? AtananPersonelAd { get; set; }
        public string? Durum { get; set; } 
        public string? Oncelik { get; set; }
        public DateTime SonTarih { get; set; }
        public DateTime BitisTarihi { get; set; }
        public DateTime OlusturmaTarihi { get; set; } = DateTime.Now;
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }
}
