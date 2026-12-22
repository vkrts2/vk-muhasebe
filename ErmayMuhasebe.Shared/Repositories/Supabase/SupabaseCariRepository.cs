using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseCariRepository : SupabaseRepositoryBase<CariKart>, ICariRepository
    {
        public SupabaseCariRepository(ISupabaseDataClient client, IYearContext yearContext)
            : base(client, yearContext)
        {
        }

        protected override string TableName => "cariler";
        protected override string DefaultOrder => "unvan.asc";
        protected override string[] CacheDependencies => new[] { "cariler", "cari_hareketler" };

        protected override int GetEntityId(CariKart entity) => entity.Id;
        protected override void SetEntityId(CariKart entity, int id) => entity.Id = id;
        protected override string? GetEntityUuid(CariKart entity) => entity.Uuid;
        protected override void SetEntityUuid(CariKart entity, string uuid) => entity.Uuid = uuid;

        protected override CariKart MapFromJson(JsonElement el)
        {
            var c = new CariKart
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id", _client.CurrentTenantId),
                CariKod = SupabaseDataClient.GetFirstString(el, "kod", "cari_kodu"),
                Unvan = SupabaseDataClient.GetString(el, "unvan"),
                Tur = SupabaseDataClient.GetFirstString(el, "cari_tipi", "tur"),
                Yetkili = SupabaseDataClient.GetFirstString(el, "yetkili", "yetkili_kisi"),
                VergiDairesi = SupabaseDataClient.GetString(el, "vergi_dairesi"),
                VergiNo = SupabaseDataClient.GetString(el, "vergi_no"),
                TCNo = SupabaseDataClient.GetFirstString(el, "tc_kimlik_no", "tc_no"),
                Telefon = SupabaseDataClient.GetString(el, "telefon"),
                CepTelefon = SupabaseDataClient.GetFirstString(el, "cep_telefonu", "gsm", "cep_telefon"),
                Email = SupabaseDataClient.GetFirstString(el, "eposta", "email"),
                WebAdresi = SupabaseDataClient.GetString(el, "web"),
                Adres = SupabaseDataClient.GetString(el, "adres"),
                Il = SupabaseDataClient.GetFirstString(el, "il", "sehir"),
                Ilce = SupabaseDataClient.GetString(el, "ilce"),
                PostaKodu = SupabaseDataClient.GetString(el, "posta_kodu"),
                Ulke = SupabaseDataClient.GetString(el, "ulke", "Türkiye"),
                DevirBorc = SupabaseDataClient.GetDecimal(el, "devir_borc"),
                DevirAlacak = SupabaseDataClient.GetDecimal(el, "devir_alacak"),
                Borc = SupabaseDataClient.GetDecimal(el, "borc"),
                Alacak = SupabaseDataClient.GetDecimal(el, "alacak"),
                RiskLimiti = SupabaseDataClient.GetDecimal(el, "risk_limiti"),
                VadeGunu = SupabaseDataClient.GetInt(el, "vade_gunu"),
                Aciklama = SupabaseDataClient.GetFirstString(el, "aciklama", "notlar"),
                AktifMi = SupabaseDataClient.GetBool(el, "is_active", true),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false),
                KayitTarihi = SupabaseDataClient.GetDateTime(el, "olusturma_tarihi"),
                UpdatedAt = SupabaseDataClient.GetDateTime(el, "updated_at")
            };
            c.Grup = NormalizeCariGrup(!string.IsNullOrWhiteSpace(c.Grup) ? c.Grup : c.Tur);
            return c;
        }

        private static string NormalizeCariGrup(string? raw)
        {
            if (string.IsNullOrWhiteSpace(raw)) return "Müşteri";
            var g = raw.Trim();
            if (g.Equals("Alici", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Alıcı", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Musteri", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Müşteri", StringComparison.OrdinalIgnoreCase))
            {
                return "Müşteri";
            }
            if (g.Equals("Satici", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Satıcı", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Tedarikci", StringComparison.OrdinalIgnoreCase) ||
                g.Equals("Tedarikçi", StringComparison.OrdinalIgnoreCase))
            {
                return "Tedarikçi";
            }
            return g;
        }

        protected override Dictionary<string, object?> MapToPayload(CariKart entity)
        {
            string tur = !string.IsNullOrWhiteSpace(entity.Tur) ? entity.Tur : (entity.Grup ?? "Müşteri");
            return new Dictionary<string, object?>
            {
                ["kod"] = entity.CariKod ?? string.Empty,
                ["cari_kodu"] = entity.CariKod ?? string.Empty,
                ["unvan"] = entity.Unvan ?? string.Empty,
                ["cari_tipi"] = tur,
                ["tur"] = tur,
                ["yetkili"] = entity.Yetkili ?? string.Empty,
                ["yetkili_kisi"] = entity.Yetkili ?? string.Empty,
                ["vergi_dairesi"] = entity.VergiDairesi ?? string.Empty,
                ["vergi_no"] = entity.VergiNo ?? string.Empty,
                ["tc_kimlik_no"] = entity.TCNo ?? string.Empty,
                ["tc_no"] = entity.TCNo ?? string.Empty,
                ["telefon"] = entity.Telefon ?? string.Empty,
                ["cep_telefonu"] = entity.CepTelefon ?? string.Empty,
                ["gsm"] = entity.CepTelefon ?? string.Empty,
                ["eposta"] = entity.Email ?? string.Empty,
                ["web"] = entity.WebAdresi ?? string.Empty,
                ["adres"] = entity.Adres ?? string.Empty,
                ["il"] = entity.Il ?? string.Empty,
                ["sehir"] = entity.Il ?? string.Empty,
                ["ilce"] = entity.Ilce ?? string.Empty,
                ["posta_kodu"] = entity.PostaKodu ?? string.Empty,
                ["ulke"] = string.IsNullOrWhiteSpace(entity.Ulke) ? "Türkiye" : entity.Ulke,
                ["devir_borc"] = entity.DevirBorc,
                ["devir_alacak"] = entity.DevirAlacak,
                ["risk_limiti"] = entity.RiskLimiti,
                ["risk_takibi_yapilsin"] = entity.RiskTakibiYapilsin,
                ["vade_gecmiste_engelle"] = entity.VadeGecmisteEngelle,
                ["faturada_risk_kontrolu"] = entity.FaturadaRiskKontrolu,
                ["sevk_adresi"] = entity.SevkAdresi ?? string.Empty,
                ["iban"] = entity.IBAN ?? string.Empty,
                ["vade_gunu"] = entity.VadeGunu,
                ["vade_gun"] = entity.VadeGunu,
                ["aciklama"] = entity.Aciklama ?? string.Empty,
                ["notlar"] = entity.Aciklama ?? string.Empty,
                ["mali_yil"] = NormalizeYear(0, _yearContext, entity.KayitTarihi),
                ["is_active"] = entity.AktifMi,
                ["aktif"] = entity.AktifMi,
                ["aktif_mi"] = entity.AktifMi
            };
        }

        public async Task<List<CariKart>> GetByTurAsync(string tur)
        {
            if (string.IsNullOrWhiteSpace(tur)) return await GetAllAsync().ConfigureAwait(false);
            string esc = Uri.EscapeDataString(tur.Trim());
            return await _client.GetListAsync(
                TableName,
                MapFromJson,
                $"or=(cari_tipi.eq.{esc},tur.eq.{esc})",
                order: DefaultOrder).ConfigureAwait(false);
        }

        public async Task<List<CariKart>> GetHareketsizCarilerAsync(int gunSayisi = 180)
        {
            var allTask = GetAllAsync();
            var hareketTask = GetAllHareketlerAsync();
            await Task.WhenAll(allTask, hareketTask).ConfigureAwait(false);

            var cutoff = DateTime.Now.AddDays(-gunSayisi);
            var latestByCari = hareketTask.Result
                .GroupBy(h => h.CariId)
                .ToDictionary(g => g.Key, g => g.Max(x => x.Tarih));

            var result = new List<CariKart>();
            foreach (var c in allTask.Result)
            {
                DateTime compareDate = latestByCari.TryGetValue(c.Id, out var txDate)
                    ? txDate
                    : (c.KayitTarihi.Year > 2000 ? c.KayitTarihi : DateTime.MinValue);

                if (compareDate < cutoff) result.Add(c);
            }
            return result;
        }

        public async Task<List<CariHareket>> GetHareketlerAsync(int cariId)
        {
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    "cari_hareketler",
                    MapHareketFromJson,
                    $"cari_id=eq.{cariId}&or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync("cari_hareketler", MapHareketFromJson, $"cari_id=eq.{cariId}", order: "tarih.desc").ConfigureAwait(false);
                return all.Where(h => h.Tarih.Year == yil).ToList();
            }
        }

        public async Task<List<CariHareket>> GetAllHareketlerAsync()
        {
            int yil = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                return await _client.GetListAsync(
                    "cari_hareketler",
                    MapHareketFromJson,
                    $"or=(mali_yil.eq.{yil},mali_yil.is.null)",
                    order: "tarih.desc").ConfigureAwait(false);
            }
            catch
            {
                var all = await _client.GetListAsync("cari_hareketler", MapHareketFromJson, order: "tarih.desc").ConfigureAwait(false);
                return all.Where(h => h.Tarih.Year == yil).ToList();
            }
        }

        public async Task<int> SaveHareketAsync(CariHareket hareket)
        {
            if (hareket == null) throw new ArgumentNullException(nameof(hareket));
            if (string.IsNullOrWhiteSpace(hareket.Uuid)) hareket.Uuid = Guid.NewGuid().ToString();

            if (string.IsNullOrWhiteSpace(hareket.CariUuid) && hareket.CariId > 0)
            {
                var c = await GetByIdAsync(hareket.CariId).ConfigureAwait(false);
                if (c != null) hareket.CariUuid = c.Uuid;
            }

            var payload = new Dictionary<string, object?>
            {
                ["uuid"] = hareket.Uuid,
                ["tenant_id"] = _client.CurrentTenantId,
                ["cari_id"] = hareket.CariId > 0 ? hareket.CariId : null,
                ["cari_uuid"] = string.IsNullOrWhiteSpace(hareket.CariUuid) ? null : hareket.CariUuid,
                ["cari_unvan"] = hareket.CariUnvan ?? string.Empty,
                ["fatura_id"] = hareket.FaturaId,
                ["fatura_uuid"] = hareket.FaturaUuid,
                ["evrak_no"] = hareket.EvrakNo ?? string.Empty,
                ["belge_no"] = hareket.EvrakNo ?? string.Empty,
                ["islem_turu"] = hareket.IslemTuru ?? string.Empty,
                ["odeme_sekli"] = hareket.OdemeSekli ?? string.Empty,
                ["aciklama"] = hareket.Aciklama ?? string.Empty,
                ["borc"] = hareket.Borc,
                ["alacak"] = hareket.Alacak,
                ["bakiye"] = hareket.KalanBakiye,
                ["ref_id"] = hareket.RefId ?? string.Empty,
                ["yonlendirilen_cari_id"] = hareket.YonlendirilenCariId,
                ["yonlendirilen_cari_uuid"] = string.IsNullOrWhiteSpace(hareket.YonlendirilenCariUuid) ? null : hareket.YonlendirilenCariUuid,
                ["yonlendirilen_cari_unvan"] = hareket.YonlendirilenCariUnvan ?? string.Empty,
                ["tarih"] = ToIsoUtc(hareket.Tarih),
                ["vade_tarihi"] = ToNullableIsoUtc(hareket.Vade),
                ["mali_yil"] = NormalizeYear(0, _yearContext, hareket.Tarih),
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            JsonElement saved = hareket.Id <= 0
                ? await _client.InsertAsync("cari_hareketler", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false)
                : await _client.UpdateByUuidAsync("cari_hareketler", hareket.Uuid, payload, throwIfNotFound: false).ConfigureAwait(false);

            if (saved.ValueKind != JsonValueKind.Object && hareket.Id > 0)
            {
                saved = await _client.UpdateByIdAsync("cari_hareketler", hareket.Id, payload, throwIfNotFound: true).ConfigureAwait(false);
            }

            if (saved.ValueKind == JsonValueKind.Object)
            {
                hareket.Id = SupabaseDataClient.GetInt(saved, "id", hareket.Id);
            }

            _client.InvalidateCache("cariler", "cari_hareketler");
            return hareket.Id;
        }

        public async Task<int> DeleteHareketAsync(CariHareket hareket)
        {
            if (hareket == null) return 0;

            if (!string.IsNullOrWhiteSpace(hareket.RefId) || !string.IsNullOrWhiteSpace(hareket.Uuid))
            {
                var deletedUuids = !string.IsNullOrWhiteSpace(hareket.Uuid) ? new[] { hareket.Uuid } : Array.Empty<string>();
                await _client.RpcAsync("api_delete_financial_transaction", new
                {
                    p_tenant_id = _client.CurrentTenantId,
                    p_ref_id = string.IsNullOrWhiteSpace(hareket.RefId) ? null : hareket.RefId,
                    p_deleted_uuids = deletedUuids
                }, idempotentRetry: true, invalidateTables: new[]
                {
                    "cariler", "cari_hareketler", "kasalar", "kasa_hareketler", "bankalar", "banka_hareketler", "cekler", "senetler", "kredi_karti_islemler", "eft_islemler"
                }).ConfigureAwait(false);
                return 1;
            }

            if (hareket.Id > 0)
            {
                bool ok = await _client.SoftDeleteByIdAsync("cari_hareketler", hareket.Id).ConfigureAwait(false);
                _client.InvalidateCache("cariler", "cari_hareketler");
                return ok ? 1 : 0;
            }

            return 0;
        }

        public async Task<int> DeleteHareketByEvrakNoAsync(string evrakNo)
        {
            if (string.IsNullOrWhiteSpace(evrakNo)) return 0;
            int count = await _client.SoftDeleteWhereAsync("cari_hareketler", $"evrak_no=eq.{Uri.EscapeDataString(evrakNo.Trim())}").ConfigureAwait(false);
            _client.InvalidateCache("cariler", "cari_hareketler");
            return count;
        }

        public async Task<CariHareket?> GetHareketByEvrakNoAsync(string evrakNo)
        {
            if (string.IsNullOrWhiteSpace(evrakNo)) return null;
            var list = await _client.GetListAsync(
                "cari_hareketler",
                MapHareketFromJson,
                $"evrak_no=eq.{Uri.EscapeDataString(evrakNo.Trim())}&limit=1",
                order: "id.desc",
                pageSize: 1).ConfigureAwait(false);
            return list.FirstOrDefault();
        }

        public async Task<int> RecalculateBalanceAsync(int cariId)
        {
            await _client.RpcAsync("auto_repair_system_integrity", new
            {
                p_tenant_id = _client.CurrentTenantId
            }, idempotentRetry: true, invalidateTables: new[] { "cariler", "cari_hareketler" }).ConfigureAwait(false);
            return 1;
        }

        public Task MatchInvoicePaymentsAsync(int cariId)
        {
            _client.InvalidateCache("cariler", "cari_hareketler", "faturalar");
            return Task.CompletedTask;
        }

        public async Task<CariSummary> GetGlobalSummaryAsync(string? search = null)
        {
            var all = await SearchPagedAsync(search, 0, int.MaxValue, aktifOnly: true).ConfigureAwait(false);

            static bool IsMusteri(CariKart c)
            {
                var g = (c.Grup ?? c.Tur ?? string.Empty).Trim();
                return g.Equals("Müşteri", StringComparison.OrdinalIgnoreCase) ||
                       g.Equals("Musteri", StringComparison.OrdinalIgnoreCase) ||
                       g.Equals("Alıcı", StringComparison.OrdinalIgnoreCase) ||
                       g.Equals("Alici", StringComparison.OrdinalIgnoreCase);
            }

            static bool IsTedarikci(CariKart c)
            {
                var g = (c.Grup ?? c.Tur ?? string.Empty).Trim();
                return g.Equals("Tedarikçi", StringComparison.OrdinalIgnoreCase) ||
                       g.Equals("Tedarikci", StringComparison.OrdinalIgnoreCase) ||
                       g.Equals("Satıcı", StringComparison.OrdinalIgnoreCase) ||
                       g.Equals("Satici", StringComparison.OrdinalIgnoreCase);
            }

            // CariKart.Bakiye = Borc - Alacak:
            // Pozitif Bakiye (+) => Müşteri bize borçlu (Firma ALACAKLI)
            // Negatif Bakiye (-) => Biz tedarikçiye borçluyuz (Firma BORÇLU)
            decimal firmaAlacagi = all.Where(c => c.Bakiye > 0).Sum(c => c.Bakiye);
            decimal firmaBorcu = all.Where(c => c.Bakiye < 0).Sum(c => Math.Abs(c.Bakiye));
            decimal musteriBakiye = all.Where(IsMusteri).Sum(c => c.Bakiye);
            decimal tedarikciBakiye = all.Where(IsTedarikci).Sum(c => c.Bakiye);

            return new CariSummary
            {
                ToplamAlacak = firmaAlacagi,
                ToplamBorc = firmaBorcu,
                MusteriBakiye = musteriBakiye,
                TedarikciBakiye = tedarikciBakiye,
                ToplamCari = all.Count
            };
        }

        public async Task MergeCariAsync(int sourceId, int targetId)
        {
            var res = await _client.RpcAsync("merge_cari_atomic", new
            {
                p_source_id = sourceId,
                p_target_id = targetId,
                p_tenant_id = _client.CurrentTenantId
            }, idempotentRetry: false, invalidateTables: new[]
            {
                "cariler", "cari_hareketler", "faturalar", "siparisler", "teklifler", "kasa_hareketler", "banka_hareketler", "cekler", "senetler", "kredi_karti_islemler", "eft_islemler"
            }).ConfigureAwait(false);

            if (!SupabaseDataClient.GetBool(res, "success", true))
            {
                throw new InvalidOperationException(SupabaseDataClient.GetString(res, "message", "Cari birleştirme başarısız."));
            }
        }

        public async Task<List<CariKart>> SearchPagedAsync(
            string? search,
            int skip,
            int take,
            bool? aktifOnly = true,
            string? selectedGrupFilter = null,
            bool isOnlyWithBalance = false,
            bool isBakiyeSortActive = false,
            bool isBakiyeDescending = false,
            int grupSortState = 0)
        {
            var all = await GetAllAsync().ConfigureAwait(false);
            IEnumerable<CariKart> query = all.Where(x => !x.IsDeleted);

            if (aktifOnly == true) query = query.Where(x => x.AktifMi);

            if (!string.IsNullOrWhiteSpace(search))
            {
                var tokens = search.Trim().Split(' ', StringSplitOptions.RemoveEmptyEntries);
                foreach (var token in tokens)
                {
                    query = query.Where(c =>
                        (c.Unvan != null && c.Unvan.Contains(token, StringComparison.OrdinalIgnoreCase)) ||
                        (c.CariKod != null && c.CariKod.Contains(token, StringComparison.OrdinalIgnoreCase)) ||
                        (c.Telefon != null && c.Telefon.Contains(token, StringComparison.OrdinalIgnoreCase)) ||
                        (c.VergiNo != null && c.VergiNo.Contains(token, StringComparison.OrdinalIgnoreCase)));
                }
            }

            if (selectedGrupFilter == "Müşteri" || selectedGrupFilter == "Sadece Müşteriler")
                query = query.Where(c => c.Grup == "Müşteri" || c.Tur == "Müşteri");
            else if (selectedGrupFilter == "Tedarikçi" || selectedGrupFilter == "Sadece Tedarikçiler")
                query = query.Where(c => c.Grup == "Tedarikçi" || c.Tur == "Tedarikçi");

            if (isOnlyWithBalance)
                query = query.Where(c => Math.Abs(c.Bakiye) > 0.001m);

            if (isBakiyeSortActive)
                query = isBakiyeDescending ? query.OrderByDescending(c => c.Bakiye) : query.OrderBy(c => c.Bakiye);
            else if (grupSortState == 1)
                query = query.OrderBy(c => c.Tur).ThenBy(c => c.Unvan);
            else if (grupSortState == 2)
                query = query.OrderByDescending(c => c.Tur).ThenBy(c => c.Unvan);
            else
                query = query.OrderBy(c => c.Unvan);

            return query.Skip(Math.Max(0, skip)).Take(Math.Max(1, take)).ToList();
        }

        public async Task<int> GetSearchCountAsync(
            string? search,
            bool? aktifOnly = true,
            string? selectedGrupFilter = null,
            bool isOnlyWithBalance = false)
        {
            var matched = await SearchPagedAsync(search, 0, int.MaxValue, aktifOnly, selectedGrupFilter, isOnlyWithBalance).ConfigureAwait(false);
            return matched.Count;
        }

        internal static CariHareket MapHareketFromJson(JsonElement el)
        {
            return new CariHareket
            {
                Id = SupabaseDataClient.GetInt(el, "id"),
                Uuid = SupabaseDataClient.GetString(el, "uuid"),
                TenantId = SupabaseDataClient.GetString(el, "tenant_id"),
                CariId = SupabaseDataClient.GetInt(el, "cari_id"),
                CariUuid = SupabaseDataClient.GetString(el, "cari_uuid"),
                CariUnvan = SupabaseDataClient.GetString(el, "cari_unvan"),
                FaturaId = SupabaseDataClient.GetNullableInt(el, "fatura_id"),
                FaturaUuid = SupabaseDataClient.GetString(el, "fatura_uuid"),
                EvrakNo = SupabaseDataClient.GetFirstString(el, "evrak_no", "belge_no"),
                IslemTuru = SupabaseDataClient.GetString(el, "islem_turu"),
                OdemeSekli = SupabaseDataClient.GetString(el, "odeme_sekli"),
                Aciklama = SupabaseDataClient.GetString(el, "aciklama"),
                Borc = SupabaseDataClient.GetDecimal(el, "borc"),
                Alacak = SupabaseDataClient.GetDecimal(el, "alacak"),
                KalanBakiye = SupabaseDataClient.GetDecimal(el, "bakiye"),
                RefId = SupabaseDataClient.GetString(el, "ref_id"),
                YonlendirilenCariId = SupabaseDataClient.GetNullableInt(el, "yonlendirilen_cari_id"),
                YonlendirilenCariUuid = SupabaseDataClient.GetString(el, "yonlendirilen_cari_uuid"),
                YonlendirilenCariUnvan = SupabaseDataClient.GetString(el, "yonlendirilen_cari_unvan"),
                Tarih = SupabaseDataClient.GetDateTime(el, "tarih"),
                Vade = SupabaseDataClient.GetNullableDateTime(el, "vade_tarihi"),
                IsDeleted = SupabaseDataClient.GetBool(el, "is_deleted", false)
            };
        }
    }
}
