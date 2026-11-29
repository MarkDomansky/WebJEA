# Active Directory over LDAPS

A WebJEA command that looks up an Active Directory user, written so that it runs on a Windows server and in a Linux container. Linux has no ActiveDirectory module, so the scripts talk LDAP directly with `System.DirectoryServices.Protocols`, which ships with WebJEA on both platforms. Only how the scripts sign in to AD changes:

| | Windows server (domain-joined) | Linux container |
| --- | --- | --- |
| Signs in as | The WebJEA service account (e.g. its gMSA), with Kerberos | A bind account, with a simple bind over LDAPS |
| Secret stored | None | The bind account's password, in `AD_PASSWORD` |
| Trusts the DCs' certificates | Already, as a domain member | Your root CA, built into the image from `ca/` |
| Extra software | None | The OpenLDAP client library, built into the image (`Dockerfile`) |

If your scripts only ever run on Windows, the ActiveDirectory module (`Get-ADUser` and the rest) is simpler. Use this approach when the same scripts must also run in a container.

## What's here

- `scripts/Connect-Ldap.ps1`: the connection helper. Each AD script dot-sources it. It opens an LDAPS connection, binds, and leaves it in `$ldap`. It also defines `ConvertTo-LdapFilterValue`, which escapes user input for LDAP filters, and `Get-LdapValue`, which reads an attribute. It isn't listed in `webjea.json`, so users can't run it on its own.
- `scripts/ad.settings.json`: the server, port and search base.
- `scripts/Get-ADUserInfo.ps1`: the command. It takes a logon name and shows the account's details and groups.
- `scripts/webjea.json`: one command, **Look up a user (AD)**.
- `ca/`: where your root CA certificate goes, for the container.
- `Dockerfile`, `Dockerfile.dockerignore`, `docker-compose.yml`, `.env.example`: the container version.

## 1. Settings

In `scripts/ad.settings.json`:

- `Server`: a name on your domain controllers' LDAPS certificates, either the domain name (`contoso.com`, which DNS resolves to any DC) or one DC's name (`dc01.contoso.com`). LDAPS checks the name against the certificate, so an IP address or an alias won't work.
- `Port`: `636` (LDAPS), or `3269` to search the global catalog across domains.
- `BaseDN`: where searches start, e.g. `DC=contoso,DC=com`.

The domain controllers need certificates for LDAPS. With AD Certificate Services, they usually get them automatically. To check from a Windows machine, run `ldp.exe`, connect to the DC on port 636 with **SSL** ticked, and look for errors.

## 2a. Run it on a Windows server

1. Leave `AD_USERNAME` unset (it's a container setting). `Connect-Ldap.ps1` then binds with Kerberos as the account WebJEA runs as. Any domain account can read most user attributes; give the service account more rights only if your scripts change things.
2. Copy the four files in `scripts/` into your WebJEA scripts folder (the `BasePath` in your `webjea.json`, e.g. `C:\scripts`). Add the `aduser` command to your `webjea.json` rather than replacing it, and set its `PermittedGroups`.

## 2b. Run it in a container

1. **Root CA.** Export your domain's root CA certificate as Base-64 (PEM) into `ca/`, with a `.crt` extension ([ca/README.md](ca/README.md)).
2. **Bind account.** Create a dedicated AD user for the scripts, with a long random password, and grant it only what the scripts need. Reading users and groups needs no extra rights.
3. Copy `.env.example` to `.env` and fill it in. `TENANT_ID`, `CLIENT_ID` and `WEBJEA_CLIENT_SECRET` are WebJEA's own sign-in registration, as in [04-compose](../../docker/04-compose/). `AD_USERNAME` and `AD_PASSWORD` are the bind account.
4. In `scripts/webjea.json`, replace `you@contoso.com` with your UPN.
5. Start it:

   ```bash
   docker compose up -d
   ```

6. Browse to `http://localhost:8080` and run **Look up a user (AD)**.

The container must be able to resolve your AD domain and reach the domain controllers on port 636. If Docker's DNS can't resolve the domain, uncomment `dns:` in `docker-compose.yml` and list your domain's DNS servers.

A simple bind sends the password to the DC, so `Connect-Ldap.ps1` only ever binds over LDAPS, never plain LDAP on port 389.

## Writing more AD scripts

- Start each one with `$ErrorActionPreference = 'Stop'` and `. (Join-Path $PSScriptRoot 'Connect-Ldap.ps1')`, and dispose `$ldap` in a `finally` block, as `Get-ADUserInfo.ps1` does.
- Pass every value a user typed through `ConvertTo-LdapFilterValue` before it goes into a filter. Without it, input such as `*` or `)(` changes what the search matches.
- To change objects, use `ModifyRequest`, `AddRequest` and the other request classes in `System.DirectoryServices.Protocols`, and give the account only the rights those changes need.

Scripts run inside the WebJEA process, so they can read its environment variables, including `AD_PASSWORD`. That's fine for scripts you wrote and reviewed; don't add scripts you don't trust to the scripts folder.

## Troubleshooting

| Message | Cause |
| --- | --- |
| `The LDAP server is unavailable.` | Any failure before signing in: DNS, a firewall, no LDAPS certificate on the DC, a CA the container doesn't trust (`ca/`), or a `Server` name that isn't on the DC's certificate. The message is the same for all of them. |
| `The supplied credential is invalid.` | Wrong `AD_USERNAME` or `AD_PASSWORD`, or the account is disabled or locked out. Use a UPN (`svc-webjea-ldap@contoso.com`) or `DOMAIN\name`. |
| `No user with logon name ...` | Nothing matched under `BaseDN`. Check `BaseDN`, or use port 3269 (the global catalog) for users in other domains. |

To narrow down `The LDAP server is unavailable.` in a container, test from inside it with OpenLDAP's own tools, which give more detail:

```bash
docker compose exec -u root webjea sh -c 'apt-get update && apt-get install -y ldap-utils && \
    ldapsearch -d 1 -H ldaps://contoso.com -x -D "$AD_USERNAME" -w "$AD_PASSWORD" -b "DC=contoso,DC=com" -s base'
```
