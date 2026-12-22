using System;
using System.Collections.Generic;
using System.Text.Json;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabasePortfoyRepository : SupabaseRepositoryBase<PortfoyKart>, IPortfoyRepository
    {
        public SupabasePortfoyRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "portfoy_kartlar";
        protected override string DefaultOrder => "firma_ismi.asc";

        protected override int GetEntityId(PortfoyKart entity) => entity.Id;
        protected override void SetEntityId(PortfoyKart entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(PortfoyKart entity) => entity.Uuid;
        protected override void SetEntityUuid(PortfoyKart entity, string uuid) => entity.Uuid = uuid;

        protected override PortfoyKart MapFromJson(JsonElement el)
        {
            return new PortfoyKart
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                PortfoyNo = SupabaseDataClient.GetString(el, "portfoy_no"),
                FirmaIsmi = SupabaseDataClient.GetString(el, "firma_ismi"),
                CariTipi = SupabaseDataClient.GetString(el, "cari_tipi", "Müşteri"),
                YetkiliKisi = SupabaseDataClient.GetString(el, "yetkili_kisi"),
                VadeGunu = SupabaseDataClient.GetInt(el, "vade_gunu", 30),
                RiskLimiti = SupabaseDataClient.GetDecimal(el, "risk_limiti"),
                VKN = SupabaseDataClient.GetString(el, "vkn"),
                VergiDairesi = SupabaseDataClient.GetString(el, "vergi_dairesi"),
                GSM = SupabaseDataClient.GetString(el, "gsm"),
                Telefon = SupabaseDataClient.GetString(el, "telefon"),
                Email = SupabaseDataClient.GetString(el, "email"),
                WebSitesi = SupabaseDataClient.GetString(el, "web_sitesi"),
                Ulke = SupabaseDataClient.GetString(el, "ulke", "Türkiye"),
                Il = SupabaseDataClient.GetString(el, "il"),
                Ilce = SupabaseDataClient.GetString(el, "ilce"),
                Adres = SupabaseDataClient.GetString(el, "adres"),
                SevkAdresi = SupabaseDataClient.GetString(el, "sevk_adresi"),
                Sektor = SupabaseDataClient.GetString(el, "sektor"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                AcilisBakiyesi = SupabaseDataClient.GetDecimal(el, "acilis_bakiyesi"),
                RiskTakibiYapilsin = SupabaseDataClient.GetBool(el, "risk_takibi_yapilsin", false),
                VadeGecmisteEngelle = SupabaseDataClient.GetBool(el, "vade_gecmiste_engelle", false),
                FaturadaRiskKontrolu = SupabaseDataClient.GetBool(el, "faturada_risk_kontrolu", true),
                Gorusuldu = SupabaseDataClient.GetBool(el, "gorusuldu", false),
                Notlar = SupabaseDataClient.GetString(el, "notlar"),
                KayitTarihi = SupabaseDataClient.GetDateTime(el, "kayit_tarihi"),
                SonGuncelleme = SupabaseDataClient.GetDateTime(el, "son_guncelleme"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(PortfoyKart entity)
        {
            return new Dictionary<string, object?>
            {
                ["portfoy_no"] = entity.PortfoyNo ?? string.Empty,
                ["firma_ismi"] = entity.FirmaIsmi ?? string.Empty,
                ["cari_tipi"] = entity.CariTipi ?? "Müşteri",
                ["yetkili_kisi"] = entity.YetkiliKisi ?? string.Empty,
                ["vade_gunu"] = entity.VadeGunu,
                ["risk_limiti"] = entity.RiskLimiti,
                ["vkn"] = entity.VKN ?? string.Empty,
                ["vergi_dairesi"] = entity.VergiDairesi ?? string.Empty,
                ["gsm"] = entity.GSM ?? string.Empty,
                ["telefon"] = entity.Telefon ?? string.Empty,
                ["email"] = entity.Email ?? string.Empty,
                ["web_sitesi"] = entity.WebSitesi ?? string.Empty,
                ["ulke"] = string.IsNullOrWhiteSpace(entity.Ulke) ? "Türkiye" : entity.Ulke,
                ["il"] = entity.Il ?? string.Empty,
                ["ilce"] = entity.Ilce ?? string.Empty,
                ["adres"] = entity.Adres ?? string.Empty,
                ["sevk_adresi"] = entity.SevkAdresi ?? string.Empty,
                ["sektor"] = entity.Sektor ?? string.Empty,
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["acilis_bakiyesi"] = entity.AcilisBakiyesi,
                ["risk_takibi_yapilsin"] = entity.RiskTakibiYapilsin,
                ["vade_gecmiste_engelle"] = entity.VadeGecmisteEngelle,
                ["faturada_risk_kontrolu"] = entity.FaturadaRiskKontrolu,
                ["gorusuldu"] = entity.Gorusuldu,
                ["notlar"] = entity.Notlar ?? string.Empty,
                ["kayit_tarihi"] = ToIsoUtc(entity.KayitTarihi),
                ["son_guncelleme"] = DateTime.UtcNow.ToString("o")
            };
        }
    }
}
