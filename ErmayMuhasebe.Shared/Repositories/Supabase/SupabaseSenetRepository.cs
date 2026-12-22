using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseSenetRepository : SupabaseRepositoryBase<Senet>, ISenetRepository
    {
        public SupabaseSenetRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "senetler";
        protected override string DefaultOrder => "vade_tarihi.asc";
        protected override string[] CacheDependencies => new[] { "senetler", "cariler", "cari_hareketler" };

        protected override int GetEntityId(Senet entity) => entity.Id;
        protected override void SetEntityId(Senet entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(Senet entity) => entity.Uuid;
        protected override void SetEntityUuid(Senet entity, string uuid) => entity.Uuid = uuid;

        protected override Senet MapFromJson(JsonElement el)
        {
            return new Senet
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                PortfoyNo = SupabaseDataClient.GetString(el, "portfoy_no"),
                SenetNo = SupabaseDataClient.GetString(el, "senet_no"),
                SenetTuru = SupabaseDataClient.GetString(el, "senet_turu", "Alınan"),
                Durum = SupabaseDataClient.GetString(el, "durum", "Portföyde"),
                CariId = SupabaseDataClient.GetNullableInt(el, "cari_id"),
                CariUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                CariUnvan = SupabaseDataClient.GetString(el, "cari_unvan"),
                Borclu = SupabaseDataClient.GetString(el, "borclu"),
                Tutar = SupabaseDataClient.GetDecimal(el, "tutar"),
                VadeTarihi = SupabaseDataClient.GetDateTime(el, "vade_tarihi"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(Senet entity)
        {
            return new Dictionary<string, object?>
            {
                ["portfoy_no"] = entity.PortfoyNo ?? string.Empty,
                ["senet_no"] = entity.SenetNo ?? string.Empty,
                ["senet_turu"] = entity.SenetTuru ?? "Alınan",
                ["durum"] = entity.Durum ?? "Portföyde",
                ["cari_id"] = entity.CariId,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(entity.CariUuid) ? null : entity.CariUuid,
                ["cari_unvan"] = entity.CariUnvan ?? string.Empty,
                ["borclu"] = entity.Borclu ?? string.Empty,
                ["tutar"] = entity.Tutar,
                ["islem_tarihi"] = ToIsoUtc(DateTime.UtcNow),
                ["vade_tarihi"] = ToIsoUtc(entity.VadeTarihi),
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["mali_yil"] = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year
            };
        }

        public override async Task<List<Senet>> GetAllAsync()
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
                return await _client.GetListAsync(TableName, MapFromJson, order: DefaultOrder).ConfigureAwait(false);
            }
        }

        public async Task<List<Senet>> GetByCariIdAsync(int cariId)
        {
            return await _client.GetListAsync(TableName, MapFromJson, $"cari_id=eq.{cariId}", order: DefaultOrder).ConfigureAwait(false);
        }

        public async Task<int> SaveWithTransactionAsync(Senet senet)
        {
            if (senet == null) throw new ArgumentNullException(nameof(senet));
            EnsureUuid(senet);
            if (string.IsNullOrWhiteSpace(senet.PortfoyNo))
            {
                senet.PortfoyNo = $"{ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.DevicePrefix}SNT-{DateTime.Now:yyyyMMddHHmmss}";
            }

            if (senet.CariId.HasValue && senet.CariId.Value > 0 && string.IsNullOrWhiteSpace(senet.CariUuid))
            {
                var c = await _client.GetByIdAsync("cariler", senet.CariId.Value, select: "uuid,unvan").ConfigureAwait(false);
                if (c.HasValue)
                {
                    senet.CariUuid = SupabaseDataClient.GetString(c.Value, "uuid");
                    if (string.IsNullOrWhiteSpace(senet.CariUnvan)) senet.CariUnvan = SupabaseDataClient.GetString(c.Value, "unvan");
                }
            }

            var senetPayload = MapToPayload(senet);
            senetPayload["uuid"] = senet.Uuid;

            object? cariHareket = null;
            if (senet.CariId.HasValue && senet.CariId.Value > 0 && senet.Tutar > 0)
            {
                bool isAlinan = string.IsNullOrWhiteSpace(senet.SenetTuru) || senet.SenetTuru.Contains("Alınan", StringComparison.OrdinalIgnoreCase);
                cariHareket = new Dictionary<string, object?>
                {
                    ["uuid"] = $"senet-ch-{senet.Uuid}",
                    ["cari_id"] = senet.CariId.Value,
                    ["cari_uuid"] = string.IsNullOrWhiteSpace(senet.CariUuid) ? null : senet.CariUuid,
                    ["cari_unvan"] = senet.CariUnvan ?? string.Empty,
                    ["tarih"] = ToIsoUtc(DateTime.UtcNow),
                    ["vade_tarihi"] = ToIsoUtc(senet.VadeTarihi),
                    ["evrak_no"] = string.IsNullOrWhiteSpace(senet.SenetNo) ? senet.PortfoyNo : senet.SenetNo,
                    ["belge_no"] = string.IsNullOrWhiteSpace(senet.SenetNo) ? senet.PortfoyNo : senet.SenetNo,
                    ["islem_turu"] = isAlinan ? "Senet Tahsilatı" : "Senet Ödemesi",
                    ["borc"] = isAlinan ? 0m : senet.Tutar,
                    ["alacak"] = isAlinan ? senet.Tutar : 0m,
                    ["bakiye"] = senet.Tutar,
                    ["aciklama"] = senet.Aciklama ?? $"{senet.SenetNo} nolu senet",
                    ["ref_id"] = $"senet-{senet.Uuid}",
                    ["mali_yil"] = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year
                };
            }

            var res = await _client.RpcAsync("save_cek_senet_transaction_atomic", new
            {
                p_payload = new
                {
                    p_tenant_id = _client.CurrentTenantId,
                    p_idempotency_key = Guid.NewGuid().ToString("N"),
                    p_ref_id = $"senet-{senet.Uuid}",
                    p_senet = senetPayload,
                    p_cari_hareket = cariHareket
                }
            }, idempotentRetry: true, invalidateTables: CacheDependencies).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", false))
            {
                string errMsg = SupabaseDataClient.GetString(res, "message", "Atomik senet kaydı sunucu tarafından reddedildi.");
                throw new InvalidOperationException(errMsg);
            }

            if (res.TryGetProperty("senet_ids", out var idsArr) && idsArr.ValueKind == JsonValueKind.Array && idsArr.GetArrayLength() > 0)
            {
                long srvId = idsArr[0].GetInt64();
                if (srvId > 0) senet.Id = (int)srvId;
            }
            return senet.Id;
        }
    }
}
