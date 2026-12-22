using System;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Net.WebSockets;
using System.Text;
using System.Text.Json;
using System.Threading;
using System.Threading.Tasks;
using System.Xml.Linq;
using System.Net.Http;
using System.Linq;
using ErmayMuhasebe.Models;
using ErmayMuhasebe.Repositories;

namespace ErmayMuhasebe.Services
{
    public class DovizService : IDisposable
    {
        private readonly IUnitOfWork _uow;
        private readonly HttpClient _http;
        private readonly ExternalApiService _externalApi;
        private readonly ConcurrentDictionary<string, DovizKur> _liveMemoryRates = new(StringComparer.OrdinalIgnoreCase);
        private DateTime _lastLiveFetchUtc = DateTime.MinValue;
        private DateTime _lastDbPersistUtc = DateTime.MinValue;
        private static readonly TimeSpan LiveFetchCooldown = TimeSpan.FromSeconds(10);
        private static readonly TimeSpan DbPersistInterval = TimeSpan.FromMinutes(3);

        private readonly SemaphoreSlim _wsLifecycleLock = new(1, 1);
        private CancellationTokenSource? _wsCts;
        private Task? _wsLoopTask;
        private volatile bool _isWsConnected;
        private bool _disposed;

        /// <summary>
        /// Fired immediately whenever a real-time WebSocket tick arrives from wss://socket.doviz.com
        /// or when fresh HTML rates are parsed from https://www.doviz.com/.
        /// </summary>
        public event Action? OnLiveRatesUpdated;

        public bool IsLiveSocketConnected => _isWsConnected;

        public DovizService(IUnitOfWork uow, HttpClient http, ExternalApiService externalApi)
        {
            _uow = uow ?? throw new ArgumentNullException(nameof(uow));
            _http = http ?? throw new ArgumentNullException(nameof(http));
            _externalApi = externalApi ?? throw new ArgumentNullException(nameof(externalApi));
        }

        public List<DovizKur> GetLiveMemoryRatesSnapshot()
        {
            return _liveMemoryRates.Values
                .OrderBy(k => k.Kod)
                .ToList();
        }

        public void StartLiveWebSocketStream()
        {
            if (_disposed) return;
            _ = Task.Run(async () =>
            {
                await _wsLifecycleLock.WaitAsync().ConfigureAwait(false);
                try
                {
                    if (_wsLoopTask != null && !_wsLoopTask.IsCompleted)
                        return;

                    _wsCts?.Dispose();
                    _wsCts = new CancellationTokenSource();
                    var token = _wsCts.Token;
                    _wsLoopTask = Task.Run(() => RunDovizComWebSocketLoopAsync(token), token);
                }
                finally
                {
                    _wsLifecycleLock.Release();
                }
            });
        }

        public async Task StopLiveWebSocketStreamAsync()
        {
            await _wsLifecycleLock.WaitAsync().ConfigureAwait(false);
            try
            {
                _isWsConnected = false;
                if (_wsCts != null)
                {
                    try { _wsCts.Cancel(); } catch { }
                    if (_wsLoopTask != null)
                    {
                        try { await _wsLoopTask.ConfigureAwait(false); } catch { }
                    }
                    _wsCts.Dispose();
                    _wsCts = null;
                }
                _wsLoopTask = null;
            }
            finally
            {
                _wsLifecycleLock.Release();
            }
        }

        private async Task RunDovizComWebSocketLoopAsync(CancellationToken ct)
        {
            // Initial HTTP seed so values are available before the first socket tick
            try { await UpdateRatesFromDovizComAsync().ConfigureAwait(false); } catch { }

            int reconnectAttempt = 0;
            while (!ct.IsCancellationRequested && !_disposed)
            {
                try
                {
                    using var ws = new ClientWebSocket();
                    ws.Options.AddSubProtocol("nokta-chat-json");
                    ws.Options.SetRequestHeader("Origin", "https://www.doviz.com");
                    ws.Options.KeepAliveInterval = TimeSpan.FromSeconds(20);

                    using var connectCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                    connectCts.CancelAfter(TimeSpan.FromSeconds(15));
                    await ws.ConnectAsync(new Uri("wss://socket.doviz.com"), connectCts.Token).ConfigureAwait(false);

                    _isWsConnected = true;
                    reconnectAttempt = 0;

                    int nickId = Random.Shared.Next(100, 999);
                    string authJson = $"{{\"action\":\"auth\",\"data\":{{\"username\":\"\",\"password\":\"\",\"joinTo\":\"info@USD,BRENT,EUR,gram-altin,GBP/webkullanici_{nickId}\"}}}}";
                    byte[] authBytes = Encoding.UTF8.GetBytes(authJson);
                    await ws.SendAsync(new ArraySegment<byte>(authBytes), WebSocketMessageType.Text, true, ct).ConfigureAwait(false);

                    // doviz.com closes socket sessions after 200s (webSocketTimeout = 200000); recycle cleanly at 185s
                    using var sessionCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                    sessionCts.CancelAfter(TimeSpan.FromSeconds(185));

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

                        string rawMsg = Encoding.UTF8.GetString(ms.GetBuffer(), 0, (int)ms.Length);
                        ProcessDovizSocketMessage(rawMsg);
                    }

                    if (ws.State == WebSocketState.Open)
                    {
                        try
                        {
                            byte[] discBytes = Encoding.UTF8.GetBytes("{\"action\":\"disconnect\",\"data\":{}}");
                            await ws.SendAsync(new ArraySegment<byte>(discBytes), WebSocketMessageType.Text, true, CancellationToken.None).ConfigureAwait(false);
                            await ws.CloseOutputAsync(WebSocketCloseStatus.NormalClosure, "recycle", CancellationToken.None).ConfigureAwait(false);
                        }
                        catch { }
                    }
                }
                catch (OperationCanceledException) when (ct.IsCancellationRequested)
                {
                    break;
                }
                catch
                {
                    _isWsConnected = false;
                }

                _isWsConnected = false;
                if (ct.IsCancellationRequested) break;

                reconnectAttempt = Math.Min(reconnectAttempt + 1, 4);
                int delayMs = reconnectAttempt == 1 ? 500 : reconnectAttempt * 1500;
                try
                {
                    await Task.Delay(delayMs, ct).ConfigureAwait(false);
                }
                catch (OperationCanceledException)
                {
                    break;
                }
            }
        }

        private void ProcessDovizSocketMessage(string rawJson)
        {
            if (string.IsNullOrWhiteSpace(rawJson)) return;
            try
            {
                using var doc = JsonDocument.Parse(rawJson);
                var root = doc.RootElement;
                if (root.ValueKind != JsonValueKind.Object) return;
                if (!root.TryGetProperty("a", out var actionProp) || actionProp.GetString() != "m") return;
                if (!root.TryGetProperty("m", out var mProp) || mProp.ValueKind != JsonValueKind.Object) return;
                if (!mProp.TryGetProperty("k", out var keyProp)) return;

                string rawKey = keyProp.GetString() ?? string.Empty;
                if (string.IsNullOrWhiteSpace(rawKey)) return;

                string dbCode = NormalizeCurrencyCode(rawKey);
                decimal spot = ExtractJsonDecimal(mProp, "sn");
                if (spot <= 0 && mProp.TryGetProperty("s", out var sProp))
                {
                    spot = ParseDovizComDecimal(sProp.GetString());
                }
                decimal bid = ExtractJsonDecimal(mProp, "bid");
                decimal ask = ExtractJsonDecimal(mProp, "ask");

                // doviz.com header bar displays data-socket-attr="s" -> c.sn (spot)
                decimal satis = spot > 0 ? spot : ask;
                if (satis <= 0) return;

                decimal alis = bid > 0 ? bid : Math.Round(satis * 0.9985m, 4);
                string displayName = dbCode switch
                {
                    "USD" => "ABD DOLARI (USD/TRY)",
                    "EUR" => "EURO (EUR/TRY)",
                    "GA" => "GRAM ALTIN (TRY)",
                    "BRENT" => "BRENT PETROL (USD)",
                    "GBP" => "İNGİLİZ STERLİNİ (GBP/TRY)",
                    _ => dbCode
                };

                bool changed = true;
                if (_liveMemoryRates.TryGetValue(dbCode, out var prev))
                {
                    changed = prev.Satis != satis || prev.Alis != alis;
                }

                var updatedKur = new DovizKur
                {
                    Id = _liveMemoryRates.TryGetValue(dbCode, out var existing) ? existing.Id : 0,
                    Kod = dbCode,
                    Isim = displayName,
                    Alis = alis,
                    Satis = satis,
                    EfektifAlis = alis,
                    EfektifSatis = satis,
                    Tarih = DateTime.Now
                };

                _liveMemoryRates[dbCode] = updatedKur;
                _lastLiveFetchUtc = DateTime.UtcNow;

                if (changed)
                {
                    try { OnLiveRatesUpdated?.Invoke(); } catch { }
                }

                if ((DateTime.UtcNow - _lastDbPersistUtc) >= DbPersistInterval)
                {
                    _lastDbPersistUtc = DateTime.UtcNow;
                    var snapshot = _liveMemoryRates.Values.ToList();
                    _ = Task.Run(async () =>
                    {
                        foreach (var k in snapshot)
                        {
                            try { await SaveDovizKurAsync(k).ConfigureAwait(false); } catch { }
                        }
                    });
                }
            }
            catch
            {
                // Ignore malformed socket frames
            }
        }

        private static decimal ExtractJsonDecimal(JsonElement obj, string propName)
        {
            if (!obj.TryGetProperty(propName, out var prop)) return 0m;
            if (prop.ValueKind == JsonValueKind.Number && prop.TryGetDecimal(out decimal d)) return d;
            if (prop.ValueKind == JsonValueKind.String && decimal.TryParse(prop.GetString()?.Replace(',', '.'), NumberStyles.Any, CultureInfo.InvariantCulture, out decimal p)) return p;
            return 0m;
        }

        private async Task<DovizKur?> GetSonDovizKurAsync(string kod)
        {
            if (string.IsNullOrWhiteSpace(kod)) return null;
            var latest = await _uow.DovizKurlari.GetLatestAsync().ConfigureAwait(false);
            return latest
                .Where(k => string.Equals(k.Kod, kod, StringComparison.OrdinalIgnoreCase))
                .OrderByDescending(k => k.Tarih)
                .FirstOrDefault();
        }

        private Task SaveDovizKurAsync(DovizKur kur) => _uow.DovizKurlari.SaveAsync(kur);

        public static string NormalizeCurrencyCode(string? dovizKodu)
        {
            if (string.IsNullOrWhiteSpace(dovizKodu)) return "USD";
            var upper = dovizKodu.Trim().ToUpperInvariant();
            return upper switch
            {
                "GRAM-ALTIN" or "GRAM_ALTIN" or "GRAMALTIN" or "ALTIN" or "XAU" or "GA" => "GA",
                "BRENT" or "BRENT-USD" => "BRENT",
                "DOLAR" or "USD/TRY" or "USD" => "USD",
                "EURO" or "EUR/TRY" or "EUR" => "EUR",
                _ => upper
            };
        }

        public async Task<decimal> GetLiveRateAsync(string dovizKodu)
        {
            var normalizedKod = NormalizeCurrencyCode(dovizKodu);
            try
            {
                // 1. Önce doğrudan doviz.com canlı verisini çek (15 saniyelik taze önbellek ile anlık veri garantisi)
                if ((DateTime.UtcNow - _lastLiveFetchUtc) >= LiveFetchCooldown || !_liveMemoryRates.ContainsKey(normalizedKod))
                {
                    await UpdateRatesFromDovizComAsync().ConfigureAwait(false);
                }

                if (_liveMemoryRates.TryGetValue(normalizedKod, out var liveKur) && liveKur.Satis > 0)
                {
                    return liveKur.Satis;
                }

                // 2. Doviz.com'a erişilemediyse veritabanındaki son kayda bak
                var kurRecord = await GetSonDovizKurAsync(normalizedKod).ConfigureAwait(false)
                                ?? await GetSonDovizKurAsync(dovizKodu).ConfigureAwait(false);

                if (kurRecord == null || kurRecord.Tarih.Date < DateTime.Today)
                {
                    await UpdateRatesFromTcmbAsync().ConfigureAwait(false);
                    kurRecord = await GetSonDovizKurAsync(normalizedKod).ConfigureAwait(false)
                                ?? await GetSonDovizKurAsync(dovizKodu).ConfigureAwait(false);

                    if (kurRecord == null || kurRecord.Tarih.Date < DateTime.Today)
                    {
                        await UpdateRatesFromExternalAsync().ConfigureAwait(false);
                        kurRecord = await GetSonDovizKurAsync(normalizedKod).ConfigureAwait(false)
                                    ?? await GetSonDovizKurAsync(dovizKodu).ConfigureAwait(false);
                    }
                }

                return kurRecord?.Satis ?? 0;
            }
            catch
            {
                if (_liveMemoryRates.TryGetValue(normalizedKod, out var memFallback) && memFallback.Satis > 0)
                {
                    return memFallback.Satis;
                }

                // İnternet yoksa veritabanındaki en son olanı döndür
                var fallback = await GetSonDovizKurAsync(normalizedKod).ConfigureAwait(false)
                               ?? await GetSonDovizKurAsync(dovizKodu).ConfigureAwait(false);
                return fallback?.Satis ?? 0;
            }
        }

        public async Task<bool> UpdateRatesFromDovizComAsync()
        {
            try
            {
                string cacheBusterUrl = $"https://www.doviz.com/?_t={DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()}";
                using var req = new HttpRequestMessage(HttpMethod.Get, cacheBusterUrl);
                req.Headers.TryAddWithoutValidation("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36");
                req.Headers.TryAddWithoutValidation("Cache-Control", "no-cache, no-store, must-revalidate");
                req.Headers.TryAddWithoutValidation("Pragma", "no-cache");

                using var res = await _http.SendAsync(req).ConfigureAwait(false);
                if (!res.IsSuccessStatusCode)
                {
                    return false;
                }

                var html = await res.Content.ReadAsStringAsync().ConfigureAwait(false);
                var parsedRates = ParseDovizComHtml(html);
                if (parsedRates.Count == 0)
                {
                    return false;
                }

                // Anlık canlı veriyi veritabanı yazımından bağımsız olarak hemen belleğe kaydet
                foreach (var kur in parsedRates)
                {
                    if (!string.IsNullOrWhiteSpace(kur.Kod))
                    {
                        _liveMemoryRates[kur.Kod] = kur;
                    }
                }
                _lastLiveFetchUtc = DateTime.UtcNow;
                try { OnLiveRatesUpdated?.Invoke(); } catch { }

                // Veritabanını gereksiz yere her saniye şişirmemek için 3 dakikada bir (veya ilk çekimde) kalıcı tabloya yaz
                if ((DateTime.UtcNow - _lastDbPersistUtc) >= DbPersistInterval)
                {
                    _lastDbPersistUtc = DateTime.UtcNow;
                    foreach (var kur in parsedRates)
                    {
                        try
                        {
                            await SaveDovizKurAsync(kur).ConfigureAwait(false);
                        }
                        catch (Exception dbEx)
                        {
                            System.Diagnostics.Debug.WriteLine($"Doviz.com DB Persist Warning ({kur.Kod}): {dbEx.Message}");
                        }
                    }
                }

                return true;
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine($"Doviz.com Fetch Error: {ex.Message}");
                return false;
            }
        }

        public List<DovizKur> ParseDovizComHtml(string html)
        {
            var results = new List<DovizKur>();
            if (string.IsNullOrWhiteSpace(html)) return results;

            var targets = new (string SocketKey, string DbCode, string DisplayName)[]
            {
                ("USD", "USD", "ABD DOLARI (USD/TRY)"),
                ("EUR", "EUR", "EURO (EUR/TRY)"),
                ("gram-altin", "GA", "GRAM ALTIN (TRY)"),
                ("BRENT", "BRENT", "BRENT PETROL (USD)"),
                ("GBP", "GBP", "İNGİLİZ STERLİNİ (GBP/TRY)")
            };

            foreach (var (socketKey, dbCode, displayName) in targets)
            {
                decimal spot = ExtractDovizComAttrValue(html, socketKey, "s");
                decimal bid = ExtractDovizComAttrValue(html, socketKey, "bid");
                decimal ask = ExtractDovizComAttrValue(html, socketKey, "ask");

                decimal satis = spot > 0 ? spot : ask;
                if (satis <= 0) continue;

                decimal alis = bid > 0 ? bid : Math.Round(satis * 0.9985m, 4);

                results.Add(new DovizKur
                {
                    Kod = dbCode,
                    Isim = displayName,
                    Alis = alis,
                    Satis = satis,
                    EfektifAlis = alis,
                    EfektifSatis = satis,
                    Tarih = DateTime.Now
                });
            }

            return results;
        }

        private decimal ExtractDovizComAttrValue(string html, string socketKey, string socketAttr)
        {
            var escapedKey = System.Text.RegularExpressions.Regex.Escape(socketKey);
            var escapedAttr = System.Text.RegularExpressions.Regex.Escape(socketAttr);

            var pattern1 = $@"data-socket-key=""{escapedKey}""[^>]*data-socket-attr=""{escapedAttr}""[^>]*>\s*([^<]+?)\s*<";
            var match = System.Text.RegularExpressions.Regex.Match(html, pattern1);
            if (!match.Success)
            {
                var pattern2 = $@"data-socket-attr=""{escapedAttr}""[^>]*data-socket-key=""{escapedKey}""[^>]*>\s*([^<]+?)\s*<";
                match = System.Text.RegularExpressions.Regex.Match(html, pattern2);
            }

            return match.Success ? ParseDovizComDecimal(match.Groups[1].Value) : 0m;
        }

        public decimal ParseDovizComDecimal(string? raw)
        {
            if (string.IsNullOrWhiteSpace(raw)) return 0m;
            var cleaned = raw.Trim()
                .Replace("$", "")
                .Replace("₺", "")
                .Replace("€", "")
                .Replace("%", "")
                .Replace("+", "")
                .Trim();

            if (cleaned.Contains(','))
            {
                cleaned = cleaned.Replace(".", "").Replace(',', '.');
            }

            return decimal.TryParse(cleaned, System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out decimal val)
                ? val
                : 0m;
        }

        public async Task UpdateRatesFromTcmbAsync()
        {
            var dovizComUpdated = await UpdateRatesFromDovizComAsync();
            try
            {
                if (!_http.DefaultRequestHeaders.Contains("User-Agent"))
                {
                    _http.DefaultRequestHeaders.TryAddWithoutValidation("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36");
                }
                var response = await _http.GetStringAsync("https://www.tcmb.gov.tr/kurlar/today.xml");
                var doc = XDocument.Parse(response);

                var yeniKurlar = doc.Descendants("Currency")
                    .Select(x => new DovizKur
                    {
                        Kod = x.Attribute("CurrencyCode")?.Value ?? "",
                        Isim = x.Element("Isim")?.Value ?? x.Element("CurrencyName")?.Value ?? "",
                        Alis = ParseDecimal(x.Element("ForexBuying")?.Value),
                        Satis = ParseDecimal(x.Element("ForexSelling")?.Value),
                        EfektifAlis = ParseDecimal(x.Element("BanknoteBuying")?.Value),
                        EfektifSatis = ParseDecimal(x.Element("BanknoteSelling")?.Value),
                        Tarih = DateTime.Today
                    })
                    .Where(x => !string.IsNullOrEmpty(x.Kod))
                    .ToList();

                foreach (var k in yeniKurlar)
                {
                    // Doviz.com'dan canlı çekilen ana kurları (USD, EUR, GA, BRENT, GBP) ezme
                    if (dovizComUpdated && (k.Kod == "USD" || k.Kod == "EUR" || k.Kod == "GBP"))
                        continue;
                    await SaveDovizKurAsync(k);
                }
                
                await UpdateSupplementalRatesAsync();
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine($"TCMB Error: {ex}. Switching to fallback.");
                if (!dovizComUpdated)
                {
                    await UpdateRatesFromExternalAsync(); 
                }
            }
        }

        public async Task UpdateRatesFromExternalAsync()
        {
            var tryBased = await _externalApi.GetExchangeRatesBackupAsync("TRY");
            if (tryBased.Count == 0)
            {
                try
                {
                    var usdBased = await _externalApi.GetExchangeRatesGlobalAsync("USD");
                    if (usdBased.TryGetValue("TRY", out decimal usdTry) && usdTry > 0)
                    {
                        await SaveDovizKurAsync(new DovizKur {
                            Kod = "USD", 
                            Isim = "ABD DOLARI", 
                            Alis = usdTry * 0.998m, 
                            Satis = usdTry, 
                            Tarih = DateTime.Today
                        });

                        if (usdBased.TryGetValue("EUR", out decimal usdEur) && usdEur > 0)
                        {
                            decimal eurTry = usdTry / usdEur;
                            await SaveDovizKurAsync(new DovizKur {
                                Kod = "EUR", 
                                Isim = "EURO", 
                                Alis = eurTry * 0.998m, 
                                Satis = eurTry, 
                                Tarih = DateTime.Today
                            });
                        }
                    }
                }
                catch { }
                return;
            }

            var targetCodes = new Dictionary<string, string> { 
                { "USD", "ABD DOLARI" }, 
                { "EUR", "EURO" }, 
                { "GBP", "İNGİLİZ STERLİNİ" } 
            };

            foreach(var kvp in targetCodes)
            {
                if (tryBased.TryGetValue(kvp.Key, out decimal rateToTry) && rateToTry > 0)
                {
                    decimal tryVal = 1 / rateToTry;
                    await SaveDovizKurAsync(new DovizKur {
                        Kod = kvp.Key, 
                        Isim = kvp.Value, 
                        Alis = tryVal * 0.998m, 
                        Satis = tryVal, 
                        Tarih = DateTime.Today
                    });
                }
            }

            await UpdateSupplementalRatesAsync();
        }

        public async Task UpdateSupplementalRatesAsync()
        {
            try 
            {
                var tryBased = await _externalApi.GetExchangeRatesBackupAsync("TRY");
                
                // Gold (XAU) and Silver (XAG) - API returns Troy Ounce rate; divide by 31.1034768m for Gram price
                const decimal TroyOunceToGram = 31.1034768m;
                var metals = new Dictionary<string, string> { 
                    { "XAU", "GRAM ALTIN" }, 
                    { "XAG", "GRAM GÜMÜŞ" } 
                };

                foreach(var kvp in metals)
                {
                    if (tryBased.TryGetValue(kvp.Key, out decimal rateToTry) && rateToTry > 0)
                    {
                        decimal tryVal = (1m / rateToTry) / TroyOunceToGram;
                        await SaveDovizKurAsync(new DovizKur {
                            Kod = kvp.Key, 
                            Isim = kvp.Value,
                            Alis = tryVal * 0.995m, 
                            Satis = tryVal, 
                            Tarih = DateTime.Today
                        });
                    }
                }
            }
            catch { }
        }

        public async Task<decimal> GetTcmbPolicyRateAsync()
        {
            try
            {
                var html = await _http.GetStringAsync("https://www.tcmb.gov.tr/");
                var match = System.Text.RegularExpressions.Regex.Match(html, @"politika faizi olan [^>]*yüzde\s*(\d+(?:[.,]\d+)?)");
                if (match.Success)
                {
                    var rateStr = match.Groups[1].Value.Replace(',', '.');
                    if (decimal.TryParse(rateStr, System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out decimal rate))
                    {
                        return rate;
                    }
                }
                
                var matchFallback = System.Text.RegularExpressions.Regex.Match(html, @"yüzde\s*(\d+(?:[.,]\d+)?)[^>]*politika faizi");
                if (matchFallback.Success)
                {
                    var rateStr = matchFallback.Groups[1].Value.Replace(',', '.');
                    if (decimal.TryParse(rateStr, System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out decimal rate))
                    {
                        return rate;
                    }
                }
            }
            catch (Exception ex)
            {
                System.Diagnostics.Debug.WriteLine($"Failed to fetch TCMB policy rate: {ex.Message}");
            }

            return 50.0m;
        }

        private decimal ParseDecimal(string? value)
        {
            if (string.IsNullOrWhiteSpace(value)) return 0;
            return decimal.TryParse(value.Trim().Replace(',', '.'), System.Globalization.NumberStyles.Any, System.Globalization.CultureInfo.InvariantCulture, out decimal result) ? result : 0;
        }

        public void Dispose()
        {
            if (_disposed) return;
            _disposed = true;
            try { _wsCts?.Cancel(); } catch { }
            try { _wsCts?.Dispose(); } catch { }
            try { _wsLifecycleLock.Dispose(); } catch { }
        }
    }
}
