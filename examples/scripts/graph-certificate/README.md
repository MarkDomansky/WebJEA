# Microsoft Graph with a certificate

A WebJEA command that reads a user's details from Microsoft Graph, signing in as an app registration with a certificate (app-only, no stored secret). The same scripts run on a Windows server and in a Linux container. Only where the certificate comes from changes:

| | Windows server | Linux container |
| --- | --- | --- |
| Certificate | `Cert:\LocalMachine\My`, by subject | A PFX file mounted at `/certs` |
| Setting in `graph.settings.json` | `CertificateSubject` | `CertificatePath` |
| Graph modules | `Install-PSResource` on the server | Built into the image (`Dockerfile`) |

## What's here

- `scripts/Connect-Graph.ps1`: the connection helper. Each Graph script dot-sources it. It loads the certificate from the store or from a PFX file, then runs `Connect-MgGraph`. It isn't listed in `webjea.json`, so users can't run it on its own.
- `scripts/graph.settings.json`: tenant ID, client ID, and where the certificate is.
- `scripts/Get-GraphUser.ps1`: the command. It takes a UPN and shows that user's account details.
- `scripts/webjea.json`: one command, **Look up a user (Graph)**.
- `Dockerfile`, `Dockerfile.dockerignore`, `docker-compose.yml`, `.env.example`: the container version.

## 1. An app registration for the scripts

The scripts sign in as their own app registration. This is separate from the one WebJEA uses to sign users in ([Entra App Registration](../../../docs/Entra-appreg.md)), so the permissions your scripts need aren't attached to WebJEA's sign-in.

1. In the Entra admin center, go to **App registrations** → **New registration**. Name it, for example, `WebJEA-Scripts`, with no redirect URI. Note the **Directory (tenant) ID** and **Application (client) ID**.
2. Under **API permissions**, add **Microsoft Graph** → **Application permissions** → `User.Read.All`, then **Grant admin consent**. Add whatever your own scripts need in the same way.
3. Create the certificate (next step) and upload its public key under **Certificates & secrets** → **Certificates**.

Put the two IDs in `scripts/graph.settings.json`.

## 2. The certificate

**Windows server:** create it in the machine store, in an elevated PowerShell on the WebJEA server, and export the public key to upload:

```powershell
$cert = New-SelfSignedCertificate -Subject 'CN=WebJEA-Scripts' -CertStoreLocation 'Cert:\LocalMachine\My' `
    -KeySpec Signature -KeyAlgorithm RSA -KeyLength 2048 -KeyExportPolicy NonExportable `
    -NotAfter (Get-Date).AddYears(2)
Export-Certificate -Cert $cert -FilePath .\WebJEA-Scripts.cer
```

Then give the WebJEA service account **Read** on the certificate's private key, the same way as for WebJEA's own Graph certificate ([Granting the key permission by hand](../../../docs/Entra-appreg.md#option-a-certificate-recommended)). In `graph.settings.json`, set `"CertificatePath": ""` and `"CertificateSubject": "CN=WebJEA-Scripts"`.

**Linux container:** create a PFX file and the public key to upload:

```bash
mkdir -p certs
openssl req -x509 -newkey rsa:2048 -nodes -days 730 -keyout scripts.key -out WebJEA-Scripts.cer -subj "/CN=WebJEA-Scripts"
openssl pkcs12 -export -inkey scripts.key -in WebJEA-Scripts.cer -out certs/graph-scripts.pfx
rm scripts.key
```

`graph.settings.json` already points at `/certs/graph-scripts.pfx`. The PFX password goes in `.env` as `GRAPH_CERT_PASSWORD`. The container's `app` user (UID 1654) must be able to read the file (`chmod 644 certs/graph-scripts.pfx` on a Linux host).

## 3a. Run it on a Windows server

1. Install the Graph modules for all users, in an elevated PowerShell 7 (`pwsh`):

   ```powershell
   Install-PSResource -Name Microsoft.Graph.Authentication, Microsoft.Graph.Users -Scope AllUsers -TrustRepository
   ```

   That installs them in `C:\Program Files\PowerShell\Modules`, where WebJEA's PowerShell engine finds them ([PowerShell 7](../../../docs/Powershell7.md)).

2. Copy the four files in `scripts/` into your WebJEA scripts folder (the `BasePath` in your `webjea.json`, e.g. `C:\scripts`). Add the `graphuser` command to your `webjea.json` rather than replacing it, and replace `you@contoso.com` with who may run it.

## 3b. Run it in a container

1. Copy `.env.example` to `.env` and fill it in. `TENANT_ID`, `CLIENT_ID` and `WEBJEA_CLIENT_SECRET` are WebJEA's own sign-in registration, as in [04-compose](../../docker/04-compose/). `GRAPH_CERT_PASSWORD` is the scripts' PFX password.
2. In `scripts/webjea.json`, replace `you@contoso.com` with your UPN.
3. Start it:

   ```bash
   docker compose up -d
   ```

4. Browse to `http://localhost:8080` and run **Look up a user (Graph)**.

The `Dockerfile` downloads the Graph modules in the .NET SDK image (the published WebJEA image has no `pwsh` to install them with) and copies them to `/usr/local/share/powershell/Modules`. To pin module versions, add `-Version` to `Save-PSResource`.

## Writing more Graph scripts

- Start each one with `$ErrorActionPreference = 'Stop'` and `. (Join-Path $PSScriptRoot 'Connect-Graph.ps1')`.
- Add the modules it imports to the `Save-PSResource` line in the `Dockerfile` and to the `Install-PSResource` command on Windows.
- Add the Graph application permissions it needs to the scripts' app registration, and grant admin consent.

> [!IMPORTANT]
> The Graph module keeps one connection for the whole WebJEA process, so a connection made in one script run is still there in the next, even for a different script or user. `Connect-Graph.ps1` connects on every run for that reason. Use one app registration for all the Graph scripts on a WebJEA instance: if scripts that sign in as different app registrations run at the same moment, one can end up using the other's connection. For different permissions, run separate instances ([06-compose-nginx-subsites](../../docker/06-compose-nginx-subsites/)).

Scripts also run inside the WebJEA process, so they can read its environment variables, including `GRAPH_CERT_PASSWORD` and WebJEA's own `AzureAd__*` settings. That's fine for scripts you wrote and reviewed; don't add scripts you don't trust to the scripts folder.

## Troubleshooting

`Connect-Graph.ps1` reports Entra's reason when the connection fails:

| Message | Fix |
| --- | --- |
| `AADSTS700027` (the certificate isn't registered on the app) | Upload the `.cer` that belongs to this PFX or store certificate to the scripts' app registration. |
| `AADSTS700016` (application not found in the directory) | Wrong client ID in `graph.settings.json`, or the app registration is in another tenant. |
| `AADSTS90002` (tenant not found) | Wrong tenant ID in `graph.settings.json`. |
| `The certificate data cannot be read with the provided password` | Wrong `GRAPH_CERT_PASSWORD`. |
| `No valid certificate with subject ...` | The certificate isn't in `LocalMachine\My`, has expired, or has no private key. |
| `Keyset does not exist` | The WebJEA service account can't read the private key. Grant it **Read** (step 2). |
| `Insufficient privileges` from `Get-MgUser` | Add the application permission and grant admin consent. |
