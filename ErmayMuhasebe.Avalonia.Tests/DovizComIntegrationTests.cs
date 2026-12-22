using System;
using System.Linq;
using System.Net.Http;
using System.Threading.Tasks;
using ErmayMuhasebe.Repositories;
using ErmayMuhasebe.Repositories.Supabase;
using ErmayMuhasebe.Services;
using Xunit;
using Xunit.Abstractions;

namespace ErmayMuhasebe.Avalonia.Tests;

public class DovizComIntegrationTests : IDisposable
{
    private readonly ITestOutputHelper _output;
    private readonly HttpClient _http;
    private readonly IUnitOfWork _uow;
    private readonly DovizService _dovizService;

    public DovizComIntegrationTests(ITestOutputHelper output)
    {
        _output = output;
        _http = new HttpClient();
        var fakeClient = new FakeSupabaseDataClient();
        var yearContext = new YearContext();
        var settings = new LocalSettingsService();
        _uow = new SupabaseDataProvider(fakeClient, settings, yearContext);
        _dovizService = new DovizService(_uow, _http, new ExternalApiService(_http));
    }

    [Fact]
    public void ParseDovizComHtml_ExtractsUsdEurGramAltinAndBrentAccurately()
    {
        const string sampleHtml = @"
            <div class=""header"">
                <span class=""value"" data-socket-key=""gram-altin"" data-socket-attr=""s"" data-socket-animate=""true"">6.280,54</span>
                <span class=""value"" data-socket-key=""USD"" data-socket-attr=""s"" data-socket-animate=""true"">50,3656</span>
                <span class=""value"" data-socket-key=""EUR"" data-socket-attr=""s"" data-socket-animate=""true"">55,5597</span>
                <span class=""value"" data-socket-key=""BRENT"" data-socket-attr=""s"" data-socket-animate=""true"">$96,13</span>
                <span class=""value"" data-socket-key=""GBP"" data-socket-attr=""s"" data-socket-animate=""true"">66,6051</span>
            </div>";

        var parsed = _dovizService.ParseDovizComHtml(sampleHtml);

        var usd = parsed.FirstOrDefault(x => x.Kod == "USD");
        var eur = parsed.FirstOrDefault(x => x.Kod == "EUR");
        var ga = parsed.FirstOrDefault(x => x.Kod == "GA");
        var brent = parsed.FirstOrDefault(x => x.Kod == "BRENT");

        Assert.NotNull(usd);
        Assert.NotNull(eur);
        Assert.NotNull(ga);
        Assert.NotNull(brent);

        Assert.Equal(50.3656m, usd!.Satis);
        Assert.Equal(55.5597m, eur!.Satis);
        Assert.Equal(6280.54m, ga!.Satis);
        Assert.Equal(96.13m, brent!.Satis);
    }

    public void Dispose()
    {
        _http.Dispose();
    }
}
