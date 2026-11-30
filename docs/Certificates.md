# Certificates

This page covers choosing where WebJEA's certificates come from, how they're checked and selected, the permissions they need, and how to renew them. `Deploy.ps1` and its settings apply to Windows installs; for containers, see [Docker](Docker-Installation.md).

WebJEA's HTTPS listener can get its certificate from one of two places. Set **exactly one** of these in the settings file, and leave the other empty:

| | `CertPath`: a PFX file | `CertSubject`: the machine store |
|---|---|---|
| Best for | ACME certificates (Let's Encrypt and others) that renew every month or two | Internal CA certificates, including AD CS autoenrollment |
| On renewal | Nothing to do. Kestrel notices the new file and switches to it without a restart | Grant the service account read on the new private key, then restart the service ([below](#renewing-a-store-certificate)) |
| Private key | A file in a folder you lock down | Protected by Windows in the machine key store |

`Deploy.ps1` writes your choice to Kestrel's built-in configuration ([what it writes](Windows-Installation.md#settings-reference)).

## Certificate requirements

The HTTPS certificate needs:

* its **private key**;
* to allow **Server Authentication** (or have no enhanced key usage restriction at all); and
* to be in date, trusted by your users' browsers, and cover every host name in `SiteFQDNs` in its subject or SANs (wildcard SANs count). WebJEA still runs without these, but browsers will complain.

## Certificate checks

`Deploy.ps1` checks the HTTPS certificate before changing anything. It **stops** only when Kestrel couldn't serve the certificate at all: the private key or Server Authentication is missing, or a PFX can't be opened.

Everything else is your call, so `Deploy.ps1` **warns and carries on** when the certificate is out of date, expires within 30 days, doesn't cover every host name, or is not **trusted by this server**. A lab or self-signed certificate deploys without any extra setting.

*Not trusted by this server* means its chain doesn't build to a root in the machine's trust store, or its revocation check fails or can't be completed. Certificates from an internal enterprise CA are trusted once that CA's chain is installed, which domain-joined servers normally receive through Group Policy.

## File mode (`CertPath`)

### Where to put the PFX

Give the PFX a folder of its own, such as `C:\webjea\tls` (for `C:\webjea\tls\webjea.pfx`), next to the default `site`, `scripts` and `logs` folders. The folder should:

* **Hold only WebJEA's PFX files** (HTTPS and, if used, Graph). `Deploy.ps1` grants the service account read on the whole folder, because a renewal replaces the file and the new file takes its permissions from the folder. Don't point `CertPath` into your ACME client's own working folder: those hold the ACME account key and any DNS provider credentials.
* **Be outside `SitePath`, `ScriptsPath` and `LogPath`.** Upgrades replace the site folder, script authors may be able to write to the scripts folder, and the service account can write to the log folder, which would let it replace its own certificate. `Deploy.ps1` warns if `CertPath` is inside any of them.
* **Be on a local disk**, not a network share or a folder synced by OneDrive or Dropbox.
* **Be excluded from backups**, or backed up encrypted. A copy of a PFX without a password is a copy of the key.

Lock the folder down once, before the first deploy. This turns off inheritance and gives full control to SYSTEM (which the ACME client's renewal task runs as) and Administrators only. `Deploy.ps1` then adds read for the service account, and changes nothing else about the folder:

```powershell
New-Item -ItemType Directory C:\webjea\tls
icacls C:\webjea\tls /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)(F)' '*S-1-5-32-544:(OI)(CI)(F)'
```

The SIDs are SYSTEM and Administrators, so this also works on non-English Windows. If your ACME client runs as some other account, grant that account Modify on the folder too.

`Deploy.ps1` warns when a broad group (Everyone, Users, Authenticated Users and similar) can write to the folder, or read it while the PFX has no password.

### Password or not

A PFX without a password in a folder locked down as above is as safe as one with a password. The service account can read both the file and the password, and so can administrators. A password only protects copies of the file that end up somewhere else, such as a backup.

If the PFX has a password, pass it to `Deploy.ps1` as a parameter. It is never read from the settings file:

```powershell
.\Deploy.ps1 -SettingsFile .\settings.json -CertPassword (Read-Host -AsSecureString 'PFX password')
```

`Deploy.ps1` stores it in `appsettings.Production.json` for Kestrel, and later deploys reuse it, so you only pass it again when it changes. Renewals must keep using the same password.

### simple-acme / win-acme

[simple-acme](https://simple-acme.com) (the successor to [win-acme](https://win-acme.com)) can write each renewal straight to the PFX file with its `pfxfile` store:

```powershell
wacs.exe --source manual --host webjea.example.com `
    --validation cloudflare --cloudflareapitoken <token> `
    --store pfxfile --pfxfilepath C:\webjea\tls --pfxfilename webjea
```

* **Use DNS validation.** Choose a DNS plugin with `--validation` (Cloudflare above; Azure, Route 53, a script and others exist). HTTP validation needs the ACME server to reach this server on port 80 from the internet, which internal WebJEA servers usually can't do. Kestrel also holds port 80 whenever `HttpPort` is set, so the client's own HTTP listener couldn't bind it anyway.
* **Check the file name after the first run.** By default the file is named after the certificate's common name, and `--pfxfilename` overrides that. Set `CertPath` to the file it actually writes, e.g. `C:\webjea\tls\webjea.pfx`.
* **Leave the renewal task running as SYSTEM**, the default. Don't run it as the WebJEA service account: that account runs your users' scripts, and shouldn't be able to read the ACME account key or DNS credentials, or write its own certificate.
* **Don't pass `--reuse-privatekey`.** A new key with every renewal means a leaked key is only useful until the next one.
* Option names differ slightly between simple-acme and win-acme versions. Check `wacs.exe --help` for yours.

### Posh-ACME

[Posh-ACME](https://poshac.me) keeps certificates in its own profile folder, which also holds the ACME account key, so copy the PFX into the WebJEA folder after each renewal instead of pointing `CertPath` there. Copy to a temporary name and then rename it, so Kestrel never sees a half-written file:

```powershell
$cert = Get-PACertificate 'webjea.example.com'
Copy-Item $cert.PfxFullChain 'C:\webjea\tls\webjea.pfx.new' -Force
Move-Item 'C:\webjea\tls\webjea.pfx.new' 'C:\webjea\tls\webjea.pfx' -Force
```

Run this after `Submit-Renewal` in the same scheduled task. Posh-ACME protects its PFX files with the password `poshacme` unless you set `-PfxPass`, so deploy with `-CertPassword` set to that password.

### Confirming a renewal was picked up

Kestrel watches the PFX file and reloads it when it changes, with no restart. New connections get the new certificate; connections already open keep the old one until they close. To see which certificate is being served:

```powershell
function Get-ServedThumbprint([string]$HostName, [int]$Port = 443)
{
    $tcp = [Net.Sockets.TcpClient]::new($HostName, $Port)
    try
    {
        # Accept any certificate; this only reports which one is served
        $ssl = [Net.Security.SslStream]::new($tcp.GetStream(), $false, { $true })
        $ssl.AuthenticateAsClient($HostName)
        [Security.Cryptography.X509Certificates.X509Certificate2]::new($ssl.RemoteCertificate).Thumbprint
    }
    finally { $tcp.Dispose() }
}

Get-ServedThumbprint webjea.example.com
```

Compare it with the thumbprint of the new file: `(Get-PfxData C:\webjea\tls\webjea.pfx).EndEntityCertificates.Thumbprint` (add `-Password` if it has one).

## Store mode (`CertSubject`)

### How the certificate is selected

Kestrel picks the certificate from `LocalMachine\My` every time the service starts:

1. It finds certificates whose **subject contains** `CertSubject` (case-insensitive; SANs are not searched).
2. It skips any that have no private key or don't allow Server Authentication. It doesn't check whether the service account can read the key.
3. If the name (normally the CN) of any remaining certificate is **exactly** `CertSubject`, it considers only those. Otherwise, it considers them all.
4. It serves the one that **expires last**.

A renewed certificate with the same subject and a later expiry date takes over on the next service restart, without any settings change. So does a self-signed certificate, even if the one it replaces is trusted; `Deploy.ps1` warns when that is the case.

Keep `CertSubject` specific enough to match only the certificates you intend: `example.com` also matches `CN=intranet.example.com`, which can be served if no certificate is named exactly `example.com`. `Deploy.ps1` warns when the matches have different subjects.

`Deploy.ps1` always sets Kestrel's `AllowInvalid` option, so a certificate that is untrusted, expired or not valid yet doesn't stop WebJEA from starting. This is done to improve reliability on service start. The client browser still performs its own checks, so security is not reduced and certificate issues are more easily exposed. Kestrel doesn't check revocation when it selects a certificate, with or without `AllowInvalid`.

### Private key permissions

Putting the certificate in `LocalMachine\My` is not by itself enough for a non-admin service account. The store's contents are readable by everyone, but the *private key file* behind the certificate is normally readable only by `SYSTEM` and the local `Administrators` group. HTTPS doesn't work if the service account can't read that file — which is why running the service as an administrator "fixes" it.

`Deploy.ps1` grants the service account plain **Read** on that file as part of the Service section, so the account can stay an ordinary user. It does this for **every** certificate matching `CertSubject`, not just the one served today, so a renewal that is already imported works on the next restart.

To do it by hand, or to check what is currently granted: `certlm.msc` → the certificate → **All Tasks** → **Manage Private Keys** → Add. For a gMSA, click **Object Types** and tick *Service Accounts* first, or the account will not be found.

Certificates whose keys live in a TPM, HSM, or smart card have no file to permission this way. `Deploy.ps1` warns and moves on; grant access with that provider's own tooling.

### Renewing a store certificate

A renewed certificate normally has a **new** private key file, without the service account's access.

> [!IMPORTANT]
> Grant the service account read on the new key **before** the service next restarts for any reason. Kestrel switches to the renewal at that restart, and HTTPS doesn't work if the account can't read its key.

After importing or auto-enrolling a renewal, use this script to grant access and restart the service. It picks the match that expires last, so if `$subject` matches certificates with different names, check that `$cert` is the renewal before granting access:

```powershell
$subject = 'webjea.example.com'
$account = 'DOMAIN\gmsa1$'
$cert = Get-ChildItem Cert:\LocalMachine\My |
    Where-Object { $_.HasPrivateKey -and $_.Subject -like "*$subject*" } |
    Sort-Object NotAfter -Descending | Select-Object -First 1

# Find the key file behind the certificate (RSA keys; legacy CryptoAPI or CNG storage)
$rsa = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
$name = if ($rsa -is [Security.Cryptography.RSACng]) { $rsa.Key.UniqueName } else { $rsa.CspKeyContainerInfo.UniqueKeyContainerName }
$keyFile = "$env:ProgramData\Microsoft\Crypto\RSA\MachineKeys", "$env:ProgramData\Microsoft\Crypto\Keys" |
    ForEach-Object { Join-Path $_ $name } | Where-Object { Test-Path $_ } | Select-Object -First 1

icacls $keyFile /grant "${account}:(R)"
Restart-Service WebJEA
```

Instead of the script, you can grant access [by hand](#private-key-permissions) or re-run `.\Deploy.ps1 -SettingsFile .\settings.json -OnlySections Service`, then restart the service.

## Graph client certificate

In [Entra mode](Authentication-Entra.md), WebJEA uses a second certificate to call Microsoft Graph. It's usually self-signed, because Entra trusts the public key you uploaded to the app registration, not a CA. So it can last a year or two, and ACME doesn't apply: every renewal also needs a new upload. `Deploy.ps1` manages it when the settings file has `GraphCertSubject` or `GraphCertPath` ([settings reference](Windows-Installation.md#settings-reference)), and grants the service account **Read** on:

* **`GraphCertSubject`:** the private key of every certificate with that exact subject, [as for `CertSubject`](#private-key-permissions).
* **`GraphCertPath`:** the PFX's folder, which can be the same folder as `CertPath`.

Either way, WebJEA loads the certificate when the service starts, so a renewal takes effect at the next restart. To renew:

1. Create the new certificate with the **same subject** ([App registration, Option A](Entra-appreg.md#option-a-certificate-recommended)) and upload its `.cer` to the app registration. Keep the old one there until WebJEA has switched.
2. Put it where WebJEA reads it from:
   * **`GraphCertSubject`:** import it into `LocalMachine\My` with its private key, then re-run `.\Deploy.ps1 -SettingsFile .\settings.json -OnlySections Service` to grant the service account read on the new key. WebJEA uses the currently valid certificate with that exact subject that was issued last.
   * **`GraphCertPath`:** replace the PFX file, in a folder that follows [the same rules as `CertPath`](#where-to-put-the-pfx). If the password changed, re-run `Deploy.ps1` with `-GraphCertPassword`.
3. Restart the service, and check the log for `Entra: Graph client credential = certificate (...)`.
4. Delete the old certificate from the app registration.

`Deploy.ps1` warns when the Graph certificate expires within 30 days or isn't valid yet. Sign-in keeps working without it, but [group overage](Authentication-Entra.md#group-overage-users-in-more-than-200-groups), group display names and [revalidation](Authentication-Entra.md#near-real-time-revocation) don't.

# BLAH

Get a certificate covering the host name(s) users will browse to, ideally from a CA your users' browsers trust, and decide where WebJEA reads it from — see [Certificate Renewal](Certificates.md):
   * **A PFX file** (`CertPath`) — best for ACME certificates (Let's Encrypt and others) that renew every month or two: renewals are picked up without a restart. Put it in a folder of its own, e.g. `C:\webjea\tls\webjea.pfx` — see [where to put the PFX](Certificates.md#where-to-put-the-pfx).
   * **The machine store** (`CertSubject`) — best for internal CA certificates: import it into `LocalMachine\My` **with its private key** and note its subject (e.g. `CN=webjea.example.com` → `webjea.example.com`).

   Either way you don't adjust permissions yourself — `Deploy.ps1` grants the service account read access to the key or the PFX's folder, which is what lets that account stay a non-administrator. *Optional but strongly recommended — see [System Requirements](Windows-Requirements.md#certificate-recommended).*