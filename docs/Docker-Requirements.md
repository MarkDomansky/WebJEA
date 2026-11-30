# Docker Requirements

This page covers what you need to run WebJEA in a Linux container. When you have it, continue to [Docker Installation](Docker-Installation.md). To run WebJEA as a Windows service instead, see [Windows Requirements](Windows-Requirements.md).

## Container host

You need a host that runs **Linux containers** on `linux/amd64` or `linux/arm64`. The [examples](../examples/) use Docker, and most of them also use Docker Compose (the `docker compose` command).

There are no Windows container images. Docker Desktop on Windows can run the Linux images, but scripts still run on Linux. If your scripts need Windows, [install WebJEA as a Windows service](Windows-Installation.md) instead.

The image includes .NET and the PowerShell engine, so you don't install either on the host. It's based on `mcr.microsoft.com/dotnet/aspnet:10.0`.

## Container user

WebJEA runs as the image's non-root `app` user (UID and GID 1654). It doesn't need root or a privileged container. The user needs access to any folders and certificate files you mount (see [Folder permissions](#folder-permissions)).

Scripts run as this user too. It has no domain identity, so unlike a [gMSA](Managed-Service-Account.md) on Windows, it can't sign in to other systems by itself. Scripts that connect to other systems need their own credentials. See [PowerShell modules and other systems](Docker-Installation.md#powershell-modules-and-other-systems).

## Entra Application Registration

Containers support **Entra ID** sign-in only. Windows authentication needs a Windows host.

You need an app registration with a client credential: a certificate in a PFX file (recommended) or a client secret. See [Entra App Registration](Entra-appreg.md), including the admin roles needed to create it. If you run several instances, we recommend one registration for each (see [Per-instance identity](Docker-Installation.md#per-instance-identity)).

## Certificate

Unless you only browse to WebJEA at `http://localhost`, you need HTTPS and a certificate for the host name users browse to. Entra accepts plain HTTP redirect URIs only for `localhost`.

The certificate can be in one of two places:

* **A reverse proxy in front of the container (recommended).** The proxy must:
  * forward `X-Forwarded-Proto` and `X-Forwarded-For`. The image trusts these headers, so make sure clients can't reach the container except through the proxy.
  * allow large headers, because the sign-in cookies can exceed default proxy limits.
  * allow requests to stay open for as long as your longest script takes to run.

  [05-compose-nginx](../examples/docker/05-compose-nginx/) has working nginx settings for all three.
* **The container itself.** You need a PFX file with the certificate and its private key, mounted into the container. See [TLS](Docker-Installation.md#tls).

This certificate is separate from the one WebJEA can use as its Entra client credential.

## Network

### Inbound

| Container port | Used for |
| --- | --- |
| 8080 | HTTP (the default). Use this port behind a reverse proxy. |
| 8443 | HTTPS from the container, as configured in the [TLS](Docker-Installation.md#tls) example. It's off by default. |

You can publish these on any free host ports. If you use a reverse proxy, users only need to reach the proxy.

### Outbound

| Destination | Needed for |
| --- | --- |
| `login.microsoftonline.com` (443) | Entra sign-in and tokens. Users' browsers need access too. |
| `graph.microsoft.com` (443) | Group lookups and [checking users before each script run](Authentication-Entra.md#near-real-time-revocation). With the recommended Graph setup, scripts don't run if WebJEA can't make this check, unless you set `RevalidateFailOpen`. |
| Systems your scripts use | Whatever the scripts connect to. The container must be able to resolve their names and reach them. |
| AWS SQS (443) | Optional: anonymous telemetry from the published images. To turn it off, set `SendTelemetry` to `false` in `webjea.json` (see [Usage](Usage.md)). |

The container host also needs access to the image registry, either `ghcr.io` or Docker Hub, when pulling images. The Entra and Graph addresses above are for the global Microsoft cloud.

## CPU / RAM

There are no firm requirements, because usage depends on your scripts and how many run at once. An idle container uses about 30 MB of RAM, and WebJEA starts with limits of 1 CPU and 512 MB. Running scripts takes more: each run needs a PowerShell 7 runspace, plus whatever the script and its modules use. Test with your own scripts before setting limits.

If you run several instances or replicas, allow for each one. Replicas also need a proxy that keeps each user on the same container (see [Scaling replicas](Docker-Installation.md#scaling-replicas)).

## Disk

The image is about a 120 MB download and takes about 325 MB on disk. The `-pwsh` troubleshooting image is about a 140 MB download. Modules you add, your scripts and your logs need more space.

> [!IMPORTANT]
> WebJEA doesn't rotate or delete its log files, and it logs in detail by default. Set up log rotation or cleanup so they don't fill the disk.

### Folder permissions

The `app` user (UID 1654) needs this access inside the container:

| Path | Access | Why |
| --- | --- | --- |
| `/webjea/scripts` | Read | Holds `webjea.json` and your scripts. Don't allow write access, so WebJEA can't change the scripts it runs. If you bind-mount it, use `:ro`. |
| `/webjea/logs` | Read and write | Holds the application and usage logs. Mount it to keep logs when the container is replaced. |
| Mounted PFX files, if used | Read | The HTTPS certificate or Entra client certificate. Mount their folders with `:ro`. |
| `/home/app/.aspnet/DataProtection-Keys`, if mounted | Read and write | Optional: keeps the keys that protect sign-in cookies when the container is replaced. These keys are sensitive, so restrict access to them. |

Scripts that write files also need write access to the folders they use. Mount those folders if the files must survive when the container is replaced.

The image already has the right permissions on its scripts and logs folders. With a bind mount, the host folder's permissions apply instead. On a Linux host, create the logs folder before starting the container, because Docker creates missing folders as root:

```bash
mkdir -p logs && sudo chown 1654 logs
```

> [!WARNING]
> If WebJEA can't write to `/webjea/logs`, it still starts but doesn't write any log files. The application log doesn't appear in `docker logs` either.

## PowerShell

You don't need to install PowerShell: scripts run in the PowerShell 7 engine included with WebJEA. They run **inside the container, on Linux**, so:

* Windows-only modules, such as ActiveDirectory, aren't available.
* Any other modules your scripts need must be added to your own image. The published image only has the ones that come with PowerShell. See [PowerShell modules and other systems](Docker-Installation.md#powershell-modules-and-other-systems).
* Scripts must use Linux paths, and file names are normally case-sensitive.

See [PowerShell 7 compatibility](Powershell7.md) for the differences from Windows PowerShell 5.1.
