<#
.SYNOPSIS
    Connects to Microsoft Graph with a certificate, on Windows or in a Linux container.
.DESCRIPTION
    Dot-source it near the top of each script that calls Graph:

        . (Join-Path $PSScriptRoot 'Connect-Graph.ps1')

    It reads graph.settings.json from the same folder:

        TenantId            Directory (tenant) ID.
        ClientId            Application (client) ID of the app registration the scripts
                            sign in as (not WebJEA's own sign-in registration).
        CertificatePath     A PFX file. Its password, if any, comes from the
                            GRAPH_CERT_PASSWORD environment variable. Use this in containers.
        CertificateSubject  A certificate in Cert:\LocalMachine\My, e.g. CN=WebJEA-Scripts.
                            Windows only; used when CertificatePath is empty. The newest valid
                            certificate with this subject is used, so a renewal needs no change.

    It isn't listed in webjea.json, so users can't run it on its own.
#>

$graphSettings = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'graph.settings.json') | ConvertFrom-Json

if ($graphSettings.CertificatePath) {
    $graphCert = [System.Security.Cryptography.X509Certificates.X509CertificateLoader]::LoadPkcs12FromFile(
        $graphSettings.CertificatePath, $env:GRAPH_CERT_PASSWORD)
}
elseif ($graphSettings.CertificateSubject) {
    $graphCert = Get-ChildItem -Path Cert:\LocalMachine\My |
        Where-Object { $_.Subject -eq $graphSettings.CertificateSubject -and $_.HasPrivateKey -and $_.NotAfter -gt (Get-Date) } |
        Sort-Object -Property NotBefore -Descending |
        Select-Object -First 1
    if (-not $graphCert) {
        throw "No valid certificate with subject '$($graphSettings.CertificateSubject)' and a private key in Cert:\LocalMachine\My."
    }
}
else {
    throw 'Set CertificatePath or CertificateSubject in graph.settings.json.'
}

# The Graph module keeps one connection for the whole WebJEA process, shared by every
# script run. Connecting on every run makes sure this one uses this app registration.
try {
    Connect-MgGraph -TenantId $graphSettings.TenantId -ClientId $graphSettings.ClientId -Certificate $graphCert -NoWelcome -ErrorAction Stop
}
catch {
    # The reason (an AADSTS code, e.g. a certificate the app registration doesn't
    # have) is in the innermost exception; the outer message only says it failed.
    $reason = $_.Exception
    while ($reason.InnerException) { $reason = $reason.InnerException }
    throw "Connecting to Microsoft Graph failed: $($reason.Message)"
}
