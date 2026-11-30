# Running WebJEA in Docker

WebJEA publishes prebuilt Linux container images with every release, and ships the Docker configuration to build them yourself under [docker/](../docker/). Working setups to copy, from a single `docker run` to several instances behind nginx, are in [examples/](../examples/).

Check the [Docker Requirements](Docker-Requirements.md) first. They cover the container host, network access, CPU, memory, disk space and folder permissions.

## Have ready

* [ ] A container host that meets the [requirements](Docker-Requirements.md#container-host)
* [ ] The host name users will browse to (or `localhost` for testing)
* [ ] A [certificate](Docker-Requirements.md#certificate) for that host name (not needed for `http://localhost`)
* [ ] An [Entra App Registration](Entra-appreg.md), with a client certificate or secret
* [ ] Any [PowerShell modules](#powershell-modules-and-other-systems) your scripts need
* [ ] A working knowledge of JSON

## Images and tags

The image is `ghcr.io/markdomansky/webjea`, mirrored to Docker Hub as `markdomansky/webjea`. It comes in two variants: minimal, and `-pwsh`, which adds interactive PowerShell for [troubleshooting](#troubleshooting). Every release pushes the same tags to both registries:

| Release | Minimal image | Troubleshooting image |
| --- | --- | --- |
| GA, e.g. `2100.1.0` | `2100.1.0`, `2100.1`, `2100`, `latest` | `2100.1.0-pwsh`, `2100.1-pwsh`, `2100-pwsh`, `latest-pwsh` |
| Beta, e.g. `2100.0.0-beta.2` | `2100.0.0-beta.2`, `beta` | `2100.0.0-beta.2-pwsh`, `beta-pwsh` |
| Alpha, e.g. `2100.0.0-alpha.7` | `2100.0.0-alpha.7`, `alpha` | `2100.0.0-alpha.7-pwsh`, `alpha-pwsh` |

Pin an exact version (`2100.1.0`) in production and update deliberately; `latest`, `2100` and `2100.1` move with each GA release, and `alpha`/`beta` follow their prerelease channels. Prereleases never move `latest`.

```bash
docker pull ghcr.io/markdomansky/webjea:latest
docker pull markdomansky/webjea:latest          # Docker Hub mirror, identical image
```

> [!NOTE]
> Until the first 2100 GA release, `latest` does not exist for this version of WebJEA — use `alpha` or `beta` (or an exact prerelease version) instead.

## Entra ID app registration setup

The container uses Entra ID, which requires an app registration in your Entra ID tenant. Follow the step-by-step walkthrough in [Entra App Registration](Entra-appreg.md) (create the registration, enable ID tokens, add the groups claim, add a client credential and grant Graph permission), then map the values you collected to environment variables.

In your `docker-compose.yml` or `.env` file, set:

```bash
AzureAd__Instance=https://login.microsoftonline.com/
AzureAd__TenantId=<Directory (tenant) ID from step 1>
AzureAd__ClientId=<Application (client) ID from step 1>
Authentication__Mode=Entra
```

Then add **one** client credential from [Step 4](Entra-appreg.md#step-4-add-a-client-credential).

**Certificate (recommended):** mount the PFX file read-only and point WebJEA at it:

```yaml
environment:
  AzureAd__ClientCredentials__0__SourceType: Path
  AzureAd__ClientCredentials__0__CertificateDiskPath: /certs/graph.pfx
  AzureAd__ClientCredentials__0__CertificatePassword: ${WEBJEA_GRAPH_PFX_PASSWORD}
volumes:
  - ./certs:/certs:ro
```

The container's `app` user must be able to read the file (e.g. `chmod 644 certs/graph.pfx`, protected by its password); see [Folder permissions](Docker-Requirements.md#folder-permissions). If your secret store can only inject environment variables, use `SourceType: Base64Encoded` with `AzureAd__ClientCredentials__0__Base64EncodedValue` set to the Base64 of the whole `.pfx` (plus `CertificatePassword` as above), and no volume.

**Client secret:**

```bash
AzureAd__ClientSecret=<Value from step 4>
```

If using a compose `.env` file, store the secret or PFX password securely (not in version control) and reference it, e.g. `AzureAd__ClientSecret=${WEBJEA_CLIENT_SECRET}`.

## Quick start

The [examples](../examples/) are complete setups to copy. 01 to 06 each add one thing to the one before; 07 and 08 each add one thing to 04:

| Example | What it adds |
| --- | --- |
| [01-run-env-file](../examples/docker/01-run-env-file/) | `docker run` with an `.env` file and the starter scripts, on `http://localhost` |
| [02-https](../examples/docker/02-https/) | HTTPS from the container, with a PFX certificate |
| [03-own-scripts](../examples/docker/03-own-scripts/) | Your own `webjea.json` and scripts, bind-mounted or built into an image |
| [04-compose](../examples/docker/04-compose/) | The same container in a `docker-compose.yml` |
| [05-compose-nginx](../examples/docker/05-compose-nginx/) | nginx in front, handling HTTPS |
| [06-compose-nginx-subsites](../examples/docker/06-compose-nginx-subsites/) | Several instances behind one nginx, routed by path |
| [07-powershell-modules](../examples/docker/07-powershell-modules/) | PowerShell modules built into the image |
| [08-ssh-remoting](../examples/docker/08-ssh-remoting/) | PowerShell remoting to other servers, over SSH |

To run your own scripts with Docker Compose, start from [04-compose](../examples/docker/04-compose/):

1. Copy the folder. It has a `docker-compose.yml`, a `Dockerfile` that builds your scripts into the image, and a sample `scripts/` folder.
2. Put your `webjea.json` and `.ps1` scripts in `scripts/`. In `webjea.json`, set `"BasePath": "/webjea/scripts"` and use Entra group object IDs, app role values, or UPNs in `PermittedGroups` (see [Authentication-Entra.md](Authentication-Entra.md#authorizing-users)).
3. Copy `.env.example` to `.env` and fill in your Entra values and the image tag (Entra ID is required; for Windows/AD authentication see [Windows-Installation.md](Windows-Installation.md)). Keep this file out of version control.
4. On a Linux host, create the `logs` folder and let the container write to it: `mkdir -p logs && sudo chown 1654 logs` (see [Folder permissions](Docker-Requirements.md#folder-permissions)).
5. Build and run:

   ```bash
   docker compose up -d
   ```

   This builds a small image on top of the published one with `./scripts` baked in, then starts it. The app listens on port 8080 in the container (mapped to 8080 on the host). After changing a script, or to upgrade (change `WEBJEA_TAG`), run `docker compose up -d` again; it rebuilds every time.

### Your scripts in the image

The example compose files don't mount your scripts. Instead, each one builds the `Dockerfile` next to it (for example [04-compose/Dockerfile](../examples/docker/04-compose/Dockerfile)), which starts `FROM` the published image and then:

1. deletes everything in `/webjea/scripts` (the demo scripts), and
2. copies in the source folder named by the `SCRIPTS` build arg (`./scripts`, or `./hr/scripts` and `./finance/scripts` in the sub-sites example).

Comment out those two steps to run the container with the default demo scripts instead. The copied files are set to root-owned and world-readable, like the published image. `pull_policy: build` makes every `docker compose up` rebuild, so script changes take effect on the next `up`. Add `--pull` (`docker compose build --pull`) to refresh the base image for the same tag.

Baking the scripts in means a running container can't drift from what you built, and the same image runs anywhere. If you'd rather edit scripts live on the host, remove the two steps and bind-mount the folder instead (`- ./scripts:/webjea/scripts:ro` under `volumes:`). [03-own-scripts](../examples/docker/03-own-scripts/) shows both ways.

### Starter scripts

The image includes the same starter `webjea.json`, `overview.ps1` and `validate.ps1` as the release zip, already at `/webjea/scripts`, adjusted for the container (see [Starter permissions](#starter-permissions)). What you see depends on how the folder is mounted:

| Mount | `/webjea/scripts` contains |
| --- | --- |
| None | the starter files |
| New named volume (`-v webjea-scripts:/webjea/scripts`) | the starter files, copied in on first use; edit them as root (`docker exec -u root ...`) |
| Bind mount (`./scripts:/webjea/scripts`) | only what's in the host folder; the starter files are hidden |

The example compose files use none of these. They build an image with your own scripts in place of the starter files (see [Your scripts in the image](#your-scripts-in-the-image)).

To start your own scripts folder from the starter files, copy them out of the image:

```bash
docker create --name webjea-tmp ghcr.io/markdomansky/webjea:latest
docker cp webjea-tmp:/webjea/scripts/. ./scripts/
docker rm webjea-tmp
```

In the image, `/webjea/scripts` is owned by root and world-readable (directories 755, files 644). The app runs as the non-root `app` user and only reads it, so a compromised app process can't rewrite the scripts it runs. With a bind mount, the host folder's permissions apply instead; see [Folder permissions](Docker-Requirements.md#folder-permissions).

#### Starter permissions

The image's `webjea.json` differs from the release zip's in three values. The zip's Windows defaults (`c:\scripts`, `.\Administrators`) mean nothing in a container:

| Setting | Release zip | Image |
| --- | --- | --- |
| `BasePath` | `c:\scripts` | `/webjea/scripts` |
| Global `PermittedGroups` | `.\Administrators` | `WebJEA.Admins` |
| `overview` command `PermittedGroups` | `.\Administrators` | `*` (any signed-in user) |

Any signed-in user can open the overview page, so you can check sign-in before you set up any groups. Members of `WebJEA.Admins` get every command. `WebJEA.Admins` can be the display name of an Entra group or an [app role](Entra-advanced.md#app-roles) value. To use a group object ID instead, replace the entry (see [Authentication-Entra.md](Authentication-Entra.md#authorizing-users)).

### Building from source

Every example under [examples/](../examples/) builds on the published image. To build the image yourself instead (e.g. to test local changes), run this from the repository root:

```bash
docker build -f docker/Dockerfile -t webjea .
```

Add `--target pwsh` for the troubleshooting variant, or `--platform linux/arm64` for Arm hosts. To run the result with one of the compose files, set its `image:` to your local tag. Self-built images use placeholder telemetry credentials, so they send no telemetry.

For contributors, [Test/Integration/docker/Start-IntegrationContainer.ps1](../Test/Integration/docker/Start-IntegrationContainer.ps1) rebuilds the image from the working tree on every run (tagged `webjea:integration`) and runs it with `wslc`, the container CLI that ships with WSL, so Docker Desktop isn't required. Its Entra settings come from a gitignored `.env` that you copy from the committed `.env.example`.

## Multiple instances (sub-sites) and scaling

Containers replace the old IIS sub-application installs: instead of installing several credentialed instances into subfolders of one site, run **one container per instance** behind a reverse proxy. See [05-compose-nginx](../examples/docker/05-compose-nginx/) for a single instance behind a proxy, and [06-compose-nginx-subsites](../examples/docker/06-compose-nginx-subsites/) for several instances behind one path-routed proxy.

### Path routing vs. host routing

- **Path routing** (`https://host/hr/` routed to an instance with `WebJEA__PathBase=/hr`): one host name and certificate serves every instance, but the proxy must **not** strip the path prefix — the app itself serves under `/hr/...`, so `proxy_pass` needs the full URI, not a trailing-slash rewrite. Each instance also needs its own Entra app registration with a matching redirect URI (`https://host/hr/signin-oidc`).
- **Host routing** (`https://hr.webjea.corp.com/`): a distinct host name per instance, proxied with a plain `proxy_pass` and no `WebJEA__PathBase` at all. Simpler than path routing if you control DNS and can issue a host name (and certificate SAN) per instance.

### Scaling replicas

WebJEA's session state is in-memory per container, so scaling an instance beyond one replica requires the proxy to keep a client pinned to the same container — the example `nginx.conf` uses `ip_hash` for this. The alternative is a distributed session store (e.g. Redis-backed session state), which WebJEA does not ship out of the box.

### Per-instance identity

Give each instance its own Entra app registration (separate client ID, client credential and redirect URI), so each can carry different group/app-role assignments and Microsoft Graph permissions.

## Configuration

Anything in `appsettings.json` can be overridden with environment variables using `__` separators. The images preset:

- `WebJEA__ConfigFile` — path to `webjea.json` inside the scripts volume.
- `WEBJEA_LOG_DIR` — directory NLog writes `webjea.log` / `webjea-usage.log` to.
- `ASPNETCORE_FORWARDEDHEADERS_ENABLED=true` — honor `X-Forwarded-Proto`/`-For` from a reverse proxy (Entra sign-in redirects require this).
- `Authentication__Mode=Entra`.

## PowerShell modules and other systems

Scripts run inside the container, so a module a script imports has to be in the image. The published image adds none beyond what ships with PowerShell. Build them into your own image instead: the image has no `pwsh` to install them with, so download them in the .NET SDK image with `Save-PSResource` and copy them to `/usr/local/share/powershell/Modules`, which is on the module path of WebJEA's PowerShell engine. [07-powershell-modules](../examples/docker/07-powershell-modules/) shows how, for PowerShell Gallery modules and your own.

To run commands on other servers, use PowerShell remoting over SSH. WinRM remoting (`New-PSSession -ComputerName`) doesn't work in the container, because there's no WinRM client. SSH remoting (`New-PSSession -HostName`) needs the SSH client added to the image, and an SSH server and PowerShell 7 on each server. It doesn't support JEA endpoints. [08-ssh-remoting](../examples/docker/08-ssh-remoting/) is a working setup.

Two examples show scripts that sign in to other systems and run unchanged on Windows and in a container:

- **Microsoft Graph** ([graph-certificate](../examples/scripts/graph-certificate/)): app-only, with a certificate from the Windows store or a PFX file. The Graph module keeps one connection for the whole WebJEA process, shared by every script run, so connect at the start of each script and use one app registration per instance.
- **Active Directory** ([active-directory](../examples/scripts/active-directory/)): the ActiveDirectory module doesn't exist on Linux, so the scripts use LDAPS through `System.DirectoryServices.Protocols`. The image needs the OpenLDAP client library and your domain's root CA, both added by that example's `Dockerfile`.

## TLS

The recommended setup is a TLS-terminating reverse proxy (nginx, Traefik, YARP, an ingress controller) in front of the container, forwarding to port 8080. The proxy handles the 80→443 redirect in that case. [05-compose-nginx](../examples/docker/05-compose-nginx/) is a working nginx setup, and its README lists what any proxy must forward and allow.

If you expose the container directly and terminate TLS in Kestrel, configure it through standard Kestrel configuration. WebJEA has no listener or certificate settings of its own (the Windows service uses the same native `Kestrel:Endpoints` configuration, written by `Deploy.ps1` — its `CertPath` mode is this same PFX-file setup). Kestrel reloads the PFX when the file changes, so a renewed certificate written to the mounted path is picked up without restarting the container. Use `ASPNETCORE_URLS` plus `Kestrel__Certificates__Default__*`:

```yaml
environment:
  ASPNETCORE_URLS: "https://+:8443;http://+:8080"
  Kestrel__Certificates__Default__Path: /https/webjea.pfx
  Kestrel__Certificates__Default__Password: "<pfx-password>"
volumes:
  - ./certs:/https:ro
```

[02-https](../examples/docker/02-https/) is this setup as a `docker run` command. With an `https` URL bound like this, WebJEA redirects plain-HTTP requests to it automatically (HTTP 308). The redirect middleware discovers the HTTPS port from the bound address, or from `ASPNETCORE_HTTPS_PORT` if the published port differs. With only `http://+:8080` bound (the default), nothing is redirected. Behind a TLS-terminating proxy, `ASPNETCORE_FORWARDEDHEADERS_ENABLED=true` (set in the image) makes proxied requests count as HTTPS, so the proxy remains the recommended setup.

## Troubleshooting

The minimal image has no interactive shell for PowerShell. To get one, switch to the `-pwsh` variant of the same release, which is the same image plus `pwsh`. With any of the example compose files, append `-pwsh` to the tag in `.env` (e.g. `WEBJEA_TAG=2100.1.0-pwsh`) and run `docker compose up -d`.

If you build from source, build the `pwsh` target instead: `docker build -f docker/Dockerfile --target pwsh -t webjea:latest-pwsh .`. The integration compose file already builds this target.

Then open a shell as the app user:

```bash
docker exec -it <container> pwsh
```

From there you can run a registered script by hand (`& /webjea/scripts/foo.ps1`), check which modules are available (`Get-Module -ListAvailable`), or test outbound network access from inside the container.

The shell's PowerShell comes from the .NET SDK image, so its patch version can differ slightly from the engine embedded in WebJEA. Check `$PSVersionTable` if a difference matters.

Run the minimal image in production, and switch to `-pwsh` only while troubleshooting.

## Notes

- The release zip is not used for containers; the images build the app from source (`dotnet publish` in a multi-stage build). The release workflow builds the published images from the same commit and version as the zip.
- Published images send the same telemetry as the release zip. Self-built images are compiled with placeholder telemetry credentials, so their telemetry sends are no-ops.
- Session state and data-protection keys are in-container and ephemeral; restarting the container invalidates sessions. Mount `/home/app/.aspnet/DataProtection-Keys` if you need them to persist.
- Legacy URLs (`/webjea/*`, `/default.aspx`, `/command.aspx`) are permanently redirected by the app itself, so old links keep working in containers with no extra proxy configuration.
