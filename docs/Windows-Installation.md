# Installation

WebJEA ships with `Deploy.ps1`, which installs and configures a self-contained Windows Server deployment: WebJEA runs as a Kestrel-backed **Windows service** — IIS is not installed or used, and no .NET runtime needs to be installed on the server. The steps below get you to a working configuration.

If you are migrating from an existing IIS install, see the [migration guide](Migration.md).

## Have ready

* [ ] Domain name you will use
* [ ] [Certificate](Certificates.md) information
* [ ] Windows OS installed (Server 2025 recommended, but any supported Windows OS should work)
* [ ] **ONE** of the following: <br>*Running as SYSTEM or Network Service is not recommended, and NT AUTHORITY\LocalService is untested.  If these are use cases you think should be supported, open [Issue](https://github.com/markdomansky/webjea/issues).*
  * [ ] [group Managed Service Account (gMSA)](Managed-Service-Account.md)
  * [ ] Service Account
* [ ] Optional: [Entra App Registration](Entra-appreg.md)
* [ ] A working knowledge of JSON

## Typical/Recommended installation

1. [Download](https://github.com/markdomansky/WebJEA/releases) the release zip and extract it on the server. `Deploy.ps1` and `settings.template.json` are in the root of the zip.
2. Copy `settings.template.json` to `settings.json` and fill it in — every setting is described in the [settings reference](#settings-reference) below.
3. From an elevated prompt — the in-box **Windows PowerShell 5.1** (`powershell.exe`) or **PowerShell 7** (`pwsh`), either works — run:

   ```powershell
   .\Deploy.ps1 -SettingsFile .\settings.json
   ```

   Add `-TestOnly` to see what would change without changing it.

   If you only want Http with no Https (`HttpPort` is set without `HttpsPort`) — add `-AllowHttpWithoutRedirect` to confirm HTTP will be served with no redirect to HTTPS.

   Passwords are parameters, never settings — the settings file can't hold them:

   * `-ServicePassword` — the password of a regular (non-gMSA) `ServiceUserName`. Needed on the first deploy and when the account or its password changes; later deploys keep the stored credential.
   * `-CertPassword` — the password of a password-protected PFX at `CertPath`. Later deploys reuse the stored one.
   * `-GraphCertPassword` — the same, for the Graph client certificate PFX at `GraphCertPath` (Entra mode).

   ```powershell
   .\Deploy.ps1 -SettingsFile .\settings.json -ServicePassword (Read-Host -AsSecureString 'Service account password')
   ```

4. Browse to `https://<SiteFQDNs>/`. By default, machine local administrators (and nested groups) have access to the starter page, which executes a demo script exercising the major features of WebJEA so you can verify everything works.

`Deploy.ps1` copies the site files, creates and starts the Windows service, writes the production configuration, grants the service account the [folder access](Windows-Requirements.md#folder-permissions) it needs and read access to the HTTPS certificate and, if configured, the Entra Graph client certificate (the private key, or the PFX's folder), opens firewall ports, verifies Kerberos SPNs, and smoke-tests every configured binding — the [deployment guide](Migration.md) describes each step in detail. It warns, without changing anything, when the site, scripts or log folder is open to every user on the server.

## Settings reference

The settings file is consumed by the installer (`Deploy.ps1`). It uses JSON syntax.

| Setting | Description |
|---|---|
| `ServiceName` | The Windows service name to create. Default `WebJEA`. |
| `SitePath` | Where to place the application files — the release zip's `site` folder is copied here. |
| `SiteFQDNs` | Every host name WebJEA answers on, as an array — the name users browse to plus any aliases or load-balanced name. Requests for other names get HTTP 400. Each name must be covered by the certificate (subject or SAN, wildcard SANs count) when `HttpsPort` is enabled, must resolve to this server in DNS, and — for Kerberos — must have an `HTTP/<name>` SPN registered to the service account (`Deploy.ps1` checks and registers these). Wildcards are not accepted; spell each name out. For cert-less test installs without DNS, the machine name works. A single name may also be given as a plain string. |
| `ServiceUserName` | The account the WebJEA Windows service runs as. We strongly recommend a gMSA (trailing `$`, no password); see [Creating a gMSA](Managed-Service-Account.md#creating-a-gmsa). **Scripts execute as this account.** Alternately, use a standard domain or local account and pass its password with the `-ServicePassword` parameter — there is no password setting. |
| `HttpPort` <br> `HttpsPort` | Ports. Set a port number to listen, or `0`/omit to disable that listener. At least one must be enabled. `HttpsPort` requires `CertSubject` or `CertPath`. When both are set, HTTP is automatically and permanently redirected to HTTPS — there is no separate setting for this. <br>Kestrel binds these ports exclusively, unlike IIS's shared `http.sys` binding — nothing else on the server, including IIS, can also be listening on the same port. |
| `CertSubject` | **Machine-store certificate.** Text contained in the subject of the HTTPS certificate in `LocalMachine\My` — usually the host name in its CN (`webjea.example.com` for `CN=webjea.example.com`). It is matched as a case-insensitive substring of the subject, not the SANs, and when several certificates match, Kestrel prefers an exact name match, then the one that expires last ([details](Certificates.md#how-the-certificate-is-selected)) — so a renewed certificate is picked up on the next service restart with no settings change. `Deploy.ps1` grants `ServiceUserName` read access to the private key of every matching certificate ([details](Certificates.md#private-key-permissions)); a later renewal needs that grant again ([Certificate Renewal](Certificates.md#renewing-a-store-certificate)). Set this or `CertPath`, not both. |
| `CertPath` | **PFX file certificate.** Full path to a `.pfx` file, in a folder of its own ([where to put it](Certificates.md#where-to-put-the-pfx)). Kestrel reloads the file whenever it changes, so an ACME client renewing it in place needs no restart and no permission changes. `Deploy.ps1` grants `ServiceUserName` read access to the file's folder. For a password-protected PFX, pass the password with the `-CertPassword` parameter. Set this or `CertSubject`, not both. |
| `GraphCertSubject` | **Entra mode, optional: Graph client certificate in the machine store.** The certificate's **exact** subject, e.g. `CN=WebJEA-Graph` — unlike `CertSubject`, part of the name doesn't match. `Deploy.ps1` writes it to `AzureAd:ClientCredentials` (`StoreWithDistinguishedName`, `LocalMachine/My`) and grants `ServiceUserName` read access to the private key of every certificate with that subject. At startup WebJEA uses the currently valid one issued last, so a renewal imported before a deploy works after the next restart ([Certificate Renewal](Certificates.md#graph-client-certificate)). Set this or `GraphCertPath`, not both; leave both empty to [configure `AzureAd` yourself](Authentication-Entra.md#configure-webjea). |
| `GraphCertPath` | **Entra mode, optional: Graph client certificate in a PFX file.** Full path to the `.pfx`, e.g. `C:\webjea\certs\webjea-graph.pfx` — it can share `CertPath`'s folder. `Deploy.ps1` writes it to `AzureAd:ClientCredentials` (`Path`) and grants `ServiceUserName` read access to the file's folder. The file is read when the service starts, so restart it after replacing the file. For a password-protected PFX, pass the password with the `-GraphCertPassword` parameter. |
| `ScriptsPath` | Where the WebJEA scripts (and `webjea.json`) will be placed. If the folder already has any files, the starter-script copy is skipped to avoid overwriting customizations. |
| `LogPath` / `LogFile` | Folder and file name for the application log. |
| `LogUsageFile` | Simplified usage log, importable into Excel or other analysis tools. |

`Deploy.ps1` turns the port and certificate settings into Kestrel's native endpoint configuration — `Kestrel:Endpoints` in the site's `appsettings.Production.json`, with the certificate as `Subject`/`Store` (always `AllowInvalid: true`) or `Path` (plus `Password` for a protected PFX) — and owns that section: hand edits to `Kestrel:Endpoints` are overwritten on the next deploy. Other `Kestrel` settings (for example `Kestrel:Limits`) are left alone.

Likewise, when `GraphCertSubject` or `GraphCertPath` is set, `Deploy.ps1` owns `AzureAd:ClientCredentials` and replaces it on every deploy. The rest of `AzureAd` (`TenantId`, `ClientId`, …) and `Authentication` are still yours to fill in ([Entra ID](Authentication-Entra.md#configure-webjea)). With neither set, `AzureAd` isn't touched.


## Next steps

* [Usage](Usage.md) — how `webjea.json` and commands work
* [Windows authentication](Authentication-Windows.md) — Kerberos SPNs and AD group authorization
* [Entra ID authentication](Authentication-Entra.md) — cloud or non-domain deployments
* [PowerShell 7 compatibility](Powershell7.md) — before pointing WebJEA at existing scripts
