using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text.Json;
using System.Threading.Tasks;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories.DataProviders;
using ErmayMuhasebe.Services;

namespace ErmayMuhasebe.Repositories.Supabase
{
    /// <summary>
    /// Direct Supabase PostgreSQL implementation of IUnitOfWork and IDataProvider.
    /// Eliminates local SQLite completely: all reads/writes target PostgREST / RPC / Realtime WSS.
    /// </summary>
    public class SupabaseDataProvider : IUnitOfWork, IDataProvider, IDisposable
    {
        private readonly ISupabaseDataClient _client;
        private readonly ILocalSettingsService _settings;
        private readonly IYearContext _yearContext;
        private readonly Lazy<ICariRepository> _cariler;
        private readonly Lazy<IStokRepository> _stoklar;
        private readonly Lazy<IFaturaRepository> _faturalar;
        private readonly Lazy<IBankaRepository> _bankalar;
        private readonly Lazy<IKasaRepository> _kasalar;
        private readonly Lazy<ISiparisRepository> _siparisler;
        private readonly Lazy<ITeklifRepository> _teklifler;
        private readonly Lazy<ICekRepository> _cekler;
        private readonly Lazy<ISenetRepository> _senetler;
        private readonly Lazy<IKrediKartiRepository> _krediKartlari;
        private readonly Lazy<IEftRepository> _eftIslemleri;
        private readonly Lazy<IStokSayimRepository> _stokSayimlar;
        private readonly Lazy<IPortfoyRepository> _portfolyo;
        private readonly Lazy<IHedefRepository> _hedefler;
        private readonly Lazy<IDovizRepository> _dovizKurlari;
        private readonly Lazy<IBelgeArsivRepository> _belgeArsiv;
        private readonly Lazy<INoteRepository> _notes;
        private readonly Lazy<IMusteriTakipRepository> _musteriTakip;
        private bool _disposed;

        public SupabaseDataProvider(
            ISupabaseDataClient client,
            ILocalSettingsService settings,
            IYearContext yearContext)
        {
            _client = client ?? throw new ArgumentNullException(nameof(client));
            _settings = settings ?? throw new ArgumentNullException(nameof(settings));
            _yearContext = yearContext ?? throw new ArgumentNullException(nameof(yearContext));
            _cariler = new Lazy<ICariRepository>(() => new SupabaseCariRepository(_client, _yearContext));
            _stoklar = new Lazy<IStokRepository>(() => new SupabaseStokRepository(_client, _yearContext));
            _faturalar = new Lazy<IFaturaRepository>(() => new SupabaseFaturaRepository(_client, _yearContext));
            _bankalar = new Lazy<IBankaRepository>(() => new SupabaseBankaRepository(_client, _yearContext));
            _kasalar = new Lazy<IKasaRepository>(() => new SupabaseKasaRepository(_client, _yearContext));
            _siparisler = new Lazy<ISiparisRepository>(() => new SupabaseSiparisRepository(_client, _yearContext));
            _teklifler = new Lazy<ITeklifRepository>(() => new SupabaseTeklifRepository(_client, _yearContext));
            _cekler = new Lazy<ICekRepository>(() => new SupabaseCekRepository(_client, _yearContext));
            _senetler = new Lazy<ISenetRepository>(() => new SupabaseSenetRepository(_client, _yearContext));
            _krediKartlari = new Lazy<IKrediKartiRepository>(() => new SupabaseKrediKartiRepository(_client, _yearContext));
            _eftIslemleri = new Lazy<IEftRepository>(() => new SupabaseEftRepository(_client, _yearContext));
            _stokSayimlar = new Lazy<IStokSayimRepository>(() => new SupabaseStokSayimRepository(_client, _yearContext));
            _portfolyo = new Lazy<IPortfoyRepository>(() => new SupabasePortfoyRepository(_client, _yearContext));
            _hedefler = new Lazy<IHedefRepository>(() => new SupabaseHedefRepository(_client, _yearContext));
            _dovizKurlari = new Lazy<IDovizRepository>(() => new SupabaseDovizRepository(_client, _yearContext));
            _belgeArsiv = new Lazy<IBelgeArsivRepository>(() => new SupabaseBelgeArsivRepository(_client, _yearContext));
            _notes = new Lazy<INoteRepository>(() => new SupabaseNoteRepository(_client, _yearContext));
            _musteriTakip = new Lazy<IMusteriTakipRepository>(() => new SupabaseMusteriTakipRepository(_client, _yearContext));
        }

        public ISupabaseDataClient Client => _client;
        public ILocalSettingsService Settings => _settings;
        public IYearContext YearContext => _yearContext;

        // 18 Direct PostgreSQL Repositories
        public virtual ICariRepository Cariler => _cariler.Value;
        public virtual IStokRepository Stoklar => _stoklar.Value;
        public virtual IFaturaRepository Faturalar => _faturalar.Value;
        public virtual IBankaRepository Bankalar => _bankalar.Value;
        public virtual IKasaRepository Kasalar => _kasalar.Value;
        public virtual ISiparisRepository Siparisler => _siparisler.Value;
        public virtual ITeklifRepository Teklifler => _teklifler.Value;
        public virtual ICekRepository Cekler => _cekler.Value;
        public virtual ISenetRepository Senetler => _senetler.Value;
        public virtual IKrediKartiRepository KrediKartlari => _krediKartlari.Value;
        public virtual IEftRepository EftIslemleri => _eftIslemleri.Value;
        public virtual IStokSayimRepository StokSayimlar => _stokSayimlar.Value;
        public virtual IPortfoyRepository Portfolyo => _portfolyo.Value;
        public virtual IHedefRepository Hedefler => _hedefler.Value;
        public virtual IDovizRepository DovizKurlari => _dovizKurlari.Value;
        public virtual IBelgeArsivRepository BelgeArsiv => _belgeArsiv.Value;
        public virtual INoteRepository Notes => _notes.Value;
        public virtual IMusteriTakipRepository MusteriTakip => _musteriTakip.Value;

        public string CurrentTenantId
        {
            get => _client.CurrentTenantId;
            set
            {
                _client.CurrentTenantId = value;
                _settings.SaveTenantId(_client.CurrentTenantId);
            }
        }

        public bool IsOnline => _client.IsOnline;

        // Maintenance / Lifecycle
        public Task InitializeAsync() => InitializeAsync(_settings.GetActiveFiscalYear().ToString(CultureInfo.InvariantCulture));

        public async Task InitializeAsync(string yearOrTenant)
        {
            if (int.TryParse(yearOrTenant, out int year) && year >= 2000 && year <= 2100)
            {
                _yearContext.CurrentYear = year;
                _settings.SaveActiveFiscalYear(year);
            }
            else if (!string.IsNullOrWhiteSpace(yearOrTenant))
            {
                _client.CurrentTenantId = yearOrTenant;
                _settings.SaveTenantId(_client.CurrentTenantId);
            }

            await _client.PingAsync().ConfigureAwait(false);
        }

        public Task<int> SaveChangesAsync() => Task.FromResult(0);
        public void InvalidateAllCache() => _client.InvalidateAllCache();

        public Task BeginTransactionAsync() => Task.CompletedTask;
        public Task CommitTransactionAsync() => Task.CompletedTask;
        public Task RollbackTransactionAsync() => Task.CompletedTask;

        public Task<string> GetDatabasePathAsync() => Task.FromResult("Supabase PostgreSQL (Direct Cloud)");
        public Task<long> GetDatabaseSizeAsync() => Task.FromResult(0L);
        public Task PerformMaintenanceAsync() => RecalculateSystemBalancesAsync();

        public async Task RestoreBackupAsync(string jsonData)
        {
            if (string.IsNullOrWhiteSpace(jsonData)) return;
            using JsonDocument doc = JsonDocument.Parse(jsonData);
            JsonElement root = doc.RootElement;

            async Task RestoreRepoAsync<T>(string propName, IRepository<T> repo) where T : class
            {
                if (root.TryGetProperty(propName, out JsonElement json) && json.ValueKind == JsonValueKind.Array)
                {
                    var list = JsonSerializer.Deserialize<List<T>>(json.GetRawText(), SupabaseDataClient.JsonOptions);
                    if (list != null)
                    {
                        foreach (var item in list)
                        {
                            try
                            {
                                await repo.SaveAsync(item).ConfigureAwait(false);
                            }
                            catch (SupabaseException ex) when (ex.StatusCode == System.Net.HttpStatusCode.NotFound && item is IBaseEntity entity && entity.Id > 0)
                            {
                                // Boş veya sıfırlanmış veritabanında eski Id bulunamazsa yeni kayıt olarak geri yükle
                                entity.Id = 0;
                                await repo.SaveAsync(item).ConfigureAwait(false);
                            }
                        }
                    }
                }
            }

            async Task RestoreRawArrayAsync(string propName, string tableName, string? alternatePropName = null)
            {
                JsonElement arr = default;
                bool found = root.TryGetProperty(propName, out arr) && arr.ValueKind == JsonValueKind.Array;
                if (!found && !string.IsNullOrEmpty(alternatePropName))
                {
                    found = root.TryGetProperty(alternatePropName, out arr) && arr.ValueKind == JsonValueKind.Array;
                }
                if (!found) return;

                foreach (var el in arr.EnumerateArray())
                {
                    var dict = JsonSerializer.Deserialize<Dictionary<string, object?>>(el.GetRawText(), SupabaseDataClient.JsonOptions);
                    if (dict == null || dict.Count == 0) continue;
                    dict.Remove("id");
                    dict["is_deleted"] = false;
                    dict["deleted_at"] = null;
                    dict["updated_at"] = DateTime.UtcNow.ToString("o");
                    bool hasUuid = dict.TryGetValue("uuid", out var u) && u != null && !string.IsNullOrWhiteSpace(u.ToString());
                    await _client.InsertAsync(tableName, dict, upsert: hasUuid, onConflict: "uuid").ConfigureAwait(false);
                }
            }

            await RestoreRepoAsync("Cariler", Cariler).ConfigureAwait(false);
            await RestoreRepoAsync("Stoklar", Stoklar).ConfigureAwait(false);
            await RestoreRepoAsync("Faturalar", Faturalar).ConfigureAwait(false);
            await RestoreRepoAsync("Bankalar", Bankalar).ConfigureAwait(false);
            if (!root.TryGetProperty("KasaHareketler", out _))
            {
                await RestoreRepoAsync("Kasalar", Kasalar).ConfigureAwait(false);
            }
            await RestoreRepoAsync("Siparisler", Siparisler).ConfigureAwait(false);
            await RestoreRepoAsync("Teklifler", Teklifler).ConfigureAwait(false);
            await RestoreRepoAsync("Cekler", Cekler).ConfigureAwait(false);
            await RestoreRepoAsync("Senetler", Senetler).ConfigureAwait(false);
            await RestoreRepoAsync("KrediKartlari", KrediKartlari).ConfigureAwait(false);
            await RestoreRepoAsync("EftIslemleri", EftIslemleri).ConfigureAwait(false);
            await RestoreRepoAsync("StokSayimlar", StokSayimlar).ConfigureAwait(false);
            await RestoreRepoAsync("Portfolyo", Portfolyo).ConfigureAwait(false);
            await RestoreRepoAsync("DovizKurlari", DovizKurlari).ConfigureAwait(false);
            await RestoreRepoAsync("BelgeArsiv", BelgeArsiv).ConfigureAwait(false);
            await RestoreRepoAsync("Notes", Notes).ConfigureAwait(false);
            await RestoreRepoAsync("MusteriTakip", MusteriTakip).ConfigureAwait(false);

            // Eksik detay ve hedef tablolarını geri yükle (veri kaybını önler)
            await RestoreRawArrayAsync("FaturaDetaylar", "fatura_detaylar").ConfigureAwait(false);
            await RestoreRawArrayAsync("SiparisDetaylar", "siparis_detaylar").ConfigureAwait(false);
            await RestoreRawArrayAsync("TeklifDetaylar", "teklif_detaylar").ConfigureAwait(false);
            await RestoreRawArrayAsync("StokSayimDetaylari", "stok_sayim_detaylari", "StokSayimDetaylar").ConfigureAwait(false);
            await RestoreRawArrayAsync("MusteriTakipDetaylar", "musteri_takip_detaylar").ConfigureAwait(false);
            await RestoreRawArrayAsync("MusteriTakipGorevler", "musteri_takip_gorevler").ConfigureAwait(false);
            await RestoreRawArrayAsync("AylikHedefler", "satis_hedefleri").ConfigureAwait(false);
            await RestoreRawArrayAsync("HaftalikHedefler", "haftalik_satis_hedefleri").ConfigureAwait(false);
            await RestoreRawArrayAsync("YillikHedefler", "yillik_satis_hedefleri").ConfigureAwait(false);

            // Restore movement and detail tables if included in backup snapshot so balance recalculation preserves ledger history
            if (root.TryGetProperty("CariHareketler", out JsonElement chJson) && chJson.ValueKind == JsonValueKind.Array)
            {
                var list = JsonSerializer.Deserialize<List<CariHareket>>(chJson.GetRawText(), SupabaseDataClient.JsonOptions);
                if (list != null) foreach (var item in list) await Cariler.SaveHareketAsync(item).ConfigureAwait(false);
            }
            if (root.TryGetProperty("StokHareketler", out JsonElement shJson) && shJson.ValueKind == JsonValueKind.Array)
            {
                var list = JsonSerializer.Deserialize<List<StokHareket>>(shJson.GetRawText(), SupabaseDataClient.JsonOptions);
                if (list != null) foreach (var item in list) await Stoklar.SaveHareketAsync(item).ConfigureAwait(false);
            }
            if (root.TryGetProperty("KasaHareketler", out JsonElement khJson) && khJson.ValueKind == JsonValueKind.Array)
            {
                var list = JsonSerializer.Deserialize<List<KasaHareket>>(khJson.GetRawText(), SupabaseDataClient.JsonOptions);
                if (list != null) foreach (var item in list) await Kasalar.SaveAsync(item).ConfigureAwait(false);
            }
            if (root.TryGetProperty("BankaHareketler", out JsonElement bhJson) && bhJson.ValueKind == JsonValueKind.Array)
            {
                var list = JsonSerializer.Deserialize<List<BankaHareket>>(bhJson.GetRawText(), SupabaseDataClient.JsonOptions);
                if (list != null) foreach (var item in list) await Bankalar.SaveHareketAsync(item).ConfigureAwait(false);
            }

            try
            {
                await RecalculateSystemBalancesAsync().ConfigureAwait(false);
            }
            catch { }
        }

        // Analytics
        public async Task<DashboardStats> GetDashboardStatsAsync()
        {
            var stats = new DashboardStats();
            bool rpcSucceeded = false;

            try
            {
                var json = await _client.RpcAsync("get_dashboard_stats", new
                {
                    p_tenant_id = _client.CurrentTenantId,
                    p_mali_yil = _yearContext.CurrentYear
                }).ConfigureAwait(false);

                if (json.ValueKind == JsonValueKind.Object)
                {
                    stats.ToplamAlacak = SupabaseDataClient.GetDecimal(json, "toplam_alacak");
                    stats.ToplamBorc = SupabaseDataClient.GetDecimal(json, "toplam_borc");
                    stats.ToplamNakitVarligi = SupabaseDataClient.GetDecimal(json, "toplam_kasa") + SupabaseDataClient.GetDecimal(json, "toplam_banka");
                    stats.AylikCiro = SupabaseDataClient.GetDecimal(json, "bu_ay_satis");
                    stats.KritikStokSayisi = SupabaseDataClient.GetInt(json, "kritik_stok_sayisi");

                    decimal aylikAlis = SupabaseDataClient.GetDecimal(json, "bu_ay_alis");
                    stats.Karlilik = stats.AylikCiro - aylikAlis;
                    stats.KarlilikOrani = stats.AylikCiro > 0
                        ? (double)Math.Round((stats.Karlilik / stats.AylikCiro) * 100m, 2)
                        : 0d;
                    rpcSucceeded = true;
                }
            }
            catch
            {
                rpcSucceeded = false;
            }

            if (!rpcSucceeded)
            {
                try
                {
                    var carilerTask = Cariler.GetAllAsync();
                    var kasalarTask = _client.QueryRawAsync("kasalar", select: "guncel_bakiye,bakiye");
                    var bankalarTask = _client.QueryRawAsync("bankalar", select: "guncel_bakiye,bakiye");
                    var stoklarTask = Stoklar.GetAllAsync();
                    var faturalarTask = Faturalar.GetAllAsync();

                    await Task.WhenAll(carilerTask, kasalarTask, bankalarTask, stoklarTask, faturalarTask).ConfigureAwait(false);

                    decimal alacak = 0m, borc = 0m;
                    foreach (var c in carilerTask.Result)
                    {
                        if (c.Bakiye > 0) alacak += c.Bakiye;
                        else if (c.Bakiye < 0) borc += Math.Abs(c.Bakiye);
                    }
                    stats.ToplamAlacak = alacak;
                    stats.ToplamBorc = borc;

                    decimal kasaToplam = kasalarTask.Result.Sum(k => SupabaseDataClient.GetFirstDecimal(k, "guncel_bakiye", "bakiye"));
                    decimal bankaToplam = bankalarTask.Result.Sum(b => SupabaseDataClient.GetFirstDecimal(b, "guncel_bakiye", "bakiye"));
                    stats.ToplamNakitVarligi = kasaToplam + bankaToplam;

                    stats.KritikStokSayisi = stoklarTask.Result.Count(s => s.MinSeviye > 0 && s.Miktar <= s.MinSeviye);

                    int curMonth = DateTime.Now.Month;
                    int curYear = _yearContext.CurrentYear is >= 2000 and <= 2100 ? _yearContext.CurrentYear : DateTime.Now.Year;
                    decimal buAySatis = 0m, buAyAlis = 0m;

                    foreach (var f in faturalarTask.Result.Where(x => !x.IsDeleted && !x.IptalMi && (x.MaliYil >= 2000 ? x.MaliYil == curYear : x.Tarih.Year == curYear) && x.Tarih.Month == curMonth))
                    {
                        string tur = f.Tur ?? string.Empty;
                        bool isIade = tur.Contains("İade", StringComparison.OrdinalIgnoreCase) || tur.Contains("Iade", StringComparison.OrdinalIgnoreCase);
                        if (isIade) continue;

                        if (tur.Contains("Satış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Satis", StringComparison.OrdinalIgnoreCase) || tur.Contains("Perakende", StringComparison.OrdinalIgnoreCase))
                            buAySatis += f.GenelToplam;
                        else if (tur.Contains("Alış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Alis", StringComparison.OrdinalIgnoreCase))
                            buAyAlis += f.GenelToplam;
                    }

                    stats.AylikCiro = buAySatis;
                    stats.Karlilik = buAySatis - buAyAlis;
                    stats.KarlilikOrani = buAySatis > 0
                        ? (double)Math.Round((stats.Karlilik / buAySatis) * 100m, 2)
                        : 0d;
                }
                catch { }
            }

            try
            {
                int activeYear = _yearContext.CurrentYear is >= 2000 and <= 2100 ? _yearContext.CurrentYear : DateTime.Now.Year;
                string todayStart = DateTime.Today.ToString("yyyy-MM-dd") + "T00:00:00";
                var todayInvoices = await _client.QueryRawAsync(
                    "faturalar",
                    $"tarih=gte.{Uri.EscapeDataString(todayStart)}&or=(mali_yil.eq.{activeYear},mali_yil.is.null)&iptal_mi=not.is.true",
                    select: "fatura_turu,tur,genel_toplam",
                    order: "id.desc").ConfigureAwait(false);

                decimal gunlukCiro = 0m;
                foreach (var el in todayInvoices)
                {
                    string tur = SupabaseDataClient.GetFirstString(el, "fatura_turu", "tur");
                    if ((tur.Contains("Satış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Satis", StringComparison.OrdinalIgnoreCase)) &&
                        !tur.Contains("İade", StringComparison.OrdinalIgnoreCase) && !tur.Contains("Iade", StringComparison.OrdinalIgnoreCase))
                    {
                        gunlukCiro += SupabaseDataClient.GetDecimal(el, "genel_toplam");
                    }
                }
                stats.GunlukCiro = gunlukCiro;
            }
            catch { }

            return stats;
        }

        private async Task<(List<JsonElement> Rows, bool UsedFallback)> QueryRecentWithYearFallbackAsync(
            string table,
            string primaryFilter,
            string fallbackFilter)
        {
            try
            {
                var rows = await _client.QueryRawAsync(table, primaryFilter, select: "*", order: "tarih.desc", pageSize: 25).ConfigureAwait(false);
                return (rows, false);
            }
            catch
            {
                var rows = await _client.QueryRawAsync(table, fallbackFilter, select: "*", order: "tarih.desc", pageSize: 25).ConfigureAwait(false);
                return (rows, true);
            }
        }

        private static bool MatchesFiscalYear(JsonElement el, DateTime date, int year)
        {
            int? maliYil = SupabaseDataClient.GetNullableInt(el, "mali_yil");
            return maliYil is >= 2000 and <= 2100 ? maliYil.Value == year : date.Year == year;
        }

        public async Task<List<RecentTransactionItem>> GetRecentTransactionsAsync()
        {
            var list = new List<RecentTransactionItem>();
            int year = _yearContext.CurrentYear is >= 2000 and <= 2100 ? _yearContext.CurrentYear : DateTime.Now.Year;
            string yearFilter = $"or=(mali_yil.eq.{year},mali_yil.is.null)";
            var addedKasaRefIds = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            try
            {
                var (faturaRows, usedFallback) = await QueryRecentWithYearFallbackAsync(
                    "faturalar",
                    $"{yearFilter}&iptal_mi=not.is.true&limit=25",
                    "limit=25").ConfigureAwait(false);

                foreach (var el in faturaRows)
                {
                    if (SupabaseDataClient.GetBool(el, "is_deleted", false)) continue;
                    if (SupabaseDataClient.GetBool(el, "iptal_mi", false)) continue;

                    DateTime dt = SupabaseDataClient.GetDateTime(el, "tarih");
                    if (usedFallback && !MatchesFiscalYear(el, dt, year)) continue;

                    decimal amount = SupabaseDataClient.GetDecimal(el, "genel_toplam");
                    if (amount <= 0) continue;

                    string tur = SupabaseDataClient.GetFirstString(el, "fatura_turu", "tur");
                    bool isIn = tur.Contains("Satış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Satis", StringComparison.OrdinalIgnoreCase);
                    string title = SupabaseDataClient.GetFirstString(el, "cari_unvan", "fatura_no");
                    if (string.IsNullOrWhiteSpace(title)) title = "Fatura";

                    list.Add(new RecentTransactionItem
                    {
                        Title = title,
                        Description = string.IsNullOrWhiteSpace(tur) ? "Fatura" : tur,
                        Amount = amount,
                        Date = dt,
                        Type = isIn ? "In" : "Out",
                        TextColor = isIn ? "#34D399" : "#F87171"
                    });
                }
            }
            catch (Exception ex)
            {
                AppLogger.Warn("SupabaseDataProvider", $"GetRecentTransactionsAsync faturalar okunamadı: {ex.Message}", ex);
            }

            try
            {
                var (kasaRows, usedFallback) = await QueryRecentWithYearFallbackAsync(
                    "kasa_hareketler",
                    $"{yearFilter}&limit=25",
                    "limit=25").ConfigureAwait(false);

                foreach (var el in kasaRows)
                {
                    if (SupabaseDataClient.GetBool(el, "is_deleted", false)) continue;

                    DateTime dt = SupabaseDataClient.GetDateTime(el, "tarih");
                    if (usedFallback && !MatchesFiscalYear(el, dt, year)) continue;

                    string tur = SupabaseDataClient.GetString(el, "islem_turu");
                    decimal giren = SupabaseDataClient.GetFirstDecimal(el, "giren", "gelir");
                    decimal cikan = SupabaseDataClient.GetFirstDecimal(el, "cikan", "gider");
                    decimal tutar = SupabaseDataClient.GetDecimal(el, "tutar");
                    bool isIn = giren >= cikan;
                    decimal amt = (isIn ? giren : cikan) > 0 ? (isIn ? giren : cikan) : tutar;
                    if (amt <= 0) continue;

                    string refId = SupabaseDataClient.GetString(el, "ref_id");
                    if (!string.IsNullOrWhiteSpace(refId))
                    {
                        addedKasaRefIds.Add(refId.Trim());
                    }

                    string title = SupabaseDataClient.GetFirstString(el, "cari_unvan", "aciklama");
                    if (string.IsNullOrWhiteSpace(title)) title = "Kasa İşlemi";

                    list.Add(new RecentTransactionItem
                    {
                        Title = title,
                        Description = string.IsNullOrWhiteSpace(tur) ? "Kasa İşlemi" : $"{tur} (Nakit)",
                        Amount = amt,
                        Date = dt,
                        Type = isIn ? "In" : "Out",
                        TextColor = isIn ? "#34D399" : "#F87171"
                    });
                }
            }
            catch (Exception ex)
            {
                AppLogger.Warn("SupabaseDataProvider", $"GetRecentTransactionsAsync kasa_hareketler okunamadı: {ex.Message}", ex);
            }

            try
            {
                var (cariRows, usedFallback) = await QueryRecentWithYearFallbackAsync(
                    "cari_hareketler",
                    $"{yearFilter}&limit=25",
                    "limit=25").ConfigureAwait(false);

                foreach (var el in cariRows)
                {
                    if (SupabaseDataClient.GetBool(el, "is_deleted", false)) continue;

                    DateTime dt = SupabaseDataClient.GetDateTime(el, "tarih");
                    if (usedFallback && !MatchesFiscalYear(el, dt, year)) continue;

                    int? faturaId = SupabaseDataClient.GetNullableInt(el, "fatura_id");
                    if (faturaId.HasValue && faturaId.Value > 0) continue;

                    string tur = SupabaseDataClient.GetString(el, "islem_turu");
                    if (tur.Contains("Fatura", StringComparison.OrdinalIgnoreCase) ||
                        tur.Contains("Satış", StringComparison.OrdinalIgnoreCase) ||
                        tur.Contains("Satis", StringComparison.OrdinalIgnoreCase) ||
                        tur.Contains("Alış", StringComparison.OrdinalIgnoreCase) ||
                        tur.Contains("Alis", StringComparison.OrdinalIgnoreCase))
                        continue;

                    string refId = SupabaseDataClient.GetString(el, "ref_id");
                    if (!string.IsNullOrWhiteSpace(refId) && addedKasaRefIds.Contains(refId.Trim()))
                        continue;

                    decimal borc = SupabaseDataClient.GetDecimal(el, "borc");
                    decimal alacak = SupabaseDataClient.GetDecimal(el, "alacak");
                    decimal amt = Math.Max(alacak, borc);
                    if (amt <= 0) continue;

                    bool isIn = tur.Contains("Tahsilat", StringComparison.OrdinalIgnoreCase) ||
                                tur.Contains("Alacak", StringComparison.OrdinalIgnoreCase) ||
                                alacak > borc;

                    string title = SupabaseDataClient.GetFirstString(el, "cari_unvan", "aciklama");
                    if (string.IsNullOrWhiteSpace(title)) title = "Cari İşlem";

                    list.Add(new RecentTransactionItem
                    {
                        Title = title,
                        Description = string.IsNullOrWhiteSpace(tur) ? "Cari İşlem" : tur,
                        Amount = amt,
                        Date = dt,
                        Type = isIn ? "In" : "Out",
                        TextColor = isIn ? "#34D399" : "#F87171"
                    });
                }
            }
            catch (Exception ex)
            {
                AppLogger.Warn("SupabaseDataProvider", $"GetRecentTransactionsAsync cari_hareketler okunamadı: {ex.Message}", ex);
            }

            return list.OrderByDescending(x => x.Date).Take(15).ToList();
        }

        public async Task<List<CariAlertItem>> GetRiskyCarisAsync()
        {
            try
            {
                var cariler = await Cariler.GetAllAsync().ConfigureAwait(false);
                return cariler
                    .Where(c => !c.IsDeleted && c.Bakiye > 0)
                    .OrderByDescending(c => c.Bakiye)
                    .Take(10)
                    .Select(c => new CariAlertItem
                    {
                        CariId = c.Id,
                        Unvan = c.Unvan ?? "",
                        Bakiye = c.Bakiye,
                        OrtalamaVade = c.VadeGunu,
                        SonIslemTarihi = c.UpdatedAt
                    })
                    .ToList();
            }
            catch (Exception ex)
            {
                AppLogger.Warn("SupabaseDataProvider", $"GetRiskyCarisAsync okunamadı: {ex.Message}", ex);
                return new List<CariAlertItem>();
            }
        }

        public async Task<List<CariAlertItem>> GetPayableCarisAsync()
        {
            try
            {
                var cariler = await Cariler.GetAllAsync().ConfigureAwait(false);
                return cariler
                    .Where(c => !c.IsDeleted && c.Bakiye < 0)
                    .OrderBy(c => c.Bakiye)
                    .Take(10)
                    .Select(c => new CariAlertItem
                    {
                        CariId = c.Id,
                        Unvan = c.Unvan ?? "",
                        Bakiye = Math.Abs(c.Bakiye),
                        OrtalamaVade = c.VadeGunu,
                        SonIslemTarihi = c.UpdatedAt
                    })
                    .ToList();
            }
            catch (Exception ex)
            {
                AppLogger.Warn("SupabaseDataProvider", $"GetPayableCarisAsync okunamadı: {ex.Message}", ex);
                return new List<CariAlertItem>();
            }
        }

        public async Task<List<IncomeExpenseItem>> GetMonthlyIncomeExpenseAsync()
        {
            var items = new List<IncomeExpenseItem>();
            int year = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            try
            {
                var json = await _client.RpcAsync("get_finance_trend", new
                {
                    p_tenant_id = _client.CurrentTenantId,
                    p_mali_yil = year,
                    p_period = "monthly"
                }).ConfigureAwait(false);

                if (json.ValueKind == JsonValueKind.Array)
                {
                    foreach (var el in json.EnumerateArray())
                    {
                        int month = Math.Clamp(SupabaseDataClient.GetInt(el, "ay", 1), 1, 12);
                        items.Add(new IncomeExpenseItem
                        {
                            Month = new DateTime(year, month, 1).ToString("MMM", CultureInfo.GetCultureInfo("tr-TR")),
                            Income = SupabaseDataClient.GetDecimal(el, "gelir"),
                            Expense = SupabaseDataClient.GetDecimal(el, "gider"),
                            Year = year,
                            MonthInt = month
                        });
                    }
                    return items;
                }
            }
            catch { }

            try
            {
                var faturalar = await Faturalar.GetAllAsync().ConfigureAwait(false);
                for (int m = 1; m <= 12; m++)
                {
                    decimal gelir = 0m, gider = 0m;
                    foreach (var f in faturalar.Where(x => !x.IsDeleted && !x.IptalMi && (x.MaliYil >= 2000 ? x.MaliYil == year : x.Tarih.Year == year) && x.Tarih.Month == m))
                    {
                        string tur = f.Tur ?? string.Empty;
                        if (tur.Contains("İade", StringComparison.OrdinalIgnoreCase) || tur.Contains("Iade", StringComparison.OrdinalIgnoreCase))
                            continue;
                        if (tur.Contains("Satış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Satis", StringComparison.OrdinalIgnoreCase))
                            gelir += f.GenelToplam;
                        else if (tur.Contains("Alış", StringComparison.OrdinalIgnoreCase) || tur.Contains("Alis", StringComparison.OrdinalIgnoreCase))
                            gider += f.GenelToplam;
                    }
                    items.Add(new IncomeExpenseItem
                    {
                        Month = new DateTime(year, m, 1).ToString("MMM", CultureInfo.GetCultureInfo("tr-TR")),
                        Income = gelir,
                        Expense = gider,
                        Year = year,
                        MonthInt = m
                    });
                }
            }
            catch { }
            return items;
        }

        public async Task<List<FinanceTrendItem>> GetFinanceTrendAsync(string period)
        {
            var list = new List<FinanceTrendItem>();
            int year = _yearContext.CurrentYear > 0 ? _yearContext.CurrentYear : DateTime.Now.Year;
            string normPeriod = (period ?? "Monthly").Trim();
            var trCulture = CultureInfo.GetCultureInfo("tr-TR");

            try
            {
                var kasaTask = Kasalar.GetAllAsync();
                var bankaTask = Bankalar.GetAllHareketlerAsync();
                var kkTask = KrediKartlari.GetAllAsync();
                var eftTask = EftIslemleri.GetAllAsync();
                var cekTask = Cekler.GetAllAsync();
                var cariMoveTask = Cariler.GetAllHareketlerAsync();

                await Task.WhenAll(kasaTask, bankaTask, kkTask, eftTask, cekTask, cariMoveTask).ConfigureAwait(false);

                var kasaHareketler = (kasaTask.Result ?? new List<KasaHareket>()).Where(k => !k.IsDeleted).ToList();
                var bankaHareketler = (bankaTask.Result ?? new List<BankaHareket>()).Where(b => !b.IsDeleted).ToList();
                var kkIslemler = (kkTask.Result ?? new List<KrediKartiIslem>()).Where(k => !k.IsDeleted && !string.Equals(k.Durum, "İptal", StringComparison.OrdinalIgnoreCase)).ToList();
                var eftIslemler = (eftTask.Result ?? new List<EftIslem>()).Where(e => !e.IsDeleted && !string.Equals(e.Durum, "İptal", StringComparison.OrdinalIgnoreCase)).ToList();
                var ceks = (cekTask.Result ?? new List<Cek>()).Where(c => !c.IsDeleted && !string.Equals(c.Durum, "İptal", StringComparison.OrdinalIgnoreCase) && !string.Equals(c.Durum, "Iptal", StringComparison.OrdinalIgnoreCase)).ToList();
                var cariHareketler = (cariMoveTask.Result ?? new List<CariHareket>()).Where(h => !h.IsDeleted).ToList();

                static bool IsRedirected(int? yonId, string? yonUnvan, string? durum) =>
                    (yonId.HasValue && yonId.Value > 0) ||
                    !string.IsNullOrWhiteSpace(yonUnvan) ||
                    (!string.IsNullOrWhiteSpace(durum) && (
                        durum.Equals("Tedarikçide", StringComparison.OrdinalIgnoreCase) ||
                        durum.Equals("Ciro Edildi", StringComparison.OrdinalIgnoreCase) ||
                        durum.Equals("Tedarikçiye Verildi", StringComparison.OrdinalIgnoreCase) ||
                        durum.Equals("Tedarikçiye Yönlendirildi", StringComparison.OrdinalIgnoreCase) ||
                        durum.Equals("Yönlendirildi", StringComparison.OrdinalIgnoreCase)));

                static bool IsDevir(string? islemTuru, string? refId, string? evrakNo) =>
                    (!string.IsNullOrWhiteSpace(islemTuru) && (islemTuru.Contains("Devir", StringComparison.OrdinalIgnoreCase) || islemTuru.Contains("Açılış", StringComparison.OrdinalIgnoreCase))) ||
                    (!string.IsNullOrWhiteSpace(refId) && refId.StartsWith("YIL_DEVIR_", StringComparison.OrdinalIgnoreCase)) ||
                    (!string.IsNullOrWhiteSpace(evrakNo) && evrakNo.StartsWith("YIL-DEVIR-", StringComparison.OrdinalIgnoreCase));

                (decimal Income, decimal Redirected, decimal Expense) ComputeBucket(DateTime bucketStart, DateTime bucketEnd)
                {
                    var s = bucketStart.Date;
                    var e = bucketEnd.Date;

                    decimal kasaIn = kasaHareketler.Where(k => k.Tarih.Date >= s && k.Tarih.Date <= e && !IsDevir(k.IslemTuru, k.RefId, k.EvrakNo) && !IsRedirected(k.YonlendirilenCariId, k.YonlendirilenCariUnvan, null)).Sum(k => k.Giren);
                    decimal kasaRed = kasaHareketler.Where(k => k.Tarih.Date >= s && k.Tarih.Date <= e && !IsDevir(k.IslemTuru, k.RefId, k.EvrakNo) && IsRedirected(k.YonlendirilenCariId, k.YonlendirilenCariUnvan, null)).Sum(k => k.Giren);
                    decimal kasaOut = kasaHareketler.Where(k => k.Tarih.Date >= s && k.Tarih.Date <= e && !IsDevir(k.IslemTuru, k.RefId, k.EvrakNo) && !IsRedirected(k.YonlendirilenCariId, k.YonlendirilenCariUnvan, null)).Sum(k => k.Cikan);

                    decimal bankaIn = bankaHareketler.Where(b => b.Tarih.Date >= s && b.Tarih.Date <= e && !IsDevir(b.IslemTuru, b.RefId, b.EvrakNo) && !IsRedirected(b.YonlendirilenCariId, b.YonlendirilenCariUnvan, null)).Sum(b => b.Giren);
                    decimal bankaOut = bankaHareketler.Where(b => b.Tarih.Date >= s && b.Tarih.Date <= e && !IsDevir(b.IslemTuru, b.RefId, b.EvrakNo) && !IsRedirected(b.YonlendirilenCariId, b.YonlendirilenCariUnvan, null)).Sum(b => b.Cikan);

                    decimal kkRed = kkIslemler.Where(k => k.Tarih.Date >= s && k.Tarih.Date <= e && IsRedirected(k.YonlendirilenCariId, k.YonlendirilenCariUnvan, k.Durum)).Sum(k => k.Tutar);
                    decimal eftRed = eftIslemler.Where(ef => ef.Tarih.Date >= s && ef.Tarih.Date <= e && IsRedirected(ef.YonlendirilenCariId, ef.YonlendirilenCariUnvan, ef.Durum)).Sum(ef => ef.Tutar);

                    decimal cekIn = ceks.Where(c => !string.Equals(c.CekTuru, "Verilen", StringComparison.OrdinalIgnoreCase) && !IsRedirected(c.YonlendirilenCariId, c.YonlendirilenCariUnvan, c.Durum) && ((c.IslemTarihi.Year >= 2000 ? c.IslemTarihi : c.VadeTarihi).Date is var dt && dt >= s && dt <= e)).Sum(c => c.Tutar);
                    decimal cekRed = ceks.Where(c => !string.Equals(c.CekTuru, "Verilen", StringComparison.OrdinalIgnoreCase) && IsRedirected(c.YonlendirilenCariId, c.YonlendirilenCariUnvan, c.Durum) && ((c.IslemTarihi.Year >= 2000 ? c.IslemTarihi : c.VadeTarihi).Date is var dt && dt >= s && dt <= e)).Sum(c => c.Tutar);
                    decimal cekOut = ceks.Where(c => string.Equals(c.CekTuru, "Verilen", StringComparison.OrdinalIgnoreCase) && ((c.IslemTarihi.Year >= 2000 ? c.IslemTarihi : c.VadeTarihi).Date is var dt && dt >= s && dt <= e)).Sum(c => c.Tutar);

                    decimal kkUnlinkedIn = kkIslemler.Where(k => k.Tarih.Date >= s && k.Tarih.Date <= e && !IsRedirected(k.YonlendirilenCariId, k.YonlendirilenCariUnvan, k.Durum) && !bankaHareketler.Any(b => b.Tarih.Date == k.Tarih.Date && b.Giren == k.Tutar)).Sum(k => k.Tutar);
                    decimal eftUnlinkedIn = eftIslemler.Where(ef => ef.Tarih.Date >= s && ef.Tarih.Date <= e && !IsRedirected(ef.YonlendirilenCariId, ef.YonlendirilenCariUnvan, ef.Durum) && !(ef.BankaId > 0) && !bankaHareketler.Any(b => b.EvrakNo == ef.EvrakNo || b.EvrakNo == ef.DekontNo)).Sum(ef => ef.Tutar);

                    decimal legacyRedirectedCash = cariHareketler.Where(h =>
                        h.Tarih.Date >= s && h.Tarih.Date <= e &&
                        h.Alacak > 0 &&
                        h.YonlendirilenCariId.HasValue && h.YonlendirilenCariId.Value > 0 &&
                        !IsDevir(h.IslemTuru, h.RefId, h.EvrakNo) &&
                        !(h.IslemTuru ?? "").Contains("Fatura", StringComparison.OrdinalIgnoreCase) &&
                        !(h.IslemTuru ?? "").Contains("Çek", StringComparison.OrdinalIgnoreCase) &&
                        !(h.IslemTuru ?? "").Contains("KK", StringComparison.OrdinalIgnoreCase) &&
                        !(h.IslemTuru ?? "").Contains("Kredi", StringComparison.OrdinalIgnoreCase) &&
                        !(h.IslemTuru ?? "").Contains("EFT", StringComparison.OrdinalIgnoreCase) &&
                        !(h.IslemTuru ?? "").Contains("Havale", StringComparison.OrdinalIgnoreCase) &&
                        !kasaHareketler.Any(k => !string.IsNullOrWhiteSpace(h.RefId) && k.RefId == h.RefId))
                        .Sum(h => h.Alacak);

                    return (
                        kasaIn + bankaIn + cekIn + kkUnlinkedIn + eftUnlinkedIn,
                        kasaRed + kkRed + eftRed + cekRed + legacyRedirectedCash,
                        kasaOut + bankaOut + cekOut
                    );
                }

                var today = DateTime.Today;
                var refToday = year == today.Year ? today : new DateTime(year, today.Month, Math.Min(today.Day, DateTime.DaysInMonth(year, today.Month)));

                if (normPeriod.Equals("Daily", StringComparison.OrdinalIgnoreCase))
                {
                    for (int i = 13; i >= 0; i--)
                    {
                        var d = refToday.AddDays(-i);
                        var (inc, red, exp) = ComputeBucket(d, d);
                        list.Add(new FinanceTrendItem { Label = d.ToString("dd.MM", trCulture), Date = d, Income = inc, Redirected = red, Expense = exp });
                    }
                    return list;
                }

                if (normPeriod.Equals("Weekly", StringComparison.OrdinalIgnoreCase))
                {
                    for (int i = 7; i >= 0; i--)
                    {
                        var weekEnd = refToday.AddDays(-(i * 7));
                        var weekStart = weekEnd.AddDays(-6);
                        var (inc, red, exp) = ComputeBucket(weekStart, weekEnd);
                        list.Add(new FinanceTrendItem { Label = $"{weekStart:dd.MM}-{weekEnd:dd.MM}", Date = weekEnd, Income = inc, Redirected = red, Expense = exp });
                    }
                    return list;
                }

                if (normPeriod.Equals("Yearly", StringComparison.OrdinalIgnoreCase))
                {
                    for (int y = year - 4; y <= year; y++)
                    {
                        var ys = new DateTime(y, 1, 1);
                        var ye = new DateTime(y, 12, 31);
                        var (inc, red, exp) = ComputeBucket(ys, ye);
                        list.Add(new FinanceTrendItem { Label = y.ToString(), Date = ys, Income = inc, Redirected = red, Expense = exp });
                    }
                    return list;
                }

                for (int m = 1; m <= 12; m++)
                {
                    var ms = new DateTime(year, m, 1);
                    var me = new DateTime(year, m, DateTime.DaysInMonth(year, m));
                    var (inc, red, exp) = ComputeBucket(ms, me);
                    list.Add(new FinanceTrendItem
                    {
                        Label = ms.ToString("MMM", trCulture),
                        Date = ms,
                        Income = inc,
                        Redirected = red,
                        Expense = exp
                    });
                }
            }
            catch { }

            return list;
        }

        public Task<List<SatisHedefi>> GetSatisHedefleriAsync() => Hedefler.GetAllAylikHedeflerAsync();
        public Task<List<SatisHedefi>> GetSatisHedefleriAsync(int yil) => Hedefler.GetAylikHedeflerAsync(yil);
        public Task<List<YillikSatisHedefi>> GetYillikSatisHedefleriAsync() => Hedefler.GetAllYillikHedeflerAsync();
        public Task<List<HaftalikSatisHedefi>> GetHaftalikSatisHedefleriAsync() => Hedefler.GetAllHaftalikHedeflerAsync();

        public async Task<List<CityProfitStat>> GetCityProfitStatsAsync()
        {
            var json = await _client.RpcAsync("get_city_profit_stats", new
            {
                p_tenant_id = _client.CurrentTenantId,
                p_mali_yil = _yearContext.CurrentYear
            }).ConfigureAwait(false);

            var list = new List<CityProfitStat>();
            if (json.ValueKind == JsonValueKind.Array)
            {
                foreach (var el in json.EnumerateArray())
                {
                    decimal satis = SupabaseDataClient.GetDecimal(el, "satis_toplam");
                    decimal alis = SupabaseDataClient.GetDecimal(el, "alis_toplam");
                    list.Add(new CityProfitStat
                    {
                        Sehir = SupabaseDataClient.GetString(el, "sehir", "Belirtilmemiş"),
                        SatisToplam = satis,
                        AlisToplam = alis
                    });
                }
            }
            return list;
        }

        public async Task RecalculateSystemBalancesAsync()
        {
            await _client.RpcAsync("auto_repair_system_integrity", new
            {
                p_tenant_id = _client.CurrentTenantId
            }, idempotentRetry: true, invalidateTables: new[]
            {
                "cariler", "kasalar", "bankalar", "stoklar"
            }).ConfigureAwait(false);
        }

        public Task InsertWithIdAsync<T>(T entity) where T : class
        {
            throw new NotSupportedException("PostgreSQL IDENTITY sequences manage primary keys; use repository SaveAsync or upsert by UUID.");
        }

        // Cloud config & connectivity
        public void SetCloudConfig(string url, string secret)
        {
            var cfg = _settings.GetCloudConfig();
            cfg.BaseUrl = url;
            cfg.AuthSecret = secret;
            cfg.IsActive = !string.IsNullOrWhiteSpace(url) && !string.IsNullOrWhiteSpace(secret);
            cfg.IsAutoSyncEnabled = cfg.IsActive;
            _settings.SaveCloudConfig(cfg);
            _client.Configure(cfg.BaseUrl, cfg.AuthSecret, _client.CurrentTenantId);
        }

        public (string Url, string Secret) GetCloudConfig()
        {
            var cfg = _settings.GetCloudConfig();
            return (cfg.BaseUrl, cfg.AuthSecret);
        }

        public void EnableAutoSync(bool enable)
        {
            var cfg = _settings.GetCloudConfig();
            cfg.IsAutoSyncEnabled = enable;
            _settings.SaveCloudConfig(cfg);
        }

        public Task SyncToCloudAsync()
        {
            // Direct PostgreSQL mode has no local SQLite outbox to push; cache invalidation + ping verifies connectivity
            return _client.PingAsync();
        }

        public Task SyncFromCloudAsync(bool fullSync = true)
        {
            if (fullSync)
            {
                _client.InvalidateAllCache();
            }
            return _client.PingAsync();
        }

        public async Task<(bool Success, string Message)> TestCloudConnectionAsync()
        {
            if (!_client.IsConfigured)
                return (false, "Supabase URL veya API anahtarı eksik.");

            bool ok = await _client.PingAsync().ConfigureAwait(false);
            return ok
                ? (true, "Supabase PostgreSQL sunucusuna başarıyla bağlanıldı.")
                : (false, "Supabase sunucusuna ulaşılamadı.");
        }

        // Fiscal year operations
        public List<int> GetAvailableYears()
        {
            try
            {
                return GetAvailableYearsAsync().GetAwaiter().GetResult();
            }
            catch
            {
                return new List<int> { _yearContext.CurrentYear };
            }
        }

        public async Task<List<int>> GetAvailableYearsAsync()
        {
            var years = new List<int>();
            try
            {
                var rows = await _client.QueryRawAsync("mali_yillar", select: "yil,is_active", order: "yil.desc", bypassCache: true).ConfigureAwait(false);
                foreach (var r in rows)
                {
                    int y = SupabaseDataClient.GetInt(r, "yil");
                    if (y >= 2000 && !years.Contains(y)) years.Add(y);
                }
            }
            catch { }
            if (years.Count == 0) years.Add(_yearContext.CurrentYear >= 2000 ? _yearContext.CurrentYear : DateTime.Now.Year);
            return years;
        }

        public async Task<RolloverResult> RolloverYearAsync(int sourceYear, int targetYear, RolloverOptions? options = null, IProgress<string>? progress = null)
        {
            progress?.Report($"{sourceYear} -> {targetYear} devir işlemi Supabase üzerinde başlatılıyor...");
            var opts = options ?? new RolloverOptions();
            var res = await _client.RpcAsync("rollover_fiscal_year_atomic", new
            {
                p_source_year = sourceYear,
                p_target_year = targetYear,
                p_options = new
                {
                    carry_cari_balances = opts.TransferCariler,
                    carry_kasa_banka_balances = opts.TransferKasaBanka,
                    carry_stok_balances = opts.TransferStoklar,
                    close_source_year = false
                },
                p_tenant_id = _client.CurrentTenantId
            }, idempotentRetry: true, invalidateTables: new[]
            {
                "mali_yillar", "cari_hareketler", "kasa_hareketler", "banka_hareketler", "stok_hareketler", "cariler", "kasalar", "bankalar", "stoklar"
            }).ConfigureAwait(false);

            bool ok = SupabaseDataClient.GetBool(res, "success", true);
            string msg = SupabaseDataClient.GetString(res, "message", "Yıl devri tamamlandı.");
            progress?.Report(msg);
            return new RolloverResult
            {
                Success = ok,
                Message = msg,
                CarilerCount = SupabaseDataClient.GetInt(res, "cari_transferred"),
                KasalarCount = SupabaseDataClient.GetInt(res, "kasa_transferred"),
                BankalarCount = SupabaseDataClient.GetInt(res, "banka_transferred"),
                StoklarCount = SupabaseDataClient.GetInt(res, "stok_transferred")
            };
        }

        public Task<RolloverResult> ReflectBalancesForwardAsync(int sourceYear, IProgress<string>? progress = null)
        {
            return RolloverYearAsync(sourceYear, sourceYear + 1, new RolloverOptions
            {
                TransferCariler = true,
                TransferKasaBanka = true,
                TransferStoklar = true,
                TransferCekSenet = true
            }, progress);
        }

        // Firma Profili & Maintenance
        public async Task<FirmaProfili> GetFirmaProfiliAsync()
        {
            FirmaProfili? localCached = null;
            try
            {
                var localJson = _settings.GetSetting("FirmaProfiliJson");
                if (!string.IsNullOrWhiteSpace(localJson))
                {
                    localCached = JsonSerializer.Deserialize<FirmaProfili>(localJson, SupabaseDataClient.JsonOptions);
                }
            }
            catch { }

            List<JsonElement> rows;
            try
            {
                rows = await _client.QueryRawAsync("firma_profili", order: "id.asc", pageSize: 1).ConfigureAwait(false);
            }
            catch
            {
                return localCached ?? new FirmaProfili { Id = 1, FirmaAdi = "VK ÖN MUHASEBE" };
            }

            if (rows.Count == 0)
            {
                return localCached ?? new FirmaProfili { Id = 1, FirmaAdi = "VK ÖN MUHASEBE" };
            }

            var r = rows[0];
            var result = localCached ?? new FirmaProfili();

            // Check if full serialized settings exist in settings_json column
            var settingsJsonStr = SupabaseDataClient.GetString(r, "settings_json");
            if (!string.IsNullOrWhiteSpace(settingsJsonStr) && settingsJsonStr.TrimStart().StartsWith("{"))
            {
                try
                {
                    var fromCloudJson = JsonSerializer.Deserialize<FirmaProfili>(settingsJsonStr, SupabaseDataClient.JsonOptions);
                    if (fromCloudJson != null) result = fromCloudJson;
                }
                catch { }
            }

            result.Id = SupabaseDataClient.GetInt(r, "id", 1);
            result.TenantId = SupabaseDataClient.GetString(r, "tenant_id", _client.CurrentTenantId);

            string cloudFirmaAdi = SupabaseDataClient.GetFirstString(r, "firma_adi", "unvan");
            if (!string.IsNullOrWhiteSpace(cloudFirmaAdi)) result.FirmaAdi = cloudFirmaAdi;

            string vd = SupabaseDataClient.GetString(r, "vergi_dairesi");
            if (!string.IsNullOrWhiteSpace(vd)) result.VergiDairesi = vd;

            string vn = SupabaseDataClient.GetString(r, "vergi_no");
            if (!string.IsNullOrWhiteSpace(vn)) result.VergiNo = vn;

            string tel = SupabaseDataClient.GetString(r, "telefon");
            if (!string.IsNullOrWhiteSpace(tel)) result.Telefon = tel;

            string mail = SupabaseDataClient.GetFirstString(r, "eposta", "email");
            if (!string.IsNullOrWhiteSpace(mail)) result.Eposta = mail;

            string web = SupabaseDataClient.GetFirstString(r, "web_sitesi", "web");
            if (!string.IsNullOrWhiteSpace(web)) result.WebSitesi = web;

            string adr = SupabaseDataClient.GetString(r, "adres");
            if (!string.IsNullOrWhiteSpace(adr)) result.Adres = adr;

            string logo = SupabaseDataClient.GetString(r, "logo_base64");
            if (!string.IsNullOrWhiteSpace(logo)) result.LogoBase64 = logo;

            string frp = SupabaseDataClient.GetString(r, "factory_reset_password");
            if (!string.IsNullOrWhiteSpace(frp)) result.FactoryResetPassword = frp;

            return result;
        }

        public async Task SaveFirmaProfiliAsync(FirmaProfili profil)
        {
            if (profil == null) return;

            try
            {
                string fullJson = JsonSerializer.Serialize(profil, SupabaseDataClient.JsonOptions);
                _settings.SaveSetting("FirmaProfiliJson", fullJson);
            }
            catch { }

            var payload = new Dictionary<string, object?>
            {
                ["tenant_id"] = _client.CurrentTenantId,
                ["firma_adi"] = profil.FirmaAdi ?? string.Empty,
                ["unvan"] = profil.FirmaAdi ?? string.Empty,
                ["vergi_dairesi"] = profil.VergiDairesi ?? string.Empty,
                ["vergi_no"] = profil.VergiNo ?? string.Empty,
                ["telefon"] = profil.Telefon ?? string.Empty,
                ["eposta"] = profil.Eposta ?? string.Empty,
                ["email"] = profil.Eposta ?? string.Empty,
                ["web"] = profil.WebSitesi ?? string.Empty,
                ["web_sitesi"] = profil.WebSitesi ?? string.Empty,
                ["adres"] = profil.Adres ?? string.Empty,
                ["logo_base64"] = profil.LogoBase64 ?? string.Empty,
                ["factory_reset_password"] = profil.FactoryResetPassword ?? string.Empty,
                ["settings_json"] = JsonSerializer.Serialize(profil, SupabaseDataClient.JsonOptions),
                ["updated_at"] = DateTime.UtcNow.ToString("o")
            };

            long existingId = profil.Id;
            if (existingId <= 0)
            {
                try
                {
                    var rows = await _client.QueryRawAsync("firma_profili", select: "id", order: "id.asc", pageSize: 1, bypassCache: true).ConfigureAwait(false);
                    if (rows.Count > 0)
                    {
                        existingId = SupabaseDataClient.GetLong(rows[0], "id", 0);
                    }
                }
                catch { }
            }

            if (existingId > 0)
            {
                await _client.UpdateByIdAsync("firma_profili", existingId, payload, throwIfNotFound: false).ConfigureAwait(false);
                profil.Id = (int)existingId;
            }
            else
            {
                var inserted = await _client.InsertAsync("firma_profili", payload, upsert: false).ConfigureAwait(false);
                int newId = SupabaseDataClient.GetInt(inserted, "id", 0);
                if (newId > 0) profil.Id = newId;
            }
        }

        public async Task ClearAllTablesAsync()
        {
            _client.ClearDiskCache();

            var profil = await GetFirmaProfiliAsync().ConfigureAwait(false);
            string verifiedPass = profil?.FactoryResetPassword ?? string.Empty;

            try
            {
                await _client.RpcAsync("factory_reset_tenant_atomic", new
                {
                    p_tenant_id = _client.CurrentTenantId,
                    p_factory_reset_password = verifiedPass,
                    p_keep_users = true
                }, idempotentRetry: false).ConfigureAwait(false);
            }
            catch { }

            string[] operationalTables =
            {
                "fatura_detaylar", "fatura_kalemleri", "faturalar",
                "cari_hareketler", "stok_hareketler", "kasa_hareketler", "banka_hareketler",
                "siparis_detaylar", "siparisler", "teklif_detaylar", "teklifler",
                "stok_sayim_detaylari", "stok_sayim_fisileri",
                "cekler", "senetler", "kredi_karti_islemler", "eft_islemler",
                "musteri_takip_gorevler", "musteri_takip_detaylar", "musteri_takip_klasorler",
                "portfoy_kartlar", "notlar", "gorevler", "belge_arsiv",
                "satis_hedefleri", "haftalik_satis_hedefleri", "yillik_satis_hedefleri",
                "stok_gruplar", "cariler", "stoklar", "bankalar", "kasalar", "mali_yillar"
            };

            foreach (var tbl in operationalTables)
            {
                try
                {
                    await _client.SoftDeleteWhereAsync(tbl, "id=not.is.null").ConfigureAwait(false);
                }
                catch { }
            }

            _settings.SaveActiveFiscalYear(0);
            _client.ClearDiskCache();
        }

        public void Dispose()
        {
            if (_disposed) return;
            _disposed = true;
            if (_client is IDisposable d)
            {
                d.Dispose();
            }
        }
    }
}
