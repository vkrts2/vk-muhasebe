using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseFaturaRepository : SupabaseRepositoryBase<Fatura>, IFaturaRepository
    {
        public SupabaseFaturaRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "faturalar";
        protected override string DefaultOrder => "tarih.desc";
        protected override string[] CacheDependencies => new[]
        {
            "faturalar", "fatura_detaylar", "cariler", "cari_hareketler",
            "stoklar", "stok_hareketler", "kasalar", "kasa_hareketler", "bankalar", "banka_hareketler"
        };

        protected override int GetEntityId(Fatura entity) => entity.Id;
        protected override void SetEntityId(Fatura entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(Fatura entity) => entity.Uuid;
        protected override void SetEntityUuid(Fatura entity, string uuid) => entity.Uuid = uuid;

        protected override Fatura MapFromJson(JsonElement el)
        {
            int rawMaliYil = SupabaseDataClient.GetInt(el, "mali_yil", 0);
            int fallbackMaliYil = _yearContext.CurrentYear is >= 2000 and <= 2100
                ? _yearContext.CurrentYear
                : DateTime.Now.Year;

            return new Fatura
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                FaturaNo = SupabaseDataClient.GetString(el, "fatura_no"),
                Tur = SupabaseDataClient.GetFirstString(el, "fatura_turu", "tur"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                MaliYil = rawMaliYil is >= 2000 and <= 2100 ? rawMaliYil : fallbackMaliYil,
                VadeTarihi = SupabaseDataClient.GetDateTime(el, "vade_tarihi"),
                CariId = SupabaseDataClient.GetInt(el, "cari_id"),
                CariUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                CariUnvan = SupabaseDataClient.GetString(el, "cari_unvan"),
                VergiDairesi = SupabaseDataClient.GetString(el, "vergi_dairesi"),
                VergiNo = SupabaseDataClient.GetString(el, "vergi_no"),
                Adres = SupabaseDataClient.GetString(el, "adres"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                DovizTuru = SupabaseDataClient.GetString(el, "doviz_turu", "TRY"),
                DovizKuru = SupabaseDataClient.GetDecimal(el, "doviz_kuru", 1m),
                AraToplam = SupabaseDataClient.GetDecimal(el, "ara_toplam"),
                ToplamKDV = SupabaseDataClient.GetFirstDecimal(el, "kdv_toplam", "kdv_toplami", "kdv_tutari"),
                IskontoToplam = SupabaseDataClient.GetFirstDecimal(el, "iskonto_toplam", "iskonto_toplami"),
                GenelToplam = SupabaseDataClient.GetDecimal(el, "genel_toplam"),
                Odenen = SupabaseDataClient.GetFirstDecimal(el, "odenen", "odenen_tutar"),
                IptalMi = SupabaseDataClient.GetBool(el, "iptal_mi", false),
                OdemeSekli = SupabaseDataClient.GetString(el, "odeme_sekli", "Açık Hesap"),
                KasaId = SupabaseDataClient.GetNullableInt(el, "kasa_id"),
                BankaId = SupabaseDataClient.GetNullableInt(el, "banka_id"),
                BaglantiEvrakNo = SupabaseDataClient.GetString(el, "baglanti_evrak_no"),
                IsEArsiv = SupabaseDataClient.GetBool(el, "is_earsiv", false),
                KayitTarihi = SupabaseDataClient.GetDateTime(el, "olusturma_tarihi"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(Fatura entity)
        {
            int yil = NormalizeYear(entity.MaliYil, _yearContext, entity.Tarih);
            bool isKapali = entity.Odenen >= entity.GenelToplam && entity.GenelToplam > 0;
            return new Dictionary<string, object?>
            {
                ["fatura_no"] = entity.FaturaNo ?? string.Empty,
                ["fatura_turu"] = entity.Tur ?? "Satış Faturası",
                ["tur"] = entity.Tur ?? "Satış Faturası",
                ["fatura_tipi"] = isKapali ? "Kapalı" : "Açık",
                ["cari_id"] = entity.CariId > 0 ? entity.CariId : null,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(entity.CariUuid) ? null : entity.CariUuid,
                ["cari_unvan"] = entity.CariUnvan ?? string.Empty,
                ["vergi_dairesi"] = entity.VergiDairesi ?? string.Empty,
                ["vergi_no"] = entity.VergiNo ?? string.Empty,
                ["adres"] = entity.Adres ?? string.Empty,
                ["tarih"] = ToIsoUtc(entity.Tarih),
                ["vade_tarihi"] = ToIsoUtc(entity.VadeTarihi),
                ["mali_yil"] = yil,
                ["ara_toplam"] = entity.AraToplam,
                ["iskonto_toplam"] = entity.IskontoToplam,
                ["iskonto_toplami"] = entity.IskontoToplam,
                ["kdv_toplam"] = entity.ToplamKDV,
                ["kdv_toplami"] = entity.ToplamKDV,
                ["kdv_tutari"] = entity.ToplamKDV,
                ["genel_toplam"] = entity.GenelToplam,
                ["odenecek_tutar"] = entity.GenelToplam,
                ["odenen"] = entity.Odenen,
                ["odenen_tutar"] = entity.Odenen,
                ["kalan_tutar"] = Math.Max(0m, entity.GenelToplam - entity.Odenen),
                ["is_kapali"] = isKapali,
                ["iptal_mi"] = entity.IptalMi,
                ["durum"] = entity.IptalMi ? "İptal" : "Aktif",
                ["odeme_sekli"] = entity.OdemeSekli ?? "Açık Hesap",
                ["kasa_id"] = entity.KasaId,
                ["banka_id"] = entity.BankaId,
                ["doviz_turu"] = string.IsNullOrWhiteSpace(entity.DovizTuru) ? "TRY" : entity.DovizTuru,
                ["doviz_kuru"] = entity.DovizKuru <= 0 ? 1m : entity.DovizKuru,
                ["baglanti_evrak_no"] = entity.BaglantiEvrakNo ?? string.Empty,
                ["is_earsiv"] = entity.IsEArsiv,
                ["aciklama"] = entity.Aciklama ?? string.Empty
            };
        }

        public override async Task<List<Fatura>> GetAllAsync()
        {
            int yil = _yearContext.CurrentYear is >= 2000 and <= 2100 ? _yearContext.CurrentYear : DateTime.Now.Year;
            List<Fatura> list;
            try
            {
                list = await _client.GetListAsync(
                    TableName,
                    MapFromJson,
                    $"or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync(TableName, MapFromJson, order: "tarih.desc").ConfigureAwait(false);
                list = all.Where(f => f.Tarih.Year == yil || f.MaliYil == yil).ToList();
            }

            if (list.Any(f => string.IsNullOrWhiteSpace(f.Adres) || f.Adres == "-" || string.IsNullOrWhiteSpace(f.VergiNo)))
            {
                var cariler = await _client.QueryRawAsync("cariler", select: "id,uuid,adres,vergi_no,tc_kimlik_no,vergi_dairesi").ConfigureAwait(false);
                var byId = cariler.Where(c => SupabaseDataClient.GetInt(c, "id") > 0)
                                  .GroupBy(c => SupabaseDataClient.GetInt(c, "id"))
                                  .ToDictionary(g => g.Key, g => g.First());
                var byUuid = cariler.Where(c => !string.IsNullOrWhiteSpace(SupabaseDataClient.GetString(c, "uuid")))
                                    .GroupBy(c => SupabaseDataClient.GetString(c, "uuid"))
                                    .ToDictionary(g => g.Key, g => g.First(), StringComparer.OrdinalIgnoreCase);

                foreach (var f in list)
                {
                    JsonElement cariEl = default;
                    bool found = !string.IsNullOrWhiteSpace(f.CariUuid) && byUuid.TryGetValue(f.CariUuid, out cariEl);
                    if (!found && f.CariId > 0) found = byId.TryGetValue(f.CariId, out cariEl);
                    if (found)
                    {
                        if (string.IsNullOrWhiteSpace(f.Adres) || f.Adres == "-")
                            f.Adres = SupabaseDataClient.GetString(cariEl, "adres");
                        if (string.IsNullOrWhiteSpace(f.VergiNo))
                            f.VergiNo = SupabaseDataClient.GetFirstString(cariEl, "vergi_no", "tc_kimlik_no");
                        if (string.IsNullOrWhiteSpace(f.VergiDairesi))
                            f.VergiDairesi = SupabaseDataClient.GetString(cariEl, "vergi_dairesi");
                    }
                }
            }

            return list;
        }

        public async Task<Fatura?> GetByNoAsync(string faturaNo)
        {
            if (string.IsNullOrWhiteSpace(faturaNo)) return null;
            var list = await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"fatura_no=eq.{Uri.EscapeDataString(faturaNo.Trim())}&limit=1",
                pageSize: 1).ConfigureAwait(false);
            return list.FirstOrDefault();
        }

        public async Task<List<Fatura>> GetByCariIdAsync(int cariId)
        {
            int yil = _yearContext.CurrentYear is >= 2000 and <= 2100 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    TableName,
                    MapFromJson,
                    $"cari_id=eq.{cariId}&or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync(TableName, MapFromJson, $"cari_id=eq.{cariId}", order: "tarih.desc").ConfigureAwait(false);
                return all.Where(f => f.Tarih.Year == yil || f.MaliYil == yil).ToList();
            }
        }

        public async Task<List<Fatura>> GetByTurAsync(string tur)
        {
            var all = await GetAllAsync().ConfigureAwait(false);
            if (string.IsNullOrWhiteSpace(tur)) return all;
            return all.Where(f => MatchesFaturaTur(f.Tur, tur)).ToList();
        }

        public async Task<decimal> GetSumAsync(DateTime? start = null, DateTime? end = null, string? tur = null)
        {
            var all = await GetAllAsync().ConfigureAwait(false);
            var query = all.Where(f => !f.IsDeleted && !f.IptalMi);
            if (start.HasValue) query = query.Where(f => f.Tarih >= start.Value);
            if (end.HasValue) query = query.Where(f => f.Tarih <= end.Value);
            if (!string.IsNullOrWhiteSpace(tur))
                query = query.Where(f => MatchesFaturaTur(f.Tur, tur));
            return query.Sum(f => f.GenelToplam);
        }

        private static bool MatchesFaturaTur(string? rowTur, string? filterTur)
        {
            if (string.IsNullOrWhiteSpace(filterTur)) return true;
            if (string.IsNullOrWhiteSpace(rowTur)) return false;

            string r = rowTur.Trim();
            string f = filterTur.Trim();
            if (string.Equals(r, f, StringComparison.OrdinalIgnoreCase)) return true;

            bool filterWantsIade = f.Contains("İade", StringComparison.OrdinalIgnoreCase) || f.Contains("Iade", StringComparison.OrdinalIgnoreCase);
            bool rowIsIade = r.Contains("İade", StringComparison.OrdinalIgnoreCase) || r.Contains("Iade", StringComparison.OrdinalIgnoreCase);
            if (filterWantsIade != rowIsIade) return false;

            if (f.Contains("Satış", StringComparison.OrdinalIgnoreCase) || f.Contains("Satis", StringComparison.OrdinalIgnoreCase))
            {
                return r.Contains("Satış", StringComparison.OrdinalIgnoreCase) ||
                       r.Contains("Satis", StringComparison.OrdinalIgnoreCase) ||
                       r.Contains("Perakende", StringComparison.OrdinalIgnoreCase);
            }

            if (f.Contains("Alış", StringComparison.OrdinalIgnoreCase) || f.Contains("Alis", StringComparison.OrdinalIgnoreCase))
            {
                return r.Contains("Alış", StringComparison.OrdinalIgnoreCase) ||
                       r.Contains("Alis", StringComparison.OrdinalIgnoreCase);
            }

            return false;
        }

        public async Task<List<FaturaDetay>> GetDetaylarAsync(int faturaId)
        {
            if (faturaId <= 0) return new List<FaturaDetay>();
            return await _client.GetListAsync(
                "fatura_detaylar",
                MapDetayFromJson,
                $"fatura_id=eq.{faturaId}",
                order: "id.asc").ConfigureAwait(false);
        }

        public async Task<List<FaturaDetay>> GetAllDetaylarAsync()
        {
            return await _client.GetListAsync(
                "fatura_detaylar",
                MapDetayFromJson,
                order: "id.asc").ConfigureAwait(false);
        }

        public Task<int> SaveWithDetailsAsync(Fatura fatura, List<FaturaDetay> detaylar)
        {
            return SaveAtomicInternalAsync(fatura, detaylar);
        }

        public Task<int> SaveWithTransactionAsync(Fatura fatura, List<FaturaDetay> detaylar, CariKart cari, bool updateCari, bool updateStok, bool updateStokPrices)
        {
            if (cari != null)
            {
                if (cari.Id > 0) fatura.CariId = cari.Id;
                if (!string.IsNullOrWhiteSpace(cari.Uuid)) fatura.CariUuid = cari.Uuid;
                if (!string.IsNullOrWhiteSpace(cari.Unvan)) fatura.CariUnvan = cari.Unvan;
            }
            return SaveAtomicInternalAsync(fatura, detaylar, updateCari, updateStok, updateStokPrices);
        }

        public Task<int> SaveWithDetailsAndTransactionAsync(Fatura fatura, List<FaturaDetay> detaylar, bool isSatis, bool updateCari, bool updateStok, bool updateStokPrices)
        {
            if (string.IsNullOrWhiteSpace(fatura.Tur))
                fatura.Tur = isSatis ? "Satış Faturası" : "Alış Faturası";
            return SaveAtomicInternalAsync(fatura, detaylar, updateCari, updateStok, updateStokPrices);
        }

        private async Task<int> SaveAtomicInternalAsync(
            Fatura fatura,
            List<FaturaDetay>? detaylar,
            bool updateCari = true,
            bool updateStok = true,
            bool updateStokPrices = false)
        {
            if (fatura == null) throw new ArgumentNullException(nameof(fatura));
            EnsureUuid(fatura);
            if (string.IsNullOrWhiteSpace(fatura.FaturaNo))
            {
                fatura.FaturaNo = ErmayMuhasebe.Shared.Helpers.DeviceIdentityHelper.GenerateFaturaNo();
            }
            fatura.MaliYil = NormalizeYear(fatura.MaliYil, _yearContext, fatura.Tarih);

            // Resolve cari_uuid if only CariId was set in caller
            if (string.IsNullOrWhiteSpace(fatura.CariUuid) && fatura.CariId > 0)
            {
                var c = await _client.GetByIdAsync("cariler", fatura.CariId, select: "uuid,unvan,adres,vergi_no,vergi_dairesi").ConfigureAwait(false);
                if (c.HasValue)
                {
                    fatura.CariUuid = SupabaseDataClient.GetString(c.Value, "uuid");
                    if (string.IsNullOrWhiteSpace(fatura.CariUnvan)) fatura.CariUnvan = SupabaseDataClient.GetString(c.Value, "unvan");
                }
            }

            var lines = (detaylar ?? fatura.Detaylar ?? new List<FaturaDetay>()).Select(d =>
            {
                if (string.IsNullOrWhiteSpace(d.Uuid)) d.Uuid = Guid.NewGuid().ToString();
                return new Dictionary<string, object?>
                {
                    ["uuid"] = d.Uuid,
                    ["stok_id"] = d.StokId > 0 ? d.StokId : null,
                    ["stok_uuid"] = string.IsNullOrWhiteSpace(d.StokUuid) ? null : d.StokUuid,
                    ["stok_kodu"] = d.StokKodu ?? string.Empty,
                    ["stok_adi"] = d.StokAdi ?? string.Empty,
                    ["miktar"] = d.Miktar,
                    ["birim"] = string.IsNullOrWhiteSpace(d.Birim) ? "Adet" : d.Birim,
                    ["birim_fiyat"] = d.BirimFiyat,
                    ["kdv_orani"] = d.KDVOrani,
                    ["kdv_tutari"] = d.KdvTutari,
                    ["iskonto_orani"] = d.IskontoOrani,
                    ["iskonto_tutari"] = d.IskontoTutari,
                    ["toplam_tutar"] = d.ToplamTutar,
                    ["net_tutar"] = d.ToplamTutar,
                    ["aciklama"] = d.Aciklama ?? string.Empty
                };
            }).ToList();

            var hdr = MapToPayload(fatura);
            hdr["id"] = fatura.Id > 0 ? fatura.Id : null;
            hdr["uuid"] = fatura.Uuid;

            var payload = new Dictionary<string, object?>
            {
                ["tenant_id"] = _client.CurrentTenantId,
                ["idempotency_key"] = Guid.NewGuid().ToString("N"),
                ["update_cari"] = updateCari,
                ["update_stok"] = updateStok,
                ["update_stok_prices"] = updateStokPrices,
                ["fatura"] = hdr,
                ["detaylar"] = lines
            };

            var res = await _client.RpcAsync(
                "save_invoice_atomic",
                new { p_payload = payload },
                idempotentRetry: true,
                invalidateTables: CacheDependencies).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", false))
            {
                string msg = SupabaseDataClient.GetString(res, "message", "Fatura sunucuda kaydedilemedi.");
                throw new InvalidOperationException(msg);
            }

            int serverId = SupabaseDataClient.GetInt(res, "fatura_id", fatura.Id);
            if (serverId > 0) fatura.Id = serverId;
            string serverUuid = SupabaseDataClient.GetString(res, "fatura_uuid");
            if (!string.IsNullOrWhiteSpace(serverUuid)) fatura.Uuid = serverUuid;
            string serverNo = SupabaseDataClient.GetString(res, "fatura_no");
            if (!string.IsNullOrWhiteSpace(serverNo)) fatura.FaturaNo = serverNo;

            return fatura.Id;
        }

        public Task RecalculateStockCostAsync(int stokId)
        {
            _client.InvalidateCache("stoklar", "stok_hareketler");
            return Task.CompletedTask;
        }

        private static FaturaDetay MapDetayFromJson(JsonElement el)
        {
            return new FaturaDetay
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                FaturaId = SupabaseDataClient.GetInt(el, "fatura_id"),
                FaturaUuid = SupabaseDataClient.GetString(el, "fatura_uuid"),
                StokId = SupabaseDataClient.GetInt(el, "stok_id"),
                StokUuid = SupabaseDataClient.GetString(el, "stok_uuid"),
                StokKodu = SupabaseDataClient.GetString(el, "stok_kodu"),
                StokAdi = SupabaseDataClient.GetString(el, "stok_adi"),
                Miktar = SupabaseDataClient.GetDecimal(el, "miktar"),
                Birim = SupabaseDataClient.GetString(el, "birim", "Adet"),
                BirimFiyat = SupabaseDataClient.GetDecimal(el, "birim_fiyat"),
                KDVOrani = (int)Math.Round(SupabaseDataClient.GetDecimal(el, "kdv_orani", 20m)),
                KdvTutari = SupabaseDataClient.GetDecimal(el, "kdv_tutari"),
                IskontoOrani = SupabaseDataClient.GetDecimal(el, "iskonto_orani"),
                IskontoTutari = SupabaseDataClient.GetDecimal(el, "iskonto_tutari"),
                ToplamTutar = SupabaseDataClient.GetFirstDecimal(el, "toplam_tutar", "genel_tutar", "tutar", "net_tutar"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }
    }
}
