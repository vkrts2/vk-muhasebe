using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseStokSayimRepository : SupabaseRepositoryBase<StokSayimFisi>, IStokSayimRepository
    {
        public SupabaseStokSayimRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "stok_sayim_fisileri";
        protected override string DefaultOrder => "tarih.desc";
        protected override string[] CacheDependencies => new[] { "stok_sayim_fisileri", "stok_sayim_detaylari", "stoklar", "stok_hareketler" };

        protected override int GetEntityId(StokSayimFisi entity) => entity.Id;
        protected override void SetEntityId(StokSayimFisi entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(StokSayimFisi entity) => entity.Uuid;
        protected override void SetEntityUuid(StokSayimFisi entity, string uuid) => entity.Uuid = uuid;

        protected override StokSayimFisi MapFromJson(JsonElement el)
        {
            return new StokSayimFisi
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                FisNo = SupabaseDataClient.GetString(el, "fis_no"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                SayimYapan = SupabaseDataClient.GetString(el, "sayim_yapan"),
                IsApplied = SupabaseDataClient.GetBool(el, "is_applied", false),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(StokSayimFisi entity)
        {
            return new Dictionary<string, object?>
            {
                ["fis_no"] = entity.FisNo ?? string.Empty,
                ["tarih"] = ToIsoUtc(entity.Tarih),
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["sayim_yapan"] = entity.SayimYapan ?? string.Empty,
                ["durum"] = entity.IsApplied ? "Onaylandı" : "Taslak",
                ["is_applied"] = entity.IsApplied
            };
        }

        public async Task<List<StokSayimDetay>> GetDetaylarAsync(int fisId)
        {
            if (fisId <= 0) return new List<StokSayimDetay>();
            return await _client.GetListAsync(
                "stok_sayim_detaylari",
                MapDetayFromJson,
                $"or=(fis_id.eq.{fisId},fisi_id.eq.{fisId})",
                order: "id.asc").ConfigureAwait(false);
        }

        public async Task<List<StokSayimDetay>> GetAllDetaylarAsync()
        {
            return await _client.GetListAsync(
                "stok_sayim_detaylari",
                MapDetayFromJson,
                order: "id.asc").ConfigureAwait(false);
        }

        public async Task<int> SaveWithDetailsAsync(StokSayimFisi fis, List<StokSayimDetay> detaylar)
        {
            if (fis == null) throw new ArgumentNullException(nameof(fis));
            EnsureUuid(fis);

            var hdr = MapToPayload(fis);
            hdr["id"] = fis.Id > 0 ? fis.Id : null;
            hdr["uuid"] = fis.Uuid;
            hdr["mali_yil"] = NormalizeYear(0, _yearContext, fis.Tarih);

            var lines = (detaylar ?? fis.Detaylar ?? new List<StokSayimDetay>()).Select(d =>
            {
                if (string.IsNullOrWhiteSpace(d.Uuid)) d.Uuid = Guid.NewGuid().ToString("D");
                return new Dictionary<string, object?>
                {
                    ["uuid"] = d.Uuid,
                    ["stok_id"] = d.StokId > 0 ? d.StokId : null,
                    ["stok_uuid"] = string.IsNullOrWhiteSpace(d.StokUuid) ? null : d.StokUuid,
                    ["stok_kodu"] = d.StokKodu ?? string.Empty,
                    ["stok_adi"] = d.StokAdi ?? string.Empty,
                    ["mevcut_miktar"] = d.MevcutMiktar,
                    ["sayilan_miktar"] = d.SayilanMiktar,
                    ["fark_miktar"] = d.SayilanMiktar - d.MevcutMiktar,
                    ["aciklama"] = d.Aciklama ?? string.Empty
                };
            }).ToList();

            var res = await _client.RpcAsync("save_stok_sayim_atomic", new
            {
                p_payload = new Dictionary<string, object?>
                {
                    ["tenant_id"] = _client.CurrentTenantId,
                    ["idempotency_key"] = Guid.NewGuid().ToString("N"),
                    ["fis"] = hdr,
                    ["detaylar"] = lines
                }
            }, idempotentRetry: true, invalidateTables: CacheDependencies).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", false))
            {
                throw new InvalidOperationException(SupabaseDataClient.GetString(res, "message", "Stok sayım fişi kaydedilemedi."));
            }

            int serverId = SupabaseDataClient.GetInt(res, "id", fis.Id);
            if (serverId > 0) fis.Id = serverId;
            return fis.Id;
        }

        public override async Task<int> DeleteAsync(int id)
        {
            if (id > 0)
            {
                await _client.SoftDeleteWhereAsync("stok_sayim_detaylari", $"or=(fis_id.eq.{id},fisi_id.eq.{id},sayim_id.eq.{id})").ConfigureAwait(false);
            }
            return await base.DeleteAsync(id).ConfigureAwait(false);
        }

        public override async Task<int> DeleteAsync(StokSayimFisi entity)
        {
            if (entity?.Id > 0)
            {
                await _client.SoftDeleteWhereAsync("stok_sayim_detaylari", $"or=(fis_id.eq.{entity.Id},fisi_id.eq.{entity.Id},sayim_id.eq.{entity.Id})").ConfigureAwait(false);
            }
            return await base.DeleteAsync(entity!).ConfigureAwait(false);
        }

        private static StokSayimDetay MapDetayFromJson(JsonElement el)
        {
            return new StokSayimDetay
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                FisId = SupabaseDataClient.GetFirstInt(el, "fis_id", "fisi_id", "sayim_id"),
                FisUuid = SupabaseDataClient.GetFirstString(el, "fisi_uuid", "fis_uuid"),
                StokId = SupabaseDataClient.GetInt(el, "stok_id"),
                StokUuid = SupabaseDataClient.GetString(el, "stok_uuid"),
                StokKodu = SupabaseDataClient.GetString(el, "stok_kodu"),
                StokAdi = SupabaseDataClient.GetString(el, "stok_adi"),
                MevcutMiktar = SupabaseDataClient.GetDecimal(el, "mevcut_miktar"),
                SayilanMiktar = SupabaseDataClient.GetDecimal(el, "sayilan_miktar"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }
    }
}
