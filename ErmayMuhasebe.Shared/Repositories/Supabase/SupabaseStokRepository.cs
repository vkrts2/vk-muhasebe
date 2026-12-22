using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseStokRepository : SupabaseRepositoryBase<StokKart>, IStokRepository
    {
        public SupabaseStokRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "stoklar";
        protected override string DefaultOrder => "stok_adi.asc";
        protected override string[] CacheDependencies => new[] { "stoklar", "stok_hareketler", "stok_gruplar" };

        protected override int GetEntityId(StokKart entity) => entity.Id;
        protected override void SetEntityId(StokKart entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(StokKart entity) => entity.Uuid;
        protected override void SetEntityUuid(StokKart entity, string uuid) => entity.Uuid = uuid;

        protected override StokKart MapFromJson(JsonElement el)
        {
            return new StokKart
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                StokKodu = SupabaseDataClient.GetFirstString(el, "stok_kodu", "kod"),
                Barkod = SupabaseDataClient.GetString(el, "barkod"),
                StokAdi = SupabaseDataClient.GetFirstString(el, "stok_adi", "ad"),
                Kategori = SupabaseDataClient.GetFirstString(el, "kategori", "grup", "grup_adi"),
                Birim = SupabaseDataClient.GetString(el, "birim", "Adet"),
                KDV = (int)Math.Round(SupabaseDataClient.GetFirstDecimal(el, "kdv_orani", "kdv") is var kdv && kdv > 0 ? kdv : 20m),
                AlisFiyati = SupabaseDataClient.GetDecimal(el, "alis_fiyati"),
                OrtalamaAlisFiyati = SupabaseDataClient.GetDecimal(el, "ortalama_alis_fiyati"),
                SatisFiyati = SupabaseDataClient.GetDecimal(el, "satis_fiyati"),
                OrtalamaSatisFiyati = SupabaseDataClient.GetDecimal(el, "ortalama_satis_fiyati"),
                Miktar = SupabaseDataClient.GetFirstDecimal(el, "miktar", "mevcut_miktar", "stok_miktari"),
                MinSeviye = SupabaseDataClient.GetFirstDecimal(el, "kritik_stok", "kritik_miktar", "kritik_seviye"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                KayitTarihi = SupabaseDataClient.GetDateTime(el, "olusturma_tarihi"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
        }

        protected override Dictionary<string, object?> MapToPayload(StokKart entity)
        {
            return new Dictionary<string, object?>
            {
                ["kod"] = entity.StokKodu ?? string.Empty,
                ["stok_kodu"] = entity.StokKodu ?? string.Empty,
                ["barkod"] = entity.Barkod ?? string.Empty,
                ["stok_adi"] = entity.StokAdi ?? string.Empty,
                ["ad"] = entity.StokAdi ?? string.Empty,
                ["kategori"] = entity.Kategori ?? string.Empty,
                ["grup"] = entity.Kategori ?? string.Empty,
                ["grup_adi"] = entity.Kategori ?? string.Empty,
                ["birim"] = string.IsNullOrWhiteSpace(entity.Birim) ? "Adet" : entity.Birim,
                ["kdv_orani"] = entity.KDV,
                ["kdv"] = entity.KDV,
                ["alis_fiyati"] = entity.AlisFiyati,
                ["ortalama_alis_fiyati"] = entity.OrtalamaAlisFiyati,
                ["satis_fiyati"] = entity.SatisFiyati,
                ["ortalama_satis_fiyati"] = entity.OrtalamaSatisFiyati,
                ["miktar"] = entity.Miktar,
                ["mevcut_miktar"] = entity.Miktar,
                ["stok_miktari"] = entity.Miktar,
                ["kritik_stok"] = entity.MinSeviye,
                ["kritik_miktar"] = entity.MinSeviye,
                ["kritik_seviye"] = entity.MinSeviye,
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["mali_yil"] = NormalizeYear(0, _yearContext, entity.KayitTarihi),
                ["is_active"] = true,
                ["aktif"] = true
            };
        }

        public async Task<StokKart?> GetByKodAsync(string kod)
        {
            if (string.IsNullOrWhiteSpace(kod)) return null;
            string esc = Uri.EscapeDataString(kod.Trim());
            var list = await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"or=(stok_kodu.eq.{esc},kod.eq.{esc})&limit=1",
                pageSize: 1).ConfigureAwait(false);
            return list.FirstOrDefault();
        }

        public async Task<StokKart?> GetByBarkodAsync(string barkod)
        {
            if (string.IsNullOrWhiteSpace(barkod)) return null;
            var list = await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"barkod=eq.{Uri.EscapeDataString(barkod.Trim())}&limit=1",
                pageSize: 1).ConfigureAwait(false);
            return list.FirstOrDefault();
        }

        public async Task<List<StokKart>> GetByKategoriAsync(string kategori)
        {
            if (string.IsNullOrWhiteSpace(kategori)) return await GetAllAsync().ConfigureAwait(false);
            string esc = Uri.EscapeDataString(kategori.Trim());
            return await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"or=(kategori.eq.{esc},grup.eq.{esc})",
                order: DefaultOrder).ConfigureAwait(false);
        }

        public async Task<List<StokKart>> GetKritikStoklarAsync()
        {
            var all = await GetAllAsync().ConfigureAwait(false);
            return all.Where(s => s.MinSeviye > 0 && s.Miktar <= s.MinSeviye).ToList();
        }

        public async Task<List<StokHareket>> GetHareketlerAsync(int stokId)
        {
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    "stok_hareketler",
                    MapHareketFromJson,
                    $"stok_id=eq.{stokId}&or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync("stok_hareketler", MapHareketFromJson, $"stok_id=eq.{stokId}", order: "tarih.desc").ConfigureAwait(false);
                return all.Where(h => h.Tarih.Year == yil).ToList();
            }
        }

        public async Task<List<StokHareket>> GetAllHareketlerAsync()
        {
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    "stok_hareketler",
                    MapHareketFromJson,
                    $"or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync("stok_hareketler", MapHareketFromJson, order: "tarih.desc").ConfigureAwait(false);
                return all.Where(h => h.Tarih.Year == yil).ToList();
            }
        }

        public async Task<int> SaveHareketAsync(StokHareket hareket)
        {
            if (hareket == null) throw new ArgumentNullException(nameof(hareket));
            if (string.IsNullOrWhiteSpace(hareket.Uuid)) hareket.Uuid = Guid.NewGuid().ToString();

            if (string.IsNullOrWhiteSpace(hareket.StokUuid) && hareket.StokId > 0)
            {
                var s = await GetByIdAsync(hareket.StokId).ConfigureAwait(false);
                if (s != null) hareket.StokUuid = s.Uuid;
            }

            var payload = new Dictionary<string, object?>
            {
                ["uuid"] = hareket.Uuid,
                ["tenant_id"] = _client.CurrentTenantId,
                ["stok_id"] = hareket.StokId > 0 ? hareket.StokId : null,
                ["stok_uuid"] = string.IsNullOrWhiteSpace(hareket.StokUuid) ? null : hareket.StokUuid,
                ["stok_kodu"] = hareket.StokKodu ?? string.Empty,
                ["stok_adi"] = hareket.StokAdi ?? string.Empty,
                ["fatura_id"] = hareket.FaturaId,
                ["fatura_uuid"] = hareket.FaturaUuid,
                ["evrak_no"] = hareket.EvrakNo ?? string.Empty,
                ["belge_no"] = hareket.EvrakNo ?? string.Empty,
                ["islem_turu"] = hareket.IslemTuru ?? string.Empty,
                ["hareket_turu"] = hareket.EvrakTuru ?? hareket.IslemTuru ?? string.Empty,
                ["hareket_tipi"] = hareket.Giren > 0 ? "Giriş" : "Çıkış",
                ["miktar"] = hareket.Miktar,
                ["giren"] = hareket.Giren,
                ["cikan"] = hareket.Cikan,
                ["birim"] = string.IsNullOrWhiteSpace(hareket.Birim) ? "Adet" : hareket.Birim,
                ["birim_fiyat"] = hareket.Fiyat,
                ["fiyat"] = hareket.Fiyat,
                ["aciklama"] = hareket.Aciklama ?? string.Empty,
                ["tarih"] = ToIsoUtc(hareket.Tarih),
                ["mali_yil"] = NormalizeYear(0, _yearContext, hareket.Tarih),
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            JsonElement saved = hareket.Id <= 0
                ? await _client.InsertAsync("stok_hareketler", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false)
                : await _client.UpdateByUuidAsync("stok_hareketler", hareket.Uuid, payload, throwIfNotFound: false).ConfigureAwait(false);

            if (saved.ValueKind != JsonValueKind.Object && hareket.Id > 0)
            {
                saved = await _client.UpdateByIdAsync("stok_hareketler", hareket.Id, payload, throwIfNotFound: true).ConfigureAwait(false);
            }

            if (saved.ValueKind == JsonValueKind.Object)
            {
                hareket.Id = SupabaseDataClient.GetInt(saved, "id", hareket.Id);
            }

            _client.InvalidateCache("stoklar", "stok_hareketler");
            return hareket.Id;
        }

        public async Task<int> DeleteHareketAsync(StokHareket hareket)
        {
            if (hareket == null) return 0;
            bool ok = !string.IsNullOrWhiteSpace(hareket.Uuid)
                ? await _client.SoftDeleteByUuidAsync("stok_hareketler", hareket.Uuid).ConfigureAwait(false)
                : (hareket.Id > 0 && await _client.SoftDeleteByIdAsync("stok_hareketler", hareket.Id).ConfigureAwait(false));

            if (ok) _client.InvalidateCache("stoklar", "stok_hareketler");
            return ok ? 1 : 0;
        }

        public Task RecalculateCostsAsync(int? stokId = null)
        {
            _client.InvalidateCache("stoklar", "stok_hareketler");
            return Task.CompletedTask;
        }

        public async Task MergeStokAsync(int kaynakStokId, int hedefStokId)
        {
            var res = await _client.RpcAsync("merge_stok_atomic", new
            {
                p_source_id = kaynakStokId,
                p_target_id = hedefStokId,
                p_tenant_id = _client.CurrentTenantId
            }, idempotentRetry: false, invalidateTables: new[]
            {
                "stoklar", "stok_hareketler", "fatura_detaylar", "siparis_detaylar", "teklif_detaylar", "stok_sayim_detaylari"
            }).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", true))
            {
                throw new InvalidOperationException(SupabaseDataClient.GetString(res, "message", "Stok birleştirme başarısız."));
            }
        }

        public async Task<List<string>> GetGruplarAsync()
        {
            var grpTask = _client.QueryRawAsync("stok_gruplar", select: "grup_adi", order: "grup_adi.asc");
            var stokTask = GetAllAsync();
            await Task.WhenAll(grpTask, stokTask).ConfigureAwait(false);

            var set = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            foreach (var r in grpTask.Result)
            {
                var name = SupabaseDataClient.GetString(r, "grup_adi");
                if (!string.IsNullOrWhiteSpace(name)) set.Add(name.Trim());
            }
            foreach (var s in stokTask.Result)
            {
                if (!string.IsNullOrWhiteSpace(s.Kategori)) set.Add(s.Kategori.Trim());
            }

            return set.OrderBy(x => x, StringComparer.CurrentCultureIgnoreCase).ToList();
        }

        public async Task<int> SaveGrupAsync(string grupAdi)
        {
            if (string.IsNullOrWhiteSpace(grupAdi)) return 0;
            string clean = grupAdi.Trim();

            var existing = await _client.QueryRawAsync("stok_gruplar", $"grup_adi=eq.{Uri.EscapeDataString(clean)}", select: "id", pageSize: 1).ConfigureAwait(false);
            if (existing.Count > 0) return SupabaseDataClient.GetInt(existing[0], "id", 1);

            var row = await _client.InsertAsync("stok_gruplar", new Dictionary<string, object?>
            {
                ["uuid"] = Guid.NewGuid().ToString(),
                ["tenant_id"] = _client.CurrentTenantId,
                ["grup_adi"] = clean,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            }, upsert: true, onConflict: "uuid").ConfigureAwait(false);

            return SupabaseDataClient.GetInt(row, "id", 1);
        }

        public async Task<int> DeleteGrupAsync(string grupAdi)
        {
            if (string.IsNullOrWhiteSpace(grupAdi)) return 0;
            return await _client.SoftDeleteWhereAsync("stok_gruplar", $"grup_adi=eq.{Uri.EscapeDataString(grupAdi.Trim())}").ConfigureAwait(false);
        }

        public async Task<List<StokKart>> SearchPagedAsync(
            string? search,
            int skip,
            int take,
            bool? aktifOnly = true,
            string? filterGrup = null,
            bool onlyWithBalance = false)
        {
            var all = await GetAllAsync().ConfigureAwait(false);
            IEnumerable<StokKart> query = all.Where(x => !x.IsDeleted);

            if (!string.IsNullOrWhiteSpace(filterGrup))
                query = query.Where(s => s.Kategori != null && s.Kategori.Contains(filterGrup.Trim(), StringComparison.OrdinalIgnoreCase));
            if (onlyWithBalance)
                query = query.Where(s => Math.Abs(s.Miktar) > 0.0001m);

            if (!string.IsNullOrWhiteSpace(search))
            {
                var tokens = search.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries);
                foreach (var token in tokens)
                {
                    query = query.Where(s =>
                        (s.StokAdi != null && s.StokAdi.Contains(token, StringComparison.OrdinalIgnoreCase)) ||
                        (s.StokKodu != null && s.StokKodu.Contains(token, StringComparison.OrdinalIgnoreCase)) ||
                        (s.Barkod != null && s.Barkod.Contains(token, StringComparison.OrdinalIgnoreCase)) ||
                        (s.Kategori != null && s.Kategori.Contains(token, StringComparison.OrdinalIgnoreCase)));
                }
            }

            return query.OrderBy(s => s.StokAdi ?? "").Skip(Math.Max(0, skip)).Take(Math.Max(1, take)).ToList();
        }

        public async Task<int> GetSearchCountAsync(
            string? search,
            bool? aktifOnly = true,
            string? filterGrup = null,
            bool onlyWithBalance = false)
        {
            var matched = await SearchPagedAsync(search, 0, int.MaxValue, aktifOnly, filterGrup, onlyWithBalance).ConfigureAwait(false);
            return matched.Count;
        }

        internal static StokHareket MapHareketFromJson(JsonElement el)
        {
            return new StokHareket
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id"),
                StokId = SupabaseDataClient.GetInt(el, "stok_id"),
                StokUuid = SupabaseDataClient.GetString(el, "stok_uuid"),
                StokKodu = SupabaseDataClient.GetString(el, "stok_kodu"),
                StokAdi = SupabaseDataClient.GetString(el, "stok_adi"),
                FaturaId = SupabaseDataClient.GetNullableInt(el, "fatura_id"),
                FaturaUuid = SupabaseDataClient.GetString(el, "fatura_uuid"),
                EvrakNo = SupabaseDataClient.GetFirstString(el, "evrak_no", "belge_no"),
                IslemTuru = SupabaseDataClient.GetString(el, "islem_turu"),
                EvrakTuru = SupabaseDataClient.GetFirstString(el, "hareket_turu", "hareket_tipi"),
                Miktar = SupabaseDataClient.GetDecimal(el, "miktar"),
                Giren = SupabaseDataClient.GetDecimal(el, "giren"),
                Cikan = SupabaseDataClient.GetDecimal(el, "cikan"),
                Birim = SupabaseDataClient.GetString(el, "birim", "Adet"),
                Fiyat = SupabaseDataClient.GetFirstDecimal(el, "birim_fiyat", "fiyat"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false)
            };
        }
    }
}
