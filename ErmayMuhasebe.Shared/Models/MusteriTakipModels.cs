using System;
using System.Text.Json.Serialization;

namespace ErmayMuhasebe.Models
{
    public class MusteriTakipKlasor : ITenantEntity, IBaseEntity
    {
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public int CariId { get; set; }
        public string CariUnvan { get; set; } = string.Empty;
        public string? CariKod { get; set; }
        public string? Telefon { get; set; }
        public string? Yetkili { get; set; }
        public string? Etiket { get; set; } // Örn: "Sıcak Müşteri", "Teklif Verildi", "Önemli"
        public string Renk { get; set; } = "#3B82F6"; // Klasör renk teması
        public DateTime OlusturmaTarihi { get; set; } = DateTime.Now;
        public DateTime SonIslemTarihi { get; set; } = DateTime.Now;
        public string? Aciklama { get; set; }
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }

    public class MusteriTakipDetay : ITenantEntity, IBaseEntity
    {
        public int Id { get; set; }
        public string TenantId { get; set; } = "default";
        public string Uuid { get; set; } = Guid.NewGuid().ToString();
        public long Version { get; set; } = 1;
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;
        public int KlasorId { get; set; }
        public int CariId { get; set; }
        public string Baslik { get; set; } = string.Empty;
        public string? Icerik { get; set; }
        public string Tip { get; set; } = "Not"; // "Not", "Gorusme", "Fiyat", "Gorsel"
        public decimal? FiyatBilgisi { get; set; }
        public string ParaBirimi { get; set; } = "₺";
        public string? DosyaYolu { get; set; }
        public string? GorselBase64 { get; set; }
        public DateTime Tarih { get; set; } = DateTime.Now;
        public bool IsDeleted { get; set; }
        public DateTime? DeletedAt { get; set; }
    }

    public class MusteriTakipGorev : ITenantEntity, IBaseEntity
    {
        [JsonPropertyName("id")]
        public int Id { get; set; }

        [JsonPropertyName("uuid")]
        public string Uuid { get; set; } = Guid.NewGuid().ToString();

        [JsonPropertyName("tenant_id")]
        public string TenantId { get; set; } = "tenant_ermay_master";

        [JsonPropertyName("klasor_id")]
        public int? KlasorId { get; set; }

        [JsonPropertyName("klasor_uuid")]
        public string? KlasorUuid { get; set; } = string.Empty;

        [JsonPropertyName("cari_id")]
        public int? CariId { get; set; }

        [JsonPropertyName("baslik")]
        public string Baslik { get; set; } = string.Empty;

        [JsonPropertyName("aciklama")]
        public string? Aciklama { get; set; } = string.Empty;

        [JsonPropertyName("gorev_tarihi")]
        public DateTime GorevTarihi { get; set; } = DateTime.Today;

        [JsonPropertyName("tamamlandi")]
        public bool Tamamlandi { get; set; }

        [JsonPropertyName("tamamlanma_tarihi")]
        public DateTime? TamamlanmaTarihi { get; set; }

        [JsonPropertyName("is_deleted")]
        public bool IsDeleted { get; set; }

        [JsonPropertyName("deleted_at")]
        public DateTime? DeletedAt { get; set; }

        [JsonPropertyName("version")]
        public long Version { get; set; } = 1;

        [JsonPropertyName("created_at")]
        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        [JsonPropertyName("updated_at")]
        public DateTime UpdatedAt { get; set; } = DateTime.UtcNow;

        [JsonPropertyName("device_id")]
        public string? DeviceId { get; set; } = "desktop";

        [JsonIgnore]
        public bool IsGecikmis => !Tamamlandi && GorevTarihi.ToLocalTime().Date < DateTime.Today;

        [JsonIgnore]
        public bool IsBugun => !Tamamlandi && GorevTarihi.ToLocalTime().Date == DateTime.Today;

        [JsonIgnore]
        public string GorevTarihiFormatli => GorevTarihi.ToLocalTime().ToString("dd.MM.yyyy");
    }
}
