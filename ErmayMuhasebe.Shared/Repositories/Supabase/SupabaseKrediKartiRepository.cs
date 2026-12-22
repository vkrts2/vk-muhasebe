using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseKrediKartiRepository : SupabaseRepositoryBase<KrediKartiIslem>, IKrediKartiRepository
    {
        public SupabaseKrediKartiRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "kredi_karti_islemler";
        protected override string DefaultOrder => "tarih.desc";
        protected override string[] CacheDependencies => new[] { "kredi_karti_islemler" };

        protected override int GetEntityId(KrediKartiIslem entity) => entity.Id;
        protected override void SetEntityId(KrediKartiIslem entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(KrediKartiIslem entity) => entity.Uuid;
        protected override void SetEntityUuid(KrediKartiIslem entity, string uuid) => entity.Uuid = uuid;

        protected override KrediKartiIslem MapFromJson(JsonElement el)
        {
            return new KrediKartiIslem
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                MusteriId = SupabaseDataClient.GetFirstInt(el, "musteri_id", "cari_id"),
                MusteriUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                MusteriUnvan = SupabaseDataClient.GetFirstString(el, "musteri_unvan", "cari_unvan"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                VadeTarihi = SupabaseDataClient.GetNullableDateTime(el, "vade_tarihi"),
                Tutar = SupabaseDataClient.GetDecimal(el, "tutar"),
                Banka = SupabaseDataClient.GetString(el, "banka"),
                KartNo = SupabaseDataClient.GetString(el, "kart_no"),
                OnayKodu = SupabaseDataClient.GetString(el, "onay_kodu"),
                Durum = SupabaseDataClient.GetString(el, "durum", "Portföyde"),
                YonlendirilenCariId = SupabaseDataClient.GetNullableInt(el, "yonlendirilen_cari_id"),
                YonlendirilenCariUuid = SupabaseDataClient.GetString(el, "yonlendirilen_cari_uuid"),
                YonlendirilenCariUnvan = SupabaseDataClient.GetString(el, "yonlendirilen_cari_unvan"),
                IslemTuru = SupabaseDataClient.GetString(el, "islem_turu"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                SlipDosyaYolu = SupabaseDataClient.GetString(el, "slip_dosya_yolu"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(KrediKartiIslem entity)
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
                ["tarih"] = ToIsoUtc(entity.Tarih),
                ["vade_tarihi"] = ToNullableIsoUtc(entity.VadeTarihi),
                ["tutar"] = entity.Tutar,
                ["net_tutar"] = entity.Tutar,
                ["banka"] = entity.Banka ?? string.Empty,
                ["kart_no"] = entity.KartNo ?? string.Empty,
                ["onay_kodu"] = entity.OnayKodu ?? string.Empty,
                ["durum"] = entity.Durum ?? "Portföyde",
                ["islem_turu"] = entity.IslemTuru ?? string.Empty,
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["slip_dosya_yolu"] = entity.SlipDosyaYolu ?? string.Empty,
                ["mali_yil"] = NormalizeYear(0, _yearContext, entity.Tarih)
            };
        }

        public override async Task<List<KrediKartiIslem>> GetAllAsync()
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
                return all.Where(k => k.Tarih.Year == yil).ToList();
            }
        }

        public async Task<KrediKartiIslem?> GetByNoAsync(string no)
        {
            if (string.IsNullOrWhiteSpace(no)) return null;
            var list = await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"onay_kodu=eq.{Uri.EscapeDataString(no.Trim())}&limit=1",
                pageSize: 1).ConfigureAwait(false);
            return list.FirstOrDefault();
        }
    }
}
