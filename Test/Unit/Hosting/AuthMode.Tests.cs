using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc.Testing;
using Xunit;

namespace WebJEA.Tests.Hosting;

/// <summary>
/// Startup with a given Authentication:Mode. UseSetting, because Program reads the
/// mode before the host is built, where ConfigureAppConfiguration is not yet visible.
/// </summary>
public class AuthModeFactory : WebApplicationFactory<Program>
{
    private readonly string _mode;

    public AuthModeFactory(string mode)
    {
        _mode = mode;
    }

    protected override void ConfigureWebHost(IWebHostBuilder builder)
    {
        builder.UseEnvironment("Development");
        builder.UseSetting("Authentication:Mode", _mode);
    }
}

public class AuthModeTests
{
    // A quoted value is what `docker run --env-file` / `wslc run --env-file` pass
    // through from KEY="Entra"; it used to fall through to Windows auth.
    [Theory]
    [InlineData("\"Entra\"")]
    [InlineData("'Entra'")]
    [InlineData("Entr")]
    [InlineData("Entra ")]
    [InlineData("Negotiate")]
    [InlineData("")]
    public void UnknownMode_FailsStartupNamingTheValue(string mode)
    {
        using var factory = new AuthModeFactory(mode);

        var ex = Assert.Throws<InvalidOperationException>(() => factory.CreateClient());

        Assert.Contains($"Authentication:Mode '{mode}' is not supported", ex.Message);
    }

    [Theory]
    [InlineData("Windows")]
    [InlineData("windows")]
    public void WindowsMode_StillStarts(string mode)
    {
        // Windows auth needs a Windows host (CI runs these tests on windows-latest)
        if (!OperatingSystem.IsWindows()) return;
        using var factory = new AuthModeFactory(mode);

        using var client = factory.CreateClient();

        Assert.NotNull(client);
    }
}
