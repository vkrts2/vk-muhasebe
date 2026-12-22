using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseKasaRepository : SupabaseRepositoryBase<KasaHareket>, IKasaRepository
    {
        public SupabaseKasaRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "kasa_hareketler";
        protected override string DefaultOrder => "tarih.desc";
        protected override string[] CacheDependencies => new[] { "kasalar", "kasa_hareketler" };

        protected override int GetEntityId(KasaHareket entity) => entity.Id;
        protected override void SetEntityId(KasaHareket entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(KasaHareket entity) => entity.Uuid;
        protected override void SetEntityUuid(KasaHareket entity, string uuid) => entity.Uuid = uuid;

        protected override KasaHareket MapFromJson(JsonElement el)
        {
            return new KasaHareket
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                KasaId = SupabaseDataClient.GetInt(el, "kasa_id", 1),
                KasaUuid = SupabaseDataClient.GetString(el, "kasa_uuid"),
                CariId = SupabaseDataClient.GetNullableInt(el, "cari_id"),
                CariUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                CariUnvan = SupabaseDataClient.GetString(el, "cari_unvan"),
                FaturaId = SupabaseDataClient.GetNullableInt(el, "fatura_id"),
                FaturaUuid = SupabaseDataClient.GetString(el, "fatura_uuid"),
                EvrakNo = SupabaseDataClient.GetFirstString(el, "evrak_no", "belge_no"),
                IslemTuru = SupabaseDataClient.GetString(el, "islem_turu"),
                Giren = SupabaseDataClient.GetFirstDecimal(el, "giren", "gelir"),
                Cikan = SupabaseDataClient.GetFirstDecimal(el, "cikan", "gider"),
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

        protected override Dictionary<string, object?> MapToPayload(KasaHareket entity)
        {
            return new Dictionary<string, object?>
            {
                ["kasa_id"] = entity.KasaId > 0 ? entity.KasaId : 1,
                ["kasa_uuid"] = string.IsNullOrWhiteSpace(entity.KasaUuid) ? null : entity.KasaUuid,
                ["hesap_id"] = (entity.KasaId > 0 ? entity.KasaId : 1).ToString(),
                ["cari_id"] = entity.CariId,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(entity.CariUuid) ? null : entity.CariUuid,
                ["cari_unvan"] = entity.CariUnvan ?? string.Empty,
                ["fatura_id"] = entity.FaturaId,
                ["fatura_uuid"] = entity.FaturaUuid,
                ["evrak_no"] = entity.EvrakNo ?? string.Empty,
                ["belge_no"] = entity.EvrakNo ?? string.Empty,
                ["islem_turu"] = entity.IslemTuru ?? string.Empty,
                ["hareket_turu"] = entity.Giren >= entity.Cikan ? "Giriş" : "Çıkış",
                ["giren"] = entity.Giren,
                ["cikan"] = entity.Cikan,
                ["gelir"] = entity.Giren,
                ["gider"] = entity.Cikan,
                ["tutar"] = Math.Max(entity.Giren, entity.Cikan),
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["ref_id"] = entity.RefId ?? string.Empty,
                ["yonlendirilen_cari_id"] = entity.YonlendirilenCariId,
                ["yonlendirilen_cari_uuid"] = string.IsNullOrWhiteSpace(entity.YonlendirilenCariUuid) ? null : entity.YonlendirilenCariUuid,
                ["yonlendirilen_cari_unvan"] = entity.YonlendirilenCariUnvan ?? string.Empty,
                ["tarih"] = ToIsoUtc(entity.Tarih),
                ["mali_yil"] = NormalizeYear(0, _yearContext, entity.Tarih)
            };
        }

        public override async Task<List<KasaHareket>> GetAllAsync()
        {
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    TableName,
                    MapFromJson,
                    $"or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync(TableName, MapFromJson, order: "tarih.desc").ConfigureAwait(false);
                return all.Where(h => h.Tarih.Year == yil).ToList();
            }
        }

        public async Task<decimal> GetBakiyeAsync()
        {
            var kasalar = await _client.QueryRawAsync("kasalar", select: "guncel_bakiye,bakiye").ConfigureAwait(false);
            if (kasalar.Count > 0)
            {
                return kasalar.Sum(k => SupabaseDataClient.GetFirstDecimal(k, "guncel_bakiye", "bakiye"));
            }
            var all = await GetAllAsync().ConfigureAwait(false);
            return all.Sum(h => h.Giren - h.Cikan);
        }

        public async Task<List<KasaHareket>> GetHareketlerByTarihAsync(DateTime baslangic, DateTime bitis)
        {
            string s = Uri.EscapeDataString(ToIsoUtc(baslangic));
            string e = Uri.EscapeDataString(ToIsoUtc(bitis));
            return await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"tarih=gte.{s}&tarih=lte.{e}",
                order: "tarih.desc").ConfigureAwait(false);
        }

        public async Task<List<KasaHareket>> GetHareketlerAsync(int kasaId)
        {
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    TableName,
                    MapFromJson,
                    $"kasa_id=eq.{kasaId}&or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync(TableName, MapFromJson, $"kasa_id=eq.{kasaId}", order: "tarih.desc").ConfigureAwait(false);
                return all.Where(h => h.Tarih.Year == yil).ToList();
            }
        }

        public Task<List<KasaHareket>> GetAllHareketlerAsync() => GetAllAsync();
    }
}
