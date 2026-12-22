using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseMusteriTakipRepository : SupabaseRepositoryBase<MusteriTakipKlasor>, IMusteriTakipRepository
    {
        public SupabaseMusteriTakipRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "musteri_takip_klasorler";
        protected override string DefaultOrder => "son_islem_tarihi.desc";
        protected override string[] CacheDependencies => new[] { "musteri_takip_klasorler", "musteri_takip_detaylar" };

        protected override int GetEntityId(MusteriTakipKlasor entity) => entity.Id;
        protected override void SetEntityId(MusteriTakipKlasor entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(MusteriTakipKlasor entity) => entity.Uuid;
        protected override void SetEntityUuid(MusteriTakipKlasor entity, string uuid) => entity.Uuid = uuid;

        protected override MusteriTakipKlasor MapFromJson(JsonElement el)
        {
            return new MusteriTakipKlasor
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                CariId = SupabaseDataClient.GetInt(el, "cari_id"),
                CariUnvan = SupabaseDataClient.GetString(el, "cari_unvan"),
                CariKod = SupabaseDataClient.GetString(el, "cari_kod"),
                Telefon = SupabaseDataClient.GetString(el, "telefon"),
                Yetkili = SupabaseDataClient.GetString(el, "yetkili"),
                Etiket = SupabaseDataClient.GetString(el, "etiket"),
                Renk = SupabaseDataClient.GetString(el, "renk", "#3B82F6"),
                OlusturmaTarihi = SupabaseDataClient.GetDateTime(el, "olusturma_tarihi", SupabaseDataClient.GetDateTime(el, "created_at")),
                SonIslemTarihi = SupabaseDataClient.GetDateTime(el, "son_islem_tarihi"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(MusteriTakipKlasor entity)
        {
            return new Dictionary<string, object?>
            {
                ["cari_id"] = entity.CariId > 0 ? entity.CariId : null,
                ["cari_unvan"] = entity.CariUnvan ?? string.Empty,
                ["cari_kod"] = entity.CariKod ?? string.Empty,
                ["telefon"] = entity.Telefon ?? string.Empty,
                ["yetkili"] = entity.Yetkili ?? string.Empty,
                ["etiket"] = entity.Etiket ?? string.Empty,
                ["klasor_adi"] = entity.CariUnvan ?? string.Empty,
                ["renk"] = string.IsNullOrWhiteSpace(entity.Renk) ? "#3B82F6" : entity.Renk,
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["olusturma_tarihi"] = ToIsoUtc(entity.OlusturmaTarihi),
                ["son_islem_tarihi"] = DateTime.UtcNow.ToString("o")
            };
        }

        public Task<List<MusteriTakipKlasor>> GetKlasorlerAsync() => GetAllAsync();

        public async Task<MusteriTakipKlasor?> GetByCariIdAsync(int cariId)
        {
            var list = await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"cari_id=eq.{cariId}&limit=1",
                pageSize: 1).ConfigureAwait(false);
            return list.FirstOrDefault();
        }

        public override Task<int> SaveAsync(MusteriTakipKlasor entity)
        {
            entity.SonIslemTarihi = DateTime.Now;
            return base.SaveAsync(entity);
        }

        public Task<List<MusteriTakipDetay>> GetDetaylarByKlasorIdAsync(int klasorId)
        {
            return _client.GetListAsync(
                "musteri_takip_detaylar",
                MapDetayFromJson,
                $"klasor_id=eq.{klasorId}",
                order: "tarih.desc");
        }

        public Task<List<MusteriTakipDetay>> GetDetaylarByTipAsync(int klasorId, string tip)
        {
            return _client.GetListAsync(
                "musteri_takip_detaylar",
                MapDetayFromJson,
                $"klasor_id=eq.{klasorId}&tip=eq.{Uri.EscapeDataString(tip)}",
                order: "tarih.desc");
        }

        public async Task<int> SaveDetayAsync(MusteriTakipDetay detay)
        {
            if (detay == null) throw new ArgumentNullException(nameof(detay));
            if (string.IsNullOrWhiteSpace(detay.Uuid)) detay.Uuid = Guid.NewGuid().ToString();
            if (detay.Tarih.Year < 1900) detay.Tarih = DateTime.Now;

            var payload = new Dictionary<string, object?>
            {
                ["uuid"] = detay.Uuid,
                ["tenant_id"] = _client.CurrentTenantId,
                ["klasor_id"] = detay.KlasorId,
                ["cari_id"] = detay.CariId,
                ["baslik"] = detay.Baslik ?? string.Empty,
                ["icerik"] = detay.Icerik ?? string.Empty,
                ["tip"] = string.IsNullOrWhiteSpace(detay.Tip) ? "Not" : detay.Tip,
                ["fiyat_bilgisi"] = detay.FiyatBilgisi,
                ["para_birimi"] = string.IsNullOrWhiteSpace(detay.ParaBirimi) ? "₺" : detay.ParaBirimi,
                ["dosya_yolu"] = detay.DosyaYolu ?? string.Empty,
                ["gorsel_base64"] = detay.GorselBase64 ?? string.Empty,
                ["tarih"] = ToIsoUtc(detay.Tarih),
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            JsonElement saved = detay.Id <= 0
                ? await _client.InsertAsync("musteri_takip_detaylar", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false)
                : await _client.UpdateByUuidAsync("musteri_takip_detaylar", detay.Uuid, payload, throwIfNotFound: false).ConfigureAwait(false);

            if (saved.ValueKind != JsonValueKind.Object && detay.Id > 0)
            {
                saved = await _client.UpdateByIdAsync("musteri_takip_detaylar", detay.Id, payload, throwIfNotFound: true).ConfigureAwait(false);
            }

            if (saved.ValueKind == JsonValueKind.Object)
                detay.Id = SupabaseDataClient.GetInt(saved, "id", detay.Id);

            if (detay.KlasorId > 0)
            {
                await _client.PatchWhereAsync(TableName, $"id=eq.{detay.KlasorId}",
                    new Dictionary<string, object?> { ["son_islem_tarihi"] = DateTime.UtcNow.ToString("o") }).ConfigureAwait(false);
            }

            _client.InvalidateCache(CacheDependencies);
            return detay.Id;
        }

        public async Task<int> DeleteDetayAsync(int id)
        {
            if (id <= 0) return 0;
            bool ok = await _client.SoftDeleteByIdAsync("musteri_takip_detaylar", id).ConfigureAwait(false);
            if (ok) _client.InvalidateCache(CacheDependencies);
            return ok ? 1 : 0;
        }

        private static MusteriTakipDetay MapDetayFromJson(JsonElement el) => new()
        {
            Id = SupabaseDataClient.GetInt(el, "id"),
            Uuid = SupabaseDataClient.GetString(el, "uuid"),
            TenantId = SupabaseDataClient.GetString(el, "tenant_id"),
            KlasorId = SupabaseDataClient.GetInt(el, "klasor_id"),
            CariId = SupabaseDataClient.GetInt(el, "cari_id"),
            Baslik = SupabaseDataClient.GetString(el, "baslik"),
            Icerik = SupabaseDataClient.GetString(el, "icerik"),
            Tip = SupabaseDataClient.GetString(el, "tip", "Not"),
            FiyatBilgisi = el.TryGetProperty("fiyat_bilgisi", out var fp) && fp.ValueKind == JsonValueKind.Number ? fp.GetDecimal() : null,
            ParaBirimi = SupabaseDataClient.GetString(el, "para_birimi", "₺"),
            DosyaYolu = SupabaseDataClient.GetString(el, "dosya_yolu"),
            GorselBase64 = SupabaseDataClient.GetString(el, "gorsel_base64"),
            Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
            IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
            UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
        };
    }
}
