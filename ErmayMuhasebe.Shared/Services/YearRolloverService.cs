using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Threading.Tasks;
using ErmayMuhasebe.Repositories;

namespace ErmayMuhasebe.Services
{
    public class RolloverOptions
    {
        public bool TransferCariler { get; set; } = true;
        public bool TransferStoklar { get; set; } = true;
        public bool TransferKasaBanka { get; set; } = true;
        public bool TransferCekSenet { get; set; } = true;
        public bool TransferTanimlar { get; set; } = true;
        public bool ExcludeZeroBalances { get; set; } = false;
    }

    public class RolloverResult
    {
        public bool Success { get; set; }
        public string Message { get; set; } = "";
        public int CarilerCount { get; set; }
        public int StoklarCount { get; set; }
        public int KasalarCount { get; set; }
        public int BankalarCount { get; set; }
        public int CeklerCount { get; set; }
        public int SenetlerCount { get; set; }
    }

    /// <summary>
    /// Direct PostgreSQL Mali Yıl yönetimi ve atomik yıl sonu devir servisi.
    /// Tüm işlemler Supabase PostgreSQL mali_yillar tablosu ve rollover_fiscal_year_atomic RPC üzerinden yürütülür.
    /// </summary>
    public class YearRolloverService
    {
        private readonly IYearContext _yearContext;
        private readonly IUnitOfWork _uow;
        private readonly ISupabaseDataClient _supabaseClient;
        private readonly ILocalSettingsService _settings;

        public YearRolloverService(
            IYearContext yearContext,
            IUnitOfWork uow,
            ISupabaseDataClient supabaseClient,
            ILocalSettingsService settings)
        {
            _yearContext = yearContext ?? throw new ArgumentNullException(nameof(yearContext));
            _uow = uow ?? throw new ArgumentNullException(nameof(uow));
            _supabaseClient = supabaseClient ?? throw new ArgumentNullException(nameof(supabaseClient));
            _settings = settings ?? throw new ArgumentNullException(nameof(settings));
        }

        public async Task EnsureFiscalYearExistsAsync(int year, bool setActive = true, bool throwOnError = false)
        {
            try
            {
                var tenant = _supabaseClient.CurrentTenantId ?? "tenant_ermay_master";
                string encodedTenant = Uri.EscapeDataString(tenant);

                // Silinmiş (is_deleted = true) kayıtlar dahil sorgula:
                // uq_mali_yillar_yil_tenant (yil, tenant_id) kısıtlaması soft-deleted satırlarla çakışmasın diye
                // eski silinmiş kayıt varsa PATCH ile canlandırılır (revive).
                var existing = await _supabaseClient.QueryRawAsync(
                    "mali_yillar",
                    $"yil=eq.{year}&tenant_id=eq.{encodedTenant}",
                    select: "id,yil,is_active,is_deleted",
                    includeDeleted: true,
                    pageSize: 1,
                    bypassCache: true).ConfigureAwait(false);

                if (setActive)
                {
                    try
                    {
                        await _supabaseClient.PatchWhereAsync(
                            "mali_yillar",
                            $"yil=neq.{year}&tenant_id=eq.{encodedTenant}&is_active=is.true",
                            new Dictionary<string, object?>
                            {
                                ["is_active"] = false,
                                ["updated_at"] = DateTime.UtcNow.ToString("o")
                            }).ConfigureAwait(false);
                    }
                    catch { }
                }

                if (existing != null && existing.Count > 0)
                {
                    long existingId = SupabaseDataClient.GetLong(existing[0], "id");
                    bool wasDeleted = SupabaseDataClient.GetBool(existing[0], "is_deleted");
                    if (setActive || wasDeleted)
                    {
                        string deletedFilter = wasDeleted ? "is_deleted=is.true" : "is_deleted=not.is.true";
                        string targetFilter = existingId > 0
                            ? $"id=eq.{existingId}&tenant_id=eq.{encodedTenant}&{deletedFilter}"
                            : $"yil=eq.{year}&tenant_id=eq.{encodedTenant}&{deletedFilter}";

                        await _supabaseClient.PatchWhereAsync(
                            "mali_yillar",
                            targetFilter,
                            new Dictionary<string, object?>
                            {
                                ["is_active"] = setActive || SupabaseDataClient.GetBool(existing[0], "is_active"),
                                ["is_closed"] = false,
                                ["is_deleted"] = false,
                                ["deleted_at"] = null,
                                ["updated_at"] = DateTime.UtcNow.ToString("o")
                            }).ConfigureAwait(false);
                    }
                    return;
                }

                try
                {
                    await _supabaseClient.InsertAsync("mali_yillar", new Dictionary<string, object?>
                    {
                        ["yil"] = year,
                        ["tenant_id"] = tenant,
                        ["aciklama"] = $"{year} Mali Yılı",
                        ["is_active"] = setActive,
                        ["is_closed"] = false,
                        ["is_deleted"] = false,
                        ["deleted_at"] = null,
                        ["updated_at"] = DateTime.UtcNow.ToString("o")
                    }, upsert: false).ConfigureAwait(false);
                }
                catch (SupabaseException ex) when (ex.StatusCode == System.Net.HttpStatusCode.Conflict)
                {
                    // Eşzamanlı başka bir cihaz veya soft-deleted satır ile 409 çakışması olursa canlandır
                    await _supabaseClient.PatchWhereAsync(
                        "mali_yillar",
                        $"yil=eq.{year}&tenant_id=eq.{encodedTenant}&is_deleted=is.true",
                        new Dictionary<string, object?>
                        {
                            ["is_active"] = setActive,
                            ["is_closed"] = false,
                            ["is_deleted"] = false,
                            ["deleted_at"] = null,
                            ["updated_at"] = DateTime.UtcNow.ToString("o")
                        }).ConfigureAwait(false);
                }
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine($"[YearRolloverService] EnsureFiscalYearExistsAsync: {ex.Message}");
                if (throwOnError)
                {
                    throw;
                }
            }
        }

        public string GetAppDirectory()
        {
            return _settings.AppDataDirectory;
        }

        public string GetDbPathForYear(int year, string? tenantId = null)
        {
            _ = tenantId;
            return year.ToString(CultureInfo.InvariantCulture);
        }

        public List<int> GetAvailableYears() => _uow.GetAvailableYears();

        public Task<List<int>> GetAvailableYearsAsync() => _uow.GetAvailableYearsAsync();

        public async Task<RolloverResult> RolloverYearAsync(int sourceYear, int targetYear, RolloverOptions? options = null, IProgress<string>? progress = null)
        {
            if (sourceYear == targetYear)
            {
                return new RolloverResult
                {
                    Success = false,
                    Message = "Kaynak yıl ile hedef yıl aynı olamaz."
                };
            }

            return await _uow.RolloverYearAsync(sourceYear, targetYear, options ?? new RolloverOptions(), progress).ConfigureAwait(false);
        }

        public Task<RolloverResult> ReflectBalancesForwardAsync(int sourceYear, IProgress<string>? progress = null)
        {
            return _uow.ReflectBalancesForwardAsync(sourceYear, progress);
        }
    }
}
