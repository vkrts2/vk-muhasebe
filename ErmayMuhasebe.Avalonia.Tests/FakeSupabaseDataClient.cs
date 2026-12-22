using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Net;
using System.Text.Json;
using System.Text.RegularExpressions;
using System.Threading;
using System.Threading.Tasks;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Avalonia.Tests;

/// <summary>
/// In-memory ISupabaseDataClient fake for Avalonia Headless UI and DI verification tests.
/// Simulates PostgreSQL BIGSERIAL IDs, PostgREST filtering, soft-delete, and atomic RPCs without live network or SQLite.
/// </summary>
public sealed class FakeSupabaseDataClient : ISupabaseDataClient
{
    private static readonly CultureInfo TrCulture = CultureInfo.GetCultureInfo("tr-TR");
    private readonly ConcurrentDictionary<string, List<Dictionary<string, object?>>> _tables = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<string, int> _sequences = new(StringComparer.OrdinalIgnoreCase);
    private readonly ConcurrentDictionary<int, decimal> _stokOpeningBaselines = new();
    private readonly object _lock = new();

    private readonly string _adminSalt;
    private readonly string _adminHash;

    public bool IsConfigured { get; private set; } = true;
    public bool IsOnline { get; private set; } = true;
    public bool IsRealtimeConnected { get; private set; } = true;
    public string BaseUrl { get; private set; } = "https://fake.supabase.local";
    public string CurrentTenantId { get; set; } = "tenant_test";
    public string SessionToken { get; set; } = string.Empty;
    public void ClearDiskCache() { }

#pragma warning disable CS0067
    public event Action<string>? OnTableChanged;
    public event Action<bool>? OnConnectivityChanged;
#pragma warning restore CS0067

    public FakeSupabaseDataClient()
    {
        _adminSalt = AuthService.GenerateSalt();
        _adminHash = AuthService.HashPassword("123", _adminSalt);

        SeedRow("mali_yillar", new Dictionary<string, object?>
        {
            ["yil"] = DateTime.Now.Year,
            ["aciklama"] = $"{DateTime.Now.Year} Mali Yılı",
            ["is_active"] = true,
            ["is_closed"] = false
        });

        SeedRow("kullanicilar", new Dictionary<string, object?>
        {
            ["id"] = 1,
            ["uuid"] = "admin-uuid-1",
            ["username"] = "admin",
            ["kullanici_adi"] = "admin",
            ["email"] = "admin@ermay.local",
            ["eposta"] = "admin@ermay.local",
            ["ad_soyad"] = "Sistem Yöneticisi",
            ["role"] = "Admin",
            ["rol"] = "Admin",
            ["password_salt"] = _adminSalt,
            ["sifre_salt"] = _adminSalt,
            ["password_hash"] = _adminHash,
            ["sifre_hash"] = _adminHash,
            ["is_active"] = true,
            ["aktif"] = true
        });
        _sequences["kullanicilar"] = 1;
    }

    public void Configure(string baseUrl, string apiKey, string? tenantId = null)
    {
        BaseUrl = baseUrl;
        IsConfigured = !string.IsNullOrWhiteSpace(baseUrl) && !string.IsNullOrWhiteSpace(apiKey);
        if (!string.IsNullOrWhiteSpace(tenantId)) CurrentTenantId = tenantId!;
    }

    public void ReloadConfiguration() { }

    public void SetOnline(bool isOnline, bool isRealtimeConnected = true)
    {
        IsOnline = isOnline;
        IsRealtimeConnected = isOnline && isRealtimeConnected;
        OnConnectivityChanged?.Invoke(isOnline);
    }

    public void RaiseTableChanged(string tableName) => OnTableChanged?.Invoke(tableName);

    public Task<bool> PingAsync(int timeoutMs = 3000, CancellationToken ct = default) => Task.FromResult(IsOnline);
    public Task StartRealtimeAsync(CancellationToken ct = default) => Task.CompletedTask;
    public Task StopRealtimeAsync() => Task.CompletedTask;
    public void InvalidateCache(params string[] tableNames) { }
    public void InvalidateAllCache() { }

    private static object? UnwrapValue(object? value)
    {
        if (value is JsonElement el)
        {
            return el.ValueKind switch
            {
                JsonValueKind.String => el.GetString(),
                JsonValueKind.Number => el.TryGetInt64(out var l) ? l : el.GetDecimal(),
                JsonValueKind.True => true,
                JsonValueKind.False => false,
                JsonValueKind.Null => null,
                JsonValueKind.Undefined => null,
                _ => el.GetRawText()
            };
        }
        return value;
    }

    public Dictionary<string, object?> SeedRow(string table, IDictionary<string, object?> row)
    {
        lock (_lock)
        {
            var list = _tables.GetOrAdd(table, _ => new List<Dictionary<string, object?>>());
            var copy = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
            foreach (var kv in row)
            {
                copy[kv.Key] = UnwrapValue(kv.Value);
            }

            if (!copy.ContainsKey("id") || copy["id"] == null || Convert.ToInt64(copy["id"]) <= 0)
            {
                copy["id"] = _sequences.AddOrUpdate(table, 1, (_, v) => v + 1);
            }
            else
            {
                int explicitId = Convert.ToInt32(copy["id"]);
                _sequences.AddOrUpdate(table, explicitId, (_, v) => Math.Max(v, explicitId));
            }

            if (!copy.ContainsKey("uuid") || string.IsNullOrWhiteSpace(copy["uuid"]?.ToString()))
            {
                copy["uuid"] = Guid.NewGuid().ToString();
            }

            copy["tenant_id"] = copy.TryGetValue("tenant_id", out var t) && !string.IsNullOrWhiteSpace(t?.ToString())
                ? t
                : CurrentTenantId;
            if (!copy.ContainsKey("is_deleted")) copy["is_deleted"] = false;
            list.Add(copy);
            if (string.Equals(table, "stoklar", StringComparison.OrdinalIgnoreCase))
            {
                CaptureStokBaselineLocked(copy);
            }
            return copy;
        }
    }

    private static JsonElement ToJsonElement(object? value)
    {
        var json = JsonSerializer.Serialize(value);
        using var doc = JsonDocument.Parse(json);
        return doc.RootElement.Clone();
    }

    private bool RowMatchesCurrentTenant(IDictionary<string, object?> row)
    {
        var rowTenant = GetRowStr(row, "tenant_id");
        if (string.IsNullOrWhiteSpace(rowTenant)) return true;
        return string.Equals(rowTenant, CurrentTenantId, StringComparison.OrdinalIgnoreCase);
    }

    private static bool FilterHasExplicitTenantId(string? queryFilter)
    {
        if (string.IsNullOrWhiteSpace(queryFilter)) return false;
        return queryFilter.Contains("tenant_id=", StringComparison.OrdinalIgnoreCase)
            || queryFilter.Contains("tenant_id.", StringComparison.OrdinalIgnoreCase);
    }

    private List<Dictionary<string, object?>> GetActiveRows(string table, bool includeDeleted, bool includeAllTenants = false)
    {
        lock (_lock)
        {
            if (!_tables.TryGetValue(table, out var list)) return new List<Dictionary<string, object?>>();
            return list
                .Where(r => (includeDeleted || !IsRowDeleted(r)) && (includeAllTenants || RowMatchesCurrentTenant(r)))
                .Select(r => new Dictionary<string, object?>(r, StringComparer.OrdinalIgnoreCase))
                .ToList();
        }
    }

    private static bool IsRowDeleted(IDictionary<string, object?> row)
    {
        if (!row.TryGetValue("is_deleted", out var d) || d == null) return false;
        if (d is bool b) return b;
        return bool.TryParse(d.ToString(), out var parsed) && parsed;
    }

    private static List<string> SplitTopLevel(string input, char separator)
    {
        var parts = new List<string>();
        if (string.IsNullOrEmpty(input)) return parts;

        int depth = 0;
        int start = 0;
        for (int i = 0; i < input.Length; i++)
        {
            char c = input[i];
            if (c == '(') depth++;
            else if (c == ')') depth = Math.Max(0, depth - 1);
            else if (c == separator && depth == 0)
            {
                parts.Add(input[start..i]);
                start = i + 1;
            }
        }
        parts.Add(input[start..]);
        return parts;
    }

    private static bool FilterHasExplicitIsDeleted(string? queryFilter)
    {
        if (string.IsNullOrWhiteSpace(queryFilter)) return false;
        return queryFilter.Contains("is_deleted=", StringComparison.OrdinalIgnoreCase)
            || queryFilter.Contains("is_deleted.", StringComparison.OrdinalIgnoreCase);
    }

    private static List<Dictionary<string, object?>> FilterAndSortRows(
        List<Dictionary<string, object?>> source,
        string? queryFilter,
        string? order,
        int? pageSize = null)
    {
        IEnumerable<Dictionary<string, object?>> rows = source;
        string? effectiveOrder = order;
        int? effectiveLimit = pageSize;

        if (!string.IsNullOrWhiteSpace(queryFilter))
        {
            foreach (var rawPart in SplitTopLevel(queryFilter, '&'))
            {
                var part = rawPart.Trim();
                if (string.IsNullOrEmpty(part)) continue;

                var eqIdx = part.IndexOf('=');
                if (eqIdx <= 0) continue;

                var key = Uri.UnescapeDataString(part[..eqIdx].Trim());
                var rawValEscaped = part[(eqIdx + 1)..].Trim();

                if (key.Equals("select", StringComparison.OrdinalIgnoreCase) ||
                    key.Equals("offset", StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }

                if (key.Equals("order", StringComparison.OrdinalIgnoreCase))
                {
                    effectiveOrder = Uri.UnescapeDataString(rawValEscaped);
                    continue;
                }

                if (key.Equals("limit", StringComparison.OrdinalIgnoreCase))
                {
                    var limStr = Uri.UnescapeDataString(rawValEscaped);
                    if (int.TryParse(limStr, NumberStyles.Integer, CultureInfo.InvariantCulture, out int lim) && lim >= 0)
                        effectiveLimit = lim;
                    continue;
                }

                if (key.Equals("or", StringComparison.OrdinalIgnoreCase))
                {
                    var inner = ExtractParenthesizedInner(rawValEscaped, "or");
                    var subExprs = SplitTopLevel(inner, ',');
                    rows = rows.Where(r => subExprs.Any(expr => EvaluateSubExpression(r, expr.Trim())));
                    continue;
                }

                if (key.Equals("and", StringComparison.OrdinalIgnoreCase))
                {
                    var inner = ExtractParenthesizedInner(rawValEscaped, "and");
                    var subExprs = SplitTopLevel(inner, ',');
                    rows = rows.Where(r => subExprs.All(expr => EvaluateSubExpression(r, expr.Trim())));
                    continue;
                }

                rows = rows.Where(r => EvaluateColumnCondition(r, key, rawValEscaped));
            }
        }

        if (!string.IsNullOrWhiteSpace(effectiveOrder))
        {
            var orderClauses = effectiveOrder.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
            IOrderedEnumerable<Dictionary<string, object?>>? ordered = null;
            foreach (var clause in orderClauses)
            {
                var orderParts = clause.Split('.', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries);
                if (orderParts.Length == 0) continue;
                var orderCol = orderParts[0];
                bool desc = orderParts.Length > 1 && orderParts[1].Equals("desc", StringComparison.OrdinalIgnoreCase);

                if (ordered == null)
                {
                    ordered = desc
                        ? rows.OrderByDescending(r => GetComparableValue(r, orderCol), ObjectComparer.Instance)
                        : rows.OrderBy(r => GetComparableValue(r, orderCol), ObjectComparer.Instance);
                }
                else
                {
                    ordered = desc
                        ? ordered.ThenByDescending(r => GetComparableValue(r, orderCol), ObjectComparer.Instance)
                        : ordered.ThenBy(r => GetComparableValue(r, orderCol), ObjectComparer.Instance);
                }
            }
            if (ordered != null) rows = ordered;
        }

        if (effectiveLimit.HasValue && effectiveLimit.Value >= 0)
        {
            rows = rows.Take(effectiveLimit.Value);
        }

        return rows.ToList();
    }

    private static string ExtractParenthesizedInner(string rawValEscaped, string opName)
    {
        if (rawValEscaped.StartsWith("(") && rawValEscaped.EndsWith(")"))
            return rawValEscaped[1..^1];
        if (rawValEscaped.StartsWith("%28", StringComparison.OrdinalIgnoreCase) &&
            rawValEscaped.EndsWith("%29", StringComparison.OrdinalIgnoreCase))
            return rawValEscaped[3..^3];
        throw new ArgumentException($"Invalid PostgREST '{opName}' filter syntax: '{rawValEscaped}'.");
    }

    private static bool EvaluateSubExpression(IDictionary<string, object?> row, string expr)
    {
        if (string.IsNullOrWhiteSpace(expr)) return false;

        if (expr.StartsWith("or(", StringComparison.OrdinalIgnoreCase) && expr.EndsWith(")"))
        {
            var sub = SplitTopLevel(expr[3..^1], ',');
            return sub.Any(e => EvaluateSubExpression(row, e.Trim()));
        }

        if (expr.StartsWith("or%28", StringComparison.OrdinalIgnoreCase) && expr.EndsWith("%29", StringComparison.OrdinalIgnoreCase))
        {
            var sub = SplitTopLevel(expr[5..^3], ',');
            return sub.Any(e => EvaluateSubExpression(row, e.Trim()));
        }

        if (expr.StartsWith("and(", StringComparison.OrdinalIgnoreCase) && expr.EndsWith(")"))
        {
            var sub = SplitTopLevel(expr[4..^1], ',');
            return sub.All(e => EvaluateSubExpression(row, e.Trim()));
        }

        if (expr.StartsWith("and%28", StringComparison.OrdinalIgnoreCase) && expr.EndsWith("%29", StringComparison.OrdinalIgnoreCase))
        {
            var sub = SplitTopLevel(expr[6..^3], ',');
            return sub.All(e => EvaluateSubExpression(row, e.Trim()));
        }

        var dotIdx = expr.IndexOf('.');
        if (dotIdx <= 0)
            throw new ArgumentException($"Invalid PostgREST filter sub-expression: '{expr}'.");
        var col = Uri.UnescapeDataString(expr[..dotIdx].Trim());
        var cond = expr[(dotIdx + 1)..].Trim();
        return EvaluateColumnCondition(row, col, cond);
    }

    private static bool EvaluateColumnCondition(IDictionary<string, object?> row, string col, string cond)
    {
        if (cond.StartsWith("not.", StringComparison.OrdinalIgnoreCase))
        {
            return !EvaluateColumnCondition(row, col, cond[4..]);
        }

        row.TryGetValue(col, out var rawVal);
        var val = UnwrapValue(rawVal);

        if (cond.Equals("is.null", StringComparison.OrdinalIgnoreCase))
        {
            return val == null || (val is string s && string.IsNullOrEmpty(s));
        }

        if (cond.Equals("is.true", StringComparison.OrdinalIgnoreCase))
        {
            return val is bool b ? b : bool.TryParse(val?.ToString(), out var p) && p;
        }

        if (cond.Equals("is.false", StringComparison.OrdinalIgnoreCase))
        {
            if (val == null) return false;
            return val is bool b ? !b : bool.TryParse(val.ToString(), out var p) && !p;
        }

        if (cond.StartsWith("eq.", StringComparison.OrdinalIgnoreCase))
        {
            return ValuesEqual(val, Uri.UnescapeDataString(cond[3..]));
        }

        if (cond.StartsWith("neq.", StringComparison.OrdinalIgnoreCase))
        {
            return !ValuesEqual(val, Uri.UnescapeDataString(cond[4..]));
        }

        if (cond.StartsWith("gt.", StringComparison.OrdinalIgnoreCase))
        {
            return CompareValues(val, Uri.UnescapeDataString(cond[3..]), out int cmp) && cmp > 0;
        }

        if (cond.StartsWith("gte.", StringComparison.OrdinalIgnoreCase))
        {
            return CompareValues(val, Uri.UnescapeDataString(cond[4..]), out int cmp) && cmp >= 0;
        }

        if (cond.StartsWith("lt.", StringComparison.OrdinalIgnoreCase))
        {
            return CompareValues(val, Uri.UnescapeDataString(cond[3..]), out int cmp) && cmp < 0;
        }

        if (cond.StartsWith("lte.", StringComparison.OrdinalIgnoreCase))
        {
            return CompareValues(val, Uri.UnescapeDataString(cond[4..]), out int cmp) && cmp <= 0;
        }

        if (cond.StartsWith("ilike.", StringComparison.OrdinalIgnoreCase) ||
            cond.StartsWith("like.", StringComparison.OrdinalIgnoreCase))
        {
            bool ignoreCase = cond.StartsWith("ilike.", StringComparison.OrdinalIgnoreCase);
            var pattern = Uri.UnescapeDataString(cond[(ignoreCase ? 6 : 5)..]).Replace('*', '%');
            if (val == null) return false;
            var actual = val.ToString() ?? string.Empty;
            if (ignoreCase)
            {
                actual = TrCulture.TextInfo.ToLower(actual);
                pattern = TrCulture.TextInfo.ToLower(pattern);
            }
            var regexPattern = "^" + Regex.Escape(pattern).Replace("%", ".*").Replace("_", ".") + "$";
            return Regex.IsMatch(actual, regexPattern, RegexOptions.Singleline);
        }

        if (cond.StartsWith("in.(", StringComparison.OrdinalIgnoreCase) && cond.EndsWith(")"))
        {
            var items = SplitTopLevel(cond[4..^1], ',')
                .Where(x => !string.IsNullOrWhiteSpace(x))
                .Select(x => Uri.UnescapeDataString(x.Trim().Trim('"', '\'')));
            return items.Any(expected => ValuesEqual(val, expected));
        }

        throw new NotSupportedException($"Unsupported PostgREST filter operator '{cond}' on column '{col}'.");
    }

    private static bool ValuesEqual(object? actual, string expected)
    {
        if (actual == null) return false;
        if (actual is bool ab && bool.TryParse(expected, out var eb)) return ab == eb;

        if (TryToDecimal(actual, out var ad) && decimal.TryParse(expected, NumberStyles.Any, CultureInfo.InvariantCulture, out var ed))
            return ad == ed;

        return TrCulture.CompareInfo.Compare(actual.ToString() ?? string.Empty, expected, CompareOptions.IgnoreCase) == 0;
    }

    private static bool CompareValues(object? actual, string expected, out int cmp)
    {
        cmp = 0;
        if (actual == null) return false;

        if (TryToDecimal(actual, out var ad) && decimal.TryParse(expected, NumberStyles.Any, CultureInfo.InvariantCulture, out var ed))
        {
            cmp = ad.CompareTo(ed);
            return true;
        }

        if (TryToDateTime(actual, out var adt) && DateTime.TryParse(expected, CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out var edt))
        {
            cmp = adt.ToUniversalTime().CompareTo(edt.ToUniversalTime());
            return true;
        }

        cmp = TrCulture.CompareInfo.Compare(actual.ToString() ?? string.Empty, expected, CompareOptions.IgnoreCase);
        return true;
    }

    private static bool TryToDecimal(object? val, out decimal d)
    {
        d = 0m;
        if (val == null || val is bool) return false;
        if (val is decimal dec) { d = dec; return true; }
        if (val is int i) { d = i; return true; }
        if (val is long l) { d = l; return true; }
        if (val is double dbl) { d = (decimal)dbl; return true; }
        if (val is float flt) { d = (decimal)flt; return true; }
        return decimal.TryParse(val.ToString(), NumberStyles.Any, CultureInfo.InvariantCulture, out d);
    }

    private static bool TryToDateTime(object? val, out DateTime dt)
    {
        dt = default;
        if (val == null) return false;
        if (val is DateTime d) { dt = d; return true; }
        if (val is DateTimeOffset dto) { dt = dto.UtcDateTime; return true; }
        return DateTime.TryParse(val.ToString(), CultureInfo.InvariantCulture, DateTimeStyles.RoundtripKind, out dt);
    }

    private static object? GetComparableValue(IDictionary<string, object?> row, string col)
    {
        if (!row.TryGetValue(col, out var val)) return null;
        return UnwrapValue(val);
    }

    private sealed class ObjectComparer : IComparer<object?>
    {
        public static readonly ObjectComparer Instance = new();
        public int Compare(object? x, object? y)
        {
            if (x == null && y == null) return 0;
            if (x == null) return -1;
            if (y == null) return 1;
            if (TryToDecimal(x, out var dx) && TryToDecimal(y, out var dy)) return dx.CompareTo(dy);
            if (TryToDateTime(x, out var tx) && TryToDateTime(y, out var ty)) return tx.ToUniversalTime().CompareTo(ty.ToUniversalTime());
            return TrCulture.CompareInfo.Compare(x.ToString() ?? string.Empty, y.ToString() ?? string.Empty, CompareOptions.IgnoreCase);
        }
    }

    public Task<List<JsonElement>> QueryRawAsync(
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
        bool effIncludeDeleted = includeDeleted || FilterHasExplicitIsDeleted(queryFilter);
        bool effIncludeAllTenants = includeAllTenants || FilterHasExplicitTenantId(queryFilter);
        var rows = GetActiveRows(table, effIncludeDeleted, effIncludeAllTenants);
        var filtered = FilterAndSortRows(rows, queryFilter, order, pageSize > 0 ? pageSize : null);
        return Task.FromResult(filtered.Select(r => ToJsonElement(r)).ToList());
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
        var raw = await QueryRawAsync(table, queryFilter, select, order, pageSize, false, false, bypassCache, ct);
        return raw.Select(mapper).ToList();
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
        var all = await GetListAsync(table, mapper, queryFilter, select, order, int.MaxValue, false, ct);
        return new SupabasePagedResult<T>
        {
            Items = all.Skip(offset).Take(limit).ToList(),
            TotalCount = all.Count,
            Offset = offset,
            Limit = limit
        };
    }

    public Task<JsonElement?> GetByIdAsync(string table, long id, string select = "*", bool bypassCache = false, CancellationToken ct = default)
    {
        var row = GetActiveRows(table, false, includeAllTenants: false).FirstOrDefault(r => r.TryGetValue("id", out var v) && v != null && Convert.ToInt64(v) == id);
        return Task.FromResult<JsonElement?>(row == null ? null : ToJsonElement(row));
    }

    public Task<JsonElement?> GetByUuidAsync(string table, string uuid, string select = "*", bool bypassCache = false, CancellationToken ct = default)
    {
        var row = GetActiveRows(table, false, includeAllTenants: false).FirstOrDefault(r => r.TryGetValue("uuid", out var v) && string.Equals(v?.ToString(), uuid, StringComparison.OrdinalIgnoreCase));
        return Task.FromResult<JsonElement?>(row == null ? null : ToJsonElement(row));
    }

    public Task<int> CountAsync(string table, string? queryFilter = null, bool includeDeleted = false, CancellationToken ct = default)
    {
        bool effIncludeDeleted = includeDeleted || FilterHasExplicitIsDeleted(queryFilter);
        bool effIncludeAllTenants = FilterHasExplicitTenantId(queryFilter);
        var rows = GetActiveRows(table, effIncludeDeleted, effIncludeAllTenants);
        var filtered = FilterAndSortRows(rows, queryFilter, null, null);
        return Task.FromResult(filtered.Count);
    }

    public Task<JsonElement> InsertAsync(string table, IDictionary<string, object?> payload, bool upsert = false, string onConflict = "uuid", CancellationToken ct = default)
    {
        Dictionary<string, object?> saved;
        if (upsert && !string.IsNullOrWhiteSpace(onConflict) &&
            payload.TryGetValue(onConflict, out var conflictVal) &&
            !string.IsNullOrWhiteSpace(conflictVal?.ToString()))
        {
            lock (_lock)
            {
                var list = _tables.GetOrAdd(table, _ => new List<Dictionary<string, object?>>());
                var existing = list.FirstOrDefault(r =>
                    RowMatchesCurrentTenant(r) &&
                    r.TryGetValue(onConflict, out var ev) &&
                    string.Equals(ev?.ToString(), conflictVal?.ToString(), StringComparison.OrdinalIgnoreCase));
                if (existing != null)
                {
                    foreach (var kv in payload)
                    {
                        if (kv.Key.Equals("id", StringComparison.OrdinalIgnoreCase) &&
                            (kv.Value == null || Convert.ToInt64(UnwrapValue(kv.Value) ?? 0) <= 0))
                        {
                            continue;
                        }
                        existing[kv.Key] = UnwrapValue(kv.Value);
                    }
                    if (string.Equals(table, "stoklar", StringComparison.OrdinalIgnoreCase) &&
                        (payload.ContainsKey("miktar") || payload.ContainsKey("mevcut_miktar") || payload.ContainsKey("stok_miktari")))
                    {
                        CaptureStokBaselineLocked(existing);
                    }
                    if (IsBalanceTriggerTable(table))
                        RecalculateAllBalancesLocked();
                    saved = new Dictionary<string, object?>(existing, StringComparer.OrdinalIgnoreCase);
                    return Task.FromResult(ToJsonElement(saved));
                }
            }
        }

        saved = SeedRow(table, payload);
        if (IsBalanceTriggerTable(table))
        {
            lock (_lock)
            {
                RecalculateAllBalancesLocked();
            }
        }
        return Task.FromResult(ToJsonElement(saved));
    }

    public async Task<List<JsonElement>> BulkInsertAsync(string table, IEnumerable<IDictionary<string, object?>> payloads, bool upsert = true, string onConflict = "uuid", int batchSize = 200, CancellationToken ct = default)
    {
        var results = new List<JsonElement>();
        foreach (var p in payloads)
        {
            results.Add(await InsertAsync(table, p, upsert, onConflict, ct));
        }
        return results;
    }

    public Task<JsonElement> UpdateByUuidAsync(string table, string uuid, IDictionary<string, object?> patchPayload, bool throwIfNotFound = true, CancellationToken ct = default)
    {
        lock (_lock)
        {
            var list = _tables.GetOrAdd(table, _ => new List<Dictionary<string, object?>>());
            var existing = list.FirstOrDefault(r =>
                !IsRowDeleted(r) &&
                RowMatchesCurrentTenant(r) &&
                string.Equals(r.TryGetValue("uuid", out var u) ? u?.ToString() : null, uuid, StringComparison.OrdinalIgnoreCase));
            if (existing == null)
            {
                if (throwIfNotFound) throw new SupabaseException($"Row not found: {table}/{uuid}", HttpStatusCode.NotFound);
                return Task.FromResult(default(JsonElement));
            }
            foreach (var kv in patchPayload) existing[kv.Key] = UnwrapValue(kv.Value);
            if (!patchPayload.ContainsKey("updated_at")) existing["updated_at"] = DateTime.UtcNow.ToString("o");
            if (string.Equals(table, "stoklar", StringComparison.OrdinalIgnoreCase) &&
                (patchPayload.ContainsKey("miktar") || patchPayload.ContainsKey("mevcut_miktar") || patchPayload.ContainsKey("stok_miktari")))
            {
                CaptureStokBaselineLocked(existing);
            }
            if (IsBalanceTriggerTable(table)) RecalculateAllBalancesLocked();
            return Task.FromResult(ToJsonElement(existing));
        }
    }

    public Task<JsonElement> UpdateByIdAsync(string table, long id, IDictionary<string, object?> patchPayload, bool throwIfNotFound = true, CancellationToken ct = default)
    {
        lock (_lock)
        {
            var list = _tables.GetOrAdd(table, _ => new List<Dictionary<string, object?>>());
            var existing = list.FirstOrDefault(r =>
                !IsRowDeleted(r) &&
                RowMatchesCurrentTenant(r) &&
                r.TryGetValue("id", out var v) && v != null && Convert.ToInt64(v) == id);
            if (existing == null)
            {
                if (throwIfNotFound) throw new SupabaseException($"Row not found: {table}/{id}", HttpStatusCode.NotFound);
                return Task.FromResult(default(JsonElement));
            }
            foreach (var kv in patchPayload) existing[kv.Key] = UnwrapValue(kv.Value);
            if (!patchPayload.ContainsKey("updated_at")) existing["updated_at"] = DateTime.UtcNow.ToString("o");
            if (string.Equals(table, "stoklar", StringComparison.OrdinalIgnoreCase) &&
                (patchPayload.ContainsKey("miktar") || patchPayload.ContainsKey("mevcut_miktar") || patchPayload.ContainsKey("stok_miktari")))
            {
                CaptureStokBaselineLocked(existing);
            }
            if (IsBalanceTriggerTable(table)) RecalculateAllBalancesLocked();
            return Task.FromResult(ToJsonElement(existing));
        }
    }

    public Task<List<JsonElement>> PatchWhereAsync(string table, string queryFilter, IDictionary<string, object?> patchPayload, bool throwIfZeroRows = false, CancellationToken ct = default)
    {
        lock (_lock)
        {
            if (!_tables.TryGetValue(table, out var list))
            {
                if (throwIfZeroRows)
                    throw new SupabaseException($"No rows matched patch: {table}?{queryFilter}", HttpStatusCode.NotFound);
                return Task.FromResult(new List<JsonElement>());
            }

            bool includeDeleted = FilterHasExplicitIsDeleted(queryFilter);
            bool includeAllTenants = FilterHasExplicitTenantId(queryFilter);
            var candidates = list.Where(r =>
                (includeDeleted || !IsRowDeleted(r)) &&
                (includeAllTenants || RowMatchesCurrentTenant(r))).ToList();
            var matched = FilterAndSortRows(candidates, queryFilter, null, null);

            if (throwIfZeroRows && matched.Count == 0)
            {
                throw new SupabaseException($"No rows matched patch: {table}?{queryFilter}", HttpStatusCode.NotFound);
            }

            var now = DateTime.UtcNow.ToString("o");
            var results = new List<JsonElement>(matched.Count);
            bool deletedFlagChanged = patchPayload.ContainsKey("is_deleted");
            foreach (var row in matched)
            {
                bool wasDeleted = IsRowDeleted(row);
                foreach (var kv in patchPayload)
                {
                    row[kv.Key] = UnwrapValue(kv.Value);
                }
                if (!patchPayload.ContainsKey("updated_at"))
                    row["updated_at"] = now;
                if (string.Equals(table, "stoklar", StringComparison.OrdinalIgnoreCase) &&
                    (patchPayload.ContainsKey("miktar") || patchPayload.ContainsKey("mevcut_miktar") || patchPayload.ContainsKey("stok_miktari")))
                {
                    CaptureStokBaselineLocked(row);
                }
                if (deletedFlagChanged && !wasDeleted && IsRowDeleted(row))
                {
                    CascadeSoftDeleteLocked(table, row, now);
                }
                results.Add(ToJsonElement(row));
            }
            if (IsBalanceTriggerTable(table) || (deletedFlagChanged && IsCascadeBalanceTable(table)))
            {
                RecalculateAllBalancesLocked();
            }
            return Task.FromResult(results);
        }
    }

    public Task<bool> SoftDeleteByIdAsync(string table, long id, CancellationToken ct = default)
    {
        lock (_lock)
        {
            var list = _tables.GetOrAdd(table, _ => new List<Dictionary<string, object?>>());
            var existing = list.FirstOrDefault(r =>
                !IsRowDeleted(r) &&
                RowMatchesCurrentTenant(r) &&
                r.TryGetValue("id", out var v) && v != null && Convert.ToInt64(v) == id);
            if (existing == null) return Task.FromResult(false);
            var now = DateTime.UtcNow.ToString("o");
            existing["is_deleted"] = true;
            existing["deleted_at"] = now;
            existing["updated_at"] = now;
            CascadeSoftDeleteLocked(table, existing, now);
            if (IsBalanceTriggerTable(table) || IsCascadeBalanceTable(table))
                RecalculateAllBalancesLocked();
            return Task.FromResult(true);
        }
    }

    public Task<bool> SoftDeleteByUuidAsync(string table, string uuid, CancellationToken ct = default)
    {
        lock (_lock)
        {
            var list = _tables.GetOrAdd(table, _ => new List<Dictionary<string, object?>>());
            var existing = list.FirstOrDefault(r =>
                !IsRowDeleted(r) &&
                RowMatchesCurrentTenant(r) &&
                string.Equals(r.TryGetValue("uuid", out var u) ? u?.ToString() : null, uuid, StringComparison.OrdinalIgnoreCase));
            if (existing == null) return Task.FromResult(false);
            var now = DateTime.UtcNow.ToString("o");
            existing["is_deleted"] = true;
            existing["deleted_at"] = now;
            existing["updated_at"] = now;
            CascadeSoftDeleteLocked(table, existing, now);
            if (IsBalanceTriggerTable(table) || IsCascadeBalanceTable(table))
                RecalculateAllBalancesLocked();
            return Task.FromResult(true);
        }
    }

    public Task<int> SoftDeleteWhereAsync(string table, string queryFilter, CancellationToken ct = default)
    {
        lock (_lock)
        {
            if (!_tables.TryGetValue(table, out var list)) return Task.FromResult(0);
            bool includeAllTenants = FilterHasExplicitTenantId(queryFilter);
            var candidates = list.Where(r => !IsRowDeleted(r) && (includeAllTenants || RowMatchesCurrentTenant(r))).ToList();
            var matched = FilterAndSortRows(candidates, queryFilter, null, null);
            var now = DateTime.UtcNow.ToString("o");
            foreach (var row in matched)
            {
                row["is_deleted"] = true;
                row["deleted_at"] = now;
                row["updated_at"] = now;
                CascadeSoftDeleteLocked(table, row, now);
            }
            if (matched.Count > 0 && (IsBalanceTriggerTable(table) || IsCascadeBalanceTable(table)))
                RecalculateAllBalancesLocked();
            return Task.FromResult(matched.Count);
        }
    }

    public Task<JsonElement> RpcAsync(
        string functionName,
        object? parameters = null,
        bool idempotentRetry = true,
        string[]? invalidateTables = null,
        CancellationToken ct = default)
    {
        var paramJson = parameters == null ? "{}" : JsonSerializer.Serialize(parameters);
        using var doc = JsonDocument.Parse(paramJson);
        var root = doc.RootElement;

        string GetParam(string name) =>
            root.TryGetProperty(name, out var el) && el.ValueKind == JsonValueKind.String ? el.GetString() ?? "" : "";

        if (functionName == "get_user_salt_v2")
        {
            var login = GetParam("p_identifier").Trim();
            var reqTenant = GetParam("p_tenant_id").Trim();
            var user = FindUserRow(login, reqTenant);
            if (user != null)
            {
                var expectedHash = GetRowStr(user, "password_hash", "sifre_hash", "password", "sifre");
                bool isPbkdf2 = string.IsNullOrEmpty(expectedHash) || expectedHash.StartsWith("PBKDF2$", StringComparison.OrdinalIgnoreCase);
                return Task.FromResult(ToJsonElement(new
                {
                    found = true,
                    username = GetRowStr(user, "username", "kullanici_adi"),
                    email = GetRowStr(user, "email", "eposta"),
                    password_salt = GetRowStr(user, "password_salt", "sifre_salt"),
                    is_pbkdf2 = isPbkdf2,
                    hash_format = isPbkdf2 ? "pbkdf2" : "sha256",
                    tenant_id = GetRowStr(user, "tenant_id") is { Length: > 0 } t ? t : CurrentTenantId
                }));
            }
            return Task.FromResult(ToJsonElement(new { found = false }));
        }

        if (functionName == "verify_user_login_v2")
        {
            var login = GetParam("p_identifier").Trim();
            var hash = GetParam("p_password_hash");
            var reqTenant = GetParam("p_tenant_id").Trim();
            var user = FindUserRow(login, reqTenant);
            if (user != null)
            {
                var expectedHash = GetRowStr(user, "password_hash", "sifre_hash", "password", "sifre");
                if (string.Equals(hash, expectedHash, StringComparison.Ordinal))
                {
                    int uid = GetRowInt(user, "id", 1);
                    string uUuid = GetRowStr(user, "uuid") is { Length: > 0 } u ? u : "admin-uuid-1";
                    string sessionToken = Guid.NewGuid().ToString("N") + Guid.NewGuid().ToString("N");
                    return Task.FromResult(ToJsonElement(new
                    {
                        success = true,
                        valid = true,
                        id = uid,
                        user_id = uid.ToString(CultureInfo.InvariantCulture),
                        uuid = uUuid,
                        user_uuid = uUuid,
                        username = GetRowStr(user, "username", "kullanici_adi"),
                        email = GetRowStr(user, "email", "eposta"),
                        ad_soyad = GetRowStr(user, "ad_soyad"),
                        role = GetRowStr(user, "role", "rol") is { Length: > 0 } r ? r : "Admin",
                        tenant_id = GetRowStr(user, "tenant_id") is { Length: > 0 } t ? t : CurrentTenantId,
                        session_token = sessionToken
                    }));
                }
            }
            return Task.FromResult(ToJsonElement(new { success = false, valid = false, message = "Hatalı kullanıcı adı veya şifre." }));
        }

        if (functionName == "register_or_setup_user")
        {
            var username = GetParam("p_kullanici_adi").Trim().ToLowerInvariant();
            if (string.IsNullOrWhiteSpace(username)) username = GetParam("p_username").Trim().ToLowerInvariant();
            var email = GetParam("p_email").Trim();
            var hash = GetParam("p_sifre_hash");
            var salt = GetParam("p_sifre_salt");
            var adSoyad = GetParam("p_ad_soyad");
            var role = GetParam("p_role");
            if (string.IsNullOrWhiteSpace(role)) role = "Personel";
            var tenant = GetParam("p_tenant_id");
            if (string.IsNullOrWhiteSpace(tenant)) tenant = CurrentTenantId;

            lock (_lock)
            {
                var existing = FindUserRow(username, tenant);
                if (existing != null)
                {
                    if (!string.IsNullOrWhiteSpace(email)) { existing["email"] = email; existing["eposta"] = email; }
                    if (!string.IsNullOrWhiteSpace(hash)) { existing["password_hash"] = hash; existing["sifre_hash"] = hash; }
                    if (!string.IsNullOrWhiteSpace(salt)) { existing["password_salt"] = salt; existing["sifre_salt"] = salt; }
                    if (!string.IsNullOrWhiteSpace(adSoyad)) existing["ad_soyad"] = adSoyad;
                    if (!string.IsNullOrWhiteSpace(role)) { existing["role"] = role; existing["rol"] = role; }
                    existing["is_deleted"] = false;
                    existing["is_active"] = true;
                    existing["aktif"] = true;
                }
                else if (!string.IsNullOrWhiteSpace(username))
                {
                    SeedRow("kullanicilar", new Dictionary<string, object?>
                    {
                        ["username"] = username,
                        ["kullanici_adi"] = username,
                        ["email"] = email,
                        ["eposta"] = email,
                        ["ad_soyad"] = string.IsNullOrWhiteSpace(adSoyad) ? username : adSoyad,
                        ["role"] = role,
                        ["rol"] = role,
                        ["password_hash"] = hash,
                        ["sifre_hash"] = hash,
                        ["password_salt"] = salt,
                        ["sifre_salt"] = salt,
                        ["tenant_id"] = tenant,
                        ["is_active"] = true,
                        ["aktif"] = true
                    });
                }
            }
            return Task.FromResult(ToJsonElement(new { success = true, tenant_id = tenant }));
        }

        if (functionName == "change_user_password")
        {
            var userIdParam = GetParam("p_user_id").Trim();
            var oldHash = GetParam("p_old_password_hash");
            var newHash = GetParam("p_new_password_hash");
            if (string.IsNullOrWhiteSpace(newHash)) newHash = GetParam("p_new_hash");
            var newSalt = GetParam("p_new_password_salt");
            if (string.IsNullOrWhiteSpace(newSalt)) newSalt = GetParam("p_new_salt");
            var reqTenant = GetParam("p_tenant_id").Trim();
            var legacyUsername = GetParam("p_username").Trim();
            if (string.IsNullOrWhiteSpace(legacyUsername)) legacyUsername = GetParam("p_kullanici_adi").Trim();

            lock (_lock)
            {
                Dictionary<string, object?>? user = null;
                if (!string.IsNullOrWhiteSpace(userIdParam) && _tables.TryGetValue("kullanicilar", out var users))
                {
                    user = users.FirstOrDefault(u => !IsRowDeleted(u) &&
                        (string.IsNullOrWhiteSpace(reqTenant) || string.Equals(GetRowStr(u, "tenant_id"), reqTenant, StringComparison.OrdinalIgnoreCase)) &&
                        (GetRowInt(u, "id").ToString(CultureInfo.InvariantCulture) == userIdParam ||
                         string.Equals(GetRowStr(u, "uuid"), userIdParam, StringComparison.OrdinalIgnoreCase) ||
                         string.Equals($"user_{GetRowStr(u, "username", "kullanici_adi")}", userIdParam, StringComparison.OrdinalIgnoreCase)));
                }
                if (user == null && !string.IsNullOrWhiteSpace(legacyUsername))
                {
                    user = FindUserRow(legacyUsername, string.IsNullOrWhiteSpace(reqTenant) ? null : reqTenant);
                }
                if (user == null)
                    return Task.FromResult(ToJsonElement(new { success = false, message = "Kullanıcı bulunamadı." }));

                if (!string.IsNullOrWhiteSpace(oldHash))
                {
                    var currentStored = GetRowStr(user, "password_hash", "sifre_hash", "password", "sifre");
                    if (!string.Equals(currentStored, oldHash, StringComparison.Ordinal))
                        return Task.FromResult(ToJsonElement(new { success = false, message = "Mevcut şifre doğrulanamadı." }));
                }

                if (!string.IsNullOrWhiteSpace(newHash))
                {
                    user["password_hash"] = newHash;
                    user["sifre_hash"] = newHash;
                    user["password"] = newHash;
                    user["sifre"] = newHash;
                }
                if (!string.IsNullOrWhiteSpace(newSalt))
                {
                    user["password_salt"] = newSalt;
                    user["sifre_salt"] = newSalt;
                }
                user["updated_at"] = DateTime.UtcNow.ToString("o");
            }
            return Task.FromResult(ToJsonElement(new { success = true, message = "Şifre başarıyla güncellendi." }));
        }

        if (functionName is "save_invoice_atomic" or "kaydet_fatura_atomik")
        {
            return Task.FromResult(HandleSaveInvoiceAtomic(root));
        }

        if (functionName == "save_siparis_atomic")
        {
            var payloadEl = root.TryGetProperty("p_payload", out var pe) ? pe : root;
            var sipDict = ExtractDict(payloadEl, "siparis");
            if (sipDict.Count == 0) sipDict = ExtractDict(root, "p_siparis");
            EnsureValidMaliYilOnPayload("siparisler", sipDict);
            var saved = UpsertByIdOrInsert("siparisler", sipDict);
            int sipId = Convert.ToInt32(saved["id"]);
            if (payloadEl.TryGetProperty("detaylar", out var detaylarEl) && detaylarEl.ValueKind == JsonValueKind.Array)
            {
                SoftDeleteByForeignKey("siparis_detaylar", "siparis_id", sipId);
                foreach (var item in detaylarEl.EnumerateArray())
                {
                    var d = JsonElementToDict(item);
                    d["siparis_id"] = sipId;
                    SeedRow("siparis_detaylar", d);
                }
            }
            return Task.FromResult(ToJsonElement(new { success = true, id = sipId, siparis_id = sipId, uuid = saved["uuid"] }));
        }

        if (functionName == "save_teklif_atomic")
        {
            var payloadEl = root.TryGetProperty("p_payload", out var pe) ? pe : root;
            var tekDict = ExtractDict(payloadEl, "teklif");
            if (tekDict.Count == 0) tekDict = ExtractDict(root, "p_teklif");
            EnsureValidMaliYilOnPayload("teklifler", tekDict);
            var saved = UpsertByIdOrInsert("teklifler", tekDict);
            int tekId = Convert.ToInt32(saved["id"]);
            if (payloadEl.TryGetProperty("detaylar", out var detaylarEl) && detaylarEl.ValueKind == JsonValueKind.Array)
            {
                SoftDeleteByForeignKey("teklif_detaylar", "teklif_id", tekId);
                foreach (var item in detaylarEl.EnumerateArray())
                {
                    var d = JsonElementToDict(item);
                    d["teklif_id"] = tekId;
                    SeedRow("teklif_detaylar", d);
                }
            }
            return Task.FromResult(ToJsonElement(new { success = true, id = tekId, teklif_id = tekId, uuid = saved["uuid"] }));
        }

        if (functionName == "convert_teklif_to_siparis_atomic")
        {
            int teklifId = root.TryGetProperty("p_teklif_id", out var tid) && tid.ValueKind == JsonValueKind.Number ? tid.GetInt32() : 0;
            string teklifUuid = GetParam("p_teklif_uuid");
            string siparisNo = GetParam("p_siparis_no");
            lock (_lock)
            {
                var teklif = GetActiveRows("teklifler", false).FirstOrDefault(r =>
                    (!string.IsNullOrWhiteSpace(teklifUuid) && string.Equals(GetRowStr(r, "uuid"), teklifUuid, StringComparison.OrdinalIgnoreCase)) ||
                    (teklifId > 0 && GetRowInt(r, "id") == teklifId));
                if (teklif == null)
                    return Task.FromResult(ToJsonElement(new { success = false, message = "Dönüştürülecek teklif bulunamadı." }));

                int resolvedTekId = GetRowInt(teklif, "id");
                string resolvedTekUuid = GetRowStr(teklif, "uuid");
                string tekTur = GetRowStr(teklif, "teklif_turu", "tur");
                bool isAlis = (tekTur.Contains("Alış", StringComparison.OrdinalIgnoreCase) ||
                               tekTur.Contains("Alis", StringComparison.OrdinalIgnoreCase) ||
                               tekTur.Contains("Verilen", StringComparison.OrdinalIgnoreCase))
                              && !tekTur.Contains("Alınan", StringComparison.OrdinalIgnoreCase)
                              && !tekTur.Contains("Alinan", StringComparison.OrdinalIgnoreCase);
                string sipTur = isAlis ? "Alış Siparişi" : "Satış Siparişi";
                string finalSipNo = string.IsNullOrWhiteSpace(siparisNo) ? $"SIP-{resolvedTekId}" : siparisNo;

                var sipDict = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase)
                {
                    ["siparis_no"] = finalSipNo,
                    ["siparis_turu"] = sipTur,
                    ["tur"] = sipTur,
                    ["cari_id"] = teklif.TryGetValue("cari_id", out var cid) ? cid : null,
                    ["cari_uuid"] = teklif.TryGetValue("cari_uuid", out var cu) ? cu : null,
                    ["cari_unvan"] = teklif.TryGetValue("cari_unvan", out var cv) ? cv : "",
                    ["tarih"] = DateTime.UtcNow.ToString("o"),
                    ["teslim_tarihi"] = DateTime.UtcNow.AddDays(7).ToString("o"),
                    ["durum"] = "Bekliyor",
                    ["ara_toplam"] = GetRowDecimal(teklif, "ara_toplam"),
                    ["iskonto_toplam"] = GetRowDecimal(teklif, "iskonto_toplam"),
                    ["iskonto_toplami"] = GetRowDecimal(teklif, "iskonto_toplam"),
                    ["kdv_toplam"] = GetRowDecimal(teklif, "kdv_toplam", "kdv_toplami", "toplam_kdv"),
                    ["toplam_kdv"] = GetRowDecimal(teklif, "kdv_toplam", "kdv_toplami", "toplam_kdv"),
                    ["genel_toplam"] = GetRowDecimal(teklif, "genel_toplam"),
                    ["aciklama"] = teklif.TryGetValue("aciklama", out var ac) ? ac : "",
                    ["odeme_bilgisi"] = teklif.TryGetValue("odeme_bilgisi", out var ob) ? ob : "",
                    ["baglanti_evrak_no"] = GetRowStr(teklif, "teklif_no"),
                    ["mali_yil"] = GetValidYearOrNull(teklif, "mali_yil") ?? GetActiveMaliYilOrNullLocked() ?? DateTime.Now.Year
                };
                var savedSip = SeedRow("siparisler", sipDict);
                int sipId = Convert.ToInt32(savedSip["id"]);
                string sipUuid = GetRowStr(savedSip, "uuid");

                var tekDetaylar = GetActiveRows("teklif_detaylar", false)
                    .Where(d => GetRowInt(d, "teklif_id") == resolvedTekId ||
                                (!string.IsNullOrWhiteSpace(resolvedTekUuid) && string.Equals(GetRowStr(d, "teklif_uuid"), resolvedTekUuid, StringComparison.OrdinalIgnoreCase)))
                    .ToList();
                foreach (var td in tekDetaylar)
                {
                    var sd = new Dictionary<string, object?>(td, StringComparer.OrdinalIgnoreCase);
                    sd.Remove("id");
                    sd.Remove("uuid");
                    sd.Remove("teklif_id");
                    sd.Remove("teklif_uuid");
                    sd["siparis_id"] = sipId;
                    sd["siparis_uuid"] = sipUuid;
                    sd["siparis_no"] = finalSipNo;
                    SeedRow("siparis_detaylar", sd);
                }

                if (_tables.TryGetValue("teklifler", out var tList))
                {
                    var orig = tList.FirstOrDefault(r => GetRowInt(r, "id") == resolvedTekId);
                    if (orig != null)
                    {
                        orig["durum"] = "Siparişe Dönüştü";
                        orig["donusen_evrak_no"] = finalSipNo;
                        orig["donusen_evrak_turu"] = "Sipariş";
                        orig["updated_at"] = DateTime.UtcNow.ToString("o");
                    }
                }

                return Task.FromResult(ToJsonElement(new { success = true, siparis_id = sipId, siparis_uuid = sipUuid, siparis_no = finalSipNo }));
            }
        }

        if (functionName == "convert_siparis_to_fatura_atomic")
        {
            int sipId = root.TryGetProperty("p_siparis_id", out var sid) && sid.ValueKind == JsonValueKind.Number ? sid.GetInt32() : 0;
            string sipUuidParam = GetParam("p_siparis_uuid");
            string faturaNo = GetParam("p_fatura_no");
            string odemeSekli = GetParam("p_odeme_sekli");
            if (string.IsNullOrWhiteSpace(odemeSekli)) odemeSekli = "Açık Hesap";
            string kasaUuidParam = GetParam("p_kasa_uuid");
            string bankaUuidParam = GetParam("p_banka_uuid");

            Dictionary<string, object?>? sip;
            List<Dictionary<string, object?>> sipDetaylar;
            int resolvedSipId;
            string finalFatNo;
            lock (_lock)
            {
                sip = GetActiveRows("siparisler", false).FirstOrDefault(r =>
                    (!string.IsNullOrWhiteSpace(sipUuidParam) && string.Equals(GetRowStr(r, "uuid"), sipUuidParam, StringComparison.OrdinalIgnoreCase)) ||
                    (sipId > 0 && GetRowInt(r, "id") == sipId));
                if (sip == null)
                    return Task.FromResult(ToJsonElement(new { success = false, message = "Faturalandırılacak sipariş bulunamadı." }));

                resolvedSipId = GetRowInt(sip, "id");
                string resolvedSipUuid = GetRowStr(sip, "uuid");
                sipDetaylar = GetActiveRows("siparis_detaylar", false)
                    .Where(d => GetRowInt(d, "siparis_id") == resolvedSipId ||
                                (!string.IsNullOrWhiteSpace(resolvedSipUuid) && string.Equals(GetRowStr(d, "siparis_uuid"), resolvedSipUuid, StringComparison.OrdinalIgnoreCase)))
                    .ToList();
            }

            finalFatNo = string.IsNullOrWhiteSpace(faturaNo) ? $"FAT-{resolvedSipId}" : faturaNo;
            string sipTur = GetRowStr(sip, "siparis_turu", "tur");
            bool isAlis = (sipTur.Contains("Alış", StringComparison.OrdinalIgnoreCase) ||
                           sipTur.Contains("Alis", StringComparison.OrdinalIgnoreCase) ||
                           sipTur.Contains("Verilen", StringComparison.OrdinalIgnoreCase))
                          && !sipTur.Contains("Alınan", StringComparison.OrdinalIgnoreCase)
                          && !sipTur.Contains("Alinan", StringComparison.OrdinalIgnoreCase);
            bool isKapali = !odemeSekli.Equals("Açık Hesap", StringComparison.OrdinalIgnoreCase)
                         && !odemeSekli.Equals("Acik Hesap", StringComparison.OrdinalIgnoreCase)
                         && !odemeSekli.Equals("Vadeli", StringComparison.OrdinalIgnoreCase);
            decimal genelToplam = GetRowDecimal(sip, "genel_toplam");

            var fatDict = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase)
            {
                ["uuid"] = Guid.NewGuid().ToString(),
                ["fatura_no"] = finalFatNo,
                ["fatura_turu"] = isAlis ? "Alış Faturası" : "Satış Faturası",
                ["tur"] = isAlis ? "Alış Faturası" : "Satış Faturası",
                ["fatura_tipi"] = isKapali ? "Kapalı" : "Açık",
                ["cari_id"] = sip.TryGetValue("cari_id", out var cid) ? cid : null,
                ["cari_uuid"] = sip.TryGetValue("cari_uuid", out var cu) ? cu : null,
                ["cari_unvan"] = sip.TryGetValue("cari_unvan", out var cv) ? cv : "",
                ["tarih"] = DateTime.UtcNow.ToString("o"),
                ["vade_tarihi"] = sip.TryGetValue("vade_tarihi", out var vt) && vt != null ? vt : DateTime.UtcNow.AddDays(30).ToString("o"),
                ["ara_toplam"] = GetRowDecimal(sip, "ara_toplam"),
                ["iskonto_toplam"] = GetRowDecimal(sip, "iskonto_toplam"),
                ["kdv_toplam"] = GetRowDecimal(sip, "kdv_toplam", "kdv_toplami", "toplam_kdv"),
                ["genel_toplam"] = genelToplam,
                ["odenen"] = isKapali ? genelToplam : 0m,
                ["is_kapali"] = isKapali,
                ["odeme_sekli"] = odemeSekli,
                ["kasa_uuid"] = string.IsNullOrWhiteSpace(kasaUuidParam) ? null : kasaUuidParam,
                ["banka_uuid"] = string.IsNullOrWhiteSpace(bankaUuidParam) ? null : bankaUuidParam,
                ["baglanti_evrak_no"] = GetRowStr(sip, "siparis_no"),
                ["aciklama"] = sip.TryGetValue("aciklama", out var ac) ? ac : "",
                ["mali_yil"] = GetValidYearOrNull(sip, "mali_yil") ?? GetActiveMaliYilOrNullLocked() ?? DateTime.Now.Year
            };

            var linePayloads = sipDetaylar.Select(sd => new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase)
            {
                ["uuid"] = Guid.NewGuid().ToString(),
                ["stok_id"] = sd.TryGetValue("stok_id", out var stid) ? stid : null,
                ["stok_uuid"] = sd.TryGetValue("stok_uuid", out var stu) ? stu : null,
                ["stok_kodu"] = GetRowStr(sd, "stok_kodu"),
                ["stok_adi"] = GetRowStr(sd, "stok_adi"),
                ["miktar"] = GetRowDecimal(sd, "miktar"),
                ["birim"] = GetRowStr(sd, "birim") is { Length: > 0 } br ? br : "Adet",
                ["birim_fiyat"] = GetRowDecimal(sd, "birim_fiyat"),
                ["iskonto_orani"] = GetRowDecimal(sd, "iskonto_orani"),
                ["iskonto_tutari"] = GetRowDecimal(sd, "iskonto_tutari"),
                ["kdv_orani"] = GetRowDecimal(sd, "kdv_orani"),
                ["kdv_tutari"] = GetRowDecimal(sd, "kdv_tutari"),
                ["toplam_tutar"] = GetRowDecimal(sd, "toplam_tutar", "tutar"),
                ["aciklama"] = GetRowStr(sd, "aciklama")
            }).ToList();

            var invoicePayloadEl = ToJsonElement(new
            {
                p_payload = new
                {
                    tenant_id = CurrentTenantId,
                    fatura = fatDict,
                    detaylar = linePayloads
                }
            });

            var invRes = HandleSaveInvoiceAtomic(invoicePayloadEl);
            if (!invRes.TryGetProperty("success", out var succEl) || succEl.ValueKind != JsonValueKind.True)
                return Task.FromResult(invRes);

            lock (_lock)
            {
                if (_tables.TryGetValue("siparisler", out var sList))
                {
                    var orig = sList.FirstOrDefault(r => GetRowInt(r, "id") == resolvedSipId);
                    if (orig != null)
                    {
                        orig["durum"] = "Faturalandı";
                        orig["donusen_evrak_no"] = finalFatNo;
                        orig["donusen_evrak_turu"] = "Fatura";
                        orig["updated_at"] = DateTime.UtcNow.ToString("o");
                    }
                }
            }

            return Task.FromResult(invRes);
        }

        if (functionName == "save_cek_senet_transaction_atomic")
        {
            return Task.FromResult(HandleApiSaveFinancialTransaction(root));
        }

        if (functionName == "save_stok_sayim_atomic")
        {
            var payloadEl = root.TryGetProperty("p_payload", out var pe) ? pe : root;
            var fisDict = ExtractDict(payloadEl, "fis");
            EnsureValidMaliYilOnPayload("stok_sayim_fisileri", fisDict);
            var savedFis = UpsertByIdOrInsert("stok_sayim_fisileri", fisDict);
            int fisId = Convert.ToInt32(savedFis["id"]);
            string fisNo = GetRowStr(savedFis, "fis_no");
            int fisMaliYil = GetValidYearOrNull(savedFis, "mali_yil") ?? GetActiveMaliYilOrNullLocked() ?? DateTime.Now.Year;
            bool isApplied = GetRowBool(fisDict, "is_applied");

            SoftDeleteByForeignKey("stok_sayim_detaylari", "fis_id", fisId);
            if (isApplied && !string.IsNullOrWhiteSpace(fisNo))
            {
                lock (_lock)
                {
                    if (_tables.TryGetValue("stok_hareketler", out var shList))
                    {
                        var now = DateTime.UtcNow.ToString("o");
                        foreach (var sh in shList.Where(x => !IsRowDeleted(x) &&
                                 RowMatchesCurrentTenant(x) &&
                                 string.Equals(GetRowStr(x, "islem_turu"), "Stok Sayım", StringComparison.OrdinalIgnoreCase) &&
                                 string.Equals(GetRowStr(x, "evrak_no"), fisNo, StringComparison.OrdinalIgnoreCase)))
                        {
                            sh["is_deleted"] = true;
                            sh["deleted_at"] = now;
                            sh["updated_at"] = now;
                        }
                        RecalculateAllBalancesLocked();
                    }
                }
            }

            if (payloadEl.TryGetProperty("detaylar", out var detaylarEl) && detaylarEl.ValueKind == JsonValueKind.Array)
            {
                foreach (var item in detaylarEl.EnumerateArray())
                {
                    var d = JsonElementToDict(item);
                    d["fis_id"] = fisId;
                    d["fisi_id"] = fisId;
                    SeedRow("stok_sayim_detaylari", d);

                    if (isApplied)
                    {
                        int stokId = GetRowInt(d, "stok_id");
                        string stokUuid = GetRowStr(d, "stok_uuid");
                        decimal sayilan = GetRowDecimal(d, "sayilan_miktar");
                        if (stokId > 0 || !string.IsNullOrWhiteSpace(stokUuid))
                        {
                            lock (_lock)
                            {
                                var stok = _tables.TryGetValue("stoklar", out var stoklar)
                                    ? stoklar.FirstOrDefault(s => !IsRowDeleted(s) && RowMatchesCurrentTenant(s) &&
                                        ((stokId > 0 && GetRowInt(s, "id") == stokId) ||
                                         (!string.IsNullOrWhiteSpace(stokUuid) && string.Equals(GetRowStr(s, "uuid"), stokUuid, StringComparison.OrdinalIgnoreCase))))
                                    : null;
                                if (stok != null)
                                {
                                    int rStokId = GetRowInt(stok, "id");
                                    string rStokUuid = GetRowStr(stok, "uuid");
                                    decimal currentMiktar = GetRowDecimal(stok, "miktar", "mevcut_miktar", "stok_miktari");
                                    decimal fark = sayilan - currentMiktar;
                                    if (fark != 0m)
                                    {
                                        SeedRow("stok_hareketler", new Dictionary<string, object?>
                                        {
                                            ["stok_id"] = rStokId,
                                            ["stok_uuid"] = rStokUuid,
                                            ["stok_kodu"] = GetRowStr(stok, "stok_kodu", "kod"),
                                            ["stok_adi"] = GetRowStr(stok, "stok_adi", "ad"),
                                            ["evrak_no"] = fisNo,
                                            ["belge_no"] = fisNo,
                                            ["islem_turu"] = "Stok Sayım",
                                            ["hareket_turu"] = fark > 0 ? "Giriş" : "Çıkış",
                                            ["hareket_tipi"] = fark > 0 ? "Giriş" : "Çıkış",
                                            ["miktar"] = Math.Abs(fark),
                                            ["giren"] = fark > 0 ? fark : 0m,
                                            ["cikan"] = fark < 0 ? Math.Abs(fark) : 0m,
                                            ["tarih"] = DateTime.UtcNow.ToString("o"),
                                            ["mali_yil"] = fisMaliYil,
                                            ["aciklama"] = $"Stok Sayım Farkı ({fisNo})"
                                        });
                                        RecalculateAllBalancesLocked();
                                    }
                                }
                            }
                        }
                    }
                }
            }

            return Task.FromResult(ToJsonElement(new { success = true, id = fisId }));
        }

        if (functionName == "api_save_financial_transaction")
        {
            return Task.FromResult(HandleApiSaveFinancialTransaction(root));
        }

        if (functionName == "api_delete_financial_transaction")
        {
            return Task.FromResult(HandleDeleteFinancialTransaction(root));
        }

        if (functionName == "merge_cari_atomic")
        {
            int srcId = root.TryGetProperty("p_source_id", out var s) && s.ValueKind == JsonValueKind.Number ? s.GetInt32() : 0;
            int dstId = root.TryGetProperty("p_target_id", out var t) && t.ValueKind == JsonValueKind.Number ? t.GetInt32() : 0;
            if (srcId <= 0 || dstId <= 0 || srcId == dstId)
                return Task.FromResult(ToJsonElement(new { success = false, message = "Geçersiz cari ID." }));

            lock (_lock)
            {
                if (!_tables.TryGetValue("cariler", out var cariler))
                    return Task.FromResult(ToJsonElement(new { success = false, message = "Cari tablosu boş." }));
                var src = cariler.FirstOrDefault(c => !IsRowDeleted(c) && GetRowInt(c, "id") == srcId);
                var dst = cariler.FirstOrDefault(c => !IsRowDeleted(c) && GetRowInt(c, "id") == dstId);
                if (src == null || dst == null)
                    return Task.FromResult(ToJsonElement(new { success = false, message = "Kaynak veya hedef cari bulunamadı." }));

                string dstUuid = GetRowStr(dst, "uuid");
                string dstUnvan = GetRowStr(dst, "unvan");

                foreach (var tbl in new[] { "cari_hareketler", "faturalar", "siparisler", "teklifler", "kasa_hareketler", "banka_hareketler", "cekler", "senetler", "kredi_karti_islemler", "eft_islemler" })
                {
                    if (!_tables.TryGetValue(tbl, out var rows)) continue;
                    foreach (var row in rows)
                    {
                        if (GetRowInt(row, "cari_id") == srcId)
                        {
                            row["cari_id"] = dstId;
                            if (!string.IsNullOrWhiteSpace(dstUuid)) row["cari_uuid"] = dstUuid;
                            if (row.ContainsKey("cari_unvan")) row["cari_unvan"] = dstUnvan;
                        }
                        if (GetRowInt(row, "musteri_id") == srcId)
                        {
                            row["musteri_id"] = dstId;
                            if (row.ContainsKey("musteri_unvan")) row["musteri_unvan"] = dstUnvan;
                        }
                    }
                }

                dst["devir_borc"] = GetRowDecimal(dst, "devir_borc") + GetRowDecimal(src, "devir_borc");
                dst["devir_alacak"] = GetRowDecimal(dst, "devir_alacak") + GetRowDecimal(src, "devir_alacak");

                src["is_deleted"] = true;
                src["deleted_at"] = DateTime.UtcNow.ToString("o");
                RecalculateAllBalancesLocked();
            }
            return Task.FromResult(ToJsonElement(new { success = true }));
        }

        if (functionName == "merge_stok_atomic")
        {
            int srcId = root.TryGetProperty("p_source_id", out var s) && s.ValueKind == JsonValueKind.Number ? s.GetInt32() : 0;
            int dstId = root.TryGetProperty("p_target_id", out var t) && t.ValueKind == JsonValueKind.Number ? t.GetInt32() : 0;
            if (srcId <= 0 || dstId <= 0 || srcId == dstId)
                return Task.FromResult(ToJsonElement(new { success = false, message = "Geçersiz stok ID." }));

            lock (_lock)
            {
                if (!_tables.TryGetValue("stoklar", out var stoklar))
                    return Task.FromResult(ToJsonElement(new { success = false, message = "Stok tablosu boş." }));
                var src = stoklar.FirstOrDefault(x => !IsRowDeleted(x) && GetRowInt(x, "id") == srcId);
                var dst = stoklar.FirstOrDefault(x => !IsRowDeleted(x) && GetRowInt(x, "id") == dstId);
                if (src == null || dst == null)
                    return Task.FromResult(ToJsonElement(new { success = false, message = "Kaynak veya hedef stok bulunamadı." }));

                string dstUuid = GetRowStr(dst, "uuid");
                string dstKod = GetRowStr(dst, "stok_kodu");
                string dstAd = GetRowStr(dst, "stok_adi");

                foreach (var tbl in new[] { "stok_hareketler", "fatura_detaylar", "siparis_detaylar", "teklif_detaylar", "stok_sayim_detaylari" })
                {
                    if (!_tables.TryGetValue(tbl, out var rows)) continue;
                    foreach (var row in rows)
                    {
                        if (GetRowInt(row, "stok_id") == srcId)
                        {
                            row["stok_id"] = dstId;
                            if (!string.IsNullOrWhiteSpace(dstUuid)) row["stok_uuid"] = dstUuid;
                            if (row.ContainsKey("stok_kodu")) row["stok_kodu"] = dstKod;
                            if (row.ContainsKey("stok_adi")) row["stok_adi"] = dstAd;
                        }
                    }
                }

                decimal srcBase = _stokOpeningBaselines.TryGetValue(srcId, out var sb) ? sb : 0m;
                decimal dstBase = _stokOpeningBaselines.TryGetValue(dstId, out var db) ? db : 0m;
                _stokOpeningBaselines[dstId] = dstBase + srcBase;
                src["is_deleted"] = true;
                src["deleted_at"] = DateTime.UtcNow.ToString("o");
                RecalculateAllBalancesLocked();
            }
            return Task.FromResult(ToJsonElement(new { success = true }));
        }

        if (functionName == "rollover_fiscal_year_atomic")
        {
            int srcYear = root.TryGetProperty("p_source_year", out var sy) && sy.ValueKind == JsonValueKind.Number ? sy.GetInt32() : DateTime.Now.Year;
            int dstYear = root.TryGetProperty("p_target_year", out var ty) && ty.ValueKind == JsonValueKind.Number ? ty.GetInt32() : srcYear + 1;
            if (srcYear == dstYear)
                return Task.FromResult(ToJsonElement(new { success = false, message = "Kaynak ve hedef mali yıl geçerli değil." }));

            bool carryCari = true, carryKasaBanka = true, carryStok = true, closeSource = false, excludeZero = true;
            if (root.TryGetProperty("p_options", out var opts) && opts.ValueKind == JsonValueKind.Object)
            {
                if (opts.TryGetProperty("carry_cari_balances", out var cc)) carryCari = cc.ValueKind == JsonValueKind.True;
                else if (opts.TryGetProperty("transfer_cari_balances", out var tc)) carryCari = tc.ValueKind == JsonValueKind.True;

                if (opts.TryGetProperty("carry_kasa_banka_balances", out var ck)) carryKasaBanka = ck.ValueKind == JsonValueKind.True;
                else if (opts.TryGetProperty("transfer_kasa_banka_balances", out var tk)) carryKasaBanka = tk.ValueKind == JsonValueKind.True;

                if (opts.TryGetProperty("carry_stok_balances", out var cs)) carryStok = cs.ValueKind == JsonValueKind.True;
                else if (opts.TryGetProperty("transfer_stok_balances", out var ts)) carryStok = ts.ValueKind == JsonValueKind.True;

                if (opts.TryGetProperty("close_source_year", out var csy)) closeSource = csy.ValueKind == JsonValueKind.True;
                if (opts.TryGetProperty("exclude_zero_balances", out var ezb)) excludeZero = ezb.ValueKind == JsonValueKind.True;
            }

            string refTag = $"YIL_DEVIR_{dstYear}";
            string evrakTag = $"YIL-DEVIR-{dstYear}";
            string devirDate = new DateTime(dstYear, 1, 1, 0, 0, 0, DateTimeKind.Utc).ToString("o");
            int cariCount = 0, kasaCount = 0, bankaCount = 0, stokCount = 0;

            lock (_lock)
            {
                var yillar = _tables.GetOrAdd("mali_yillar", _ => new List<Dictionary<string, object?>>());
                foreach (var y in yillar.Where(y => !IsRowDeleted(y) && RowMatchesCurrentTenant(y) && GetRowInt(y, "yil") != dstYear))
                {
                    y["is_active"] = false;
                    y["updated_at"] = DateTime.UtcNow.ToString("o");
                }

                var existingTarget = yillar.FirstOrDefault(y => RowMatchesCurrentTenant(y) && GetRowInt(y, "yil") == dstYear);
                if (existingTarget != null)
                {
                    existingTarget["is_active"] = true;
                    existingTarget["is_deleted"] = false;
                    existingTarget["deleted_at"] = null;
                    existingTarget["is_closed"] = false;
                    existingTarget["updated_at"] = DateTime.UtcNow.ToString("o");
                }
                else
                {
                    SeedRow("mali_yillar", new Dictionary<string, object?>
                    {
                        ["yil"] = dstYear,
                        ["aciklama"] = $"{dstYear} Mali Yılı",
                        ["is_active"] = true,
                        ["is_closed"] = false
                    });
                }

                if (closeSource)
                {
                    var srcYilRow = yillar.FirstOrDefault(y => RowMatchesCurrentTenant(y) && GetRowInt(y, "yil") == srcYear);
                    if (srcYilRow != null)
                    {
                        srcYilRow["is_closed"] = true;
                        srcYilRow["updated_at"] = DateTime.UtcNow.ToString("o");
                    }
                }

                if (carryCari && _tables.TryGetValue("cariler", out var cariler))
                {
                    var cariHar = _tables.TryGetValue("cari_hareketler", out var chList)
                        ? chList.Where(h => !IsRowDeleted(h) && RowMatchesCurrentTenant(h) && !IsYearRolloverRow(h) && GetRowYear(h) <= srcYear).ToList()
                        : new List<Dictionary<string, object?>>();

                    foreach (var c in cariler.Where(r => !IsRowDeleted(r) && RowMatchesCurrentTenant(r)))
                    {
                        int cid = GetRowInt(c, "id");
                        string cUuid = GetRowStr(c, "uuid");
                        var rows = cariHar.Where(h => GetRowInt(h, "cari_id") == cid || (!string.IsNullOrEmpty(cUuid) && string.Equals(GetRowStr(h, "cari_uuid"), cUuid, StringComparison.OrdinalIgnoreCase))).ToList();
                        decimal borc = rows.Sum(h => GetRowDecimal(h, "borc")) + GetRowDecimal(c, "devir_borc");
                        decimal alacak = rows.Sum(h => GetRowDecimal(h, "alacak")) + GetRowDecimal(c, "devir_alacak");
                        decimal netBakiye = borc - alacak;
                        if (excludeZero && Math.Abs(netBakiye) <= 0.001m) continue;

                        string keyId = !string.IsNullOrEmpty(cUuid) ? cUuid : cid.ToString(CultureInfo.InvariantCulture);
                        string detUuid = $"yil-devir-cari-{CurrentTenantId}-{keyId}-{dstYear}";
                        UpsertDeterministicRolloverRowLocked("cari_hareketler", detUuid, new Dictionary<string, object?>
                        {
                            ["uuid"] = detUuid,
                            ["cari_id"] = cid,
                            ["cari_uuid"] = cUuid,
                            ["cari_unvan"] = GetRowStr(c, "unvan"),
                            ["evrak_no"] = evrakTag,
                            ["belge_no"] = evrakTag,
                            ["islem_turu"] = "Devir",
                            ["hareket_turu"] = netBakiye >= 0 ? "Borç" : "Alacak",
                            ["borc"] = netBakiye > 0 ? netBakiye : 0m,
                            ["alacak"] = netBakiye < 0 ? Math.Abs(netBakiye) : 0m,
                            ["bakiye"] = Math.Abs(netBakiye),
                            ["aciklama"] = $"{srcYear} Yılından Devir",
                            ["ref_id"] = refTag,
                            ["tarih"] = devirDate,
                            ["mali_yil"] = dstYear
                        });
                        cariCount++;
                    }
                }

                if (carryKasaBanka)
                {
                    if (_tables.TryGetValue("kasalar", out var kasalar))
                    {
                        var kHar = _tables.TryGetValue("kasa_hareketler", out var khList)
                            ? khList.Where(h => !IsRowDeleted(h) && RowMatchesCurrentTenant(h) && !IsYearRolloverRow(h) && GetRowYear(h) <= srcYear).ToList()
                            : new List<Dictionary<string, object?>>();
                        foreach (var k in kasalar.Where(r => !IsRowDeleted(r) && RowMatchesCurrentTenant(r)))
                        {
                            int kid = GetRowInt(k, "id");
                            string kUuid = GetRowStr(k, "uuid");
                            var rows = kHar.Where(h => GetRowInt(h, "kasa_id") == kid || (!string.IsNullOrEmpty(kUuid) && string.Equals(GetRowStr(h, "kasa_uuid"), kUuid, StringComparison.OrdinalIgnoreCase))).ToList();
                            decimal net = GetRowDecimal(k, "acilis_bakiye", "acilis_bakiyesi") + rows.Sum(h => GetRowDecimal(h, "giren", "gelir") - GetRowDecimal(h, "cikan", "gider"));
                            if (excludeZero && Math.Abs(net) <= 0.001m) continue;

                            string keyId = !string.IsNullOrEmpty(kUuid) ? kUuid : kid.ToString(CultureInfo.InvariantCulture);
                            string detUuid = $"yil-devir-kasa-{CurrentTenantId}-{keyId}-{dstYear}";
                            UpsertDeterministicRolloverRowLocked("kasa_hareketler", detUuid, new Dictionary<string, object?>
                            {
                                ["uuid"] = detUuid,
                                ["kasa_id"] = kid,
                                ["kasa_uuid"] = kUuid,
                                ["hesap_id"] = kid.ToString(CultureInfo.InvariantCulture),
                                ["evrak_no"] = evrakTag,
                                ["belge_no"] = evrakTag,
                                ["islem_turu"] = "Devir",
                                ["hareket_turu"] = net >= 0 ? "Giriş" : "Çıkış",
                                ["giren"] = net >= 0 ? net : 0m,
                                ["cikan"] = net < 0 ? Math.Abs(net) : 0m,
                                ["tutar"] = Math.Abs(net),
                                ["aciklama"] = $"{srcYear} Yılından Kasa Devri",
                                ["ref_id"] = refTag,
                                ["tarih"] = devirDate,
                                ["mali_yil"] = dstYear
                            });
                            kasaCount++;
                        }
                    }

                    if (_tables.TryGetValue("bankalar", out var bankalar))
                    {
                        var bHar = _tables.TryGetValue("banka_hareketler", out var bhList)
                            ? bhList.Where(h => !IsRowDeleted(h) && RowMatchesCurrentTenant(h) && !IsYearRolloverRow(h) && GetRowYear(h) <= srcYear).ToList()
                            : new List<Dictionary<string, object?>>();
                        foreach (var b in bankalar.Where(r => !IsRowDeleted(r) && RowMatchesCurrentTenant(r)))
                        {
                            int bid = GetRowInt(b, "id");
                            string bUuid = GetRowStr(b, "uuid");
                            var rows = bHar.Where(h => GetRowInt(h, "banka_id") == bid || (!string.IsNullOrEmpty(bUuid) && string.Equals(GetRowStr(h, "banka_uuid"), bUuid, StringComparison.OrdinalIgnoreCase))).ToList();
                            decimal net = GetRowDecimal(b, "acilis_bakiye", "acilis_bakiyesi") + rows.Sum(h => GetRowDecimal(h, "giren", "yatan", "gelir") - GetRowDecimal(h, "cikan", "ceken", "gider"));
                            if (excludeZero && Math.Abs(net) <= 0.001m) continue;

                            string keyId = !string.IsNullOrEmpty(bUuid) ? bUuid : bid.ToString(CultureInfo.InvariantCulture);
                            string detUuid = $"yil-devir-banka-{CurrentTenantId}-{keyId}-{dstYear}";
                            UpsertDeterministicRolloverRowLocked("banka_hareketler", detUuid, new Dictionary<string, object?>
                            {
                                ["uuid"] = detUuid,
                                ["banka_id"] = bid,
                                ["banka_uuid"] = bUuid,
                                ["evrak_no"] = evrakTag,
                                ["belge_no"] = evrakTag,
                                ["islem_turu"] = "Devir",
                                ["hareket_turu"] = net >= 0 ? "Giriş" : "Çıkış",
                                ["giren"] = net >= 0 ? net : 0m,
                                ["cikan"] = net < 0 ? Math.Abs(net) : 0m,
                                ["tutar"] = Math.Abs(net),
                                ["aciklama"] = $"{srcYear} Yılından Banka Devri",
                                ["ref_id"] = refTag,
                                ["tarih"] = devirDate,
                                ["mali_yil"] = dstYear
                            });
                            bankaCount++;
                        }
                    }
                }

                if (carryStok && _tables.TryGetValue("stoklar", out var stoklar))
                {
                    var sHar = _tables.TryGetValue("stok_hareketler", out var shList)
                        ? shList.Where(h => !IsRowDeleted(h) && RowMatchesCurrentTenant(h) && !IsYearRolloverRow(h) && GetRowYear(h) <= srcYear).ToList()
                        : new List<Dictionary<string, object?>>();
                    foreach (var s in stoklar.Where(r => !IsRowDeleted(r) && RowMatchesCurrentTenant(r)))
                    {
                        int sid = GetRowInt(s, "id");
                        string sUuid = GetRowStr(s, "uuid");
                        decimal baseline = _stokOpeningBaselines.TryGetValue(sid, out var sb) ? sb : 0m;
                        decimal movNet = sHar
                            .Where(h => GetRowInt(h, "stok_id") == sid || (!string.IsNullOrEmpty(sUuid) && string.Equals(GetRowStr(h, "stok_uuid"), sUuid, StringComparison.OrdinalIgnoreCase)))
                            .Sum(ComputeStokHareketDelta);
                        decimal netMiktar = baseline + movNet;
                        if (excludeZero && Math.Abs(netMiktar) <= 0.0001m) continue;

                        string keyId = !string.IsNullOrEmpty(sUuid) ? sUuid : sid.ToString(CultureInfo.InvariantCulture);
                        string detUuid = $"yil-devir-stok-{CurrentTenantId}-{keyId}-{dstYear}";
                        UpsertDeterministicRolloverRowLocked("stok_hareketler", detUuid, new Dictionary<string, object?>
                        {
                            ["uuid"] = detUuid,
                            ["stok_id"] = sid,
                            ["stok_uuid"] = sUuid,
                            ["stok_kodu"] = GetRowStr(s, "stok_kodu", "kod"),
                            ["stok_adi"] = GetRowStr(s, "stok_adi", "ad"),
                            ["evrak_no"] = evrakTag,
                            ["belge_no"] = evrakTag,
                            ["islem_turu"] = "Devir",
                            ["hareket_turu"] = "Devir",
                            ["hareket_tipi"] = netMiktar >= 0 ? "Giriş" : "Çıkış",
                            ["miktar"] = Math.Abs(netMiktar),
                            ["giren"] = netMiktar >= 0 ? netMiktar : 0m,
                            ["cikan"] = netMiktar < 0 ? Math.Abs(netMiktar) : 0m,
                            ["birim"] = GetRowStr(s, "birim") is { Length: > 0 } br ? br : "Adet",
                            ["aciklama"] = $"{srcYear} Yılından Stok Devri",
                            ["tarih"] = devirDate,
                            ["mali_yil"] = dstYear
                        });
                        stokCount++;
                    }
                }
            }

            return Task.FromResult(ToJsonElement(new
            {
                success = true,
                source_year = srcYear,
                target_year = dstYear,
                message = $"{srcYear} -> {dstYear} devri tamamlandı.",
                cari_transferred = cariCount,
                kasa_transferred = kasaCount,
                banka_transferred = bankaCount,
                stok_transferred = stokCount
            }));
        }

        if (functionName == "auto_repair_system_integrity")
        {
            lock (_lock)
            {
                SoftDeleteOrphanFaturaDetaylarLocked();
                RecalculateAllBalancesLocked();
            }
            return Task.FromResult(ToJsonElement(new { success = true, status_message = "Sistem bakiye ve bütünlük onarımı tamamlandı." }));
        }

        if (functionName == "verify_schema_health")
        {
            return Task.FromResult(ToJsonElement(new { success = true, healthy = true }));
        }

        if (functionName == "factory_reset_tenant_atomic")
        {
            lock (_lock)
            {
                foreach (var kv in _tables)
                {
                    if (kv.Key.Equals("kullanicilar", StringComparison.OrdinalIgnoreCase) ||
                        kv.Key.Equals("mali_yillar", StringComparison.OrdinalIgnoreCase))
                        continue;
                    kv.Value.Clear();
                }
                _stokOpeningBaselines.Clear();
            }
            return Task.FromResult(ToJsonElement(new { success = true }));
        }

        if (functionName == "get_city_profit_stats")
        {
            int curYear = root.TryGetProperty("p_mali_yil", out var yEl) && yEl.ValueKind == JsonValueKind.Number && yEl.GetInt32() > 0
                ? yEl.GetInt32()
                : DateTime.Now.Year;
            var cityMap = new Dictionary<string, (decimal Satis, decimal Alis, int Count)>(StringComparer.OrdinalIgnoreCase);
            lock (_lock)
            {
                var activeCariler = GetActiveRows("cariler", false);
                var byId = activeCariler.Where(c => GetRowInt(c, "id") > 0)
                    .GroupBy(c => GetRowInt(c, "id"))
                    .ToDictionary(g => g.Key, g => GetRowStr(g.First(), "il", "sehir") is { Length: > 0 } il ? il : "Belirtilmemiş");
                var byUuid = activeCariler.Where(c => !string.IsNullOrWhiteSpace(GetRowStr(c, "uuid")))
                    .GroupBy(c => GetRowStr(c, "uuid"), StringComparer.OrdinalIgnoreCase)
                    .ToDictionary(g => g.Key, g => GetRowStr(g.First(), "il", "sehir") is { Length: > 0 } il ? il : "Belirtilmemiş", StringComparer.OrdinalIgnoreCase);

                var faturalar = GetActiveRows("faturalar", false);
                foreach (var f in faturalar)
                {
                    if (GetRowBool(f, "iptal_mi")) continue;
                    if (GetRowYear(f) != curYear) continue;

                    string cUuid = GetRowStr(f, "cari_uuid");
                    int cid = GetRowInt(f, "cari_id");
                    string city = (!string.IsNullOrWhiteSpace(cUuid) && byUuid.TryGetValue(cUuid, out var ilByUuid))
                        ? ilByUuid
                        : (byId.TryGetValue(cid, out var ilById) ? ilById : "Belirtilmemiş");

                    string tur = GetRowStr(f, "fatura_turu", "tur");
                    bool isIade = ContainsIgnoreCaseTr(tur, "iade");
                    decimal total = GetRowDecimal(f, "genel_toplam");
                    var cur = cityMap.TryGetValue(city, out var existing) ? existing : (Satis: 0m, Alis: 0m, Count: 0);
                    decimal addSatis = 0m, addAlis = 0m;
                    if (!isIade)
                    {
                        if (ContainsIgnoreCaseTr(tur, "sat") || ContainsIgnoreCaseTr(tur, "perakende"))
                            addSatis = total;
                        else if (ContainsIgnoreCaseTr(tur, "al"))
                            addAlis = total;
                    }
                    cityMap[city] = (cur.Satis + addSatis, cur.Alis + addAlis, cur.Count + 1);
                }
            }
            var result = cityMap
                .OrderByDescending(kv => kv.Value.Satis)
                .Take(50)
                .Select(kv => new
                {
                    sehir = kv.Key,
                    satis_toplam = kv.Value.Satis,
                    alis_toplam = kv.Value.Alis,
                    fatura_sayisi = kv.Value.Count
                }).ToList();
            return Task.FromResult(ToJsonElement(result));
        }

        if (functionName == "get_dashboard_stats")
        {
            decimal alacak = 0m, borc = 0m, kasaTop = 0m, bankaTop = 0m, buAySatis = 0m, buAyAlis = 0m;
            int kritik = 0;
            int curYear = root.TryGetProperty("p_mali_yil", out var yEl) && yEl.ValueKind == JsonValueKind.Number && yEl.GetInt32() > 0
                ? yEl.GetInt32()
                : DateTime.Now.Year;
            int curMonth = DateTime.Now.Month;

            lock (_lock)
            {
                foreach (var c in GetActiveRows("cariler", false))
                {
                    decimal bak = GetRowDecimal(c, "bakiye");
                    if (bak > 0) alacak += bak;
                    else if (bak < 0) borc += Math.Abs(bak);
                }
                foreach (var k in GetActiveRows("kasalar", false))
                    kasaTop += GetRowDecimal(k, "guncel_bakiye", "bakiye");
                foreach (var b in GetActiveRows("bankalar", false))
                    bankaTop += GetRowDecimal(b, "guncel_bakiye", "bakiye");
                foreach (var s in GetActiveRows("stoklar", false))
                {
                    decimal minS = GetRowDecimal(s, "min_seviye");
                    decimal mik = GetRowDecimal(s, "miktar");
                    if (minS > 0 && mik <= minS) kritik++;
                }
                foreach (var f in GetActiveRows("faturalar", false))
                {
                    if (f.TryGetValue("iptal_mi", out var im) && im is bool b && b) continue;
                    if (!TryToDateTime(f.TryGetValue("tarih", out var tv) ? tv : null, out var dt)) continue;
                    if (dt.Year != curYear || dt.Month != curMonth) continue;
                    string tur = GetRowStr(f, "fatura_turu", "tur");
                    if (tur.Contains("İade", StringComparison.OrdinalIgnoreCase) || tur.Contains("Iade", StringComparison.OrdinalIgnoreCase))
                        continue;
                    if (tur.Contains("Satış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Satis", StringComparison.OrdinalIgnoreCase))
                        buAySatis += GetRowDecimal(f, "genel_toplam");
                    else if (tur.Contains("Alış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Alis", StringComparison.OrdinalIgnoreCase))
                        buAyAlis += GetRowDecimal(f, "genel_toplam");
                }
            }

            return Task.FromResult(ToJsonElement(new
            {
                toplam_alacak = alacak,
                toplam_borc = borc,
                toplam_kasa = kasaTop,
                toplam_banka = bankaTop,
                bu_ay_satis = buAySatis,
                bu_ay_alis = buAyAlis,
                kritik_stok_sayisi = kritik
            }));
        }

        if (functionName == "get_finance_trend")
        {
            int curYear = root.TryGetProperty("p_mali_yil", out var yEl) && yEl.ValueKind == JsonValueKind.Number && yEl.GetInt32() > 0
                ? yEl.GetInt32()
                : DateTime.Now.Year;
            var months = new List<object>();
            lock (_lock)
            {
                var faturalar = GetActiveRows("faturalar", false);
                var kasaHar = GetActiveRows("kasa_hareketler", false);
                var bankaHar = GetActiveRows("banka_hareketler", false);

                for (int m = 1; m <= 12; m++)
                {
                    decimal gelir = 0m, gider = 0m, nakitGiris = 0m, nakitCikis = 0m;
                    foreach (var f in faturalar)
                    {
                        if (GetRowBool(f, "iptal_mi")) continue;
                        if (!TryToDateTime(f.TryGetValue("tarih", out var tv) ? tv : null, out var dt)) continue;
                        if (GetRowYear(f) != curYear || dt.Month != m) continue;
                        string tur = GetRowStr(f, "fatura_turu", "tur");
                        if (ContainsIgnoreCaseTr(tur, "iade")) continue;
                        if (ContainsIgnoreCaseTr(tur, "sat") || ContainsIgnoreCaseTr(tur, "perakende"))
                            gelir += GetRowDecimal(f, "genel_toplam");
                        else if (ContainsIgnoreCaseTr(tur, "al"))
                            gider += GetRowDecimal(f, "genel_toplam");
                    }
                    foreach (var kh in kasaHar)
                    {
                        if (IsYearRolloverRow(kh)) continue;
                        if (!TryToDateTime(kh.TryGetValue("tarih", out var tv) ? tv : null, out var dt)) continue;
                        if (GetRowYear(kh) != curYear || dt.Month != m) continue;
                        nakitGiris += GetRowDecimal(kh, "giren", "gelir");
                        nakitCikis += GetRowDecimal(kh, "cikan", "gider");
                    }
                    foreach (var bh in bankaHar)
                    {
                        if (IsYearRolloverRow(bh)) continue;
                        if (!TryToDateTime(bh.TryGetValue("tarih", out var tv) ? tv : null, out var dt)) continue;
                        if (GetRowYear(bh) != curYear || dt.Month != m) continue;
                        nakitGiris += GetRowDecimal(bh, "giren", "yatan", "gelir");
                        nakitCikis += GetRowDecimal(bh, "cikan", "ceken", "gider");
                    }
                    months.Add(new { ay = m, gelir, gider, nakit_giris = nakitGiris, nakit_cikis = nakitCikis });
                }
            }
            return Task.FromResult(ToJsonElement(months));
        }

        return Task.FromResult(ToJsonElement(new { success = true }));
    }

    private JsonElement HandleApiSaveFinancialTransaction(JsonElement root)
    {
        var payloadEl = root.TryGetProperty("payload", out var pe1) ? pe1
                      : (root.TryGetProperty("p_payload", out var pe2) ? pe2 : root);

        string refId = "";
        if (payloadEl.ValueKind == JsonValueKind.Object)
        {
            if (payloadEl.TryGetProperty("p_ref_id", out var r1) && r1.ValueKind == JsonValueKind.String) refId = r1.GetString() ?? "";
            else if (payloadEl.TryGetProperty("ref_id", out var r2) && r2.ValueKind == JsonValueKind.String) refId = r2.GetString() ?? "";
        }
        if (string.IsNullOrWhiteSpace(refId)) refId = $"FIN-{Guid.NewGuid():N}"[..16];

        var cariHareketIds = new List<int>();
        var kasaHareketIds = new List<int>();
        var bankaHareketIds = new List<int>();
        var kkIds = new List<int>();
        var eftIds = new List<int>();
        var cekIds = new List<int>();
        var senetIds = new List<int>();
        var uuids = new List<string>();

        lock (_lock)
        {
            if (payloadEl.ValueKind == JsonValueKind.Object)
            {
                var deletedUuids = new List<string>();
                if (payloadEl.TryGetProperty("p_deleted_uuids", out var delArr1) && delArr1.ValueKind == JsonValueKind.Array)
                    deletedUuids.AddRange(delArr1.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString()!));
                if (payloadEl.TryGetProperty("deleted_uuids", out var delArr2) && delArr2.ValueKind == JsonValueKind.Array)
                    deletedUuids.AddRange(delArr2.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString()!));

                if (deletedUuids.Count > 0)
                    SoftDeleteByUuidsAcrossFinancialTables(deletedUuids);

                void UpsertSubObj(string table, string prop1, string? prop2, List<int> idsTarget)
                {
                    JsonElement subEl = default;
                    bool found = payloadEl.TryGetProperty(prop1, out subEl) && subEl.ValueKind == JsonValueKind.Object;
                    if (!found && !string.IsNullOrEmpty(prop2))
                        found = payloadEl.TryGetProperty(prop2, out subEl) && subEl.ValueKind == JsonValueKind.Object;
                    if (!found) return;

                    var dict = JsonElementToDict(subEl);
                    dict["is_deleted"] = false;
                    dict["deleted_at"] = null;
                    if (!dict.ContainsKey("ref_id") && (table is "cari_hareketler" or "kasa_hareketler" or "banka_hareketler" or "kredi_karti_islemler" or "eft_islemler" or "cekler" or "senetler"))
                        dict["ref_id"] = refId;
                    if (!GetValidYearOrNull(dict, "mali_yil").HasValue)
                    {
                        dict["mali_yil"] = GetActiveMaliYilOrNullLocked()
                            ?? (dict.TryGetValue("tarih", out var tVal) && TryToDateTime(UnwrapValue(tVal), out var tDt) && tDt.Year >= 2000 && tDt.Year <= 2100 ? tDt.Year : (int?)null)
                            ?? DateTime.Now.Year;
                    }

                    var saved = UpsertByIdOrUuidOrInsert(table, dict);
                    int savedId = GetRowInt(saved, "id");
                    if (savedId > 0) idsTarget.Add(savedId);
                    var savedUuid = GetRowStr(saved, "uuid");
                    if (!string.IsNullOrWhiteSpace(savedUuid)) uuids.Add(savedUuid);
                }

                UpsertSubObj("cari_hareketler", "p_cari_hareket", "cari_hareket", cariHareketIds);
                UpsertSubObj("cari_hareketler", "p_supplier_hareket", "supplier_hareket", cariHareketIds);
                UpsertSubObj("kasa_hareketler", "p_kasa_hareket", "kasa_hareket", kasaHareketIds);
                UpsertSubObj("kasa_hareketler", "p_supplier_kasa_hareket", "supplier_kasa_hareket", kasaHareketIds);
                UpsertSubObj("banka_hareketler", "p_banka_hareket", "banka_hareket", bankaHareketIds);
                UpsertSubObj("kredi_karti_islemler", "p_kredi_karti", "kredi_karti", kkIds);
                UpsertSubObj("eft_islemler", "p_eft", "eft", eftIds);
                UpsertSubObj("cekler", "p_cek", "cek", cekIds);
                UpsertSubObj("senetler", "p_senet", "senet", senetIds);

                RecalculateAllBalancesLocked();
            }
        }

        return ToJsonElement(new
        {
            success = true,
            ref_id = refId,
            cari_hareket_ids = cariHareketIds,
            kasa_hareket_ids = kasaHareketIds,
            banka_hareket_ids = bankaHareketIds,
            kredi_karti_ids = kkIds,
            eft_ids = eftIds,
            cek_ids = cekIds,
            senet_ids = senetIds,
            uuids,
            message = "Finansal işlem atomik olarak kaydedildi."
        });
    }

    private JsonElement HandleDeleteFinancialTransaction(JsonElement root)
    {
        string refId = root.TryGetProperty("p_ref_id", out var rEl) && rEl.ValueKind == JsonValueKind.String
            ? rEl.GetString() ?? ""
            : "";
        string reqTenant = root.TryGetProperty("p_tenant_id", out var tEl) && tEl.ValueKind == JsonValueKind.String
            ? tEl.GetString() ?? ""
            : "";
        var uuids = new List<string>();
        if (root.TryGetProperty("p_deleted_uuids", out var delArr) && delArr.ValueKind == JsonValueKind.Array)
        {
            uuids.AddRange(delArr.EnumerateArray().Where(x => x.ValueKind == JsonValueKind.String).Select(x => x.GetString()!));
        }

        lock (_lock)
        {
            if (!string.IsNullOrWhiteSpace(refId))
            {
                string trimmedRef = refId.Trim();
                string baseRef = trimmedRef.EndsWith("-SUP", StringComparison.OrdinalIgnoreCase)
                    ? trimmedRef[..^4]
                    : trimmedRef;
                string supRef = baseRef + "-SUP";

                var now = DateTime.UtcNow.ToString("o");
                foreach (var tbl in new[] { "cari_hareketler", "kasa_hareketler", "banka_hareketler", "kredi_karti_islemler", "eft_islemler", "cekler", "senetler" })
                {
                    if (_tables.TryGetValue(tbl, out var list))
                    {
                        foreach (var row in list.Where(r => !IsRowDeleted(r) &&
                            (string.IsNullOrWhiteSpace(reqTenant)
                                ? RowMatchesCurrentTenant(r)
                                : string.Equals(GetRowStr(r, "tenant_id"), reqTenant, StringComparison.OrdinalIgnoreCase) || string.IsNullOrWhiteSpace(GetRowStr(r, "tenant_id"))) &&
                            (string.Equals(GetRowStr(r, "ref_id"), baseRef, StringComparison.OrdinalIgnoreCase) ||
                             string.Equals(GetRowStr(r, "ref_id"), supRef, StringComparison.OrdinalIgnoreCase))))
                        {
                            row["is_deleted"] = true;
                            row["deleted_at"] = now;
                            row["updated_at"] = now;
                        }
                    }
                }
            }
            if (uuids.Count > 0)
                SoftDeleteByUuidsAcrossFinancialTables(uuids);
            RecalculateAllBalancesLocked();
        }
        return ToJsonElement(new { success = true });
    }

    private JsonElement HandleSaveInvoiceAtomic(JsonElement root)
    {
        var payloadEl = root.TryGetProperty("p_payload", out var pe) ? pe : root;
        var faturaDict = ExtractDict(payloadEl, "fatura");
        if (faturaDict.Count == 0) faturaDict = ExtractDict(root, "p_fatura");

        int requestedId = GetRowInt(faturaDict, "id");
        string requestedUuid = GetRowStr(faturaDict, "uuid");
        Dictionary<string, object?>? existingFatura = null;

        bool updateCari = GetJsonBool(payloadEl, "update_cari")
            ?? GetJsonBool(root, "p_update_cari")
            ?? GetNullableRowBool(faturaDict, "update_cari")
            ?? true;
        bool updateStok = GetJsonBool(payloadEl, "update_stok")
            ?? GetJsonBool(root, "p_update_stok")
            ?? GetNullableRowBool(faturaDict, "update_stok")
            ?? true;
        bool updateStokPrices = GetJsonBool(payloadEl, "update_stok_prices")
            ?? GetJsonBool(root, "p_update_stok_prices")
            ?? GetNullableRowBool(faturaDict, "update_stok_prices")
            ?? false;

        var stokMoveUuids = new List<string>();
        var cariMoveUuids = new List<string>();
        var kasaMoveUuids = new List<string>();
        var bankaMoveUuids = new List<string>();

        lock (_lock)
        {
            if (_tables.TryGetValue("faturalar", out var fList))
            {
                existingFatura = fList.FirstOrDefault(r => !IsRowDeleted(r) && RowMatchesCurrentTenant(r) &&
                    ((requestedId > 0 && GetRowInt(r, "id") == requestedId) ||
                     (!string.IsNullOrWhiteSpace(requestedUuid) && string.Equals(GetRowStr(r, "uuid"), requestedUuid, StringComparison.OrdinalIgnoreCase))));
            }

            int? explicitMaliYil = GetValidYearOrNull(faturaDict, "mali_yil");
            int? existingMaliYil = existingFatura != null ? GetValidYearOrNull(existingFatura, "mali_yil") : null;

            if (existingFatura != null)
            {
                foreach (var kv in faturaDict)
                {
                    if (kv.Key.Equals("id", StringComparison.OrdinalIgnoreCase)) continue;
                    if (kv.Key.Equals("mali_yil", StringComparison.OrdinalIgnoreCase) && !explicitMaliYil.HasValue) continue;
                    existingFatura[kv.Key] = UnwrapValue(kv.Value);
                }
                existingFatura["is_deleted"] = false;
                existingFatura["deleted_at"] = null;
                existingFatura["updated_at"] = DateTime.UtcNow.ToString("o");
            }

            var saved = existingFatura ?? SeedRow("faturalar", faturaDict);
            int faturaId = GetRowInt(saved, "id");
            string faturaUuid = GetRowStr(saved, "uuid");
            string faturaNo = GetRowStr(saved, "fatura_no");
            string faturaTur = GetRowStr(saved, "fatura_turu", "tur");
            string durum = GetRowStr(saved, "durum");
            bool iptalMi = GetRowBool(saved, "iptal_mi");
            bool isCancel = iptalMi || durum.Contains("iptal", StringComparison.OrdinalIgnoreCase);
            var (stockSign, cariSign) = GetInvoiceSigns(faturaTur);
            bool vCariBorclanir = cariSign > 0;
            bool isIade = ContainsIgnoreCaseTr(faturaTur, "iade");
            bool isAlisTur = ContainsIgnoreCaseTr(faturaTur, "alış") || ContainsIgnoreCaseTr(faturaTur, "alis");
            bool isSatisTur = ContainsIgnoreCaseTr(faturaTur, "sat") || ContainsIgnoreCaseTr(faturaTur, "perakende") || ContainsIgnoreCaseTr(faturaTur, "ihracat") || !isAlisTur;

            object tarihVal = saved.TryGetValue("tarih", out var tv) && tv != null ? tv : DateTime.UtcNow.ToString("o");
            object vadeVal = saved.TryGetValue("vade_tarihi", out var vtv) && vtv != null ? vtv : tarihVal;
            int? tarihYear = TryToDateTime(UnwrapValue(tarihVal), out var parsedTarih) && parsedTarih.Year >= 2000 && parsedTarih.Year <= 2100
                ? parsedTarih.Year
                : null;
            int maliYil = explicitMaliYil
                ?? existingMaliYil
                ?? GetActiveMaliYilOrNullLocked()
                ?? tarihYear
                ?? DateTime.Now.Year;
            saved["mali_yil"] = maliYil;
            string aciklama = GetRowStr(saved, "aciklama");

            // Resolve cari_id / cari_uuid
            int cariId = GetRowInt(saved, "cari_id");
            string cariUuid = GetRowStr(saved, "cari_uuid");
            string cariUnvan = GetRowStr(saved, "cari_unvan");
            if (_tables.TryGetValue("cariler", out var cariler))
            {
                Dictionary<string, object?>? cRow = null;
                if (!string.IsNullOrWhiteSpace(cariUuid))
                    cRow = cariler.FirstOrDefault(c => !IsRowDeleted(c) && RowMatchesCurrentTenant(c) && string.Equals(GetRowStr(c, "uuid"), cariUuid, StringComparison.OrdinalIgnoreCase));
                if (cRow == null && cariId > 0)
                    cRow = cariler.FirstOrDefault(c => !IsRowDeleted(c) && RowMatchesCurrentTenant(c) && GetRowInt(c, "id") == cariId);
                if (cRow != null)
                {
                    cariId = GetRowInt(cRow, "id");
                    cariUuid = GetRowStr(cRow, "uuid");
                    if (string.IsNullOrWhiteSpace(cariUnvan)) cariUnvan = GetRowStr(cRow, "unvan");
                    saved["cari_id"] = cariId;
                    saved["cari_uuid"] = cariUuid;
                }
            }

            // Resolve kasa_id / kasa_uuid & banka_id / banka_uuid
            int kasaId = GetRowInt(saved, "kasa_id");
            string kasaUuid = GetRowStr(saved, "kasa_uuid");
            if (_tables.TryGetValue("kasalar", out var kasalar))
            {
                Dictionary<string, object?>? kRow = null;
                if (!string.IsNullOrWhiteSpace(kasaUuid))
                    kRow = kasalar.FirstOrDefault(k => !IsRowDeleted(k) && RowMatchesCurrentTenant(k) && string.Equals(GetRowStr(k, "uuid"), kasaUuid, StringComparison.OrdinalIgnoreCase));
                if (kRow == null && kasaId > 0)
                    kRow = kasalar.FirstOrDefault(k => !IsRowDeleted(k) && RowMatchesCurrentTenant(k) && GetRowInt(k, "id") == kasaId);
                if (kRow != null)
                {
                    kasaId = GetRowInt(kRow, "id");
                    kasaUuid = GetRowStr(kRow, "uuid");
                    saved["kasa_id"] = kasaId;
                    saved["kasa_uuid"] = kasaUuid;
                }
            }

            int bankaId = GetRowInt(saved, "banka_id");
            string bankaUuid = GetRowStr(saved, "banka_uuid");
            if (_tables.TryGetValue("bankalar", out var bankalar))
            {
                Dictionary<string, object?>? bRow = null;
                if (!string.IsNullOrWhiteSpace(bankaUuid))
                    bRow = bankalar.FirstOrDefault(b => !IsRowDeleted(b) && RowMatchesCurrentTenant(b) && string.Equals(GetRowStr(b, "uuid"), bankaUuid, StringComparison.OrdinalIgnoreCase));
                if (bRow == null && bankaId > 0)
                    bRow = bankalar.FirstOrDefault(b => !IsRowDeleted(b) && RowMatchesCurrentTenant(b) && GetRowInt(b, "id") == bankaId);
                if (bRow != null)
                {
                    bankaId = GetRowInt(bRow, "id");
                    bankaUuid = GetRowStr(bRow, "uuid");
                    saved["banka_id"] = bankaId;
                    saved["banka_uuid"] = bankaUuid;
                }
            }

            // Soft-delete prior active lines & ledger movements across all 6 tables on edit (07_MIGRATION:1349-1383)
            var now = DateTime.UtcNow.ToString("o");
            foreach (var childTbl in new[] { "fatura_detaylar", "fatura_kalemleri", "stok_hareketler", "cari_hareketler", "kasa_hareketler", "banka_hareketler" })
            {
                if (!_tables.TryGetValue(childTbl, out var childList)) continue;
                foreach (var row in childList.Where(r => !IsRowDeleted(r) && RowMatchesCurrentTenant(r) &&
                             ((faturaId > 0 && GetRowInt(r, "fatura_id") == faturaId) ||
                              (!string.IsNullOrWhiteSpace(faturaUuid) && string.Equals(GetRowStr(r, "fatura_uuid"), faturaUuid, StringComparison.OrdinalIgnoreCase)))))
                {
                    row["is_deleted"] = true;
                    row["deleted_at"] = now;
                    row["updated_at"] = now;
                }
            }

            if (payloadEl.TryGetProperty("detaylar", out var detaylarEl) && detaylarEl.ValueKind == JsonValueKind.Array)
            {
                foreach (var item in detaylarEl.EnumerateArray())
                {
                    var d = JsonElementToDict(item);
                    int stokId = GetRowInt(d, "stok_id");
                    string stokUuid = GetRowStr(d, "stok_uuid");
                    string stokKodu = GetRowStr(d, "stok_kodu");
                    string stokAdi = GetRowStr(d, "stok_adi");

                    Dictionary<string, object?>? sRow = null;
                    if (_tables.TryGetValue("stoklar", out var stoklar))
                    {
                        if (!string.IsNullOrWhiteSpace(stokUuid))
                            sRow = stoklar.FirstOrDefault(s => !IsRowDeleted(s) && RowMatchesCurrentTenant(s) && string.Equals(GetRowStr(s, "uuid"), stokUuid, StringComparison.OrdinalIgnoreCase));
                        if (sRow == null && stokId > 0)
                            sRow = stoklar.FirstOrDefault(s => !IsRowDeleted(s) && RowMatchesCurrentTenant(s) && GetRowInt(s, "id") == stokId);
                        if (sRow == null && !string.IsNullOrWhiteSpace(stokKodu))
                            sRow = stoklar.FirstOrDefault(s => !IsRowDeleted(s) && RowMatchesCurrentTenant(s) &&
                                (string.Equals(GetRowStr(s, "stok_kodu"), stokKodu, StringComparison.OrdinalIgnoreCase) ||
                                 string.Equals(GetRowStr(s, "kod"), stokKodu, StringComparison.OrdinalIgnoreCase)));
                        if (sRow != null)
                        {
                            stokId = GetRowInt(sRow, "id");
                            stokUuid = GetRowStr(sRow, "uuid");
                            if (string.IsNullOrWhiteSpace(stokKodu)) stokKodu = GetRowStr(sRow, "stok_kodu", "kod");
                            if (string.IsNullOrWhiteSpace(stokAdi)) stokAdi = GetRowStr(sRow, "stok_adi", "ad");
                        }
                    }

                    d["fatura_id"] = faturaId;
                    d["fatura_uuid"] = faturaUuid;
                    d["fatura_no"] = faturaNo;
                    if (stokId > 0) d["stok_id"] = stokId;
                    if (!string.IsNullOrWhiteSpace(stokUuid)) d["stok_uuid"] = stokUuid;
                    d["is_deleted"] = false;
                    d["deleted_at"] = null;
                    UpsertByIdOrUuidOrInsert("fatura_detaylar", d);

                    if (!isCancel && updateStokPrices && !isSatisTur && !isIade && sRow != null)
                    {
                        decimal birimFiyat = GetRowDecimal(d, "birim_fiyat");
                        if (birimFiyat > 0m)
                        {
                            sRow["alis_fiyati"] = birimFiyat;
                            sRow["updated_at"] = now;
                        }
                    }

                    decimal miktar = GetRowDecimal(d, "miktar");
                    if (!isCancel && updateStok && (stokId > 0 || !string.IsNullOrWhiteSpace(stokUuid)) && miktar != 0m)
                    {
                        string moveUuid = Guid.NewGuid().ToString();
                        SeedRow("stok_hareketler", new Dictionary<string, object?>
                        {
                            ["uuid"] = moveUuid,
                            ["stok_id"] = stokId > 0 ? stokId : null,
                            ["stok_uuid"] = string.IsNullOrWhiteSpace(stokUuid) ? null : stokUuid,
                            ["stok_kodu"] = stokKodu,
                            ["stok_adi"] = stokAdi,
                            ["fatura_id"] = faturaId,
                            ["fatura_uuid"] = faturaUuid,
                            ["cari_id"] = cariId > 0 ? cariId : null,
                            ["cari_uuid"] = string.IsNullOrWhiteSpace(cariUuid) ? null : cariUuid,
                            ["cari_unvan"] = cariUnvan,
                            ["evrak_no"] = faturaNo,
                            ["belge_no"] = faturaNo,
                            ["islem_turu"] = faturaTur,
                            ["hareket_turu"] = stockSign > 0 ? "Giriş" : "Çıkış",
                            ["hareket_tipi"] = stockSign > 0 ? "Giriş" : "Çıkış",
                            ["miktar"] = Math.Abs(miktar),
                            ["giren"] = stockSign > 0 ? Math.Abs(miktar) : 0m,
                            ["cikan"] = stockSign < 0 ? Math.Abs(miktar) : 0m,
                            ["birim"] = GetRowStr(d, "birim") is { Length: > 0 } br ? br : "Adet",
                            ["birim_fiyat"] = GetRowDecimal(d, "birim_fiyat"),
                            ["fiyat"] = GetRowDecimal(d, "birim_fiyat"),
                            ["toplam_tutar"] = GetRowDecimal(d, "toplam_tutar", "tutar"),
                            ["aciklama"] = string.IsNullOrWhiteSpace(aciklama) ? $"{faturaTur} - {faturaNo}" : aciklama,
                            ["tarih"] = tarihVal,
                            ["mali_yil"] = maliYil
                        });
                        stokMoveUuids.Add(moveUuid);
                    }
                }
            }

            decimal genelToplam = GetRowDecimal(saved, "genel_toplam");
            string odemeSekli = GetRowStr(saved, "odeme_sekli");
            if (string.IsNullOrWhiteSpace(odemeSekli)) odemeSekli = "Açık Hesap";
            bool isCreditMethod = !odemeSekli.Equals("Açık Hesap", StringComparison.OrdinalIgnoreCase)
                               && !odemeSekli.Equals("Acik Hesap", StringComparison.OrdinalIgnoreCase)
                               && !odemeSekli.Equals("Vadeli", StringComparison.OrdinalIgnoreCase);
            bool isKapali = GetRowBool(saved, "is_kapali") || isCreditMethod;
            decimal odenen = GetRowDecimal(saved, "odenen", "odenen_tutar");
            if (odenen == 0m && isKapali && isCreditMethod)
            {
                odenen = genelToplam;
                saved["odenen"] = odenen;
                saved["odenen_tutar"] = odenen;
            }
            saved["is_kapali"] = isKapali;

            if (!isCancel)
            {
                if (updateCari && (cariId > 0 || !string.IsNullOrWhiteSpace(cariUuid)) && genelToplam != 0m)
                {
                    string invCariUuid = Guid.NewGuid().ToString();
                    SeedRow("cari_hareketler", new Dictionary<string, object?>
                    {
                        ["uuid"] = invCariUuid,
                        ["cari_id"] = cariId > 0 ? cariId : null,
                        ["cari_uuid"] = string.IsNullOrWhiteSpace(cariUuid) ? null : cariUuid,
                        ["cari_unvan"] = cariUnvan,
                        ["fatura_id"] = faturaId,
                        ["fatura_uuid"] = faturaUuid,
                        ["evrak_no"] = faturaNo,
                        ["belge_no"] = faturaNo,
                        ["islem_turu"] = faturaTur,
                        ["hareket_turu"] = vCariBorclanir ? "Borç" : "Alacak",
                        ["odeme_sekli"] = odemeSekli,
                        ["aciklama"] = string.IsNullOrWhiteSpace(aciklama) ? $"{faturaTur} - {faturaNo}" : aciklama,
                        ["borc"] = vCariBorclanir ? genelToplam : 0m,
                        ["alacak"] = vCariBorclanir ? 0m : genelToplam,
                        ["bakiye"] = genelToplam,
                        ["tarih"] = tarihVal,
                        ["vade_tarihi"] = vadeVal,
                        ["mali_yil"] = maliYil
                    });
                    cariMoveUuids.Add(invCariUuid);

                    if (odenen > 0m && (isKapali || isCreditMethod))
                    {
                        string settleUuid = Guid.NewGuid().ToString();
                        SeedRow("cari_hareketler", new Dictionary<string, object?>
                        {
                            ["uuid"] = settleUuid,
                            ["cari_id"] = cariId > 0 ? cariId : null,
                            ["cari_uuid"] = string.IsNullOrWhiteSpace(cariUuid) ? null : cariUuid,
                            ["cari_unvan"] = cariUnvan,
                            ["fatura_id"] = faturaId,
                            ["fatura_uuid"] = faturaUuid,
                            ["evrak_no"] = faturaNo,
                            ["belge_no"] = faturaNo,
                            ["islem_turu"] = vCariBorclanir ? "Fatura Tahsilatı" : "Fatura Ödemesi",
                            ["hareket_turu"] = vCariBorclanir ? "Alacak" : "Borç",
                            ["odeme_sekli"] = odemeSekli,
                            ["aciklama"] = $"{faturaNo} Fatura Kapama ({odemeSekli})",
                            ["borc"] = vCariBorclanir ? 0m : odenen,
                            ["alacak"] = vCariBorclanir ? odenen : 0m,
                            ["bakiye"] = odenen,
                            ["tarih"] = tarihVal,
                            ["mali_yil"] = maliYil
                        });
                        cariMoveUuids.Add(settleUuid);
                    }
                }

                if (odenen > 0m && (isKapali || isCreditMethod))
                {
                    if ((kasaId > 0 || !string.IsNullOrWhiteSpace(kasaUuid)) && bankaId <= 0 && string.IsNullOrWhiteSpace(bankaUuid))
                    {
                        string kUuid = Guid.NewGuid().ToString();
                        SeedRow("kasa_hareketler", new Dictionary<string, object?>
                        {
                            ["uuid"] = kUuid,
                            ["kasa_id"] = kasaId > 0 ? kasaId : null,
                            ["kasa_uuid"] = string.IsNullOrWhiteSpace(kasaUuid) ? null : kasaUuid,
                            ["cari_id"] = cariId > 0 ? cariId : null,
                            ["cari_uuid"] = string.IsNullOrWhiteSpace(cariUuid) ? null : cariUuid,
                            ["cari_unvan"] = cariUnvan,
                            ["fatura_id"] = faturaId,
                            ["fatura_uuid"] = faturaUuid,
                            ["evrak_no"] = faturaNo,
                            ["belge_no"] = faturaNo,
                            ["islem_turu"] = vCariBorclanir ? "Fatura Tahsilatı" : "Fatura Ödemesi",
                            ["hareket_turu"] = vCariBorclanir ? "Giriş" : "Çıkış",
                            ["giren"] = vCariBorclanir ? odenen : 0m,
                            ["cikan"] = vCariBorclanir ? 0m : odenen,
                            ["tutar"] = odenen,
                            ["aciklama"] = $"{faturaNo} - {(string.IsNullOrWhiteSpace(cariUnvan) ? "Fatura Ödemesi" : cariUnvan)}",
                            ["tarih"] = tarihVal,
                            ["mali_yil"] = maliYil
                        });
                        kasaMoveUuids.Add(kUuid);
                    }
                    else if (bankaId > 0 || !string.IsNullOrWhiteSpace(bankaUuid))
                    {
                        string bUuid = Guid.NewGuid().ToString();
                        SeedRow("banka_hareketler", new Dictionary<string, object?>
                        {
                            ["uuid"] = bUuid,
                            ["banka_id"] = bankaId > 0 ? bankaId : null,
                            ["banka_uuid"] = string.IsNullOrWhiteSpace(bankaUuid) ? null : bankaUuid,
                            ["cari_id"] = cariId > 0 ? cariId : null,
                            ["cari_uuid"] = string.IsNullOrWhiteSpace(cariUuid) ? null : cariUuid,
                            ["cari_unvan"] = cariUnvan,
                            ["fatura_id"] = faturaId,
                            ["fatura_uuid"] = faturaUuid,
                            ["evrak_no"] = faturaNo,
                            ["belge_no"] = faturaNo,
                            ["islem_turu"] = vCariBorclanir ? "Fatura Tahsilatı" : "Fatura Ödemesi",
                            ["hareket_turu"] = vCariBorclanir ? "Giriş" : "Çıkış",
                            ["giren"] = vCariBorclanir ? odenen : 0m,
                            ["cikan"] = vCariBorclanir ? 0m : odenen,
                            ["tutar"] = odenen,
                            ["aciklama"] = $"{faturaNo} - {(string.IsNullOrWhiteSpace(cariUnvan) ? "Fatura Ödemesi" : cariUnvan)}",
                            ["tarih"] = tarihVal,
                            ["mali_yil"] = maliYil
                        });
                        bankaMoveUuids.Add(bUuid);
                    }
                }
            }

            RecalculateAllBalancesLocked();

            return ToJsonElement(new
            {
                success = true,
                id = faturaId,
                fatura_id = faturaId,
                fatura_uuid = faturaUuid,
                uuid = faturaUuid,
                fatura_no = faturaNo,
                is_kapali = isKapali,
                stok_hareket_uuids = stokMoveUuids,
                cari_hareket_uuids = cariMoveUuids,
                kasa_hareket_uuids = kasaMoveUuids,
                banka_hareket_uuids = bankaMoveUuids,
                message = "Fatura ve ilişkili tüm hareketler atomik olarak kaydedildi."
            });
        }
    }

    private static (int StockSign, int CariSign) GetInvoiceSigns(string? faturaTur)
    {
        var tur = faturaTur ?? string.Empty;
        bool isAlis = ContainsIgnoreCaseTr(tur, "alış") || ContainsIgnoreCaseTr(tur, "alis");
        bool isSatis = ContainsIgnoreCaseTr(tur, "sat") || ContainsIgnoreCaseTr(tur, "perakende") || ContainsIgnoreCaseTr(tur, "ihracat");
        if (!isAlis && !isSatis) isSatis = true;
        bool isIade = ContainsIgnoreCaseTr(tur, "iade");

        // Satış: stok -1, cari borç (+1)
        // Satış İade: stok +1, cari alacak (-1)
        // Alış: stok +1, cari alacak (-1)
        // Alış İade: stok -1, cari borç (+1)
        int stockSign = isAlis ? (isIade ? -1 : 1) : (isIade ? 1 : -1);
        int cariSign = isAlis ? (isIade ? 1 : -1) : (isIade ? -1 : 1);
        return (stockSign, cariSign);
    }

    private void AdjustStokQuantity(int stokId, decimal delta)
    {
        lock (_lock)
        {
            if (_tables.TryGetValue("stoklar", out var stoklar))
            {
                var stok = stoklar.FirstOrDefault(s => !IsRowDeleted(s) && GetRowInt(s, "id") == stokId);
                if (stok != null)
                {
                    decimal cur = GetRowDecimal(stok, "miktar");
                    stok["miktar"] = cur + delta;
                }
            }
        }
    }

    private void AdjustCariBalance(int cariId, decimal borcDelta, decimal alacakDelta)
    {
        lock (_lock)
        {
            if (_tables.TryGetValue("cariler", out var cariler))
            {
                var cari = cariler.FirstOrDefault(c => !IsRowDeleted(c) && GetRowInt(c, "id") == cariId);
                if (cari != null)
                {
                    decimal curBorc = GetRowDecimal(cari, "borc");
                    decimal curAlacak = GetRowDecimal(cari, "alacak");
                    decimal curBakiye = GetRowDecimal(cari, "bakiye");
                    cari["borc"] = curBorc + borcDelta;
                    cari["alacak"] = curAlacak + alacakDelta;
                    cari["bakiye"] = curBakiye + borcDelta - alacakDelta;
                }
            }
        }
    }

    private void AdjustAccountBalance(string tableName, int accountId, decimal delta)
    {
        lock (_lock)
        {
            if (_tables.TryGetValue(tableName, out var list))
            {
                var acc = list.FirstOrDefault(a => !IsRowDeleted(a) && GetRowInt(a, "id") == accountId);
                if (acc != null)
                {
                    decimal cur = GetRowDecimal(acc, "guncel_bakiye", "bakiye");
                    decimal updated = cur + delta;
                    acc["guncel_bakiye"] = updated;
                    acc["bakiye"] = updated;
                }
            }
        }
    }

    private static bool IsBalanceTriggerTable(string table) =>
        table.Equals("cari_hareketler", StringComparison.OrdinalIgnoreCase) ||
        table.Equals("kasa_hareketler", StringComparison.OrdinalIgnoreCase) ||
        table.Equals("banka_hareketler", StringComparison.OrdinalIgnoreCase) ||
        table.Equals("stok_hareketler", StringComparison.OrdinalIgnoreCase);

    private static bool IsCascadeBalanceTable(string table) =>
        table.Equals("faturalar", StringComparison.OrdinalIgnoreCase) ||
        table.Equals("cariler", StringComparison.OrdinalIgnoreCase) ||
        table.Equals("stoklar", StringComparison.OrdinalIgnoreCase) ||
        table.Equals("kasalar", StringComparison.OrdinalIgnoreCase) ||
        table.Equals("bankalar", StringComparison.OrdinalIgnoreCase);

    private static bool IsYearRolloverRow(IDictionary<string, object?> row)
    {
        var refId = GetRowStr(row, "ref_id");
        var evrakNo = GetRowStr(row, "evrak_no");
        return refId.StartsWith("YIL_DEVIR_", StringComparison.OrdinalIgnoreCase)
            || evrakNo.StartsWith("YIL-DEVIR-", StringComparison.OrdinalIgnoreCase)
            || evrakNo.StartsWith("YIL_DEVIR_", StringComparison.OrdinalIgnoreCase);
    }

    private static bool ContainsIgnoreCaseTr(string? haystack, string needle)
    {
        if (string.IsNullOrEmpty(haystack) || string.IsNullOrEmpty(needle)) return false;
        return TrCulture.CompareInfo.IndexOf(haystack, needle, CompareOptions.IgnoreCase) >= 0;
    }

    private static int GetRowYear(IDictionary<string, object?> row)
    {
        int my = GetRowInt(row, "mali_yil");
        if (my >= 2000 && my <= 2100) return my;
        if (row.TryGetValue("tarih", out var tv) && TryToDateTime(UnwrapValue(tv), out var dt))
            return dt.Year;
        return DateTime.Now.Year;
    }

    private static bool GetRowBool(IDictionary<string, object?> row, string key, bool fallback = false)
    {
        if (row.TryGetValue(key, out var v) && v != null)
        {
            var u = UnwrapValue(v);
            if (u is bool b) return b;
            if (bool.TryParse(u?.ToString(), out var parsed)) return parsed;
        }
        return fallback;
    }

    private static bool? GetNullableRowBool(IDictionary<string, object?> row, string key)
    {
        if (row.TryGetValue(key, out var v) && v != null)
        {
            var u = UnwrapValue(v);
            if (u is bool b) return b;
            if (bool.TryParse(u?.ToString(), out var parsed)) return parsed;
        }
        return null;
    }

    private static bool? GetJsonBool(JsonElement el, string propName)
    {
        if (el.ValueKind != JsonValueKind.Object || !el.TryGetProperty(propName, out var prop))
            return null;
        return prop.ValueKind switch
        {
            JsonValueKind.True => true,
            JsonValueKind.False => false,
            JsonValueKind.String when bool.TryParse(prop.GetString(), out var parsed) => parsed,
            _ => null
        };
    }

    private static int? GetValidYearOrNull(IDictionary<string, object?> row, string key)
    {
        int y = GetRowInt(row, key, 0);
        return y >= 2000 && y <= 2100 ? y : null;
    }

    private int? GetActiveMaliYilOrNullLocked()
    {
        if (!_tables.TryGetValue("mali_yillar", out var years)) return null;
        var active = years
            .Where(y => !IsRowDeleted(y) && RowMatchesCurrentTenant(y) && GetRowBool(y, "is_active"))
            .Select(y => GetRowInt(y, "yil", 0))
            .Where(yil => yil >= 2000 && yil <= 2100)
            .OrderByDescending(yil => yil)
            .FirstOrDefault();
        return active >= 2000 && active <= 2100 ? active : null;
    }

    private void EnsureValidMaliYilOnPayload(string table, Dictionary<string, object?> payload)
    {
        if (GetValidYearOrNull(payload, "mali_yil").HasValue) return;
        int id = GetRowInt(payload, "id");
        string uuid = GetRowStr(payload, "uuid");
        lock (_lock)
        {
            int? existingYear = null;
            if (_tables.TryGetValue(table, out var list) && (id > 0 || !string.IsNullOrWhiteSpace(uuid)))
            {
                var existing = list.FirstOrDefault(r => !IsRowDeleted(r) && RowMatchesCurrentTenant(r) &&
                    ((id > 0 && GetRowInt(r, "id") == id) ||
                     (!string.IsNullOrWhiteSpace(uuid) && string.Equals(GetRowStr(r, "uuid"), uuid, StringComparison.OrdinalIgnoreCase))));
                if (existing != null) existingYear = GetValidYearOrNull(existing, "mali_yil");
            }
            payload["mali_yil"] = existingYear
                ?? GetActiveMaliYilOrNullLocked()
                ?? (payload.TryGetValue("tarih", out var tVal) && TryToDateTime(UnwrapValue(tVal), out var tDt) && tDt.Year >= 2000 && tDt.Year <= 2100 ? tDt.Year : (int?)null)
                ?? DateTime.Now.Year;
        }
    }

    private static decimal ComputeStokHareketDelta(IDictionary<string, object?> h)
    {
        decimal giren = GetRowDecimal(h, "giren");
        decimal cikan = GetRowDecimal(h, "cikan");
        if (giren != 0m || cikan != 0m) return giren - cikan;
        decimal miktar = GetRowDecimal(h, "miktar");
        if (miktar == 0m) return 0m;
        string tur = GetRowStr(h, "hareket_tipi", "hareket_turu", "islem_turu");
        if (ContainsIgnoreCaseTr(tur, "çıkış") || ContainsIgnoreCaseTr(tur, "cikis") ||
            (ContainsIgnoreCaseTr(tur, "sat") && !ContainsIgnoreCaseTr(tur, "iade")) ||
            (ContainsIgnoreCaseTr(tur, "al") && ContainsIgnoreCaseTr(tur, "iade")))
            return -Math.Abs(miktar);
        return Math.Abs(miktar);
    }

    private decimal GetActiveStokMovementDeltaLocked(int stokId, string? stokUuid)
    {
        if (!_tables.TryGetValue("stok_hareketler", out var sh)) return 0m;
        return sh.Where(r => !IsRowDeleted(r) && !IsYearRolloverRow(r) &&
                             ((stokId > 0 && GetRowInt(r, "stok_id") == stokId) ||
                              (!string.IsNullOrWhiteSpace(stokUuid) && string.Equals(GetRowStr(r, "stok_uuid"), stokUuid, StringComparison.OrdinalIgnoreCase))))
                 .Sum(ComputeStokHareketDelta);
    }

    private void CaptureStokBaselineLocked(IDictionary<string, object?> stokRow)
    {
        int stokId = GetRowInt(stokRow, "id");
        if (stokId <= 0) return;
        string stokUuid = GetRowStr(stokRow, "uuid");
        decimal explicitMiktar = GetRowDecimal(stokRow, "miktar", "mevcut_miktar", "stok_miktari");
        decimal movDelta = GetActiveStokMovementDeltaLocked(stokId, stokUuid);
        _stokOpeningBaselines[stokId] = explicitMiktar - movDelta;
    }

    private void CascadeSoftDeleteLocked(string table, IDictionary<string, object?> parentRow, string nowIso)
    {
        int parentId = GetRowInt(parentRow, "id");
        string parentUuid = GetRowStr(parentRow, "uuid");

        void SoftDeleteChildren(string childTable, string fkIdCol, string fkUuidCol)
        {
            if (!_tables.TryGetValue(childTable, out var list)) return;
            foreach (var r in list.Where(x => !IsRowDeleted(x) && RowMatchesCurrentTenant(x) &&
                                              ((parentId > 0 && GetRowInt(x, fkIdCol) == parentId) ||
                                               (!string.IsNullOrWhiteSpace(parentUuid) && string.Equals(GetRowStr(x, fkUuidCol), parentUuid, StringComparison.OrdinalIgnoreCase)))))
            {
                r["is_deleted"] = true;
                r["deleted_at"] = nowIso;
                r["updated_at"] = nowIso;
            }
        }

        if (table.Equals("faturalar", StringComparison.OrdinalIgnoreCase))
        {
            SoftDeleteChildren("fatura_detaylar", "fatura_id", "fatura_uuid");
            SoftDeleteChildren("fatura_kalemleri", "fatura_id", "fatura_uuid");
            SoftDeleteChildren("stok_hareketler", "fatura_id", "fatura_uuid");
            SoftDeleteChildren("cari_hareketler", "fatura_id", "fatura_uuid");
            SoftDeleteChildren("kasa_hareketler", "fatura_id", "fatura_uuid");
            SoftDeleteChildren("banka_hareketler", "fatura_id", "fatura_uuid");
        }
        else if (table.Equals("cariler", StringComparison.OrdinalIgnoreCase))
        {
            SoftDeleteChildren("cari_hareketler", "cari_id", "cari_uuid");
        }
        else if (table.Equals("stoklar", StringComparison.OrdinalIgnoreCase))
        {
            SoftDeleteChildren("stok_hareketler", "stok_id", "stok_uuid");
        }
        else if (table.Equals("kasalar", StringComparison.OrdinalIgnoreCase))
        {
            SoftDeleteChildren("kasa_hareketler", "kasa_id", "kasa_uuid");
        }
        else if (table.Equals("bankalar", StringComparison.OrdinalIgnoreCase))
        {
            SoftDeleteChildren("banka_hareketler", "banka_id", "banka_uuid");
        }
        else if (table.Equals("siparisler", StringComparison.OrdinalIgnoreCase))
        {
            SoftDeleteChildren("siparis_detaylar", "siparis_id", "siparis_uuid");
        }
        else if (table.Equals("teklifler", StringComparison.OrdinalIgnoreCase))
        {
            SoftDeleteChildren("teklif_detaylar", "teklif_id", "teklif_uuid");
        }
    }

    private void SoftDeleteOrphanFaturaDetaylarLocked()
    {
        if (!_tables.TryGetValue("fatura_detaylar", out var detaylar)) return;
        var activeFaturas = _tables.TryGetValue("faturalar", out var fList)
            ? fList.Where(f => !IsRowDeleted(f)).ToList()
            : new List<Dictionary<string, object?>>();
        var activeIds = activeFaturas.Select(f => GetRowInt(f, "id")).Where(id => id > 0).ToHashSet();
        var activeUuids = activeFaturas.Select(f => GetRowStr(f, "uuid")).Where(u => !string.IsNullOrWhiteSpace(u)).ToHashSet(StringComparer.OrdinalIgnoreCase);
        var now = DateTime.UtcNow.ToString("o");
        foreach (var d in detaylar.Where(r => !IsRowDeleted(r)))
        {
            int fid = GetRowInt(d, "fatura_id");
            string fuuid = GetRowStr(d, "fatura_uuid");
            bool hasParent = (fid > 0 && activeIds.Contains(fid)) || (!string.IsNullOrWhiteSpace(fuuid) && activeUuids.Contains(fuuid));
            if (!hasParent)
            {
                d["is_deleted"] = true;
                d["deleted_at"] = now;
                d["updated_at"] = now;
            }
        }
    }

    private void UpsertDeterministicRolloverRowLocked(string table, string deterministicUuid, Dictionary<string, object?> row)
    {
        var list = _tables.GetOrAdd(table, _ => new List<Dictionary<string, object?>>());
        var existing = list.FirstOrDefault(r => string.Equals(GetRowStr(r, "uuid"), deterministicUuid, StringComparison.OrdinalIgnoreCase));
        if (existing != null)
        {
            foreach (var kv in row)
            {
                if (kv.Key.Equals("id", StringComparison.OrdinalIgnoreCase)) continue;
                existing[kv.Key] = UnwrapValue(kv.Value);
            }
            existing["is_deleted"] = false;
            existing["deleted_at"] = null;
            existing["updated_at"] = DateTime.UtcNow.ToString("o");
            return;
        }
        SeedRow(table, row);
    }

    private void RecalculateAllBalancesLocked()
    {
        if (_tables.TryGetValue("cariler", out var cariler))
        {
            var hareketler = _tables.TryGetValue("cari_hareketler", out var ch)
                ? ch.Where(r => !IsRowDeleted(r) && !IsYearRolloverRow(r)).ToList()
                : new List<Dictionary<string, object?>>();

            foreach (var c in cariler.Where(r => !IsRowDeleted(r)))
            {
                int cid = GetRowInt(c, "id");
                string cUuid = GetRowStr(c, "uuid");
                var rows = hareketler.Where(h =>
                    (cid > 0 && GetRowInt(h, "cari_id") == cid) ||
                    (!string.IsNullOrWhiteSpace(cUuid) && string.Equals(GetRowStr(h, "cari_uuid"), cUuid, StringComparison.OrdinalIgnoreCase))).ToList();
                decimal b = rows.Sum(h => GetRowDecimal(h, "borc")) + GetRowDecimal(c, "devir_borc");
                decimal a = rows.Sum(h => GetRowDecimal(h, "alacak")) + GetRowDecimal(c, "devir_alacak");
                c["borc"] = b;
                c["alacak"] = a;
                c["bakiye"] = b - a;
            }
        }

        if (_tables.TryGetValue("kasalar", out var kasalar))
        {
            var kHar = _tables.TryGetValue("kasa_hareketler", out var kh)
                ? kh.Where(r => !IsRowDeleted(r) && !IsYearRolloverRow(r)).ToList()
                : new List<Dictionary<string, object?>>();

            foreach (var k in kasalar.Where(r => !IsRowDeleted(r)))
            {
                int kid = GetRowInt(k, "id");
                string kUuid = GetRowStr(k, "uuid");
                var rows = kHar.Where(h =>
                    (kid > 0 && GetRowInt(h, "kasa_id") == kid) ||
                    (!string.IsNullOrWhiteSpace(kUuid) && string.Equals(GetRowStr(h, "kasa_uuid"), kUuid, StringComparison.OrdinalIgnoreCase))).ToList();
                decimal acilis = GetRowDecimal(k, "acilis_bakiyesi", "acilis_bakiye");
                decimal net = acilis + rows.Sum(h => GetRowDecimal(h, "giren", "gelir") - GetRowDecimal(h, "cikan", "gider"));
                k["guncel_bakiye"] = net;
                k["bakiye"] = net;
            }
        }

        if (_tables.TryGetValue("bankalar", out var bankalar))
        {
            var bHar = _tables.TryGetValue("banka_hareketler", out var bh)
                ? bh.Where(r => !IsRowDeleted(r) && !IsYearRolloverRow(r)).ToList()
                : new List<Dictionary<string, object?>>();

            foreach (var b in bankalar.Where(r => !IsRowDeleted(r)))
            {
                int bid = GetRowInt(b, "id");
                string bUuid = GetRowStr(b, "uuid");
                var rows = bHar.Where(h =>
                    (bid > 0 && GetRowInt(h, "banka_id") == bid) ||
                    (!string.IsNullOrWhiteSpace(bUuid) && string.Equals(GetRowStr(h, "banka_uuid"), bUuid, StringComparison.OrdinalIgnoreCase))).ToList();
                decimal acilis = GetRowDecimal(b, "acilis_bakiyesi", "acilis_bakiye");
                decimal net = acilis + rows.Sum(h => GetRowDecimal(h, "giren", "yatan", "gelir") - GetRowDecimal(h, "cikan", "ceken", "gider"));
                b["guncel_bakiye"] = net;
                b["bakiye"] = net;
            }
        }

        if (_tables.TryGetValue("stoklar", out var stoklar))
        {
            var sHar = _tables.TryGetValue("stok_hareketler", out var sh)
                ? sh.Where(r => !IsRowDeleted(r) && !IsYearRolloverRow(r)).ToList()
                : new List<Dictionary<string, object?>>();

            foreach (var s in stoklar.Where(r => !IsRowDeleted(r)))
            {
                int sid = GetRowInt(s, "id");
                string sUuid = GetRowStr(s, "uuid");
                var entityMoves = sHar.Where(h =>
                        (sid > 0 && GetRowInt(h, "stok_id") == sid) ||
                        (!string.IsNullOrWhiteSpace(sUuid) && string.Equals(GetRowStr(h, "stok_uuid"), sUuid, StringComparison.OrdinalIgnoreCase)))
                    .ToList();
                bool hasOpeningMove = entityMoves.Any(h =>
                    string.Equals(GetRowStr(h, "aciklama"), "Açılış Bakiyesi", StringComparison.OrdinalIgnoreCase));
                decimal baseline = hasOpeningMove ? 0m : (_stokOpeningBaselines.TryGetValue(sid, out var sb) ? sb : 0m);
                decimal movNet = entityMoves.Sum(ComputeStokHareketDelta);
                decimal net = baseline + movNet;
                s["miktar"] = net;
                s["mevcut_miktar"] = net;
                s["stok_miktari"] = net;
            }
        }
    }

    private Dictionary<string, object?> UpsertByIdOrInsert(string table, Dictionary<string, object?> dict)
    {
        int id = dict.TryGetValue("id", out var idVal) && idVal != null ? Convert.ToInt32(idVal) : 0;
        if (id > 0)
        {
            lock (_lock)
            {
                if (_tables.TryGetValue(table, out var list))
                {
                    var existing = list.FirstOrDefault(r => !IsRowDeleted(r) && RowMatchesCurrentTenant(r) && GetRowInt(r, "id") == id);
                    if (existing != null)
                    {
                        foreach (var kv in dict)
                        {
                            if (kv.Key.Equals("id", StringComparison.OrdinalIgnoreCase)) continue;
                            existing[kv.Key] = UnwrapValue(kv.Value);
                        }
                        return existing;
                    }
                }
            }
        }
        return SeedRow(table, dict);
    }

    private Dictionary<string, object?> UpsertByIdOrUuidOrInsert(string table, Dictionary<string, object?> dict)
    {
        int id = dict.TryGetValue("id", out var idVal) && idVal != null ? Convert.ToInt32(idVal) : 0;
        string uuid = dict.TryGetValue("uuid", out var uVal) ? uVal?.ToString() ?? "" : "";
        lock (_lock)
        {
            if (_tables.TryGetValue(table, out var list))
            {
                var existing = list.FirstOrDefault(r => !IsRowDeleted(r) && RowMatchesCurrentTenant(r) &&
                    ((id > 0 && GetRowInt(r, "id") == id) ||
                     (!string.IsNullOrWhiteSpace(uuid) && string.Equals(GetRowStr(r, "uuid"), uuid, StringComparison.OrdinalIgnoreCase))));
                if (existing != null)
                {
                    foreach (var kv in dict)
                    {
                        if (kv.Key.Equals("id", StringComparison.OrdinalIgnoreCase)) continue;
                        existing[kv.Key] = UnwrapValue(kv.Value);
                    }
                    return existing;
                }
            }
        }
        return SeedRow(table, dict);
    }

    private void SoftDeleteByForeignKey(string table, string fkCol, int fkId)
    {
        lock (_lock)
        {
            if (!_tables.TryGetValue(table, out var list)) return;
            var now = DateTime.UtcNow.ToString("o");
            foreach (var r in list.Where(x => !IsRowDeleted(x) && GetRowInt(x, fkCol) == fkId))
            {
                r["is_deleted"] = true;
                r["deleted_at"] = now;
                r["updated_at"] = now;
            }
        }
    }

    private void SoftDeleteByUuidsAcrossFinancialTables(List<string> uuids)
    {
        if (uuids.Count == 0) return;
        var set = new HashSet<string>(uuids, StringComparer.OrdinalIgnoreCase);
        var now = DateTime.UtcNow.ToString("o");
        lock (_lock)
        {
            foreach (var tbl in new[] { "cari_hareketler", "kasa_hareketler", "banka_hareketler", "cekler", "senetler", "kredi_karti_islemler", "eft_islemler" })
            {
                if (!_tables.TryGetValue(tbl, out var list)) continue;
                foreach (var r in list.Where(x => !IsRowDeleted(x) && RowMatchesCurrentTenant(x) && set.Contains(GetRowStr(x, "uuid"))))
                {
                    r["is_deleted"] = true;
                    r["deleted_at"] = now;
                    r["updated_at"] = now;
                }
            }
        }
    }

    private Dictionary<string, object?>? FindUserRow(string identifier, string? tenantFilter = null)
    {
        if (string.IsNullOrWhiteSpace(identifier)) return null;
        var clean = identifier.Trim();
        string? normalizedTenant = !string.IsNullOrWhiteSpace(tenantFilter) && !tenantFilter.Equals("auto", StringComparison.OrdinalIgnoreCase)
            ? LocalSettingsService.NormalizeTenantId(tenantFilter)
            : null;
        lock (_lock)
        {
            if (!_tables.TryGetValue("kullanicilar", out var users)) return null;
            return users.FirstOrDefault(u => !IsRowDeleted(u) &&
                (normalizedTenant == null || string.Equals(GetRowStr(u, "tenant_id"), normalizedTenant, StringComparison.OrdinalIgnoreCase)) &&
                (string.Equals(GetRowStr(u, "username"), clean, StringComparison.OrdinalIgnoreCase) ||
                 string.Equals(GetRowStr(u, "kullanici_adi"), clean, StringComparison.OrdinalIgnoreCase) ||
                 string.Equals(GetRowStr(u, "email"), clean, StringComparison.OrdinalIgnoreCase) ||
                 string.Equals(GetRowStr(u, "eposta"), clean, StringComparison.OrdinalIgnoreCase)));
        }
    }

    private static string GetRowStr(IDictionary<string, object?> row, params string[] keys)
    {
        foreach (var k in keys)
        {
            if (row.TryGetValue(k, out var v) && v != null)
            {
                var s = UnwrapValue(v)?.ToString();
                if (!string.IsNullOrWhiteSpace(s)) return s;
            }
        }
        return "";
    }

    private static int GetRowInt(IDictionary<string, object?> row, string key, int fallback = 0)
    {
        if (row.TryGetValue(key, out var v) && v != null)
        {
            var u = UnwrapValue(v);
            if (u != null && int.TryParse(u.ToString(), out var i)) return i;
        }
        return fallback;
    }

    private static decimal GetRowDecimal(IDictionary<string, object?> row, params string[] keys)
    {
        foreach (var k in keys)
        {
            if (row.TryGetValue(k, out var v) && v != null && TryToDecimal(UnwrapValue(v), out var d))
                return d;
        }
        return 0m;
    }

    private void ApplyFinancialMovement(JsonElement payloadEl, string propName)
    {
        if (!payloadEl.TryGetProperty(propName, out var chEl) || chEl.ValueKind != JsonValueKind.Object)
            return;
        var dict = JsonElementToDict(chEl);
        SeedRow("cari_hareketler", dict);
        UpdateCariBalanceFromMovement(dict);
    }

    private void UpdateCariBalanceFromMovement(Dictionary<string, object?> dict)
    {
        int cariId = dict.TryGetValue("cari_id", out var cid) && cid != null ? Convert.ToInt32(cid) : 0;
        decimal borc = dict.TryGetValue("borc", out var b) && b != null ? Convert.ToDecimal(b) : 0m;
        decimal alacak = dict.TryGetValue("alacak", out var a) && a != null ? Convert.ToDecimal(a) : 0m;
        if (cariId > 0)
        {
            AdjustCariBalance(cariId, borc, alacak);
        }
    }

    private static Dictionary<string, object?> ExtractDict(JsonElement root, string propName)
    {
        if (root.TryGetProperty(propName, out var el) && el.ValueKind == JsonValueKind.Object)
            return JsonElementToDict(el);
        return new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
    }

    private static Dictionary<string, object?> JsonElementToDict(JsonElement el)
    {
        var dict = new Dictionary<string, object?>(StringComparer.OrdinalIgnoreCase);
        if (el.ValueKind != JsonValueKind.Object) return dict;
        foreach (var prop in el.EnumerateObject())
        {
            dict[prop.Name] = prop.Value.ValueKind switch
            {
                JsonValueKind.String => prop.Value.GetString(),
                JsonValueKind.Number => prop.Value.TryGetInt64(out var l) ? l : prop.Value.GetDecimal(),
                JsonValueKind.True => true,
                JsonValueKind.False => false,
                _ => null
            };
        }
        return dict;
    }
}
