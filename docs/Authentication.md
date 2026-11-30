# WebJEA Authentication

WebJEA supports two authentication modes, selected by `Authentication:Mode` in `appsettings.json` (in Docker, see [Environment Variables](#environment-variables)):

| Mode | Hosts | Identity source | Authorization |
|---|---|---|---|
| `Windows` | Windows only | Active Directory | Active Directory groups/users |
| `Entra` | Windows or Container | Entra ID (Azure AD) OIDC | Entra groups, users, or app roles |
| `DevAutoLogin` | Windows or Container | `appsettings.json` | Skips authentication, but simulates group lookups for testing. **Use with Caution** |

## Mode selection

- **Windows** is the default for domain-joined Windows Server deployments (self-hosted as a Windows service on Kestrel) with on-premises AD. Requires a Windows host.  It's a great entry point because most PowerShell users are familiar with Windows Server management.
- **Entra** is **required** for Linux containers but works great with both Windows and containers and can be deployed in the  cloud or locally.
- Development: use **DevAutoLogin** mode for local testing without an identity provider (Development environment only).

## Detailed guides

- [Windows mode](Authentication-Windows.md) — Kerberos/NTLM via Negotiate on Kestrel, SPN requirements, AD group resolution
- [Entra ID mode](Authentication-Entra.md) — OIDC sign-in, group object IDs, app roles, Microsoft Graph integration
- [Development auto-login](Dev.md) — Local development without an identity provider
- [API access](API.md) — Scripts and services calling WebJEA without a user.  *Works in all authentication modes.*

## Linux containers

`Authentication:Mode` must be `Entra` (or `DevAutoLogin`) in a Linux container — Windows/AD mode requires a Windows host and refuses to start elsewhere. Scripts run under `pwsh` on Linux, so Windows-specific modules (ActiveDirectory, IIS, etc.) are unavailable; see [Docker-Installation.md](Docker-Installation.md) and [Powershell7.md](Powershell7.md).

## Environment Variables

The `Authentication__Mode` environment variable can also be used to define the Entra or Windows Integrated auth.  On Windows, use `appsettings.json`.  For Docker, use .env.