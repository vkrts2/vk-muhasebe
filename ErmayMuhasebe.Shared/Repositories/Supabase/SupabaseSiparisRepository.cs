using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseSiparisRepository : SupabaseRepositoryBase<Siparis>, ISiparisRepository
    {
        public SupabaseSiparisRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "siparisler";
        protected override string DefaultOrder => "tarih.desc";
        protected override string[] CacheDependencies => new[] { "siparisler", "siparis_detaylar", "faturalar", "fatura_detaylar" };

        protected override int GetEntityId(Siparis entity) => entity.Id;
        protected override void SetEntityId(Siparis entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(Siparis entity) => entity.Uuid;
        protected override void SetEntityUuid(Siparis entity, string uuid) => entity.Uuid = uuid;

        protected override Siparis MapFromJson(JsonElement el)
        {
            return new Siparis
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                SiparisNo = SupabaseDataClient.GetString(el, "siparis_no"),
                CariId = SupabaseDataClient.GetInt(el, "cari_id"),
                CariUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                CariUnvan = SupabaseDataClient.GetString(el, "cari_unvan"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                TeslimatTarihi = SupabaseDataClient.GetNullableDateTime(el, "teslim_tarihi"),
                VadeTarihi = SupabaseDataClient.GetNullableDateTime(el, "vade_tarihi"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                PdfNotlar = SupabaseDataClient.GetString(el, "pdf_notlar"),
                GenelToplam = SupabaseDataClient.GetDecimal(el, "genel_toplam"),
                Durum = SupabaseDataClient.GetString(el, "durum", "Bekliyor"),
                OdemeBilgisi = SupabaseDataClient.GetString(el, "odeme_bilgisi"),
                Oncelik = SupabaseDataClient.GetString(el, "oncelik", "Normal"),
                BaglantiEvrakNo = SupabaseDataClient.GetString(el, "baglanti_evrak_no"),
                KayitTarihi = SupabaseDataClient.GetDateTime(el, "created_at"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(Siparis entity)
        {
            return new Dictionary<string, object?>
            {
                ["siparis_no"] = entity.SiparisNo ?? string.Empty,
                ["siparis_turu"] = "Satış Siparişi",
                ["tur"] = "Satış Siparişi",
                ["cari_id"] = entity.CariId > 0 ? entity.CariId : null,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(entity.CariUuid) ? null : entity.CariUuid,
                ["cari_unvan"] = entity.CariUnvan ?? string.Empty,
                ["tarih"] = ToIsoUtc(entity.Tarih),
                ["teslim_tarihi"] = ToNullableIsoUtc(entity.TeslimatTarihi),
                ["vade_tarihi"] = ToNullableIsoUtc(entity.VadeTarihi),
                ["genel_toplam"] = entity.GenelToplam,
                ["ara_toplam"] = entity.GenelToplam,
                ["durum"] = entity.Durum ?? "Bekliyor",
                ["oncelik"] = entity.Oncelik ?? "Normal",
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["pdf_notlar"] = entity.PdfNotlar ?? string.Empty,
                ["odeme_bilgisi"] = entity.OdemeBilgisi ?? string.Empty,
                ["baglanti_evrak_no"] = entity.BaglantiEvrakNo ?? string.Empty,
                ["mali_yil"] = NormalizeYear(0, _yearContext, entity.Tarih)
            };
        }

        public override async Task<List<Siparis>> GetAllAsync()
        {
            int yil = _yearContext.CurrentYear is >= 2000 and <= 2100 ? _yearContext.CurrentYear : DateTime.Now.Year;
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
                return all.Where(s => s.Tarih.Year == yil).ToList();
            }
        }

        public async Task<List<SiparisDetay>> GetDetaylarAsync(int siparisId)
        {
            if (siparisId <= 0) return new List<SiparisDetay>();
            return await _client.GetListAsync(
                "siparis_detaylar",
                MapDetayFromJson,
                $"siparis_id=eq.{siparisId}",
                order: "id.asc").ConfigureAwait(false);
        }

        public async Task<List<SiparisDetay>> GetAllDetaylarAsync()
        {
            return await _client.GetListAsync(
                "siparis_detaylar",
                MapDetayFromJson,
                order: "id.asc").ConfigureAwait(false);
        }

        public async Task<int> SaveWithDetailsAsync(Siparis siparis, List<SiparisDetay> detaylar)
        {
            if (siparis == null) throw new ArgumentNullException(nameof(siparis));
            EnsureUuid(siparis);
            if (string.IsNullOrWhiteSpace(siparis.SiparisNo))
            {
                siparis.SiparisNo = ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.GenerateSiparisNo();
            }

            if (string.IsNullOrWhiteSpace(siparis.CariUuid) && siparis.CariId > 0)
            {
                var c = await _client.GetByIdAsync("cariler", siparis.CariId, select: "uuid,unvan").ConfigureAwait(false);
                if (c.HasValue)
                {
                    siparis.CariUuid = SupabaseDataClient.GetString(c.Value, "uuid");
                    if (string.IsNullOrWhiteSpace(siparis.CariUnvan)) siparis.CariUnvan = SupabaseDataClient.GetString(c.Value, "unvan");
                }
            }

            var hdr = MapToPayload(siparis);
            hdr["id"] = siparis.Id > 0 ? siparis.Id : null;
            hdr["uuid"] = siparis.Uuid;

            var lines = (detaylar ?? new List<SiparisDetay>()).Select(d =>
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

            var res = await _client.RpcAsync("save_siparis_atomic", new
            {
                p_payload = new Dictionary<string, object?>
                {
                    ["tenant_id"] = _client.CurrentTenantId,
                    ["idempotency_key"] = Guid.NewGuid().ToString("N"),
                    ["siparis"] = hdr,
                    ["detaylar"] = lines
                }
            }, idempotentRetry: true, invalidateTables: CacheDependencies).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", false))
            {
                throw new InvalidOperationException(SupabaseDataClient.GetString(res, "message", "Sipariş kaydedilemedi."));
            }

            int serverId = SupabaseDataClient.GetInt(res, "siparis_id", siparis.Id);
            if (serverId > 0) siparis.Id = serverId;
            return siparis.Id;
        }

        public async Task<int?> ConvertToFaturaAtomicAsync(int siparisId, string? faturaNo = null, string odemeSekli = "Açık Hesap")
        {
            string finalFaturaNo = string.IsNullOrWhiteSpace(faturaNo)
                ? ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.GenerateFaturaNo()
                : faturaNo;
            var res = await _client.RpcAsync("convert_siparis_to_fatura_atomic", new
            {
                p_siparis_id = siparisId,
                p_tenant_id = _client.CurrentTenantId,
                p_fatura_no = finalFaturaNo,
                p_odeme_sekli = odemeSekli
            }, idempotentRetry: false, invalidateTables: new[]
            {
                "siparisler", "faturalar", "fatura_detaylar", "cariler", "cari_hareketler", "stoklar", "stok_hareketler",
                "kasalar", "kasa_hareketler", "bankalar", "banka_hareketler"
            }).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", false))
                throw new InvalidOperationException(SupabaseDataClient.GetString(res, "message", "Sipariş faturaya dönüştürülemedi."));

            int fatId = SupabaseDataClient.GetInt(res, "fatura_id", 0);
            return fatId > 0 ? fatId : null;
        }

        public override async Task<int> DeleteAsync(int id)
        {
            if (id > 0)
            {
                await _client.SoftDeleteWhereAsync("siparis_detaylar", $"siparis_id=eq.{id}").ConfigureAwait(false);
            }
            return await base.DeleteAsync(id).ConfigureAwait(false);
        }

        public override async Task<int> DeleteAsync(Siparis entity)
        {
            if (entity?.Id > 0)
            {
                await _client.SoftDeleteWhereAsync("siparis_detaylar", $"siparis_id=eq.{entity.Id}").ConfigureAwait(false);
            }
            return await base.DeleteAsync(entity!).ConfigureAwait(false);
        }

        private static SiparisDetay MapDetayFromJson(JsonElement el)
        {
            return new SiparisDetay
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                SiparisId = SupabaseDataClient.GetInt(el, "siparis_id"),
                SiparisUuid = SupabaseDataClient.GetString(el, "siparis_uuid"),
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
