using System;
using System.Collections.Generic;
using System.Linq;
using System.Net;
using System.Net.Http;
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
        protected override string[] CacheDependencies => new[] { "musteri_takip_klasorler", "musteri_takip_detaylar", "musteri_takip_gorevler" };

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

        public override async Task<int> DeleteAsync(int id)
        {
            int res = await base.DeleteAsync(id).ConfigureAwait(false);
            if (res > 0)
            {
                try { await _client.SoftDeleteWhereAsync("musteri_takip_detaylar", $"klasor_id=eq.{id}").ConfigureAwait(false); } catch { }
                try { await _client.SoftDeleteWhereAsync("musteri_takip_gorevler", $"klasor_id=eq.{id}").ConfigureAwait(false); } catch { }
                _client.InvalidateCache(CacheDependencies);
            }
            return res;
        }

        public override async Task<int> DeleteAsync(MusteriTakipKlasor entity)
        {
            int res = await base.DeleteAsync(entity).ConfigureAwait(false);
            if (res > 0 && entity != null)
            {
                if (entity.Id > 0)
                {
                    try { await _client.SoftDeleteWhereAsync("musteri_takip_detaylar", $"klasor_id=eq.{entity.Id}").ConfigureAwait(false); } catch { }
                    try { await _client.SoftDeleteWhereAsync("musteri_takip_gorevler", $"klasor_id=eq.{entity.Id}").ConfigureAwait(false); } catch { }
                }
                if (!string.IsNullOrWhiteSpace(entity.Uuid))
                {
                    try { await _client.SoftDeleteWhereAsync("musteri_takip_gorevler", $"klasor_uuid=eq.{Uri.EscapeDataString(entity.Uuid.Trim())}").ConfigureAwait(false); } catch { }
                }
                _client.InvalidateCache(CacheDependencies);
            }
            return res;
        }

        public async Task<List<MusteriTakipGorev>> GetGorevlerByKlasorIdAsync(int klasorId, string? klasorUuid = null)
        {
            string? filter = null;
            string cleanUuid = (klasorUuid ?? string.Empty).Trim();

            if (klasorId > 0 && !string.IsNullOrWhiteSpace(cleanUuid))
            {
                filter = $"or=(klasor_id.eq.{klasorId},klasor_uuid.eq.{Uri.EscapeDataString(cleanUuid)})";
            }
            else if (klasorId > 0)
            {
                filter = $"klasor_id=eq.{klasorId}";
            }
            else if (!string.IsNullOrWhiteSpace(cleanUuid))
            {
                filter = $"klasor_uuid=eq.{Uri.EscapeDataString(cleanUuid)}";
            }

            if (string.IsNullOrWhiteSpace(filter))
            {
                return new List<MusteriTakipGorev>();
            }

            try
            {
                return await _client.GetListAsync(
                    "musteri_takip_gorevler",
                    MapGorevFromJson,
                    filter,
                    order: "tamamlandi.asc,gorev_tarihi.asc").ConfigureAwait(false);
            }
            catch (Exception ex) when (IsMissingGorevlerTableException(ex))
            {
                AppLogger.Warn("SupabaseMusteriTakipRepository", $"musteri_takip_gorevler tablosu bulunamadı; boş görev listesi dönülüyor: {ex.Message}");
                return new List<MusteriTakipGorev>();
            }
        }

        public async Task<List<MusteriTakipGorev>> GetAllActiveGorevlerAsync()
        {
            try
            {
                return await _client.GetListAsync(
                    "musteri_takip_gorevler",
                    MapGorevFromJson,
                    "or=(tamamlandi.is.false,tamamlandi.is.null)",
                    order: "gorev_tarihi.asc").ConfigureAwait(false);
            }
            catch (Exception ex) when (IsMissingGorevlerTableException(ex))
            {
                AppLogger.Warn("SupabaseMusteriTakipRepository", $"musteri_takip_gorevler tablosu bulunamadı; boş aktif görev listesi dönülüyor: {ex.Message}");
                return new List<MusteriTakipGorev>();
            }
        }

        private static bool IsMissingGorevlerTableException(Exception ex)
        {
            if (ex is SupabaseException sx)
            {
                if (sx.StatusCode == HttpStatusCode.NotFound ||
                    string.Equals(sx.PgCode, "42P01", StringComparison.OrdinalIgnoreCase) ||
                    string.Equals(sx.PgCode, "PGRST205", StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }

                string msg = $"{sx.Message} {sx.Details} {sx.Hint}";
                if (msg.Contains("PGRST205", StringComparison.OrdinalIgnoreCase) ||
                    msg.Contains("42P01", StringComparison.OrdinalIgnoreCase) ||
                    msg.Contains("Could not find the table", StringComparison.OrdinalIgnoreCase) ||
                    msg.Contains("does not exist", StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }

            if (ex is HttpRequestException hre)
            {
                string msg = hre.Message ?? string.Empty;
                if (hre.StatusCode == HttpStatusCode.NotFound ||
                    msg.Contains("404", StringComparison.OrdinalIgnoreCase) ||
                    msg.Contains("PGRST205", StringComparison.OrdinalIgnoreCase) ||
                    msg.Contains("42P01", StringComparison.OrdinalIgnoreCase) ||
                    msg.Contains("Could not find the table", StringComparison.OrdinalIgnoreCase) ||
                    msg.Contains("does not exist", StringComparison.OrdinalIgnoreCase))
                {
                    return true;
                }
            }

            return false;
        }

        public async Task<int> SaveGorevAsync(MusteriTakipGorev gorev)
        {
            if (gorev == null) throw new ArgumentNullException(nameof(gorev));
            if (string.IsNullOrWhiteSpace(gorev.Uuid)) gorev.Uuid = Guid.NewGuid().ToString();
            if (gorev.GorevTarihi.Year < 1900) gorev.GorevTarihi = DateTime.Today;
            if (gorev.Tamamlandi && !gorev.TamamlanmaTarihi.HasValue) gorev.TamamlanmaTarihi = DateTime.UtcNow;
            if (!gorev.Tamamlandi) gorev.TamamlanmaTarihi = null;
            if (gorev.Version <= 0) gorev.Version = 1;
            if (string.IsNullOrWhiteSpace(gorev.DeviceId)) gorev.DeviceId = "desktop";

            var payload = new Dictionary<string, object?>
            {
                ["uuid"] = gorev.Uuid,
                ["tenant_id"] = _client.CurrentTenantId,
                ["klasor_id"] = gorev.KlasorId is > 0 ? gorev.KlasorId : null,
                ["klasor_uuid"] = gorev.KlasorUuid ?? string.Empty,
                ["cari_id"] = gorev.CariId is > 0 ? gorev.CariId : null,
                ["baslik"] = gorev.Baslik ?? string.Empty,
                ["aciklama"] = gorev.Aciklama ?? string.Empty,
                ["gorev_tarihi"] = ToIsoUtc(gorev.GorevTarihi),
                ["tamamlandi"] = gorev.Tamamlandi,
                ["tamamlanma_tarihi"] = ToNullableIsoUtc(gorev.TamamlanmaTarihi),
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["version"] = gorev.Version,
                ["updated_at"] = DateTime.UtcNow.ToString("o"),
                ["device_id"] = gorev.DeviceId
            };

            JsonElement saved = gorev.Id <= 0
                ? await _client.InsertAsync("musteri_takip_gorevler", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false)
                : await _client.UpdateByUuidAsync("musteri_takip_gorevler", gorev.Uuid, payload, throwIfNotFound: false).ConfigureAwait(false);

            if (saved.ValueKind != JsonValueKind.Object && gorev.Id > 0)
            {
                saved = await _client.UpdateByIdAsync("musteri_takip_gorevler", gorev.Id, payload, throwIfNotFound: true).ConfigureAwait(false);
            }

            if (saved.ValueKind == JsonValueKind.Object)
            {
                gorev.Id = SupabaseDataClient.GetInt(saved, "id", gorev.Id);
                string serverUuid = SupabaseDataClient.GetString(saved, "uuid", gorev.Uuid);
                if (!string.IsNullOrWhiteSpace(serverUuid)) gorev.Uuid = serverUuid;
            }

            if (gorev.KlasorId is > 0)
            {
                await _client.PatchWhereAsync(TableName, $"id=eq.{gorev.KlasorId.Value}",
                    new Dictionary<string, object?> { ["son_islem_tarihi"] = DateTime.UtcNow.ToString("o") }).ConfigureAwait(false);
            }

            _client.InvalidateCache(CacheDependencies);
            return gorev.Id;
        }

        public async Task<bool> ToggleGorevTamamlandiAsync(int id, bool tamamlandi)
        {
            if (id <= 0) return false;
            var nowIso = DateTime.UtcNow.ToString("o");
            var patch = new Dictionary<string, object?>
            {
                ["tamamlandi"] = tamamlandi,
                ["tamamlanma_tarihi"] = tamamlandi ? nowIso : null,
                ["updated_at"] = nowIso
            };

            var rows = await _client.PatchWhereAsync("musteri_takip_gorevler", $"id=eq.{id}", patch, throwIfZeroRows: false).ConfigureAwait(false);
            if (rows.Count > 0)
            {
                _client.InvalidateCache(CacheDependencies);
                return true;
            }
            return false;
        }

        public async Task<int> DeleteGorevAsync(int id)
        {
            if (id <= 0) return 0;
            bool ok = await _client.SoftDeleteByIdAsync("musteri_takip_gorevler", id).ConfigureAwait(false);
            if (ok) _client.InvalidateCache(CacheDependencies);
            return ok ? 1 : 0;
        }

        private static MusteriTakipGorev MapGorevFromJson(JsonElement el) => new()
        {
            Id = SupabaseDataClient.GetInt(el, "id"),
            Uuid = SupabaseDataClient.GetString(el, "uuid"),
            TenantId = SupabaseDataClient.GetString(el, "tenant_id"),
            KlasorId = SupabaseDataClient.GetNullableInt(el, "klasor_id"),
            KlasorUuid = SupabaseDataClient.GetString(el, "klasor_uuid"),
            CariId = SupabaseDataClient.GetNullableInt(el, "cari_id"),
            Baslik = SupabaseDataClient.GetString(el, "baslik"),
            Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
            GorevTarihi = SupabaseDataClient.GetDateTime(el, "gorev_tarihi"),
            Tamamlandi = SupabaseDataClient.GetBool(el, "tamamlandi", false),
            TamamlanmaTarihi = SupabaseDataClient.GetNullableDateTime(el, "tamamlanma_tarihi"),
            IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
            DeletedAt = SupabaseDataClient.GetNullableDateTime(el, "deleted_at"),
            Version = SupabaseDataClient.GetLong(el, "version", 1),
            CreatedAt = SupabaseDataClient.GetDateTime(el, "created_at"),
            UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at"),
            DeviceId = SupabaseDataClient.GetString(el, "device_id", "system")
        };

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
