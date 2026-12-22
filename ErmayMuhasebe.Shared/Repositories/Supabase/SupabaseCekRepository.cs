using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseCekRepository : SupabaseRepositoryBase<Cek>, ICekRepository
    {
        public SupabaseCekRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "cekler";
        protected override string DefaultOrder => "vade_tarihi.asc";
        protected override string[] CacheDependencies => new[] { "cekler", "cariler", "cari_hareketler" };

        protected override int GetEntityId(Cek entity) => entity.Id;
        protected override void SetEntityId(Cek entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(Cek entity) => entity.Uuid;
        protected override void SetEntityUuid(Cek entity, string uuid) => entity.Uuid = uuid;

        protected override Cek MapFromJson(JsonElement el)
        {
            return new Cek
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                PortfoyNo = SupabaseDataClient.GetString(el, "portfoy_no"),
                CekNo = SupabaseDataClient.GetString(el, "cek_no"),
                SeriNo = SupabaseDataClient.GetString(el, "seri_no"),
                CekTuru = SupabaseDataClient.GetString(el, "cek_turu", "Alınan"),
                IslemTuru = SupabaseDataClient.GetString(el, "islem_turu", "Portföyde"),
                Durum = SupabaseDataClient.GetString(el, "durum", "Portföyde"),
                CariId = SupabaseDataClient.GetNullableInt(el, "cari_id"),
                CariUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                CariUnvan = SupabaseDataClient.GetString(el, "cari_unvan"),
                YonlendirilenCariId = SupabaseDataClient.GetNullableInt(el, "yonlendirilen_cari_id"),
                YonlendirilenCariUuid = SupabaseDataClient.GetString(el, "yonlendirilen_cari_uuid"),
                YonlendirilenCariUnvan = SupabaseDataClient.GetString(el, "yonlendirilen_cari_unvan"),
                Borclu = SupabaseDataClient.GetFirstString(el, "borclu", "kesideci"),
                Banka = SupabaseDataClient.GetString(el, "banka"),
                Sube = SupabaseDataClient.GetString(el, "sube"),
                HesapNo = SupabaseDataClient.GetString(el, "hesap_no"),
                Tutar = SupabaseDataClient.GetDecimal(el, "tutar"),
                IslemTarihi = SupabaseDataClient.GetDateTime(el, "islem_tarihi"),
                VadeTarihi = SupabaseDataClient.GetDateTime(el, "vade_tarihi"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                YonlendirmeTarihi = SupabaseDataClient.GetNullableDateTime(el, "yonlendirme_tarihi"),
                GorselYoluOn = SupabaseDataClient.GetString(el, "gorsel_yolu_on"),
                GorselYoluArka = SupabaseDataClient.GetString(el, "gorsel_yolu_arka"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(Cek entity)
        {
            return new Dictionary<string, object?>
            {
                ["portfoy_no"] = entity.PortfoyNo ?? string.Empty,
                ["cek_no"] = entity.CekNo ?? string.Empty,
                ["seri_no"] = entity.SeriNo ?? string.Empty,
                ["cek_turu"] = entity.CekTuru ?? "Alınan",
                ["islem_turu"] = entity.IslemTuru ?? "Portföyde",
                ["durum"] = entity.Durum ?? "Portföyde",
                ["cari_id"] = entity.CariId,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(entity.CariUuid) ? null : entity.CariUuid,
                ["cari_unvan"] = entity.CariUnvan ?? string.Empty,
                ["yonlendirilen_cari_id"] = entity.YonlendirilenCariId,
                ["yonlendirilen_cari_uuid"] = string.IsNullOrWhiteSpace(entity.YonlendirilenCariUuid) ? null : entity.YonlendirilenCariUuid,
                ["yonlendirilen_cari_unvan"] = entity.YonlendirilenCariUnvan ?? string.Empty,
                ["yonlendirme_tarihi"] = entity.YonlendirmeTarihi.HasValue ? ToIsoUtc(entity.YonlendirmeTarihi.Value) : null,
                ["gorsel_yolu_on"] = entity.GorselYoluOn ?? string.Empty,
                ["gorsel_yolu_arka"] = entity.GorselYoluArka ?? string.Empty,
                ["borclu"] = entity.Borclu ?? string.Empty,
                ["kesideci"] = entity.Borclu ?? string.Empty,
                ["banka"] = entity.Banka ?? string.Empty,
                ["sube"] = entity.Sube ?? string.Empty,
                ["hesap_no"] = entity.HesapNo ?? string.Empty,
                ["tutar"] = entity.Tutar,
                ["islem_tarihi"] = ToIsoUtc(entity.IslemTarihi),
                ["vade_tarihi"] = ToIsoUtc(entity.VadeTarihi),
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["mali_yil"] = NormalizeYear(0, _yearContext, entity.IslemTarihi)
            };
        }

        public override async Task<List<Cek>> GetAllAsync()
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

        public async Task<List<Cek>> GetByCariIdAsync(int cariId)
        {
            return await _client.GetListAsync(TableName, MapFromJson, $"cari_id=eq.{cariId}", order: DefaultOrder).ConfigureAwait(false);
        }

        public async Task<int> SaveWithTransactionAsync(Cek cek)
        {
            if (cek == null) throw new ArgumentNullException(nameof(cek));
            EnsureUuid(cek);

            if (cek.CariId.HasValue && cek.CariId.Value > 0 && string.IsNullOrWhiteSpace(cek.CariUuid))
            {
                var c = await _client.GetByIdAsync("cariler", cek.CariId.Value, select: "uuid,unvan").ConfigureAwait(false);
                if (c.HasValue)
                {
                    cek.CariUuid = SupabaseDataClient.GetString(c.Value, "uuid");
                    if (string.IsNullOrWhiteSpace(cek.CariUnvan)) cek.CariUnvan = SupabaseDataClient.GetString(c.Value, "unvan");
                }
            }

            bool hasSupplier = cek.YonlendirilenCariId.HasValue && cek.YonlendirilenCariId.Value > 0 && cek.YonlendirilenCariId != cek.CariId;
            if (hasSupplier)
            {
                if (string.IsNullOrWhiteSpace(cek.YonlendirilenCariUuid) || string.IsNullOrWhiteSpace(cek.YonlendirilenCariUnvan))
                {
                    var s = await _client.GetByIdAsync("cariler", cek.YonlendirilenCariId!.Value, select: "uuid,unvan").ConfigureAwait(false);
                    if (s.HasValue)
                    {
                        if (string.IsNullOrWhiteSpace(cek.YonlendirilenCariUuid))
                            cek.YonlendirilenCariUuid = SupabaseDataClient.GetString(s.Value, "uuid");
                        if (string.IsNullOrWhiteSpace(cek.YonlendirilenCariUnvan))
                            cek.YonlendirilenCariUnvan = SupabaseDataClient.GetString(s.Value, "unvan");
                    }
                }

                if (string.IsNullOrWhiteSpace(cek.Durum) ||
                    cek.Durum.Equals("Portföyde", StringComparison.OrdinalIgnoreCase) ||
                    cek.Durum.Equals("Portfoyde", StringComparison.OrdinalIgnoreCase))
                {
                    cek.Durum = "Tedarikçide";
                }
            }

            var cekPayload = MapToPayload(cek);
            cekPayload["uuid"] = cek.Uuid;

            string evrakNo = string.IsNullOrWhiteSpace(cek.CekNo) ? (cek.PortfoyNo ?? string.Empty) : cek.CekNo!;
            string refId = $"cek-{cek.Uuid}";
            int maliYil = NormalizeYear(0, _yearContext, cek.IslemTarihi);
            bool isAlinan = string.IsNullOrWhiteSpace(cek.CekTuru) || cek.CekTuru.Contains("Alınan", StringComparison.OrdinalIgnoreCase);

            object? cariHareket = null;
            object? supplierHareket = null;
            if (cek.CariId.HasValue && cek.CariId.Value > 0 && cek.Tutar > 0)
            {
                cariHareket = new Dictionary<string, object?>
                {
                    ["uuid"] = $"cek-ch-{cek.Uuid}",
                    ["cari_id"] = cek.CariId.Value,
                    ["cari_uuid"] = cek.CariUuid,
                    ["cari_unvan"] = cek.CariUnvan ?? string.Empty,
                    ["tarih"] = ToIsoUtc(cek.IslemTarihi),
                    ["vade_tarihi"] = ToIsoUtc(cek.VadeTarihi),
                    ["evrak_no"] = evrakNo,
                    ["islem_turu"] = isAlinan ? "Çek Tahsilatı" : "Çek Ödemesi",
                    ["borc"] = isAlinan ? 0m : cek.Tutar,
                    ["alacak"] = isAlinan ? cek.Tutar : 0m,
                    ["bakiye"] = cek.Tutar,
                    ["aciklama"] = cek.Aciklama ?? $"{evrakNo} nolu çek",
                    ["ref_id"] = refId,
                    ["yonlendirilen_cari_id"] = hasSupplier ? cek.YonlendirilenCariId!.Value : null,
                    ["yonlendirilen_cari_uuid"] = hasSupplier && !string.IsNullOrWhiteSpace(cek.YonlendirilenCariUuid) ? cek.YonlendirilenCariUuid : null,
                    ["yonlendirilen_cari_unvan"] = hasSupplier ? (cek.YonlendirilenCariUnvan ?? string.Empty) : string.Empty,
                    ["mali_yil"] = maliYil
                };
            }

            if (hasSupplier && cek.Tutar > 0)
            {
                supplierHareket = new Dictionary<string, object?>
                {
                    ["uuid"] = $"cek-sup-ch-{cek.Uuid}",
                    ["cari_id"] = cek.YonlendirilenCariId!.Value,
                    ["cari_uuid"] = string.IsNullOrWhiteSpace(cek.YonlendirilenCariUuid) ? null : cek.YonlendirilenCariUuid,
                    ["cari_unvan"] = cek.YonlendirilenCariUnvan ?? string.Empty,
                    ["tarih"] = ToIsoUtc(cek.IslemTarihi),
                    ["vade_tarihi"] = ToIsoUtc(cek.VadeTarihi),
                    ["evrak_no"] = evrakNo,
                    ["islem_turu"] = isAlinan ? "Çek Cirosu (Yönlendirme)" : "Çek Ödemesi (Yönlendirme)",
                    ["borc"] = isAlinan ? cek.Tutar : 0m,
                    ["alacak"] = isAlinan ? 0m : cek.Tutar,
                    ["bakiye"] = cek.Tutar,
                    ["aciklama"] = string.IsNullOrWhiteSpace(cek.Aciklama)
                        ? $"{cek.CariUnvan} -> Çek Yönlendirme ({cek.PortfoyNo})"
                        : $"{cek.CariUnvan} -> {cek.Aciklama}",
                    ["ref_id"] = refId,
                    ["yonlendirilen_cari_id"] = cek.CariId.HasValue && cek.CariId.Value > 0 ? cek.CariId.Value : null,
                    ["yonlendirilen_cari_uuid"] = string.IsNullOrWhiteSpace(cek.CariUuid) ? null : cek.CariUuid,
                    ["yonlendirilen_cari_unvan"] = cek.CariUnvan ?? string.Empty,
                    ["mali_yil"] = maliYil
                };
            }

            var deletedUuids = !hasSupplier ? new[] { $"cek-sup-ch-{cek.Uuid}" } : Array.Empty<string>();

            var res = await _client.RpcAsync("save_cek_senet_transaction_atomic", new
            {
                p_payload = new
                {
                    p_tenant_id = _client.CurrentTenantId,
                    p_idempotency_key = Guid.NewGuid().ToString("N"),
                    p_ref_id = refId,
                    p_deleted_uuids = deletedUuids,
                    p_cek = cekPayload,
                    p_cari_hareket = cariHareket,
                    p_supplier_hareket = supplierHareket
                }
            }, idempotentRetry: true, invalidateTables: CacheDependencies).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", false))
            {
                throw new InvalidOperationException(SupabaseDataClient.GetString(res, "message", "Çek kaydedilemedi."));
            }

            if (res.TryGetProperty("cek_ids", out var idsArr) && idsArr.ValueKind == JsonValueKind.Array && idsArr.GetArrayLength() > 0)
            {
                int srvId = idsArr[0].GetInt32();
                if (srvId > 0) cek.Id = srvId;
            }

            return cek.Id;
        }
    }
}
