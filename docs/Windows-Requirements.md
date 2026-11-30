# Requirements

## Service account
> [!NOTE] Applies to Windows Server Deployment only

We strongly recommend a **gMSA** (group Managed Service Account) to run the WebJEA Windows service. A standard user account with a password also works — set `ServiceUserName`, and pass the password to `Deploy.ps1` with `-ServicePassword` (passwords are never stored in the settings file). Scripts execute in the context of this account, so grant it only the permissions your scripts need. For Windows authentication mode, the account must be able to read AD to resolve group membership ([Authentication-Windows.md](Authentication-Windows.md)).

**The service account does not need to be a local administrator.** The one thing that often pushed people into granting it admin rights is the HTTPS certificate's private key; `Deploy.ps1` handles that directly — see [Private key permissions](Certificates.md#private-key-permissions).

## IIS not installed (recommended)

> [!IMPORTANT]
> WebJEA now uses .NET 10's Kestrel web service and runs as a service.  This means it must exclusively own any ports it listens on.  In a typical install, WebJEA will own port 80 and 443, preventing IIS from using them.  If IIS is running on the same server, WebJEA must be configured to use different ports.  If not, whichever service starts first will take control of the ports and prevent the other service from using them.
>
> Best practice is isolation of services anyway, so WebJEA, which will generally be a highly-privileged service, should run on an dedicated Windows install.

## Certificate (recommended)

A certificate is not required (HTTP-only installs are possible), but if you pass sensitive data to or from users you may be exposing it to untrusted networks.

WebJEA reads the certificate from a **PFX file** (`CertPath`, required for containers) or the **`LocalMachine\My` store** (`CertSubject`). [Certificate Renewal](Certificates.md) helps you choose, and covers [what the certificate needs](Certificates.md#certificate-requirements), the checks `Deploy.ps1` makes, how the certificate is selected, permissions and renewal.

## Entra Application Registration

> [!NOTE] Applies to both Windows and container deployments, but only when using Entra Authentication

For Entra authentication, an app registration is required - see [Entra-appreg.md](Entra-appreg.md). If WebJEA uses a certificate to call Microsoft Graph, see [Graph client certificate](Certificates.md#graph-client-certificate) for its permissions and renewal.

## CPU / RAM

There are no firm requirements beyond the Microsoft recommendations for your Windows Server version — usage drives requirements. Expect roughly the cost of spinning up a PowerShell 7 runspace per execution plus typical ASP.NET Core consumption. WebJEA has been demonstrated to work on 1 CPU and 1 GB of RAM and runs reliably on Windows Server Desktop Experience with 2 CPU and 4 GB of RAM; what your scripts do will drive the requirements.

## Disk

The application itself is a few hundred MB (self-contained .NET plus the embedded PowerShell engine). Beyond that, disk usage is driven by your scripts and log files.

### Folder permissions

The service account needs this access to the folders in the settings file:

| Folder        | Access         | Why                                                                                                    |
| ------------- | -------------- | ------------------------------------------------------------------------------------------------------ |
| `SitePath`    | Read & execute | Runs `WebJEA.exe` and reads its configuration. WebJEA writes nothing here.                             |
| `ScriptsPath` | Read & execute | Reads `webjea.json` and the scripts. Scripts that write files need more, on the folders they write to. |
| `LogPath`     | Modify         | Creates, appends to and archives the log files.                                                        |

`Deploy.ps1` grants only what is missing, and never removes an entry or changes inheritance. Access the account already has through Everyone, Authenticated Users, Users or Service counts, so a default install usually gets a new entry on `LogPath` only.

Because `Deploy.ps1` leaves your permissions alone, it **warns** when one of these folders is open to everyone on the server instead:

* **Write access for a broad group** (Everyone, Authenticated Users, Users, Interactive, Guests, Domain Users) on any of the three. Anyone who can sign in to the server could then change what WebJEA runs: drop a DLL next to `WebJEA.exe`, or edit a script that runs as the service account. Folders created under `C:\` get this by default: Windows Server lets Users create files in subfolders, and Windows 10/11 gives Authenticated Users Modify.
* **Read access for a broad group** on `SitePath`, once `appsettings.Production.json` holds a secret (`AzureAd:ClientSecret`, the password of a `CertPath` or `GraphCertPath` PFX, or a whole PFX in a `ClientCredentials` entry).

To restrict a folder, turn off inheritance and grant only SYSTEM, Administrators and the service account. The well-known SIDs make this work on non-English Windows too:

```powershell
$account = 'DOMAIN\gmsa1$'
$sid = ([System.Security.Principal.NTAccount]$account).Translate([System.Security.Principal.SecurityIdentifier]).Value
$folders = [ordered]@{ 'C:\webjea\site' = 'RX'; 'C:\webjea\scripts' = 'RX'; 'C:\webjea\logs' = 'M' }
foreach ($folder in $folders.GetEnumerator())
{
    # SYSTEM and Administrators get full control; the service account gets what the table above lists
    icacls $folder.Key /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)(F)' '*S-1-5-32-544:(OI)(CI)(F)' "*${sid}:(OI)(CI)($($folder.Value))"
}
```

> [!NOTE]
> `/inheritance:r` removes every entry the folder inherited, including access you granted on a parent folder such as `C:\webjea`. Entries added directly to the folder, such as a group of script authors on `ScriptsPath`, are kept. Grant anything else on the folder itself; `Deploy.ps1` leaves those entries alone.

## PowerShell

Currently, nothing to install: WebJEA hosts PowerShell 7 in-process, and the engine ships inside the web application. Scripts execute under PowerShell 7 — see [Powershell7.md](Powershell7.md) for the (small) compatibility differences from Windows PowerShell 5.1. `Deploy.ps1` itself is *run from* either edition — the in-box Windows PowerShell 5.1 (`powershell.exe`) or PowerShell 7 (`pwsh`) — elevated. No PowerShell Gallery access, DSC modules or WinRM configuration are required; it uses in-box tooling only.

> [!WARNING] Deprecation Warning
> In a future version, `Deploy.ps1` will require PowerShell 7.
