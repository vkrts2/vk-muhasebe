using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Http;
using System.Net.Http.Headers;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using ErmayMuhasebe.Data;

namespace ErmayMuhasebe.Services
{
    public sealed class SupabaseDataClient : ISupabaseDataClient, IDisposable
    {
        private readonly ILocalSettingsService _settingsService;
        private readonly HttpClient _http;
        private readonly bool _ownsHttpClient;
        private readonly Func<DateTime> _utcNow;

        private string _baseUrl = string.Empty;
        private string _apiKey = string.Empty;
        private string _currentTenantId = Constants.DefaultEnterpriseTenant;
        private string _sessionToken = string.Empty;
        private volatile bool _isOnline = true;
        private volatile bool _isRealtimeConnected;
        private bool _disposed;

        // Per-table short-TTL read cache to deduplicate burst reads inside one view render,
        // immediately invalidated on any local write or incoming Realtime event for that table.
        private sealed record CacheEntry(DateTime ExpiresUtc, List<JsonElement> Items);
        private readonly ConcurrentDictionary<string, CacheEntry> _queryCache = new(StringComparer.OrdinalIgnoreCase);
        private readonly ConcurrentDictionary<string, ConcurrentDictionary<string, byte>> _unsupportedColumnsByTable = new(StringComparer.OrdinalIgnoreCase);
        private static readonly TimeSpan DefaultCacheTtl = TimeSpan.FromSeconds(5);

        // Realtime socket & per-table debounce
        private readonly SemaphoreSlim _realtimeLifecycleLock = new(1, 1);
        private CancellationTokenSource? _realtimeCts;
        private Task? _realtimeLoopTask;
        private readonly ConcurrentDictionary<string, CancellationTokenSource> _tableDebounceTokens = new(StringComparer.OrdinalIgnoreCase);
        private static readonly TimeSpan RealtimeDebounceWindow = TimeSpan.FromMilliseconds(120);

        public static readonly JsonSerializerOptions JsonOptions = new()
        {
            PropertyNameCaseInsensitive = true
        };

        public event Action<string>? OnTableChanged;
        public event Action<bool>? OnConnectivityChanged;

        public bool IsConfigured =>
            !string.IsNullOrWhiteSpace(_baseUrl) &&
            !string.IsNullOrWhiteSpace(_apiKey);

        public bool IsOnline => _isOnline;
        public bool IsRealtimeConnected => _isRealtimeConnected;
        public string BaseUrl => _baseUrl;
        public string SessionToken
        {
            get => _sessionToken;
            set => _sessionToken = (value ?? string.Empty).Trim();
        }

        public string CurrentTenantId
        {
            get => _currentTenantId;
            set
            {
                var normalized = LocalSettingsService.NormalizeTenantId(value);
                if (!string.Equals(_currentTenantId, normalized, StringComparison.Ordinal))
                {
                    _currentTenantId = normalized;
                    InvalidateAllCache();
                }
            }
        }

        public SupabaseDataClient()
            : this(null, null, null)
        {
        }

        public SupabaseDataClient(
            HttpClient? httpClient,
            ILocalSettingsService? settingsService = null,
            Func<DateTime>? utcNowProvider = null)
        {
            _settingsService = settingsService ?? new LocalSettingsService();
            _utcNow = utcNowProvider ?? (() => DateTime.UtcNow);

            if (httpClient != null)
            {
                _http = httpClient;
                _ownsHttpClient = false;
            }
            else
            {
                _http = new HttpClient
                {
                    Timeout = TimeSpan.FromSeconds(30)
                };
                _ownsHttpClient = true;
            }

            ReloadConfiguration();
        }

        public void Configure(string baseUrl, string apiKey, string? tenantId = null)
        {
            _baseUrl = CleanUrl(baseUrl);
            _apiKey = (apiKey ?? string.Empty).Trim();
            if (!string.IsNullOrWhiteSpace(tenantId))
            {
                _currentTenantId = LocalSettingsService.NormalizeTenantId(tenantId);
            }
            _unsupportedColumnsByTable.Clear();
            InvalidateAllCache();
        }

        public void ReloadConfiguration()
        {
            try
            {
                var cfg = _settingsService.GetCloudConfig();
                _baseUrl = CleanUrl(cfg.BaseUrl);
                _apiKey = (cfg.AuthSecret ?? string.Empty).Trim();
                _currentTenantId = _settingsService.GetTenantId();
                _unsupportedColumnsByTable.Clear();
                InvalidateAllCache();
            }
            catch (Exception ex)
            {
                AppLogger.Warn("SupabaseDataClient", $"ReloadConfiguration fallback: {ex.Message}");
                _baseUrl = CleanUrl(CloudConfig.DefaultSupabaseUrl);
                _apiKey = CloudConfig.DefaultSupabaseKey;
                _currentTenantId = Constants.DefaultEnterpriseTenant;
                _unsupportedColumnsByTable.Clear();
            }
        }

        public async Task<bool> PingAsync(int timeoutMs = 3000, CancellationToken ct = default)
        {
            if (!IsConfigured)
            {
                SetOnlineState(false);
                return false;
            }

            try
            {
                using var cts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                cts.CancelAfter(Math.Max(500, timeoutMs));

                using var req = CreateRequest(HttpMethod.Get, "rest/v1/mali_yillar?select=yil&limit=1");
                using var res = await _http.SendAsync(req, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
                bool ok = res.IsSuccessStatusCode;
                SetOnlineState(ok);
                return ok;
            }
            catch
            {
                SetOnlineState(false);
                return false;
            }
        }

        public void InvalidateCache(params string[] tableNames)
        {
            if (tableNames == null || tableNames.Length == 0) return;
            foreach (var rawTable in tableNames)
            {
                if (string.IsNullOrWhiteSpace(rawTable)) continue;
                var prefix = $"{_currentTenantId}|{rawTable.Trim().ToLowerInvariant()}|";
                foreach (var key in _queryCache.Keys)
                {
                    if (key.StartsWith(prefix, StringComparison.OrdinalIgnoreCase))
                    {
                        _queryCache.TryRemove(key, out _);
                    }
                }
            }
        }

        public void InvalidateAllCache()
        {
            _queryCache.Clear();
        }

        public void ClearDiskCache()
        {
            _queryCache.Clear();
            try
            {
                string rootDir = _settingsService?.AppDataDirectory
                    ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe");
                string cacheDir = Path.Combine(rootDir, "readonly_cache");
                if (Directory.Exists(cacheDir))
                {
                    foreach (var file in Directory.GetFiles(cacheDir))
                    {
                        try { File.Delete(file); } catch { }
                    }
                }
            }
            catch { }
        }

        public async Task<List<JsonElement>> QueryRawAsync(
            string table,
            string? queryFilter = null,
            string select = "*",
            string? order = "id.asc",
            int pageSize = 1000,
            bool includeDeleted = false,
            bool includeAllTenants = false,
            bool bypassCache = false,
            CancellationToken ct = default)
        {
            EnsureConfigured();
            string cleanTable = NormalizeTableName(table);
            int normalizedPageSize = Math.Clamp(pageSize, 1, 1000);
            string baseQuery = BuildQueryString(select, queryFilter, order, includeDeleted, includeAllTenants, cleanTable);
            string cacheKey = $"{_currentTenantId}|{cleanTable}|{baseQuery}";

            if (!bypassCache && _queryCache.TryGetValue(cacheKey, out var cached) && cached.ExpiresUtc > _utcNow())
            {
                return cached.Items;
            }

            var results = new List<JsonElement>();
            int offset = 0;
            const int MaxSafetyRows = 250_000;
            bool hasExplicitLimit = Regex.IsMatch((queryFilter ?? string.Empty).Trim('&', '?'), @"(^|&)limit=\d+", RegexOptions.IgnoreCase);

            try
            {
                while (results.Count < MaxSafetyRows)
                {
                    string path = $"rest/v1/{cleanTable}?{baseQuery}";
                    using var req = CreateRequest(HttpMethod.Get, path);
                    req.Headers.TryAddWithoutValidation("Range-Unit", "items");
                    req.Headers.TryAddWithoutValidation("Range", $"{offset}-{offset + normalizedPageSize - 1}");

                    using var res = await SendWithRetryAsync(req, retryOnTransient: true, ct).ConfigureAwait(false);
                    if (offset > 0 && res.StatusCode == HttpStatusCode.RequestedRangeNotSatisfiable)
                    {
                        break;
                    }

                    string body = await res.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
                    if (!res.IsSuccessStatusCode)
                    {
                        throw CreateSupabaseException(res.StatusCode, body, $"GET {cleanTable}");
                    }

                    var page = ParseArrayElements(body);
                    if (page.Count == 0) break;

                    results.AddRange(page);
                    if (hasExplicitLimit || page.Count < normalizedPageSize) break;
                    offset += normalizedPageSize;
                }

                _queryCache[cacheKey] = new CacheEntry(_utcNow().Add(DefaultCacheTtl), results);
                TrySaveReadOnlyDiskCache(cacheKey, results);
                return results;
            }
            catch (Exception ex) when (IsOfflineReadableException(ex, ct))
            {
                AppLogger.Warn("SupabaseDataClient", $"GET {cleanTable} offline; trying read-only disk cache", ex);
                if (TryLoadReadOnlyDiskCache(cacheKey, out var diskRows))
                {
                    return diskRows;
                }
                throw;
            }
        }

        private static bool IsOfflineReadableException(Exception ex, CancellationToken callerCt)
        {
            if (callerCt.IsCancellationRequested) return false;
            return ex is HttpRequestException
                || ex is TaskCanceledException
                || (ex is SupabaseException se && se.IsTransient);
        }

        private string? GetReadOnlyCacheFilePath(string cacheKey)
        {
            try
            {
                string rootDir = _settingsService?.AppDataDirectory
                    ?? Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "ErmayMuhasebe");
                string cacheDir = Path.Combine(rootDir, "readonly_cache");
                if (!Directory.Exists(cacheDir)) Directory.CreateDirectory(cacheDir);
                byte[] hashBytes = System.Security.Cryptography.SHA256.HashData(Encoding.UTF8.GetBytes(cacheKey));
                string keyHash = Convert.ToHexString(hashBytes)[..24].ToLowerInvariant();
                return Path.Combine(cacheDir, $"{keyHash}.json");
            }
            catch
            {
                return null;
            }
        }

        private void TrySaveReadOnlyDiskCache(string cacheKey, List<JsonElement> rows)
        {
            try
            {
                string? path = GetReadOnlyCacheFilePath(cacheKey);
                if (string.IsNullOrWhiteSpace(path)) return;
                string json = JsonSerializer.Serialize(rows);
                string tmp = $"{path}.{Guid.NewGuid():N}.tmp";
                File.WriteAllText(tmp, json, Encoding.UTF8);
                File.Move(tmp, path, overwrite: true);
            }
            catch (Exception ex)
            {
                AppLogger.Warn("SupabaseDataClient", "Read-only cache write failed", ex);
            }
        }

        private bool TryLoadReadOnlyDiskCache(string cacheKey, out List<JsonElement> rows)
        {
            rows = new List<JsonElement>();
            try
            {
                string? path = GetReadOnlyCacheFilePath(cacheKey);
                if (string.IsNullOrWhiteSpace(path) || !File.Exists(path)) return false;
                string json = File.ReadAllText(path, Encoding.UTF8);
                rows = ParseArrayElements(json);
                return true;
            }
            catch (Exception ex)
            {
                AppLogger.Warn("SupabaseDataClient", "Read-only cache read failed", ex);
                return false;
            }
        }

        public async Task<List<T>> GetListAsync<T>(
            string table,
            Func<JsonElement, T> mapper,
            string? queryFilter = null,
            string select = "*",
            string? order = "id.asc",
            int pageSize = 1000,
            bool bypassCache = false,
            CancellationToken ct = default)
        {
            var raw = await QueryRawAsync(table, queryFilter, select, order, pageSize, includeDeleted: false, includeAllTenants: false, bypassCache: bypassCache, ct: ct).ConfigureAwait(false);
            var list = new List<T>(raw.Count);
            foreach (var el in raw)
            {
                list.Add(mapper(el));
            }
            return list;
        }

        public async Task<SupabasePagedResult<T>> FetchPagedAsync<T>(
            string table,
            Func<JsonElement, T> mapper,
            int offset,
            int limit,
            string? queryFilter = null,
            string select = "*",
            string? order = "id.desc",
            CancellationToken ct = default)
        {
            EnsureConfigured();
            string cleanTable = NormalizeTableName(table);
            int safeOffset = Math.Max(0, offset);
            int safeLimit = Math.Clamp(limit, 1, 1000);
            string baseQuery = BuildQueryString(select, queryFilter, order, includeDeleted: false, includeAllTenants: false, cleanTable);

            using var req = CreateRequest(HttpMethod.Get, $"rest/v1/{cleanTable}?{baseQuery}");
            req.Headers.TryAddWithoutValidation("Range-Unit", "items");
            req.Headers.TryAddWithoutValidation("Range", $"{safeOffset}-{safeOffset + safeLimit - 1}");
            req.Headers.TryAddWithoutValidation("Prefer", "count=exact");

            using var res = await SendWithRetryAsync(req, retryOnTransient: true, ct).ConfigureAwait(false);
            string body = await res.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
            if (!res.IsSuccessStatusCode)
            {
                throw CreateSupabaseException(res.StatusCode, body, $"GET paged {cleanTable}");
            }

            var raw = ParseArrayElements(body);
            var items = new List<T>(raw.Count);
            foreach (var el in raw)
            {
                items.Add(mapper(el));
            }

            int total = TryParseContentRangeTotal(res.Headers, res.Content.Headers) ?? (safeOffset + items.Count);
            return new SupabasePagedResult<T>
            {
                Items = items,
                TotalCount = total,
                Offset = safeOffset,
                Limit = safeLimit
            };
        }

        public async Task<JsonElement?> GetByIdAsync(string table, long id, string select = "*", bool bypassCache = false, CancellationToken ct = default)
        {
            var rows = await QueryRawAsync(table, $"id=eq.{id}", select, order: null, pageSize: 1, includeDeleted: false, includeAllTenants: false, bypassCache: bypassCache, ct: ct).ConfigureAwait(false);
            return rows.Count > 0 ? rows[0] : null;
        }

        public async Task<JsonElement?> GetByUuidAsync(string table, string uuid, string select = "*", bool bypassCache = false, CancellationToken ct = default)
        {
            if (string.IsNullOrWhiteSpace(uuid)) return null;
            var rows = await QueryRawAsync(table, $"uuid=eq.{Uri.EscapeDataString(uuid.Trim())}", select, order: null, pageSize: 1, includeDeleted: false, includeAllTenants: false, bypassCache: bypassCache, ct: ct).ConfigureAwait(false);
            return rows.Count > 0 ? rows[0] : null;
        }

        public async Task<int> CountAsync(string table, string? queryFilter = null, bool includeDeleted = false, CancellationToken ct = default)
        {
            EnsureConfigured();
            string cleanTable = NormalizeTableName(table);
            string baseQuery = BuildQueryString("id", queryFilter, order: null, includeDeleted: includeDeleted, includeAllTenants: false, cleanTable);

            using var req = CreateRequest(HttpMethod.Get, $"rest/v1/{cleanTable}?{baseQuery}");
            req.Headers.TryAddWithoutValidation("Range-Unit", "items");
            req.Headers.TryAddWithoutValidation("Range", "0-0");
            req.Headers.TryAddWithoutValidation("Prefer", "count=exact");

            using var res = await SendWithRetryAsync(req, retryOnTransient: true, ct).ConfigureAwait(false);
            string body = await res.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
            if (!res.IsSuccessStatusCode)
            {
                throw CreateSupabaseException(res.StatusCode, body, $"COUNT {cleanTable}");
            }

            return TryParseContentRangeTotal(res.Headers, res.Content.Headers) ?? ParseArrayElements(body).Count;
        }

        public async Task<JsonElement> InsertAsync(
            string table,
            IDictionary<string, object?> payload,
            bool upsert = false,
            string onConflict = "uuid",
            CancellationToken ct = default)
        {
            EnsureConfigured();
            string cleanTable = NormalizeTableName(table);
            var bodyDict = PrepareMutationPayload(payload, includeTenantIfMissing: true, cleanTable);

            string endpoint = upsert
                ? $"rest/v1/{cleanTable}?on_conflict={Uri.EscapeDataString(onConflict)}"
                : $"rest/v1/{cleanTable}";

            string respBody = string.Empty;
            for (int schemaAttempt = 0; schemaAttempt < 25; schemaAttempt++)
            {
                using var req = CreateRequest(HttpMethod.Post, endpoint);
                req.Headers.TryAddWithoutValidation("Prefer", upsert
                    ? "resolution=merge-duplicates,return=representation"
                    : "return=representation");

                string json = JsonSerializer.Serialize(bodyDict, JsonOptions);
                req.Content = new StringContent(json, Encoding.UTF8, "application/json");

                // Never retry blind POST insert without upsert because duplicate conflict or double insert can occur;
                // upsert by UUID/idempotency conflict target IS safe to retry on transient 5xx.
                using var res = await SendWithRetryAsync(req, retryOnTransient: upsert, ct).ConfigureAwait(false);
                respBody = await res.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
                if (res.IsSuccessStatusCode)
                {
                    break;
                }

                if (TryStripUnsupportedColumn(cleanTable, respBody, bodyDict))
                {
                    continue;
                }

                throw CreateSupabaseException(res.StatusCode, respBody, $"{(upsert ? "UPSERT" : "INSERT")} {cleanTable}");
            }

            InvalidateCache(cleanTable);
            var rows = ParseArrayElements(respBody);
            if (rows.Count == 0)
            {
                throw new SupabaseException($"Sunucu '{cleanTable}' kaydını onaylamadı (boş yanıt döndü).", HttpStatusCode.InternalServerError);
            }
            return rows[0];
        }

        public async Task<List<JsonElement>> BulkInsertAsync(
            string table,
            IEnumerable<IDictionary<string, object?>> payloads,
            bool upsert = true,
            string onConflict = "uuid",
            int batchSize = 200,
            CancellationToken ct = default)
        {
            EnsureConfigured();
            string cleanTable = NormalizeTableName(table);
            var list = payloads?.Select(p => PrepareMutationPayload(p, includeTenantIfMissing: true, cleanTable)).ToList() ?? new();
            var allReturned = new List<JsonElement>(list.Count);
            if (list.Count == 0) return allReturned;

            int chunk = Math.Clamp(batchSize, 1, 500);
            for (int i = 0; i < list.Count; i += chunk)
            {
                var slice = list.Skip(i).Take(chunk).ToList();
                string endpoint = upsert
                    ? $"rest/v1/{cleanTable}?on_conflict={Uri.EscapeDataString(onConflict)}"
                    : $"rest/v1/{cleanTable}";

                string respBody = string.Empty;
                for (int schemaAttempt = 0; schemaAttempt < 25; schemaAttempt++)
                {
                    using var req = CreateRequest(HttpMethod.Post, endpoint);
                    req.Headers.TryAddWithoutValidation("Prefer", upsert
                        ? "resolution=merge-duplicates,return=representation"
                        : "return=representation");
                    req.Content = new StringContent(JsonSerializer.Serialize(slice, JsonOptions), Encoding.UTF8, "application/json");

                    using var res = await SendWithRetryAsync(req, retryOnTransient: upsert, ct).ConfigureAwait(false);
                    respBody = await res.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
                    if (res.IsSuccessStatusCode)
                    {
                        break;
                    }

                    if (TryStripUnsupportedColumnFromBatch(cleanTable, respBody, slice))
                    {
                        continue;
                    }

                    throw CreateSupabaseException(res.StatusCode, respBody, $"BULK {(upsert ? "UPSERT" : "INSERT")} {cleanTable}");
                }

                allReturned.AddRange(ParseArrayElements(respBody));
            }

            InvalidateCache(cleanTable);
            return allReturned;
        }

        public async Task<JsonElement> UpdateByUuidAsync(
            string table,
            string uuid,
            IDictionary<string, object?> patchPayload,
            bool throwIfNotFound = true,
            CancellationToken ct = default)
        {
            if (string.IsNullOrWhiteSpace(uuid))
                throw new ArgumentException("UUID cannot be empty.", nameof(uuid));

            var updated = await PatchWhereAsync(table, $"uuid=eq.{Uri.EscapeDataString(uuid.Trim())}", patchPayload, throwIfZeroRows: throwIfNotFound, ct: ct).ConfigureAwait(false);
            return updated.Count > 0 ? updated[0] : default;
        }

        public async Task<JsonElement> UpdateByIdAsync(
            string table,
            long id,
            IDictionary<string, object?> patchPayload,
            bool throwIfNotFound = true,
            CancellationToken ct = default)
        {
            var updated = await PatchWhereAsync(table, $"id=eq.{id}", patchPayload, throwIfZeroRows: throwIfNotFound, ct: ct).ConfigureAwait(false);
            return updated.Count > 0 ? updated[0] : default;
        }

        public async Task<List<JsonElement>> PatchWhereAsync(
            string table,
            string queryFilter,
            IDictionary<string, object?> patchPayload,
            bool throwIfZeroRows = false,
            CancellationToken ct = default)
        {
            EnsureConfigured();
            if (string.IsNullOrWhiteSpace(queryFilter))
                throw new ArgumentException("Patch query filter cannot be empty.", nameof(queryFilter));

            string cleanTable = NormalizeTableName(table);
            var bodyDict = PrepareMutationPayload(patchPayload, includeTenantIfMissing: false, cleanTable);
            if (!bodyDict.ContainsKey("updated_at"))
            {
                bodyDict["updated_at"] = _utcNow().ToString("o");
            }

            string scopedFilter = AppendScopeFilters(queryFilter, includeDeleted: false, includeAllTenants: false);
            string respBody = string.Empty;
            for (int schemaAttempt = 0; schemaAttempt < 25; schemaAttempt++)
            {
                using var req = CreateRequest(HttpMethod.Patch, $"rest/v1/{cleanTable}?{scopedFilter}");
                req.Headers.TryAddWithoutValidation("Prefer", "return=representation");
                req.Content = new StringContent(JsonSerializer.Serialize(bodyDict, JsonOptions), Encoding.UTF8, "application/json");

                using var res = await SendWithRetryAsync(req, retryOnTransient: true, ct).ConfigureAwait(false);
                respBody = await res.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
                if (res.IsSuccessStatusCode)
                {
                    break;
                }

                if (TryStripUnsupportedColumn(cleanTable, respBody, bodyDict))
                {
                    continue;
                }

                throw CreateSupabaseException(res.StatusCode, respBody, $"PATCH {cleanTable}");
            }

            InvalidateCache(cleanTable);
            var rows = ParseArrayElements(respBody);
            if (throwIfZeroRows && rows.Count == 0)
            {
                throw new SupabaseException(
                    $"'{cleanTable}' tablosunda güncellenecek kayıt bulunamadı veya başka bir cihaz tarafından silinmiş.",
                    HttpStatusCode.NotFound);
            }
            return rows;
        }

        public async Task<bool> SoftDeleteByIdAsync(string table, long id, CancellationToken ct = default)
        {
            int count = await SoftDeleteWhereAsync(table, $"id=eq.{id}", ct).ConfigureAwait(false);
            return count > 0;
        }

        public async Task<bool> SoftDeleteByUuidAsync(string table, string uuid, CancellationToken ct = default)
        {
            if (string.IsNullOrWhiteSpace(uuid)) return false;
            int count = await SoftDeleteWhereAsync(table, $"uuid=eq.{Uri.EscapeDataString(uuid.Trim())}", ct).ConfigureAwait(false);
            return count > 0;
        }

        public async Task<int> SoftDeleteWhereAsync(string table, string queryFilter, CancellationToken ct = default)
        {
            EnsureConfigured();
            if (string.IsNullOrWhiteSpace(queryFilter))
                throw new ArgumentException("SoftDelete filter cannot be empty.", nameof(queryFilter));

            string cleanTable = NormalizeTableName(table);
            string nowIso = _utcNow().ToString("o");
            var tombstone = new Dictionary<string, object?>
            {
                ["is_deleted"] = true,
                ["deleted_at"] = nowIso,
                ["updated_at"] = nowIso
            };

            string scopedFilter = AppendScopeFilters(queryFilter, includeDeleted: false, includeAllTenants: false);
            using var req = CreateRequest(HttpMethod.Patch, $"rest/v1/{cleanTable}?{scopedFilter}");
            req.Headers.TryAddWithoutValidation("Prefer", "return=representation");
            req.Content = new StringContent(JsonSerializer.Serialize(tombstone, JsonOptions), Encoding.UTF8, "application/json");

            using var res = await SendWithRetryAsync(req, retryOnTransient: true, ct).ConfigureAwait(false);
            string respBody = await res.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
            if (!res.IsSuccessStatusCode)
            {
                throw CreateSupabaseException(res.StatusCode, respBody, $"SOFT_DELETE {cleanTable}");
            }

            InvalidateCache(cleanTable);
            return ParseArrayElements(respBody).Count;
        }

        public async Task<JsonElement> RpcAsync(
            string functionName,
            object? parameters = null,
            bool idempotentRetry = true,
            string[]? invalidateTables = null,
            CancellationToken ct = default)
        {
            EnsureConfigured();
            if (string.IsNullOrWhiteSpace(functionName))
                throw new ArgumentException("RPC function name cannot be empty.", nameof(functionName));

            string cleanFn = functionName.Trim();
            using var req = CreateRequest(HttpMethod.Post, $"rest/v1/rpc/{cleanFn}");
            string json = parameters != null
                ? JsonSerializer.Serialize(parameters, JsonOptions)
                : "{}";
            req.Content = new StringContent(json, Encoding.UTF8, "application/json");

            using var res = await SendWithRetryAsync(req, retryOnTransient: idempotentRetry, ct).ConfigureAwait(false);
            string respBody = await res.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
            if (!res.IsSuccessStatusCode)
            {
                throw CreateSupabaseException(res.StatusCode, respBody, $"RPC {cleanFn}");
            }

            if (invalidateTables != null && invalidateTables.Length > 0)
            {
                InvalidateCache(invalidateTables);
            }

            if (string.IsNullOrWhiteSpace(respBody))
            {
                return JsonDocument.Parse("{}").RootElement.Clone();
            }

            using var doc = JsonDocument.Parse(respBody);
            return doc.RootElement.Clone();
        }

        // ---------------------------------------------------------------------
        // PHOENIX REALTIME WEBSOCKET (TARGETED TABLE INVALIDATION)
        // ---------------------------------------------------------------------

        public async Task StartRealtimeAsync(CancellationToken ct = default)
        {
            if (_disposed || !IsConfigured) return;

            await _realtimeLifecycleLock.WaitAsync(ct).ConfigureAwait(false);
            try
            {
                if (_realtimeLoopTask != null && !_realtimeLoopTask.IsCompleted)
                    return;

                _realtimeCts?.Dispose();
                _realtimeCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                var token = _realtimeCts.Token;
                _realtimeLoopTask = Task.Run(() => RunRealtimeLoopAsync(token), token);
            }
            finally
            {
                _realtimeLifecycleLock.Release();
            }
        }

        public async Task StopRealtimeAsync()
        {
            await _realtimeLifecycleLock.WaitAsync().ConfigureAwait(false);
            try
            {
                _isRealtimeConnected = false;
                if (_realtimeCts != null)
                {
                    try { _realtimeCts.Cancel(); } catch { }
                    if (_realtimeLoopTask != null)
                    {
                        try { await _realtimeLoopTask.ConfigureAwait(false); } catch { }
                    }
                    _realtimeCts.Dispose();
                    _realtimeCts = null;
                }
                _realtimeLoopTask = null;
            }
            finally
            {
                _realtimeLifecycleLock.Release();
            }
        }

        private async Task RunRealtimeLoopAsync(CancellationToken ct)
        {
            int reconnectAttempt = 0;

            while (!ct.IsCancellationRequested && IsConfigured)
            {
                try
                {
                    string wsBase = _baseUrl.StartsWith("https://", StringComparison.OrdinalIgnoreCase)
                        ? "wss://" + _baseUrl["https://".Length..]
                        : "ws://" + _baseUrl["http://".Length..];

                    string wsUrl = $"{wsBase}/realtime/v1/websocket?apikey={Uri.EscapeDataString(_apiKey)}&vsn=1.0.0";
                    using var ws = new ClientWebSocket();
                    using var wsSendLock = new SemaphoreSlim(1, 1);

                    await ws.ConnectAsync(new Uri(wsUrl), ct).ConfigureAwait(false);
                    reconnectAttempt = 0;
                    _isRealtimeConnected = true;
                    SetOnlineState(true);

                    var joinMsg = new
                    {
                        topic = "realtime:public",
                        @event = "phx_join",
                        payload = new
                        {
                            config = new
                            {
                                broadcast = new { ack = false },
                                presence = new { key = "" },
                                postgres_changes = new object[]
                                {
                                    new { @event = "*", schema = "public" }
                                }
                            }
                        },
                        @ref = "join_1"
                    };

                    await SendWsJsonAsync(ws, wsSendLock, joinMsg, ct).ConfigureAwait(false);

                    using var sessionCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                    var hbTask = Task.Run(async () =>
                    {
                        int seq = 1;
                        while (!sessionCts.IsCancellationRequested && ws.State == WebSocketState.Open)
                        {
                            try
                            {
                                await Task.Delay(TimeSpan.FromSeconds(25), sessionCts.Token).ConfigureAwait(false);
                                if (ws.State != WebSocketState.Open || sessionCts.IsCancellationRequested) break;
                                var hb = new { topic = "phoenix", @event = "heartbeat", payload = new { }, @ref = $"hb_{seq++}" };
                                await SendWsJsonAsync(ws, wsSendLock, hb, sessionCts.Token).ConfigureAwait(false);
                            }
                            catch (OperationCanceledException) { break; }
                            catch
                            {
                                try { sessionCts.Cancel(); } catch { }
                                break;
                            }
                        }
                    }, sessionCts.Token);

                    var buffer = new byte[8192];
                    using var ms = new MemoryStream();

                    while (ws.State == WebSocketState.Open && !sessionCts.IsCancellationRequested)
                    {
                        ms.SetLength(0);
                        WebSocketReceiveResult result;
                        do
                        {
                            result = await ws.ReceiveAsync(new ArraySegment<byte>(buffer), sessionCts.Token).ConfigureAwait(false);
                            if (result.MessageType == WebSocketMessageType.Close) break;
                            ms.Write(buffer, 0, result.Count);
                        }
                        while (!result.EndOfMessage);

                        if (result.MessageType == WebSocketMessageType.Close) break;

                        string msgText = Encoding.UTF8.GetString(ms.GetBuffer(), 0, (int)ms.Length);
                        ProcessRealtimeMessage(msgText);
                    }

                    try { sessionCts.Cancel(); } catch { }
                    try { await hbTask.ConfigureAwait(false); } catch { }
                }
                catch (OperationCanceledException) when (ct.IsCancellationRequested)
                {
                    break;
                }
                catch
                {
                    _isRealtimeConnected = false;
                }

                _isRealtimeConnected = false;
                if (ct.IsCancellationRequested) break;

                reconnectAttempt = Math.Min(reconnectAttempt + 1, 5);
                int delaySeconds = (int)Math.Min(30, Math.Pow(2, reconnectAttempt));
                try
                {
                    await Task.Delay(TimeSpan.FromSeconds(delaySeconds), ct).ConfigureAwait(false);
                }
                catch (OperationCanceledException)
                {
                    break;
                }
            }

            _isRealtimeConnected = false;
        }

        private static async Task SendWsJsonAsync(ClientWebSocket ws, SemaphoreSlim sendLock, object message, CancellationToken ct)
        {
            byte[] bytes = Encoding.UTF8.GetBytes(JsonSerializer.Serialize(message, JsonOptions));
            await sendLock.WaitAsync(ct).ConfigureAwait(false);
            try
            {
                if (ws.State == WebSocketState.Open)
                {
                    await ws.SendAsync(new ArraySegment<byte>(bytes), WebSocketMessageType.Text, true, ct).ConfigureAwait(false);
                }
            }
            finally
            {
                sendLock.Release();
            }
        }

        /// <summary>
        /// Parses Supabase Realtime v1/v2 Phoenix messages, invalidates only the changed table cache,
        /// and emits a debounced per-table OnTableChanged notification.
        /// </summary>
        public void ProcessRealtimeMessage(string rawJson)
        {
            if (string.IsNullOrWhiteSpace(rawJson)) return;
            try
            {
                using var doc = JsonDocument.Parse(rawJson);
                var root = doc.RootElement;
                if (!root.TryGetProperty("event", out var evtProp)) return;

                string evt = evtProp.GetString() ?? string.Empty;
                if (evt is "phx_reply" or "phx_close" or "phx_error" or "heartbeat") return;

                string? changedTable = null;
                if (root.TryGetProperty("payload", out var payload))
                {
                    if (payload.TryGetProperty("data", out var data) && data.TryGetProperty("table", out var tblV2))
                    {
                        changedTable = tblV2.GetString();
                    }
                    else if (payload.TryGetProperty("table", out var tblV1))
                    {
                        changedTable = tblV1.GetString();
                    }
                }

                if (string.IsNullOrWhiteSpace(changedTable)) return;

                string normalizedTable = changedTable.Trim().ToLowerInvariant();
                InvalidateCache(normalizedTable);
                ScheduleTableChangedNotification(normalizedTable);
            }
            catch
            {
                // Ignore malformed non-data frames
            }
        }

        private void ScheduleTableChangedNotification(string tableName)
        {
            if (OnTableChanged == null) return;

            if (_tableDebounceTokens.TryRemove(tableName, out var oldCts))
            {
                try { oldCts.Cancel(); oldCts.Dispose(); } catch { }
            }

            var cts = new CancellationTokenSource();
            _tableDebounceTokens[tableName] = cts;

            _ = Task.Run(async () =>
            {
                try
                {
                    await Task.Delay(RealtimeDebounceWindow, cts.Token).ConfigureAwait(false);
                    if (!cts.IsCancellationRequested)
                    {
                        OnTableChanged?.Invoke(tableName);
                    }
                }
                catch (OperationCanceledException) { }
                finally
                {
                    if (_tableDebounceTokens.TryGetValue(tableName, out var current) && ReferenceEquals(current, cts))
                    {
                        _tableDebounceTokens.TryRemove(tableName, out _);
                    }
                    cts.Dispose();
                }
            });
        }

        // ---------------------------------------------------------------------
        // HTTP TRANSPORT, SCOPING & SAFE JSON PARSING HELPERS
        // ---------------------------------------------------------------------

        private async Task<HttpResponseMessage> SendWithRetryAsync(HttpRequestMessage template, bool retryOnTransient, CancellationToken ct)
        {
            int maxAttempts = retryOnTransient ? 3 : 1;
            Exception? lastException = null;

            for (int attempt = 0; attempt < maxAttempts; attempt++)
            {
                if (attempt > 0)
                {
                    int backoffMs = attempt switch
                    {
                        1 => 250,
                        2 => 750,
                        _ => 1500
                    };
                    await Task.Delay(backoffMs, ct).ConfigureAwait(false);
                }

                using var cloned = await CloneRequestAsync(template, ct).ConfigureAwait(false);
                try
                {
                    var response = await _http.SendAsync(cloned, HttpCompletionOption.ResponseContentRead, ct).ConfigureAwait(false);
                    SetOnlineState(true);

                    if (retryOnTransient && attempt < maxAttempts - 1 && IsTransientStatus(response.StatusCode))
                    {
                        response.Dispose();
                        continue;
                    }

                    return response;
                }
                catch (Exception ex) when (attempt < maxAttempts - 1 && IsTransientException(ex, ct))
                {
                    lastException = ex;
                    SetOnlineState(false);
                }
                catch (Exception ex) when (IsNetworkException(ex, ct))
                {
                    SetOnlineState(false);
                    throw new SupabaseException("Sunucuya bağlanılamadı. İnternet bağlantınızı kontrol edin.", HttpStatusCode.ServiceUnavailable, innerException: ex);
                }
            }

            throw new SupabaseException("Sunucuya bağlanılamadı. Lütfen tekrar deneyin.", HttpStatusCode.ServiceUnavailable, innerException: lastException);
        }

        private static async Task<HttpRequestMessage> CloneRequestAsync(HttpRequestMessage source, CancellationToken ct)
        {
            var clone = new HttpRequestMessage(source.Method, source.RequestUri);
            foreach (var h in source.Headers)
            {
                clone.Headers.TryAddWithoutValidation(h.Key, h.Value);
            }

            if (source.Content != null)
            {
                byte[] bytes = await source.Content.ReadAsByteArrayAsync(ct).ConfigureAwait(false);
                var memContent = new ByteArrayContent(bytes);
                foreach (var h in source.Content.Headers)
                {
                    memContent.Headers.TryAddWithoutValidation(h.Key, h.Value);
                }
                clone.Content = memContent;
            }
            return clone;
        }

        private HttpRequestMessage CreateRequest(HttpMethod method, string relativePath)
        {
            string uri = $"{_baseUrl}/{relativePath.TrimStart('/')}";
            var req = new HttpRequestMessage(method, uri);
            req.Headers.TryAddWithoutValidation("apikey", _apiKey);
            req.Headers.Authorization = new AuthenticationHeaderValue("Bearer", _apiKey);
            req.Headers.TryAddWithoutValidation("X-Tenant-Id", _currentTenantId);
            if (!string.IsNullOrWhiteSpace(_sessionToken))
            {
                req.Headers.TryAddWithoutValidation("X-App-Session", _sessionToken);
            }
            req.Headers.Accept.Add(new MediaTypeWithQualityHeaderValue("application/json"));
            return req;
        }

        private string BuildQueryString(string select, string? queryFilter, string? order, bool includeDeleted, bool includeAllTenants, string? table = null)
        {
            var parts = new List<string>
            {
                $"select={select}"
            };

            string scoped = AppendScopeFilters(queryFilter, includeDeleted, includeAllTenants);
            if (!string.IsNullOrWhiteSpace(scoped))
            {
                parts.Add(scoped);
            }

            if (!string.IsNullOrWhiteSpace(order))
            {
                string finalOrder = order.Trim();
                if (!string.Equals(table, "mali_yillar", StringComparison.OrdinalIgnoreCase) &&
                    !finalOrder.Contains("id.", StringComparison.OrdinalIgnoreCase))
                {
                    finalOrder = $"{finalOrder},id.asc";
                }
                parts.Add($"order={finalOrder}");
            }

            return string.Join("&", parts);
        }

        private string AppendScopeFilters(string? queryFilter, bool includeDeleted, bool includeAllTenants)
        {
            var parts = new List<string>();
            if (!string.IsNullOrWhiteSpace(queryFilter))
            {
                parts.Add(queryFilter.Trim('&', '?'));
            }

            string raw = queryFilter ?? string.Empty;
            if (!includeAllTenants && !raw.Contains("tenant_id=", StringComparison.OrdinalIgnoreCase))
            {
                parts.Add($"tenant_id=eq.{Uri.EscapeDataString(_currentTenantId)}");
            }

            if (!includeDeleted && !raw.Contains("is_deleted=", StringComparison.OrdinalIgnoreCase))
            {
                parts.Add("is_deleted=not.is.true");
            }

            return string.Join("&", parts);
        }

        private Dictionary<string, object?> PrepareMutationPayload(IDictionary<string, object?> source, bool includeTenantIfMissing, string? cleanTable = null)
        {
            ConcurrentDictionary<string, byte>? unsupported = null;
            if (!string.IsNullOrWhiteSpace(cleanTable))
            {
                _unsupportedColumnsByTable.TryGetValue(cleanTable, out unsupported);
            }

            var dict = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
            if (source != null)
            {
                foreach (var kvp in source)
                {
                    if (unsupported != null && unsupported.ContainsKey(kvp.Key))
                    {
                        continue;
                    }
                    dict[kvp.Key] = kvp.Value;
                }
            }

            if (includeTenantIfMissing && (!dict.TryGetValue("tenant_id", out var existingTenant) || existingTenant == null || string.IsNullOrWhiteSpace(existingTenant.ToString())))
            {
                dict["tenant_id"] = _currentTenantId;
            }

            return dict;
        }

        private bool TryStripUnsupportedColumn(string cleanTable, string responseBody, Dictionary<string, object?> bodyDict)
        {
            if (!TryExtractMissingColumn(responseBody, out string missingCol) || string.IsNullOrWhiteSpace(missingCol))
            {
                return false;
            }

            var tableMap = _unsupportedColumnsByTable.GetOrAdd(cleanTable, _ => new ConcurrentDictionary<string, byte>(StringComparer.OrdinalIgnoreCase));
            tableMap[missingCol] = 1;
            AppLogger.Warn("SupabaseDataClient", $"Şemada bulunmayan kolon geçici olarak atlandı: {cleanTable}.{missingCol}");

            return bodyDict.Remove(missingCol) && bodyDict.Count > 0;
        }

        private bool TryStripUnsupportedColumnFromBatch(string cleanTable, string responseBody, List<Dictionary<string, object?>> batch)
        {
            if (!TryExtractMissingColumn(responseBody, out string missingCol) || string.IsNullOrWhiteSpace(missingCol))
            {
                return false;
            }

            var tableMap = _unsupportedColumnsByTable.GetOrAdd(cleanTable, _ => new ConcurrentDictionary<string, byte>(StringComparer.OrdinalIgnoreCase));
            tableMap[missingCol] = 1;
            AppLogger.Warn("SupabaseDataClient", $"Toplu yazmada şemada bulunmayan kolon geçici olarak atlandı: {cleanTable}.{missingCol}");

            bool removedAny = false;
            foreach (var row in batch)
            {
                if (row.Remove(missingCol))
                {
                    removedAny = true;
                }
            }

            return removedAny;
        }

        private static readonly Regex MissingColumnPattern1 = new(@"Could not find the '([^']+)' column", RegexOptions.IgnoreCase | RegexOptions.Compiled);
        private static readonly Regex MissingColumnPattern2 = new(@"column [""']([^""']+)[""'] of relation", RegexOptions.IgnoreCase | RegexOptions.Compiled);

        private static bool TryExtractMissingColumn(string? responseBody, out string missingColumn)
        {
            missingColumn = string.Empty;
            if (string.IsNullOrWhiteSpace(responseBody)) return false;

            var m1 = MissingColumnPattern1.Match(responseBody);
            if (m1.Success && m1.Groups.Count > 1)
            {
                missingColumn = m1.Groups[1].Value.Trim();
                return !string.IsNullOrWhiteSpace(missingColumn);
            }

            var m2 = MissingColumnPattern2.Match(responseBody);
            if (m2.Success && m2.Groups.Count > 1)
            {
                missingColumn = m2.Groups[1].Value.Trim();
                return !string.IsNullOrWhiteSpace(missingColumn);
            }

            return false;
        }

        private void EnsureConfigured()
        {
            if (!IsConfigured)
                throw new SupabaseException("Supabase bağlantı ayarları yapılandırılmamış.", HttpStatusCode.PreconditionFailed);
        }

        private void SetOnlineState(bool online)
        {
            if (_isOnline != online)
            {
                _isOnline = online;
                try { OnConnectivityChanged?.Invoke(online); } catch { }
            }
        }

        private static string NormalizeTableName(string table)
        {
            if (string.IsNullOrWhiteSpace(table))
                throw new ArgumentException("Table name cannot be empty.", nameof(table));
            return table.Trim().ToLowerInvariant();
        }

        private static string CleanUrl(string? url)
        {
            if (string.IsNullOrWhiteSpace(url)) return string.Empty;
            string clean = url.Trim().TrimEnd('/');
            if (clean.EndsWith("/rest/v1", StringComparison.OrdinalIgnoreCase))
                clean = clean[..^"/rest/v1".Length].TrimEnd('/');
            return clean;
        }

        private static List<JsonElement> ParseArrayElements(string json)
        {
            var list = new List<JsonElement>();
            if (string.IsNullOrWhiteSpace(json)) return list;

            using var doc = JsonDocument.Parse(json);
            if (doc.RootElement.ValueKind == JsonValueKind.Array)
            {
                foreach (var el in doc.RootElement.EnumerateArray())
                {
                    list.Add(el.Clone());
                }
            }
            else if (doc.RootElement.ValueKind == JsonValueKind.Object)
            {
                list.Add(doc.RootElement.Clone());
            }
            return list;
        }

        private static int? TryParseContentRangeTotal(HttpResponseHeaders headers, HttpContentHeaders contentHeaders)
        {
            IEnumerable<string>? values = null;
            if (!contentHeaders.TryGetValues("Content-Range", out values))
            {
                headers.TryGetValues("Content-Range", out values);
            }
            if (values == null) return null;

            foreach (var raw in values)
            {
                int slash = raw.IndexOf('/');
                if (slash >= 0 && slash < raw.Length - 1)
                {
                    var totalPart = raw[(slash + 1)..].Trim();
                    if (int.TryParse(totalPart, NumberStyles.Integer, CultureInfo.InvariantCulture, out int total))
                        return total;
                }
            }
            return null;
        }

        private static bool IsTransientStatus(HttpStatusCode statusCode) =>
            statusCode == HttpStatusCode.RequestTimeout ||
            (int)statusCode == 429 ||
            statusCode == HttpStatusCode.BadGateway ||
            statusCode == HttpStatusCode.ServiceUnavailable ||
            statusCode == HttpStatusCode.GatewayTimeout;

        private static bool IsTransientException(Exception ex, CancellationToken callerToken) =>
            (ex is HttpRequestException) ||
            (ex is TaskCanceledException && !callerToken.IsCancellationRequested);

        private static bool IsNetworkException(Exception ex, CancellationToken callerToken) =>
            (ex is HttpRequestException) ||
            (ex is TaskCanceledException && !callerToken.IsCancellationRequested);

        private static SupabaseException CreateSupabaseException(HttpStatusCode statusCode, string responseBody, string operation)
        {
            string? message = null;
            string? code = null;
            string? details = null;
            string? hint = null;

            if (!string.IsNullOrWhiteSpace(responseBody))
            {
                try
                {
                    using var doc = JsonDocument.Parse(responseBody);
                    var root = doc.RootElement;
                    if (root.ValueKind == JsonValueKind.Object)
                    {
                        if (root.TryGetProperty("message", out var m)) message = m.GetString();
                        if (root.TryGetProperty("code", out var c)) code = c.GetString();
                        if (root.TryGetProperty("details", out var d)) details = d.GetString();
                        if (root.TryGetProperty("hint", out var h)) hint = h.GetString();
                    }
                }
                catch
                {
                    message = responseBody;
                }
            }

            if (code == "23505" || statusCode == HttpStatusCode.Conflict)
            {
                message = string.IsNullOrWhiteSpace(message)
                    ? $"Tekil anahtar çakışması ({operation})."
                    : $"Kayıt zaten mevcut veya çakışma oluştu: {message}";
            }
            else if (string.IsNullOrWhiteSpace(message))
            {
                message = $"Supabase hatası ({(int)statusCode} {statusCode}) [{operation}]";
            }

            return new SupabaseException(message, statusCode, code, details, hint);
        }

        // ---------------------------------------------------------------------
        // SHARED JSON ELEMENT EXTRACTION HELPERS FOR REPOSITORIES
        // ---------------------------------------------------------------------

        public static string GetString(JsonElement el, string prop, string fallback = "")
        {
            if (el.ValueKind != JsonValueKind.Object) return fallback;
            if (!el.TryGetProperty(prop, out var val)) return fallback;
            return val.ValueKind switch
            {
                JsonValueKind.String => val.GetString() ?? fallback,
                JsonValueKind.Number => val.GetRawText(),
                JsonValueKind.True => "true",
                JsonValueKind.False => "false",
                _ => fallback
            };
        }

        public static string GetFirstString(JsonElement el, params string[] props)
        {
            foreach (var p in props)
            {
                var v = GetString(el, p);
                if (!string.IsNullOrWhiteSpace(v)) return v;
            }
            return string.Empty;
        }

        public static int GetInt(JsonElement el, string prop, int fallback = 0)
        {
            if (el.ValueKind != JsonValueKind.Object || !el.TryGetProperty(prop, out var val)) return fallback;
            if (val.ValueKind == JsonValueKind.Number && val.TryGetInt32(out int num)) return num;
            if (val.ValueKind == JsonValueKind.String && int.TryParse(val.GetString(), NumberStyles.Any, CultureInfo.InvariantCulture, out int parsed)) return parsed;
            return fallback;
        }

        public static int GetFirstInt(JsonElement el, params string[] props)
        {
            foreach (var p in props)
            {
                int val = GetInt(el, p, 0);
                if (val > 0) return val;
            }
            return 0;
        }

        public static long GetLong(JsonElement el, string prop, long fallback = 0)
        {
            if (el.ValueKind != JsonValueKind.Object || !el.TryGetProperty(prop, out var val)) return fallback;
            if (val.ValueKind == JsonValueKind.Number && val.TryGetInt64(out long num)) return num;
            if (val.ValueKind == JsonValueKind.String && long.TryParse(val.GetString(), NumberStyles.Any, CultureInfo.InvariantCulture, out long parsed)) return parsed;
            return fallback;
        }

        public static int? GetNullableInt(JsonElement el, string prop)
        {
            if (el.ValueKind != JsonValueKind.Object || !el.TryGetProperty(prop, out var val) || val.ValueKind == JsonValueKind.Null) return null;
            if (val.ValueKind == JsonValueKind.Number && val.TryGetInt32(out int num)) return num;
            if (val.ValueKind == JsonValueKind.String && int.TryParse(val.GetString(), NumberStyles.Any, CultureInfo.InvariantCulture, out int parsed)) return parsed;
            return null;
        }

        public static decimal GetDecimal(JsonElement el, string prop, decimal fallback = 0m)
        {
            if (el.ValueKind != JsonValueKind.Object || !el.TryGetProperty(prop, out var val)) return fallback;
            if (val.ValueKind == JsonValueKind.Number && val.TryGetDecimal(out decimal d)) return d;
            if (val.ValueKind == JsonValueKind.String && decimal.TryParse(val.GetString(), NumberStyles.Any, CultureInfo.InvariantCulture, out decimal parsed)) return parsed;
            return fallback;
        }

        public static decimal GetFirstDecimal(JsonElement el, params string[] props)
        {
            foreach (var p in props)
            {
                if (el.ValueKind == JsonValueKind.Object && el.TryGetProperty(p, out var val) && val.ValueKind != JsonValueKind.Null)
                {
                    decimal d = GetDecimal(el, p, 0m);
                    if (d != 0m) return d;
                }
            }
            return props.Length > 0 ? GetDecimal(el, props[0], 0m) : 0m;
        }

        public static double GetDouble(JsonElement el, string prop, double fallback = 0d)
        {
            if (el.ValueKind != JsonValueKind.Object || !el.TryGetProperty(prop, out var val)) return fallback;
            if (val.ValueKind == JsonValueKind.Number && val.TryGetDouble(out double d)) return d;
            if (val.ValueKind == JsonValueKind.String && double.TryParse(val.GetString(), NumberStyles.Any, CultureInfo.InvariantCulture, out double parsed)) return parsed;
            return fallback;
        }

        public static bool GetBool(JsonElement el, string prop, bool fallback = false)
        {
            if (el.ValueKind != JsonValueKind.Object || !el.TryGetProperty(prop, out var val)) return fallback;
            if (val.ValueKind == JsonValueKind.True) return true;
            if (val.ValueKind == JsonValueKind.False) return false;
            if (val.ValueKind == JsonValueKind.String && bool.TryParse(val.GetString(), out bool parsed)) return parsed;
            if (val.ValueKind == JsonValueKind.Number && val.TryGetInt32(out int num)) return num != 0;
            return fallback;
        }

        public static DateTime GetDateTime(JsonElement el, string prop, DateTime? fallback = null)
        {
            var parsed = GetNullableDateTime(el, prop);
            return parsed ?? (fallback ?? DateTime.Now);
        }

        public static DateTime? GetNullableDateTime(JsonElement el, string prop)
        {
            if (el.ValueKind != JsonValueKind.Object || !el.TryGetProperty(prop, out var val) || val.ValueKind != JsonValueKind.String) return null;
            var str = val.GetString();
            if (string.IsNullOrWhiteSpace(str)) return null;
            if (DateTime.TryParse(str, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var dt))
            {
                return dt.Kind == DateTimeKind.Utc ? dt.ToLocalTime() : dt;
            }
            if (DateTime.TryParse(str, CultureInfo.CurrentCulture, DateTimeStyles.None, out dt))
            {
                return dt;
            }
            return null;
        }

        public void Dispose()
        {
            if (_disposed) return;
            _disposed = true;

            try { _realtimeCts?.Cancel(); } catch { }
            try { _realtimeCts?.Dispose(); } catch { }
            try { _realtimeLifecycleLock.Dispose(); } catch { }

            foreach (var kvp in _tableDebounceTokens)
            {
                try { kvp.Value.Cancel(); kvp.Value.Dispose(); } catch { }
            }
            _tableDebounceTokens.Clear();

            if (_ownsHttpClient)
            {
                _http.Dispose();
            }
        }
    }
}
