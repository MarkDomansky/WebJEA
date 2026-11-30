# WebJEA examples

Working examples you can copy and run. Each folder stands on its own: copy the whole folder somewhere, fill in the values it asks for, and run it. Files repeat between folders on purpose, so that no example depends on another.

The full reference is in the [documentation](../docs/Home.md). These examples show the same settings put together.

## Docker

01 to 06 each add one thing to the step before. 07 and 08 each add one thing to 04-compose, and don't depend on each other.

| Example | What it adds |
| --- | --- |
| [01-run-env-file](docker/01-run-env-file/) | The smallest setup: `docker run` with an `.env` file, the demo scripts, plain HTTP on `localhost`. |
| [02-https](docker/02-https/) | HTTPS served by the container itself, with a PFX certificate. |
| [03-own-scripts](docker/03-own-scripts/) | Your own `webjea.json` and scripts: bind-mounted while you develop, then built into your own image. |
| [04-compose](docker/04-compose/) | The same container described in a `docker-compose.yml`. |
| [05-compose-nginx](docker/05-compose-nginx/) | nginx in front, handling HTTPS. WebJEA is reachable only through it. |
| [06-compose-nginx-subsites](docker/06-compose-nginx-subsites/) | Several WebJEA instances behind one nginx, each under its own path (`/hr/`, `/finance/`). |
| [07-powershell-modules](docker/07-powershell-modules/) | PowerShell modules built into the image, ready for your scripts to use. |
| [08-ssh-remoting](docker/08-ssh-remoting/) | Scripts that run commands on Windows or Linux servers, with PowerShell remoting over SSH. |

## Scripts

Scripts that sign in to other systems. Each one runs unchanged on a Windows server and in a Linux container. Each folder also has a `docker-compose.yml` that builds an image with what the scripts need.

| Example | What it shows |
| --- | --- |
| [graph-certificate](scripts/graph-certificate/) | Microsoft Graph with a certificate (app-only): the certificate store on Windows, a PFX file in a container. |
| [active-directory](scripts/active-directory/) | Active Directory over LDAPS, without the ActiveDirectory module (it doesn't exist on Linux): the service account on Windows, a bind account in a container. |

## Before you start

- **Entra ID app registration.** Containers sign users in with Entra ID only. Follow [Entra App Registration](../docs/Entra-appreg.md) and keep the tenant ID, client ID, and a client secret or certificate. Add the redirect URI each example lists.
- **Image tag.** The examples use `latest`. Until the first 2100 GA release there is no `latest` tag: use `alpha` or `beta` instead (`WEBJEA_TAG=alpha` in a compose `.env`, or `ghcr.io/markdomansky/webjea:alpha` in a `docker run` command). See [Images and tags](../docs/Docker-Installation.md#images-and-tags).
- **Secrets.** `.env` files, `certs/` and `ssh/` folders, and `*.pfx` files are gitignored here. Keep them out of version control wherever you copy an example to.
