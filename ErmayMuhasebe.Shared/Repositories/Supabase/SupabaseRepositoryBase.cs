using System;
using System.Collections.Generic;
using System.Linq;
using System.Linq.Expressions;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    /// <summary>
    /// Shared PostgREST CRUD base for Direct-PostgreSQL repositories.
    /// Zero SQLite usage; all deletes are soft-delete PATCH operations and all reads auto-paginate.
    /// </summary>
    public abstract class SupabaseRepositoryBase<T> : IRepository<T> where T : class
    {
        protected readonly ISupabaseDataClient _client;
        protected readonly IYearContext _yearContext;

        protected SupabaseRepositoryBase(ISupabaseDataClient client, IYearContext yearContext)
        {
            _client = client ?? throw new ArgumentNullException(nameof(client));
            _yearContext = yearContext ?? throw new ArgumentNullException(nameof(yearContext));
        }

        protected abstract string TableName { get; }
        protected virtual string DefaultOrder => "id.desc";
        protected virtual string[] CacheDependencies => new[] { TableName };

        protected abstract T MapFromJson(JsonElement el);
        protected abstract Dictionary<string, object?> MapToPayload(T entity);
        protected abstract int GetEntityId(T entity);
        protected abstract void SetEntityId(T entity, int id);
        protected abstract string? GetEntityUuid(T entity);
        protected abstract void SetEntityUuid(T entity, string uuid);

        public virtual async Task<List<T>> GetAllAsync()
        {
            return await _client.GetListAsync(TableName, MapFromJson, order: DefaultOrder).ConfigureAwait(false);
        }

        public virtual async Task<List<T>> GetPagedAsync(
            int skip,
            int take,
            Expression<Func<T, bool>>? predicate = null,
            Expression<Func<T, object>>? orderBy = null,
            bool descending = false)
        {
            if (predicate == null && orderBy == null && skip >= 0 && take > 0 && take <= 1000)
            {
                var paged = await _client.FetchPagedAsync(TableName, MapFromJson, skip, take, order: DefaultOrder).ConfigureAwait(false);
                return paged.Items;
            }

            var all = await GetAllAsync().ConfigureAwait(false);
            IEnumerable<T> query = all;

            if (predicate != null)
                query = query.Where(predicate.Compile());

            if (orderBy != null)
            {
                var keySelector = orderBy.Compile();
                query = descending ? query.OrderByDescending(keySelector) : query.OrderBy(keySelector);
            }

            return query.Skip(Math.Max(0, skip)).Take(Math.Max(1, take)).ToList();
        }

        public virtual async Task<int> GetCountAsync(Expression<Func<T, bool>>? predicate = null)
        {
            if (predicate == null)
                return await _client.CountAsync(TableName).ConfigureAwait(false);

            var all = await GetAllAsync().ConfigureAwait(false);
            return all.Count(predicate.Compile());
        }

        public virtual async Task<T?> GetByIdAsync(int id)
        {
            if (id <= 0) return null;
            var el = await _client.GetByIdAsync(TableName, id).ConfigureAwait(false);
            return el.HasValue ? MapFromJson(el.Value) : null;
        }

        public virtual async Task<T?> GetByUuidAsync(string uuid)
        {
            if (string.IsNullOrWhiteSpace(uuid)) return null;
            var el = await _client.GetByUuidAsync(TableName, uuid.Trim()).ConfigureAwait(false);
            return el.HasValue ? MapFromJson(el.Value) : null;
        }

        public virtual async Task<int> SaveAsync(T entity)
        {
            if (entity == null) throw new ArgumentNullException(nameof(entity));

            string uuid = EnsureUuid(entity);
            int id = GetEntityId(entity);
            var payload = MapToPayload(entity);
            payload["uuid"] = uuid;
            payload["tenant_id"] = _client.CurrentTenantId;
            payload["updated_at"] = DateTime.UtcNow.ToString("o");
            payload["is_deleted"] = false;
            payload["deleted_at"] = null;

            JsonElement savedRow;
            if (id <= 0)
            {
                savedRow = await _client.InsertAsync(TableName, payload, upsert: true, onConflict: "uuid").ConfigureAwait(false);
            }
            else
            {
                // Prefer PATCH by UUID; fall back to ID if legacy row lacks local UUID sync
                var patched = await _client.UpdateByUuidAsync(TableName, uuid, payload, throwIfNotFound: false).ConfigureAwait(false);
                if (patched.ValueKind != JsonValueKind.Object)
                {
                    patched = await _client.UpdateByIdAsync(TableName, id, payload, throwIfNotFound: true).ConfigureAwait(false);
                }
                savedRow = patched;
            }

            if (savedRow.ValueKind == JsonValueKind.Object)
            {
                int serverId = SupabaseDataClient.GetInt(savedRow, "id", id);
                string serverUuid = SupabaseDataClient.GetString(savedRow, "uuid", uuid);
                if (serverId > 0) SetEntityId(entity, serverId);
                if (!string.IsNullOrWhiteSpace(serverUuid)) SetEntityUuid(entity, serverUuid);
            }

            _client.InvalidateCache(CacheDependencies);
            return GetEntityId(entity);
        }

        public virtual async Task<int> DeleteAsync(T entity)
        {
            if (entity == null) return 0;
            string? uuid = GetEntityUuid(entity);
            int id = GetEntityId(entity);

            bool deleted = !string.IsNullOrWhiteSpace(uuid)
                ? await _client.SoftDeleteByUuidAsync(TableName, uuid).ConfigureAwait(false)
                : false;

            if (!deleted && id > 0)
                deleted = await _client.SoftDeleteByIdAsync(TableName, id).ConfigureAwait(false);

            if (deleted) _client.InvalidateCache(CacheDependencies);
            return deleted ? 1 : 0;
        }

        public virtual async Task<int> DeleteAsync(int id)
        {
            if (id <= 0) return 0;
            bool deleted = await _client.SoftDeleteByIdAsync(TableName, id).ConfigureAwait(false);
            if (deleted) _client.InvalidateCache(CacheDependencies);
            return deleted ? 1 : 0;
        }

        public virtual async Task<List<T>> GetDeletedAsync()
        {
            var rows = await _client.QueryRawAsync(
                TableName,
                "is_deleted=is.true",
                order: DefaultOrder,
                includeDeleted: true).ConfigureAwait(false);

            return rows.Select(MapFromJson).ToList();
        }

        public virtual async Task RestoreAsync(T entity)
        {
            if (entity == null) return;
            string? uuid = GetEntityUuid(entity);
            int id = GetEntityId(entity);
            string filter = !string.IsNullOrWhiteSpace(uuid)
                ? $"uuid=eq.{Uri.EscapeDataString(uuid.Trim())}&is_deleted=is.true"
                : $"id=eq.{id}&is_deleted=is.true";

            var patch = new Dictionary<string, object?>
            {
                ["is_deleted"] = false,
                ["deleted_at"] = null,
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            await _client.PatchWhereAsync(TableName, filter, patch, throwIfZeroRows: false).ConfigureAwait(false);
            _client.InvalidateCache(CacheDependencies);
        }

        protected string EnsureUuid(T entity)
        {
            var uuid = GetEntityUuid(entity);
            if (string.IsNullOrWhiteSpace(uuid))
            {
                uuid = Guid.NewGuid().ToString();
                SetEntityUuid(entity, uuid);
            }
            return uuid.Trim();
        }

        protected static string ToIsoUtc(DateTime dt)
        {
            if (dt.Year < 1900) return DateTime.UtcNow.ToString("o");
            return dt.Kind switch
            {
                DateTimeKind.Utc => dt.ToString("o"),
                DateTimeKind.Local => dt.ToUniversalTime().ToString("o"),
                _ => DateTime.SpecifyKind(dt, DateTimeKind.Local).ToUniversalTime().ToString("o")
            };
        }

        protected static string? ToNullableIsoUtc(DateTime? dt)
        {
            if (!dt.HasValue || dt.Value.Year < 1900) return null;
            return ToIsoUtc(dt.Value);
        }

        protected static int NormalizeYear(int year, IYearContext? yearContext, DateTime? fallbackDate = null)
        {
            if (year >= 2000 && year <= 2100) return year;
            if (yearContext != null && yearContext.CurrentYear >= 2000 && yearContext.CurrentYear <= 2100)
                return yearContext.CurrentYear;
            if (fallbackDate.HasValue && fallbackDate.Value.Year >= 2000 && fallbackDate.Value.Year <= 2100)
                return fallbackDate.Value.Year;
            return DateTime.Now.Year;
        }
    }
}
