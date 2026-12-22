using System;
using System.Collections.Generic;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseBelgeArsivRepository : SupabaseRepositoryBase<BelgeArsiv>, IBelgeArsivRepository
    {
        public SupabaseBelgeArsivRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "belge_arsiv";
        protected override string DefaultOrder => "tarih.desc";

        protected override int GetEntityId(BelgeArsiv entity) => entity.Id;
        protected override void SetEntityId(BelgeArsiv entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(BelgeArsiv entity) => entity.Uuid;
        protected override void SetEntityUuid(BelgeArsiv entity, string uuid) => entity.Uuid = uuid;

        protected override BelgeArsiv MapFromJson(JsonElement el)
        {
            return new BelgeArsiv
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                Ad = SupabaseDataClient.GetFirstString(el, "ad", "belge_adi"),
                Kategori = SupabaseDataClient.GetString(el, "kategori"),
                Tur = SupabaseDataClient.GetFirstString(el, "tur", "belge_turu"),
                Boyut = SupabaseDataClient.GetString(el, "boyut"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                Veri = SupabaseDataClient.GetString(el, "veri"),
                Yol = SupabaseDataClient.GetFirstString(el, "yol", "dosya_yolu"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(BelgeArsiv entity)
        {
            return new Dictionary<string, object?>
            {
                ["ad"] = entity.Ad ?? string.Empty,
                ["belge_adi"] = entity.Ad ?? string.Empty,
                ["kategori"] = entity.Kategori ?? string.Empty,
                ["tur"] = entity.Tur ?? string.Empty,
                ["belge_turu"] = entity.Tur ?? string.Empty,
                ["boyut"] = entity.Boyut ?? string.Empty,
                ["tarih"] = ToIsoUtc(entity.Tarih),
                ["veri"] = entity.Veri ?? string.Empty,
                ["yol"] = entity.Yol ?? string.Empty,
                ["dosya_yolu"] = entity.Yol ?? string.Empty
            };
        }

        public async Task<List<BelgeArsiv>> GetByKategoriAsync(string kategori)
        {
            if (string.IsNullOrWhiteSpace(kategori)) return await GetAllAsync().ConfigureAwait(false);
            return await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"kategori=eq.{Uri.EscapeDataString(kategori.Trim())}",
                order: DefaultOrder).ConfigureAwait(false);
        }
    }
}
