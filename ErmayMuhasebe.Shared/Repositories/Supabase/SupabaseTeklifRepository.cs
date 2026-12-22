using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseTeklifRepository : SupabaseRepositoryBase<Teklif>, ITeklifRepository
    {
        public SupabaseTeklifRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "teklifler";
        protected override string DefaultOrder => "tarih.desc";
        protected override string[] CacheDependencies => new[] { "teklifler", "teklif_detaylar", "siparisler", "siparis_detaylar" };

        protected override int GetEntityId(Teklif entity) => entity.Id;
        protected override void SetEntityId(Teklif entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(Teklif entity) => entity.Uuid;
        protected override void SetEntityUuid(Teklif entity, string uuid) => entity.Uuid = uuid;

        protected override Teklif MapFromJson(JsonElement el)
        {
            return new Teklif
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                TeklifNo = SupabaseDataClient.GetString(el, "teklif_no"),
                CariId = SupabaseDataClient.GetInt(el, "cari_id"),
                CariUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                CariUnvan = SupabaseDataClient.GetString(el, "cari_unvan"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                GecerlilikTarihi = SupabaseDataClient.GetNullableDateTime(el, "gecerlilik_tarihi"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                GenelToplam = SupabaseDataClient.GetDecimal(el, "genel_toplam"),
                Durum = SupabaseDataClient.GetString(el, "durum", "Bekliyor"),
                OdemeBilgisi = SupabaseDataClient.GetString(el, "odeme_bilgisi"),
                KayitTarihi = SupabaseDataClient.GetDateTime(el, "created_at"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(Teklif entity)
        {
            return new Dictionary<string, object?>
            {
                ["teklif_no"] = entity.TeklifNo ?? string.Empty,
                ["teklif_turu"] = "Satış Teklifi",
                ["tur"] = "Satış Teklifi",
                ["cari_id"] = entity.CariId > 0 ? entity.CariId : null,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(entity.CariUuid) ? null : entity.CariUuid,
                ["cari_unvan"] = entity.CariUnvan ?? string.Empty,
                ["tarih"] = ToIsoUtc(entity.Tarih),
                ["gecerlilik_tarihi"] = ToNullableIsoUtc(entity.GecerlilikTarihi),
                ["genel_toplam"] = entity.GenelToplam,
                ["ara_toplam"] = entity.GenelToplam,
                ["durum"] = entity.Durum ?? "Bekliyor",
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["odeme_bilgisi"] = entity.OdemeBilgisi ?? string.Empty,
                ["mali_yil"] = NormalizeYear(0, _yearContext, entity.Tarih)
            };
        }

        public override async Task<List<Teklif>> GetAllAsync()
        {
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    TableName,
                    MapFromJson,
                    $"or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: DefaultOrder).ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync(TableName, MapFromJson, order: DefaultOrder).ConfigureAwait(false);
                return all.Where(t => t.Tarih.Year == yil).ToList();
            }
        }

        public async Task<List<TeklifDetay>> GetDetaylarAsync(int teklifId)
        {
            if (teklifId <= 0) return new List<TeklifDetay>();
            return await _client.GetListAsync(
                "teklif_detaylar",
                MapDetayFromJson,
                $"teklif_id=eq.{teklifId}",
                order: "id.asc").ConfigureAwait(false);
        }

        public async Task<List<TeklifDetay>> GetAllDetaylarAsync()
        {
            return await _client.GetListAsync(
                "teklif_detaylar",
                MapDetayFromJson,
                order: "id.asc").ConfigureAwait(false);
        }

        public async Task<int> SaveWithDetailsAsync(Teklif teklif, List<TeklifDetay> detaylar)
        {
            if (teklif == null) throw new ArgumentNullException(nameof(teklif));
            EnsureUuid(teklif);
            if (string.IsNullOrWhiteSpace(teklif.TeklifNo))
            {
                teklif.TeklifNo = ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.GenerateTeklifNo();
            }

            if (string.IsNullOrWhiteSpace(teklif.CariUuid) && teklif.CariId > 0)
            {
                var c = await _client.GetByIdAsync("cariler", teklif.CariId, select: "uuid,unvan").ConfigureAwait(false);
                if (c.HasValue)
                {
                    teklif.CariUuid = SupabaseDataClient.GetString(c.Value, "uuid");
                    if (string.IsNullOrWhiteSpace(teklif.CariUnvan)) teklif.CariUnvan = SupabaseDataClient.GetString(c.Value, "unvan");
                }
            }

            var hdr = MapToPayload(teklif);
            hdr["id"] = teklif.Id > 0 ? teklif.Id : null;
            hdr["uuid"] = teklif.Uuid;

            var lines = (detaylar ?? new List<TeklifDetay>()).Select(d =>
            {
                if (string.IsNullOrWhiteSpace(d.Uuid)) d.Uuid = Guid.NewGuid().ToString();
                return new Dictionary<string, object?>
                {
                    ["uuid"] = d.Uuid,
                    ["stok_id"] = d.StokId > 0 ? d.StokId : null,
                    ["stok_uuid"] = string.IsNullOrWhiteSpace(d.StokUuid) ? null : d.StokUuid,
                    ["stok_kodu"] = d.StokKodu ?? string.Empty,
                    ["stok_adi"] = d.StokAdi ?? string.Empty,
                    ["birim"] = string.IsNullOrWhiteSpace(d.Birim) ? "Adet" : d.Birim,
                    ["miktar"] = d.Miktar,
                    ["birim_fiyat"] = d.BirimFiyat,
                    ["kdv_orani"] = d.KdvOrani,
                    ["tutar"] = d.Tutar,
                    ["toplam_tutar"] = d.Tutar,
                    ["aciklama"] = d.Aciklama ?? string.Empty
                };
            }).ToList();

            var res = await _client.RpcAsync("save_teklif_atomic", new
            {
                p_payload = new Dictionary<string, object?>
                {
                    ["tenant_id"] = _client.CurrentTenantId,
                    ["idempotency_key"] = Guid.NewGuid().ToString("N"),
                    ["teklif"] = hdr,
                    ["detaylar"] = lines
                }
            }, idempotentRetry: true, invalidateTables: CacheDependencies).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", false))
            {
                throw new InvalidOperationException(SupabaseDataClient.GetString(res, "message", "Teklif kaydedilemedi."));
            }

            int serverId = SupabaseDataClient.GetInt(res, "teklif_id", teklif.Id);
            if (serverId > 0) teklif.Id = serverId;
            return teklif.Id;
        }

        public async Task<int?> ConvertToSiparisAtomicAsync(int teklifId, string? siparisNo = null)
        {
            string finalSiparisNo = string.IsNullOrWhiteSpace(siparisNo)
                ? ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.GenerateSiparisNo()
                : siparisNo;
            var res = await _client.RpcAsync("convert_teklif_to_siparis_atomic", new
            {
                p_teklif_id = teklifId,
                p_tenant_id = _client.CurrentTenantId,
                p_siparis_no = finalSiparisNo
            }, idempotentRetry: false, invalidateTables: CacheDependencies).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", false))
                throw new InvalidOperationException(SupabaseDataClient.GetString(res, "message", "Teklif siparişe dönüştürülemedi."));

            int sipId = SupabaseDataClient.GetInt(res, "siparis_id", 0);
            return sipId > 0 ? sipId : null;
        }

        public override async Task<int> DeleteAsync(int id)
        {
            if (id > 0)
            {
                await _client.SoftDeleteWhereAsync("teklif_detaylar", $"teklif_id=eq.{id}").ConfigureAwait(false);
            }
            return await base.DeleteAsync(id).ConfigureAwait(false);
        }

        public override async Task<int> DeleteAsync(Teklif entity)
        {
            if (entity?.Id > 0)
            {
                await _client.SoftDeleteWhereAsync("teklif_detaylar", $"teklif_id=eq.{entity.Id}").ConfigureAwait(false);
            }
            return await base.DeleteAsync(entity!).ConfigureAwait(false);
        }

        private static TeklifDetay MapDetayFromJson(JsonElement el)
        {
            return new TeklifDetay
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TeklifId = SupabaseDataClient.GetInt(el, "teklif_id"),
                TeklifUuid = SupabaseDataClient.GetString(el, "teklif_uuid"),
                StokId = SupabaseDataClient.GetInt(el, "stok_id"),
                StokUuid = SupabaseDataClient.GetString(el, "stok_uuid"),
                StokKodu = SupabaseDataClient.GetString(el, "stok_kodu"),
                StokAdi = SupabaseDataClient.GetString(el, "stok_adi"),
                Miktar = SupabaseDataClient.GetDecimal(el, "miktar"),
                Birim = SupabaseDataClient.GetString(el, "birim", "Adet"),
                BirimFiyat = SupabaseDataClient.GetDecimal(el, "birim_fiyat"),
                Tutar = SupabaseDataClient.GetFirstDecimal(el, "tutar", "toplam_tutar"),
                KdvOrani = SupabaseDataClient.GetDouble(el, "kdv_orani", 20d),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }
    }
}
