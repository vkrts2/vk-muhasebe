using System;
using System.Collections.Generic;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    public class SupabaseDovizRepository : IDovizRepository
    {
        private readonly ISupabaseDataClient _client;
        private readonly IYearContext _yearContext;

        public SupabaseDovizRepository(ISupabaseDataClient client, IYearContext yearContext)
        {
            _client = client ?? throw new ArgumentNullException(nameof(client));
            _yearContext = yearContext ?? throw new ArgumentNullException(nameof(yearContext));
        }

        public async Task<List<DovizKur>> GetAllAsync()
        {
            return await _client.GetListAsync("doviz_kurlari", MapFromJson, order: "tarih.desc").ConfigureAwait(false);
        }

        public async Task<List<DovizKur>> GetPagedAsync(int skip, int take, System.Linq.Expressions.Expression<Func<DovizKur, bool>>? predicate = null, System.Linq.Expressions.Expression<Func<DovizKur, object>>? orderBy = null, bool descending = false)
        {
            var all = await GetAllAsync().ConfigureAwait(false);
            IEnumerable<DovizKur> q = all;
            if (predicate != null) q = q.Where(predicate.Compile());
            if (orderBy != null)
            {
                var k = orderBy.Compile();
                q = descending ? q.OrderByDescending(k) : q.OrderBy(k);
            }
            return q.Skip(Math.Max(0, skip)).Take(Math.Max(1, take)).ToList();
        }

        public async Task<int> GetCountAsync(System.Linq.Expressions.Expression<Func<DovizKur, bool>>? predicate = null)
        {
            if (predicate == null) return await _client.CountAsync("doviz_kurlari").ConfigureAwait(false);
            return (await GetAllAsync().ConfigureAwait(false)).Count(predicate.Compile());
        }

        public async Task<DovizKur?> GetByIdAsync(int id)
        {
            if (id <= 0) return null;
            var el = await _client.GetByIdAsync("doviz_kurlari", id).ConfigureAwait(false);
            return el.HasValue ? MapFromJson(el.Value) : null;
        }

        public async Task<List<DovizKur>> GetLatestAsync()
        {
            var all = await GetAllAsync().ConfigureAwait(false);
            return all
                .Where(d => !string.IsNullOrWhiteSpace(d.Kod))
                .GroupBy(d => d.Kod!.Trim().ToUpperInvariant())
                .Select(g => g.OrderByDescending(x => x.Tarih).ThenByDescending(x => x.Id).First())
                .OrderBy(d => d.Kod)
                .ToList();
        }

        public async Task<int> SaveAsync(DovizKur entity)
        {
            if (entity == null) throw new ArgumentNullException(nameof(entity));
            var payload = new Dictionary<string, object?>
            {
                ["tenant_id"] = _client.CurrentTenantId,
                ["kod"] = entity.Kod ?? string.Empty,
                ["ad"] = entity.Isim ?? string.Empty,
                ["alis"] = entity.Alis,
                ["satis"] = entity.Satis,
                ["efektif_alis"] = entity.EfektifAlis,
                ["efektif_satis"] = entity.EfektifSatis,
                ["tarih"] = (entity.Tarih.Year < 1900 ? DateTime.UtcNow : entity.Tarih.ToUniversalTime()).ToString("o"),
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            if (entity.Id <= 0 && !string.IsNullOrWhiteSpace(entity.Kod))
            {
                try
                {
                    var latest = await GetLatestAsync().ConfigureAwait(false);
                    var existing = latest.FirstOrDefault(x => string.Equals(x.Kod, entity.Kod, StringComparison.OrdinalIgnoreCase));
                    if (existing != null && existing.Id > 0)
                    {
                        entity.Id = existing.Id;
                    }
                }
                catch { }
            }

            JsonElement saved;
            if (entity.Id > 0)
            {
                saved = await _client.UpdateByIdAsync("doviz_kurlari", entity.Id, payload, throwIfNotFound: false).ConfigureAwait(false);
                if (saved.ValueKind != JsonValueKind.Object)
                {
                    payload["uuid"] = Guid.NewGuid().ToString();
                    saved = await _client.InsertAsync("doviz_kurlari", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
                }
            }
            else
            {
                payload["uuid"] = Guid.NewGuid().ToString();
                saved = await _client.InsertAsync("doviz_kurlari", payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
            }

            if (saved.ValueKind == JsonValueKind.Object)
                entity.Id = SupabaseDataClient.GetInt(saved, "id", entity.Id);
            return entity.Id;
        }

        public Task<int> DeleteAsync(DovizKur entity) => entity != null ? DeleteAsync(entity.Id) : Task.FromResult(0);

        public async Task<int> DeleteAsync(int id)
        {
            return id > 0 && await _client.SoftDeleteByIdAsync("doviz_kurlari", id).ConfigureAwait(false) ? 1 : 0;
        }

        public async Task<List<DovizKur>> GetDeletedAsync()
        {
            var rows = await _client.QueryRawAsync("doviz_kurlari", "is_deleted=is.true", includeDeleted: true).ConfigureAwait(false);
            return rows.Select(MapFromJson).ToList();
        }

        public async Task RestoreAsync(DovizKur entity)
        {
            if (entity?.Id > 0)
            {
                await _client.PatchWhereAsync("doviz_kurlari", $"id=eq.{entity.Id}&is_deleted=is.true",
                    new Dictionary<string, object?> { ["is_deleted"] = false, ["deleted_at"] = null }).ConfigureAwait(false);
            }
        }

        private static DovizKur MapFromJson(JsonElement el) => new()
        {
            Id = SupabaseDataClient.GetInt(el, "id"),
            Kod = SupabaseDataClient.GetString(el, "kod"),
            Isim = SupabaseDataClient.GetString(el, "ad"),
            Alis = SupabaseDataClient.GetDecimal(el, "alis"),
            Satis = SupabaseDataClient.GetDecimal(el, "satis"),
            EfektifAlis = SupabaseDataClient.GetDecimal(el, "efektif_alis"),
            EfektifSatis = SupabaseDataClient.GetDecimal(el, "efektif_satis"),
            Tarih = SupabaseDataClient.GetDateTime(el, "tarih")
        };
    }
}
