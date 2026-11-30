# 03: Your own webjea.json and scripts

[01-run-env-file](../01-run-env-file/) with your own `webjea.json` and scripts in place of the demo ones. There are two ways to get them into the container:

| | Bind mount | Built into an image |
| --- | --- | --- |
| How | Mount `./scripts` over `/webjea/scripts` | Build a small image `FROM` the published one, with `./scripts` copied in |
| Script changes | Apply immediately: WebJEA reads `webjea.json` and each script on every request | Apply after a rebuild and a new container |
| Good for | Writing and testing scripts | Production: the container can't drift from what you built, and the same image runs anywhere |

This folder works with either. HTTPS is left out to keep it short; add the settings from [02-https](../02-https/) to `.env` and the `docker run` command when you need it.

## What's here

- `scripts/webjea.json`: one command, **Greeting**.
- `scripts/Get-Greeting.ps1`: the script behind it. It takes a `Name` parameter and prints who ran it (`$env:WebJEAUserName`).
- `Dockerfile` and `Dockerfile.dockerignore`: build the image for the second option.

## Before you start

1. Set up the app registration as in [01-run-env-file](../01-run-env-file/) (redirect URI `http://localhost:8080/signin-oidc`).
2. Copy `.env.example` to `.env` and fill it in.
3. In `scripts/webjea.json`, replace both `you@contoso.com` entries with your own sign-in name (UPN). In Entra mode, `PermittedGroups` takes UPNs, group object IDs or app role values; see [Authorizing users](../../../docs/Authentication-Entra.md#authorizing-users). Keep `BasePath` at `/webjea/scripts`, the path inside the container.

## Option 1: bind-mount the scripts

```bash
docker run -d --name webjea --env-file .env -p 8080:8080 \
    -v ./scripts:/webjea/scripts:ro ghcr.io/markdomansky/webjea:latest
```

Browse to `http://localhost:8080`, sign in, and run **Greeting**. Edit `Get-Greeting.ps1` or `webjea.json` and run it again: the change applies without a restart.

The mount hides everything the image has in `/webjea/scripts`, so only your files are there. Mount it `:ro` so the app can't change the scripts it runs. On a Linux host, the files must be readable by the container's `app` user (UID 1654).

## Option 2: build the scripts into an image

```bash
docker build -t my-webjea .
docker run -d --name webjea --env-file .env -p 8080:8080 my-webjea
```

The `Dockerfile` starts from the published image, deletes the demo scripts, copies `./scripts` in, and makes the files root-owned and read-only to the app. Pick a release with `--build-arg WEBJEA_TAG=2100.1.0` (or `alpha`/`beta` before GA).

After changing a script, rebuild and replace the container:

```bash
docker build -t my-webjea . && docker rm -f webjea
docker run -d --name webjea --env-file .env -p 8080:8080 my-webjea
```

## Next

[04-compose](../04-compose/) puts the build and run steps in a `docker-compose.yml`, so that one `docker compose up` does both.
