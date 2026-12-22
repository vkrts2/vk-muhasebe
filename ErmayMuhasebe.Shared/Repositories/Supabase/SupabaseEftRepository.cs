using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseEftRepository : SupabaseRepositoryBase<EftIslem>, IEftRepository
    {
        public SupabaseEftRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "eft_islemler";
        protected override string DefaultOrder => "tarih.desc";
        protected override string[] CacheDependencies => new[] { "eft_islemler" };

        protected override int GetEntityId(EftIslem entity) => entity.Id;
        protected override void SetEntityId(EftIslem entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(EftIslem entity) => entity.Uuid;
        protected override void SetEntityUuid(EftIslem entity, string uuid) => entity.Uuid = uuid;

        protected override EftIslem MapFromJson(JsonElement el)
        {
            return new EftIslem
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                MusteriId = SupabaseDataClient.GetInt(el, "musteri_id") is var m && m > 0 ? m : SupabaseDataClient.GetInt(el, "cari_id"),
                MusteriUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                MusteriUnvan = SupabaseDataClient.GetFirstString(el, "musteri_unvan", "cari_unvan"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                Tutar = SupabaseDataClient.GetDecimal(el, "tutar"),
                Banka = SupabaseDataClient.GetString(el, "banka"),
                BankaId = SupabaseDataClient.GetInt(el, "banka_id"),
                BankaUuid = SupabaseDataClient.GetString(el, "banka_uuid"),
                HesapNo = SupabaseDataClient.GetString(el, "hesap_no"),
                DekontNo = SupabaseDataClient.GetFirstString(el, "dekont_no", "evrak_no"),
                EvrakNo = SupabaseDataClient.GetFirstString(el, "evrak_no", "dekont_no"),
                Durum = SupabaseDataClient.GetString(el, "durum", "Tamamlandı"),
                YonlendirilenCariId = SupabaseDataClient.GetNullableInt(el, "yonlendirilen_cari_id"),
                YonlendirilenCariUuid = SupabaseDataClient.GetString(el, "yonlendirilen_cari_uuid"),
                YonlendirilenCariUnvan = SupabaseDataClient.GetString(el, "yonlendirilen_cari_unvan"),
                IslemTuru = SupabaseDataClient.GetString(el, "islem_turu"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                DekontPath = SupabaseDataClient.GetFirstString(el, "dekont_path", "dekont_dosya_yolu"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(EftIslem entity)
        {
            return new Dictionary<string, object?>
            {
                ["musteri_id"] = entity.MusteriId > 0 ? entity.MusteriId : null,
                ["cari_id"] = entity.MusteriId > 0 ? entity.MusteriId : null,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(entity.MusteriUuid) ? null : entity.MusteriUuid,
                ["musteri_unvan"] = entity.MusteriUnvan ?? string.Empty,
                ["yonlendirilen_cari_id"] = entity.YonlendirilenCariId,
                ["yonlendirilen_cari_uuid"] = string.IsNullOrWhiteSpace(entity.YonlendirilenCariUuid) ? null : entity.YonlendirilenCariUuid,
                ["yonlendirilen_cari_unvan"] = entity.YonlendirilenCariUnvan ?? string.Empty,
                ["banka_id"] = entity.BankaId > 0 ? entity.BankaId : null,
                ["banka_uuid"] = string.IsNullOrWhiteSpace(entity.BankaUuid) ? null : entity.BankaUuid,
                ["banka"] = entity.Banka ?? string.Empty,
                ["hesap_no"] = entity.HesapNo ?? string.Empty,
                ["dekont_no"] = string.IsNullOrWhiteSpace(entity.DekontNo) ? entity.EvrakNo : entity.DekontNo,
                ["evrak_no"] = string.IsNullOrWhiteSpace(entity.EvrakNo) ? (entity.DekontNo ?? string.Empty) : entity.EvrakNo,
                ["tarih"] = ToIsoUtc(entity.Tarih),
                ["tutar"] = entity.Tutar,
                ["durum"] = entity.Durum ?? "Tamamlandı",
                ["islem_turu"] = entity.IslemTuru ?? string.Empty,
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["dekont_path"] = entity.DekontPath ?? string.Empty,
                ["dekont_dosya_yolu"] = entity.DekontPath ?? string.Empty,
                ["mali_yil"] = NormalizeYear(0, _yearContext, entity.Tarih)
            };
        }

        public override async Task<List<EftIslem>> GetAllAsync()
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
                return all.Where(e => e.Tarih.Year == yil).ToList();
            }
        }

        public async Task<EftIslem?> GetByNoAsync(string no)
        {
            if (string.IsNullOrWhiteSpace(no)) return null;
            string esc = Uri.EscapeDataString(no.Trim());
            var list = await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"or=(dekont_no.eq.{esc},evrak_no.eq.{esc})&limit=1",
                pageSize: 1).ConfigureAwait(false);
            return list.FirstOrDefault();
        }
    }
}
