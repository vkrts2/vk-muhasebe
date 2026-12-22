using System;
using System.Collections.Generic;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseHedefRepository : IHedefRepository
    {
        private readonly ISupabaseDataClient _client;
        private readonly IYearContext? _yearContext;

        public SupabaseHedefRepository(ISupabaseDataClient client, IYearContext? yearContext = null)
        {
            _client = client ?? throw new ArgumentNullException(nameof(client));
            _yearContext = yearContext;
        }

        private int ResolveYear(int yil)
        {
            if (yil >= 2000 && yil <= 2100) return yil;
            if (_yearContext != null && _yearContext.CurrentYear >= 2000 && _yearContext.CurrentYear <= 2100)
                return _yearContext.CurrentYear;
            return DateTime.Now.Year;
        }

        // --- Aylık ---
        public Task<List<SatisHedefi>> GetAylikHedeflerAsync(int yil)
        {
            int resolvedYil = ResolveYear(yil);
            return _client.GetListAsync("satis_hedefleri", MapAylik, $"yil=eq.{resolvedYil}", order: "ay.asc");
        }

        public Task<List<SatisHedefi>> GetAllAylikHedeflerAsync()
        {
            return _client.GetListAsync("satis_hedefleri", MapAylik, order: "yil.desc,ay.asc");
        }

        public async Task<int> SaveAylikHedefAsync(SatisHedefi hedef)
        {
            if (hedef == null) throw new ArgumentNullException(nameof(hedef));
            int yil = ResolveYear(hedef.Yil);
            hedef.Yil = yil;
            var payload = new Dictionary<string, object?>
            {
                ["tenant_id"] = _client.CurrentTenantId,
                ["yil"] = yil,
                ["mali_yil"] = yil,
                ["ay"] = hedef.Ay,
                ["hedef_tutar"] = hedef.HedefTutari,
                ["hedef_tutari"] = hedef.HedefTutari,
                ["hedef_ciro"] = hedef.HedefTutari,
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            JsonElement saved;
            if (hedef.Id > 0)
            {
                saved = await _client.UpdateByIdAsync("satis_hedefleri", hedef.Id, payload, throwIfNotFound: false).ConfigureAwait(false);
                if (saved.ValueKind != JsonValueKind.Object)
                {
                    payload["uuid"] = Guid.NewGuid().ToString();
                    saved = await _client.InsertAsync("satis_hedefleri", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
                }
            }
            else
            {
                payload["uuid"] = Guid.NewGuid().ToString();
                saved = await _client.InsertAsync("satis_hedefleri", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
            }

            if (saved.ValueKind == JsonValueKind.Object)
                hedef.Id = SupabaseDataClient.GetInt(saved, "id", hedef.Id);

            _client.InvalidateCache("satis_hedefleri");
            return hedef.Id;
        }

        public async Task<int> DeleteAylikHedefAsync(int id)
        {
            return await _client.SoftDeleteByIdAsync("satis_hedefleri", id).ConfigureAwait(false) ? 1 : 0;
        }

        // --- Haftalık ---
        public Task<List<HaftalikSatisHedefi>> GetHaftalikHedeflerAsync(int yil)
        {
            int resolvedYil = ResolveYear(yil);
            return _client.GetListAsync("haftalik_satis_hedefleri", MapHaftalik, $"yil=eq.{resolvedYil}", order: "hafta.asc");
        }

        public Task<List<HaftalikSatisHedefi>> GetAllHaftalikHedeflerAsync()
        {
            return _client.GetListAsync("haftalik_satis_hedefleri", MapHaftalik, order: "yil.desc,hafta.asc");
        }

        public async Task<int> SaveHaftalikHedefAsync(HaftalikSatisHedefi hedef)
        {
            if (hedef == null) throw new ArgumentNullException(nameof(hedef));
            int yil = ResolveYear(hedef.Yil);
            hedef.Yil = yil;
            var payload = new Dictionary<string, object?>
            {
                ["tenant_id"] = _client.CurrentTenantId,
                ["yil"] = yil,
                ["mali_yil"] = yil,
                ["hafta"] = hedef.Hafta,
                ["hafta_no"] = hedef.Hafta,
                ["hedef_tutar"] = hedef.HedefTutari,
                ["hedef_tutari"] = hedef.HedefTutari,
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            JsonElement saved;
            if (hedef.Id > 0)
            {
                saved = await _client.UpdateByIdAsync("haftalik_satis_hedefleri", hedef.Id, payload, throwIfNotFound: false).ConfigureAwait(false);
                if (saved.ValueKind != JsonValueKind.Object)
                {
                    payload["uuid"] = Guid.NewGuid().ToString();
                    saved = await _client.InsertAsync("haftalik_satis_hedefleri", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
                }
            }
            else
            {
                payload["uuid"] = Guid.NewGuid().ToString();
                saved = await _client.InsertAsync("haftalik_satis_hedefleri", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
            }

            if (saved.ValueKind == JsonValueKind.Object)
                hedef.Id = SupabaseDataClient.GetInt(saved, "id", hedef.Id);

            _client.InvalidateCache("haftalik_satis_hedefleri");
            return hedef.Id;
        }

        public async Task<int> DeleteHaftalikHedefAsync(int id)
        {
            return await _client.SoftDeleteByIdAsync("haftalik_satis_hedefleri", id).ConfigureAwait(false) ? 1 : 0;
        }

        // --- Yıllık ---
        public Task<List<YillikSatisHedefi>> GetAllYillikHedeflerAsync()
        {
            return _client.GetListAsync("yillik_satis_hedefleri", MapYillik, order: "yil.desc");
        }

        public async Task<int> SaveYillikHedefAsync(YillikSatisHedefi hedef)
        {
            if (hedef == null) throw new ArgumentNullException(nameof(hedef));
            int yil = ResolveYear(hedef.Yil);
            hedef.Yil = yil;
            var payload = new Dictionary<string, object?>
            {
                ["tenant_id"] = _client.CurrentTenantId,
                ["yil"] = yil,
                ["hedef_tutar"] = hedef.HedefTutari,
                ["hedef_tutari"] = hedef.HedefTutari,
                ["aciklama"] = hedef.Aciklama ?? string.Empty,
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            JsonElement saved;
            if (hedef.Id > 0)
            {
                saved = await _client.UpdateByIdAsync("yillik_satis_hedefleri", hedef.Id, payload, throwIfNotFound: false).ConfigureAwait(false);
                if (saved.ValueKind != JsonValueKind.Object)
                {
                    payload["uuid"] = Guid.NewGuid().ToString();
                    saved = await _client.InsertAsync("yillik_satis_hedefleri", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
                }
            }
            else
            {
                payload["uuid"] = Guid.NewGuid().ToString();
                saved = await _client.InsertAsync("yillik_satis_hedefleri", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
            }

            if (saved.ValueKind == JsonValueKind.Object)
                hedef.Id = SupabaseDataClient.GetInt(saved, "id", hedef.Id);

            _client.InvalidateCache("yillik_satis_hedefleri");
            return hedef.Id;
        }

        private SatisHedefi MapAylik(JsonElement el) => new()
        {
            Id = SupabaseDataClient.GetInt(el, "id"),
            Yil = ResolveYear(SupabaseDataClient.GetInt(el, "yil", 0)),
            Ay = SupabaseDataClient.GetInt(el, "ay", 1),
            HedefTutari = SupabaseDataClient.GetFirstDecimal(el, "hedef_tutari", "hedef_tutar", "hedef_ciro")
        };

        private HaftalikSatisHedefi MapHaftalik(JsonElement el) => new()
        {
            Id = SupabaseDataClient.GetInt(el, "id"),
            Yil = ResolveYear(SupabaseDataClient.GetInt(el, "yil", 0)),
            Hafta = SupabaseDataClient.GetFirstInt(el, "hafta", "hafta_no"),
            HedefTutari = SupabaseDataClient.GetFirstDecimal(el, "hedef_tutari", "hedef_tutar")
        };

        private YillikSatisHedefi MapYillik(JsonElement el) => new()
        {
            Id = SupabaseDataClient.GetInt(el, "id"),
            Yil = ResolveYear(SupabaseDataClient.GetInt(el, "yil", 0)),
            HedefTutari = SupabaseDataClient.GetFirstDecimal(el, "hedef_tutari", "hedef_tutar"),
            Aciklama = SupabaseDataClient.GetString(el, "aciklama")
        };
    }
}
