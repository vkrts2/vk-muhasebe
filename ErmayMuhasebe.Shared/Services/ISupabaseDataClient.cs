using System;
using System.Collections.Generic;
using System.Net;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;

namespace ErmayMuhasebe.Services
{
    public class SupabaseException : Exception
    {
        public HttpStatusCode StatusCode { get; }
        public string? PgCode { get; }
        public string? Details { get; }
        public string? Hint { get; }

        public SupabaseException(
            string message,
            HttpStatusCode statusCode = HttpStatusCode.InternalServerError,
            string? pgCode = null,
            string? details = null,
            string? hint = null,
            Exception? innerException = null)
            : base(message, innerException)
        {
            StatusCode = statusCode;
            PgCode = pgCode;
            Details = details;
            Hint = hint;
        }

        public bool IsDuplicateKey =>
            PgCode == "23505" || StatusCode == HttpStatusCode.Conflict;

        public bool IsTransient =>
            StatusCode == HttpStatusCode.RequestTimeout ||
            (int)StatusCode == 429 ||
            StatusCode == HttpStatusCode.BadGateway ||
            StatusCode == HttpStatusCode.ServiceUnavailable ||
            StatusCode == HttpStatusCode.GatewayTimeout;
    }

    public class SupabasePagedResult<T>
    {
        public List<T> Items { get; set; } = new();
        public int TotalCount { get; set; }
        public int Offset { get; set; }
        public int Limit { get; set; }
    }

    /// <summary>
    /// Direct Supabase PostgreSQL (PostgREST + RPC + Realtime WSS) data transport client.
    /// Replaces local SQLite persistence as the Single Source of Truth.
    /// </summary>
    public interface ISupabaseDataClient
    {
        bool IsConfigured { get; }
        bool IsOnline { get; }
        bool IsRealtimeConnected { get; }
        string BaseUrl { get; }
        string CurrentTenantId { get; set; }
        string SessionToken { get; set; }

        event Action<string>? OnTableChanged;
        event Action<bool>? OnConnectivityChanged;

        void Configure(string baseUrl, string apiKey, string? tenantId = null);
        void ReloadConfiguration();

        Task<bool> PingAsync(int timeoutMs = 3000, CancellationToken ct = default);
        Task StartRealtimeAsync(CancellationToken ct = default);
        Task StopRealtimeAsync();

        void InvalidateCache(params string[] tableNames);
        void InvalidateAllCache();
        void ClearDiskCache();

        Task<List<JsonElement>> QueryRawAsync(
            string table,
            string? queryFilter = null,
            string select = "*",
            string? order = "id.asc",
            int pageSize = 1000,
            bool includeDeleted = false,
            bool includeAllTenants = false,
            bool bypassCache = false,
            CancellationToken ct = default);

        Task<List<T>> GetListAsync<T>(
            string table,
            Func<JsonElement, T> mapper,
            string? queryFilter = null,
            string select = "*",
            string? order = "id.asc",
            int pageSize = 1000,
            bool bypassCache = false,
            CancellationToken ct = default);

        Task<SupabasePagedResult<T>> FetchPagedAsync<T>(
            string table,
            Func<JsonElement, T> mapper,
            int offset,
            int limit,
            string? queryFilter = null,
            string select = "*",
            string? order = "id.desc",
            CancellationToken ct = default);

        Task<JsonElement?> GetByIdAsync(string table, long id, string select = "*", bool bypassCache = false, CancellationToken ct = default);
        Task<JsonElement?> GetByUuidAsync(string table, string uuid, string select = "*", bool bypassCache = false, CancellationToken ct = default);
        Task<int> CountAsync(string table, string? queryFilter = null, bool includeDeleted = false, CancellationToken ct = default);

        Task<JsonElement> InsertAsync(string table, IDictionary<string, object?> payload, bool upsert = false, string onConflict = "uuid", CancellationToken ct = default);
        Task<List<JsonElement>> BulkInsertAsync(string table, IEnumerable<IDictionary<string, object?>> payloads, bool upsert = true, string onConflict = "uuid", int batchSize = 200, CancellationToken ct = default);

        Task<JsonElement> UpdateByUuidAsync(string table, string uuid, IDictionary<string, object?> patchPayload, bool throwIfNotFound = true, CancellationToken ct = default);
        Task<JsonElement> UpdateByIdAsync(string table, long id, IDictionary<string, object?> patchPayload, bool throwIfNotFound = true, CancellationToken ct = default);
        Task<List<JsonElement>> PatchWhereAsync(string table, string queryFilter, IDictionary<string, object?> patchPayload, bool throwIfZeroRows = false, CancellationToken ct = default);

        Task<bool> SoftDeleteByIdAsync(string table, long id, CancellationToken ct = default);
        Task<bool> SoftDeleteByUuidAsync(string table, string uuid, CancellationToken ct = default);
        Task<int> SoftDeleteWhereAsync(string table, string queryFilter, CancellationToken ct = default);

        Task<JsonElement> RpcAsync(
            string functionName,
            object? parameters = null,
            bool idempotentRetry = true,
            string[]? invalidateTables = null,
            CancellationToken ct = default);
    }
}
