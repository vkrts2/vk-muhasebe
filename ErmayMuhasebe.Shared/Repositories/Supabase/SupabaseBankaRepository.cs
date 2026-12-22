using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    /// <summary>
    /// Handles BOTH public.bankalar and public.kasalar cleanly without id=1 collisions:
    /// rows from kasalar are tagged KartTuru="Kasa", while rows from bankalar preserve their bank type.
    /// Mutations and deletes ALWAYS target the matching table via Uuid + KartTuru.
    /// </summary>
    public class SupabaseBankaRepository : SupabaseRepositoryBase<BankaKart>, IBankaRepository
    {
        public SupabaseBankaRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "bankalar";
        protected override string DefaultOrder => "banka_adi.asc";
        protected override string[] CacheDependencies => new[] { "bankalar", "banka_hareketler", "kasalar", "kasa_hareketler" };

        protected override int GetEntityId(BankaKart entity) => entity.Id;
        protected override void SetEntityId(BankaKart entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(BankaKart entity) => entity.Uuid;
        protected override void SetEntityUuid(BankaKart entity, string uuid) => entity.Uuid = uuid;

        private static bool IsKasa(BankaKart? kart) =>
            kart != null && string.Equals(kart.KartTuru?.Trim(), "Kasa", StringComparison.OrdinalIgnoreCase);

        protected override BankaKart MapFromJson(JsonElement el) => MapBankaFromJson(el, _client.CurrentTenantId);

        protected override Dictionary<string, object?> MapToPayload(BankaKart entity)
        {
            if (IsKasa(entity))
            {
                return new Dictionary<string, object?>
                {
                    ["kasa_kodu"] = string.IsNullOrWhiteSpace(entity.HesapNo) ? "KAS-001" : entity.HesapNo,
                    ["kasa_adi"] = entity.BankaAdi ?? "MERKEZ KASA",
                    ["hesap_adi"] = entity.BankaAdi ?? "MERKEZ KASA",
                    ["hesap_turu"] = "KASA",
                    ["para_birimi"] = string.IsNullOrWhiteSpace(entity.DovizTuru) ? "TRY" : entity.DovizTuru,
                    ["doviz_cinsi"] = string.IsNullOrWhiteSpace(entity.DovizTuru) ? "TRY" : entity.DovizTuru,
                    ["acilis_bakiye"] = entity.AcilisBakiyesi,
                    ["acilis_bakiyesi"] = entity.AcilisBakiyesi,
                    ["bakiye"] = entity.GuncelBakiye,
                    ["guncel_bakiye"] = entity.GuncelBakiye,
                    ["mali_yil"] = _yearContext.CurrentYear,
                    ["is_active"] = true,
                    ["aktif"] = true
                };
            }

            return new Dictionary<string, object?>
            {
                ["banka_adi"] = entity.BankaAdi ?? string.Empty,
                ["hesap_adi"] = entity.BankaAdi ?? string.Empty,
                ["sube_adi"] = entity.SubeAdi ?? string.Empty,
                ["sube_kodu"] = entity.SubeKodu ?? string.Empty,
                ["hesap_no"] = entity.HesapNo ?? string.Empty,
                ["iban"] = entity.IBAN ?? string.Empty,
                ["para_birimi"] = string.IsNullOrWhiteSpace(entity.DovizTuru) ? "TRY" : entity.DovizTuru,
                ["doviz_turu"] = string.IsNullOrWhiteSpace(entity.DovizTuru) ? "TRY" : entity.DovizTuru,
                ["yetkili"] = entity.Yetkili ?? string.Empty,
                ["telefon"] = entity.Telefon ?? string.Empty,
                ["kart_turu"] = string.IsNullOrWhiteSpace(entity.KartTuru) ? "Vadesiz" : entity.KartTuru,
                ["acilis_bakiye"] = entity.AcilisBakiyesi,
                ["acilis_bakiyesi"] = entity.AcilisBakiyesi,
                ["bakiye"] = entity.GuncelBakiye,
                ["guncel_bakiye"] = entity.GuncelBakiye,
                ["mali_yil"] = _yearContext.CurrentYear,
                ["is_active"] = true,
                ["aktif"] = true
            };
        }

        public override async Task<List<BankaKart>> GetAllAsync()
        {
            var bankTask = _client.QueryRawAsync("bankalar", order: "banka_adi.asc");
            var kasaTask = _client.QueryRawAsync("kasalar", order: "kasa_adi.asc");
            await Task.WhenAll(bankTask, kasaTask).ConfigureAwait(false);

            var list = new List<BankaKart>(bankTask.Result.Count + kasaTask.Result.Count);
            foreach (var r in kasaTask.Result) list.Add(MapKasaFromJson(r, _client.CurrentTenantId));
            foreach (var r in bankTask.Result) list.Add(MapBankaFromJson(r, _client.CurrentTenantId));

            return list.OrderBy(b => b.BankaAdi ?? string.Empty).ToList();
        }

        public override async Task<BankaKart?> GetByIdAsync(int id)
        {
            if (id <= 0) return null;
            var el = await _client.GetByIdAsync("bankalar", id).ConfigureAwait(false);
            if (el.HasValue) return MapBankaFromJson(el.Value, _client.CurrentTenantId);

            var kEl = await _client.GetByIdAsync("kasalar", id).ConfigureAwait(false);
            return kEl.HasValue ? MapKasaFromJson(kEl.Value, _client.CurrentTenantId) : null;
        }

        public override async Task<BankaKart?> GetByUuidAsync(string uuid)
        {
            if (string.IsNullOrWhiteSpace(uuid)) return null;
            var el = await _client.GetByUuidAsync("bankalar", uuid.Trim()).ConfigureAwait(false);
            if (el.HasValue) return MapBankaFromJson(el.Value, _client.CurrentTenantId);

            var kEl = await _client.GetByUuidAsync("kasalar", uuid.Trim()).ConfigureAwait(false);
            return kEl.HasValue ? MapKasaFromJson(kEl.Value, _client.CurrentTenantId) : null;
        }

        public override async Task<int> SaveAsync(BankaKart entity)
        {
            if (entity == null) throw new ArgumentNullException(nameof(entity));
            string targetTable = IsKasa(entity) ? "kasalar" : "bankalar";
            string uuid = EnsureUuid(entity);
            int id = entity.Id;

            var payload = MapToPayload(entity);
            payload["uuid"] = uuid;
            payload["tenant_id"] = _client.CurrentTenantId;
            payload["updated_at"] = DateTime.UtcNow.ToString("o");
            payload["is_deleted"] = false;
            payload["deleted_at"] = null;

            JsonElement savedRow;
            if (id <= 0)
            {
                savedRow = await _client.InsertAsync(targetTable, payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
            }
            else
            {
                savedRow = await _client.UpdateByUuidAsync(targetTable, uuid, payload, throwIfNotFound: false).ConfigureAwait(false);
                if (savedRow.ValueKind != JsonValueKind.Object)
                {
                    savedRow = await _client.UpdateByIdAsync(targetTable, id, payload, throwIfNotFound: true).ConfigureAwait(false);
                }
            }

            if (savedRow.ValueKind == JsonValueKind.Object)
            {
                int serverId = SupabaseDataClient.GetInt(savedRow, "id", id);
                string serverUuid = SupabaseDataClient.GetString(savedRow, "uuid", uuid);
                if (serverId > 0) entity.Id = serverId;
                if (!string.IsNullOrWhiteSpace(serverUuid)) entity.Uuid = serverUuid;
            }

            _client.InvalidateCache(CacheDependencies);
            return entity.Id;
        }

        public override async Task<int> DeleteAsync(BankaKart entity)
        {
            if (entity == null) return 0;
            string targetTable = IsKasa(entity) ? "kasalar" : "bankalar";

            bool ok = !string.IsNullOrWhiteSpace(entity.Uuid)
                ? await _client.SoftDeleteByUuidAsync(targetTable, entity.Uuid).ConfigureAwait(false)
                : false;

            if (!ok && entity.Id > 0)
                ok = await _client.SoftDeleteByIdAsync(targetTable, entity.Id).ConfigureAwait(false);

            if (ok) _client.InvalidateCache(CacheDependencies);
            return ok ? 1 : 0;
        }

        public override async Task<int> DeleteAsync(int id)
        {
            // Disambiguate when possible; only delete from bankalar by raw int id since kasalar also uses id=1
            bool ok = await _client.SoftDeleteByIdAsync("bankalar", id).ConfigureAwait(false);
            if (ok) _client.InvalidateCache(CacheDependencies);
            return ok ? 1 : 0;
        }

        public async Task<List<BankaHareket>> GetHareketlerAsync(int bankaId)
        {
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    "banka_hareketler",
                    MapHareketFromJson,
                    $"banka_id=eq.{bankaId}&or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync("banka_hareketler", MapHareketFromJson, $"banka_id=eq.{bankaId}", order: "tarih.desc").ConfigureAwait(false);
                return all.Where(h => h.Tarih.Year == yil).ToList();
            }
        }

        public async Task<List<BankaHareket>> GetHareketlerByUuidAsync(string bankaUuid)
        {
            if (string.IsNullOrWhiteSpace(bankaUuid)) return new List<BankaHareket>();
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    "banka_hareketler",
                    MapHareketFromJson,
                    $"banka_uuid=eq.{Uri.EscapeDataString(bankaUuid.Trim())}&or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync("banka_hareketler", MapHareketFromJson, $"banka_uuid=eq.{Uri.EscapeDataString(bankaUuid.Trim())}", order: "tarih.desc").ConfigureAwait(false);
                return all.Where(h => h.Tarih.Year == yil).ToList();
            }
        }

        public async Task<List<BankaHareket>> GetAllHareketlerAsync()
        {
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    "banka_hareketler",
                    MapHareketFromJson,
                    $"or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync("banka_hareketler", MapHareketFromJson, order: "tarih.desc").ConfigureAwait(false);
                return all.Where(h => h.Tarih.Year == yil).ToList();
            }
        }

        public async Task<decimal> GetBakiyeAsync(int bankaId)
        {
            var card = await _client.GetByIdAsync("bankalar", bankaId, select: "guncel_bakiye,bakiye").ConfigureAwait(false);
            return card.HasValue
                ? SupabaseDataClient.GetFirstDecimal(card.Value, "guncel_bakiye", "bakiye")
                : 0m;
        }

        public async Task<int> SaveHareketAsync(BankaHareket hareket)
        {
            if (hareket == null) throw new ArgumentNullException(nameof(hareket));
            if (string.IsNullOrWhiteSpace(hareket.Uuid)) hareket.Uuid = Guid.NewGuid().ToString();

            if (string.IsNullOrWhiteSpace(hareket.BankaUuid) && hareket.BankaId > 0)
            {
                var b = await _client.GetByIdAsync("bankalar", hareket.BankaId, select: "uuid,banka_adi").ConfigureAwait(false);
                if (b.HasValue)
                {
                    hareket.BankaUuid = SupabaseDataClient.GetString(b.Value, "uuid");
                    if (string.IsNullOrWhiteSpace(hareket.BankaAdi)) hareket.BankaAdi = SupabaseDataClient.GetString(b.Value, "banka_adi");
                }
            }

            var payload = new Dictionary<string, object?>
            {
                ["uuid"] = hareket.Uuid,
                ["tenant_id"] = _client.CurrentTenantId,
                ["banka_id"] = hareket.BankaId > 0 ? hareket.BankaId : null,
                ["banka_uuid"] = string.IsNullOrWhiteSpace(hareket.BankaUuid) ? null : hareket.BankaUuid,
                ["cari_id"] = hareket.CariId,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(hareket.CariUuid) ? null : hareket.CariUuid,
                ["cari_unvan"] = hareket.CariUnvan ?? string.Empty,
                ["fatura_id"] = hareket.FaturaId,
                ["fatura_uuid"] = hareket.FaturaUuid,
                ["evrak_no"] = hareket.EvrakNo ?? string.Empty,
                ["belge_no"] = hareket.EvrakNo ?? string.Empty,
                ["islem_turu"] = hareket.IslemTuru ?? string.Empty,
                ["hareket_turu"] = hareket.Giren >= hareket.Cikan ? "Giriş" : "Çıkış",
                ["giren"] = hareket.Giren,
                ["cikan"] = hareket.Cikan,
                ["yatan"] = hareket.Giren,
                ["ceken"] = hareket.Cikan,
                ["gelir"] = hareket.Giren,
                ["gider"] = hareket.Cikan,
                ["tutar"] = hareket.Tutar > 0 ? hareket.Tutar : Math.Max(hareket.Giren, hareket.Cikan),
                ["aciklama"] = hareket.Aciklama ?? string.Empty,
                ["ref_id"] = hareket.RefId ?? string.Empty,
                ["yonlendirilen_cari_id"] = hareket.YonlendirilenCariId,
                ["yonlendirilen_cari_uuid"] = string.IsNullOrWhiteSpace(hareket.YonlendirilenCariUuid) ? null : hareket.YonlendirilenCariUuid,
                ["yonlendirilen_cari_unvan"] = hareket.YonlendirilenCariUnvan ?? string.Empty,
                ["tarih"] = ToIsoUtc(hareket.Tarih),
                ["mali_yil"] = NormalizeYear(0, _yearContext, hareket.Tarih),
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            JsonElement saved = hareket.Id <= 0
                ? await _client.InsertAsync("banka_hareketler", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false)
                : await _client.UpdateByUuidAsync("banka_hareketler", hareket.Uuid, payload, throwIfNotFound: false).ConfigureAwait(false);

            if (saved.ValueKind != JsonValueKind.Object && hareket.Id > 0)
            {
                saved = await _client.UpdateByIdAsync("banka_hareketler", hareket.Id, payload, throwIfNotFound: true).ConfigureAwait(false);
            }

            if (saved.ValueKind == JsonValueKind.Object)
            {
                hareket.Id = SupabaseDataClient.GetInt(saved, "id", hareket.Id);
            }

            _client.InvalidateCache(CacheDependencies);
            return hareket.Id;
        }

        public async Task<int> DeleteHareketAsync(BankaHareket hareket)
        {
            if (hareket == null) return 0;
            bool ok = !string.IsNullOrWhiteSpace(hareket.Uuid)
                ? await _client.SoftDeleteByUuidAsync("banka_hareketler", hareket.Uuid).ConfigureAwait(false)
                : (hareket.Id > 0 && await _client.SoftDeleteByIdAsync("banka_hareketler", hareket.Id).ConfigureAwait(false));
            if (ok) _client.InvalidateCache(CacheDependencies);
            return ok ? 1 : 0;
        }

        public async Task<int> DeleteHareketAsync(int id)
        {
            if (id <= 0) return 0;
            bool ok = await _client.SoftDeleteByIdAsync("banka_hareketler", id).ConfigureAwait(false);
            if (ok) _client.InvalidateCache(CacheDependencies);
            return ok ? 1 : 0;
        }

        public async Task<int> RecalculateBalanceAsync(int bankaId)
        {
            await _client.RpcAsync("auto_repair_system_integrity", new
            {
                p_tenant_id = _client.CurrentTenantId
            }, idempotentRetry: true, invalidateTables: CacheDependencies).ConfigureAwait(false);
            return 1;
        }

        private static BankaKart MapBankaFromJson(JsonElement el, string tenantFallback)
        {
            string kartTuru = SupabaseDataClient.GetString(el, "kart_turu", "Vadesiz");
            if (string.Equals(kartTuru.Trim(), "Kasa", StringComparison.OrdinalIgnoreCase))
                kartTuru = "Vadesiz";

            return new BankaKart
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", tenantFallback),
                BankaAdi = SupabaseDataClient.GetFirstString(el, "banka_adi", "hesap_adi"),
                SubeAdi = SupabaseDataClient.GetString(el, "sube_adi"),
                SubeKodu = SupabaseDataClient.GetString(el, "sube_kodu"),
                HesapNo = SupabaseDataClient.GetString(el, "hesap_no"),
                IBAN = SupabaseDataClient.GetString(el, "iban"),
                DovizTuru = SupabaseDataClient.GetFirstString(el, "doviz_turu", "para_birimi") is var dv && !string.IsNullOrWhiteSpace(dv) ? dv : "TRY",
                Yetkili = SupabaseDataClient.GetString(el, "yetkili"),
                Telefon = SupabaseDataClient.GetString(el, "telefon"),
                KartTuru = kartTuru,
                AcilisBakiyesi = SupabaseDataClient.GetFirstDecimal(el, "acilis_bakiyesi", "acilis_bakiye"),
                GuncelBakiye = SupabaseDataClient.GetFirstDecimal(el, "guncel_bakiye", "bakiye"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        private static BankaKart MapKasaFromJson(JsonElement el, string tenantFallback)
        {
            return new BankaKart
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", tenantFallback),
                BankaAdi = SupabaseDataClient.GetFirstString(el, "kasa_adi", "hesap_adi"),
                HesapNo = SupabaseDataClient.GetFirstString(el, "kasa_kodu", "hesap_no"),
                DovizTuru = SupabaseDataClient.GetFirstString(el, "para_birimi", "doviz_cinsi") is var dv && !string.IsNullOrWhiteSpace(dv) ? dv : "TRY",
                KartTuru = "Kasa",
                AcilisBakiyesi = SupabaseDataClient.GetFirstDecimal(el, "acilis_bakiyesi", "acilis_bakiye"),
                GuncelBakiye = SupabaseDataClient.GetFirstDecimal(el, "guncel_bakiye", "bakiye"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        internal static BankaHareket MapHareketFromJson(JsonElement el)
        {
            return new BankaHareket
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id"),
                BankaId = SupabaseDataClient.GetInt(el, "banka_id"),
                BankaUuid = SupabaseDataClient.GetString(el, "banka_uuid"),
                BankaAdi = SupabaseDataClient.GetString(el, "banka_adi"),
                IBAN = SupabaseDataClient.GetString(el, "iban"),
                CariId = SupabaseDataClient.GetNullableInt(el, "cari_id"),
                CariUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                CariUnvan = SupabaseDataClient.GetString(el, "cari_unvan"),
                FaturaId = SupabaseDataClient.GetNullableInt(el, "fatura_id"),
                FaturaUuid = SupabaseDataClient.GetString(el, "fatura_uuid"),
                EvrakNo = SupabaseDataClient.GetFirstString(el, "evrak_no", "belge_no"),
                IslemTuru = SupabaseDataClient.GetString(el, "islem_turu"),
                Giren = SupabaseDataClient.GetFirstDecimal(el, "giren", "yatan", "gelir"),
                Cikan = SupabaseDataClient.GetFirstDecimal(el, "cikan", "ceken", "gider"),
                Tutar = SupabaseDataClient.GetDecimal(el, "tutar"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                RefId = SupabaseDataClient.GetString(el, "ref_id"),
                YonlendirilenCariId = SupabaseDataClient.GetNullableInt(el, "yonlendirilen_cari_id"),
                YonlendirilenCariUuid = SupabaseDataClient.GetString(el, "yonlendirilen_cari_uuid"),
                YonlendirilenCariUnvan = SupabaseDataClient.GetString(el, "yonlendirilen_cari_unvan"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }
    }
}
