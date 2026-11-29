# 04: Docker Compose

[03-own-scripts](../03-own-scripts/) (option 2, scripts built into an image) described in a `docker-compose.yml`. `docker compose up` builds the image and starts the container in one step, and the settings live in a file you can keep with your scripts.

## What's here

- `docker-compose.yml`: the service, with commented-out settings for a Graph certificate and for HTTPS from the container.
- `.env.example`: the values `docker-compose.yml` reads.
- `Dockerfile`, `Dockerfile.dockerignore`, `scripts/`: the same as in 03.

## Run it

1. Set up the app registration as in [01-run-env-file](../01-run-env-file/) (redirect URI `http://localhost:8080/signin-oidc`).
2. Copy `.env.example` to `.env` and fill it in. Compose reads `.env` to fill in the `${...}` references in `docker-compose.yml`. Unlike `docker run --env-file`, values aren't passed to the container directly.
3. In `scripts/webjea.json`, replace `you@contoso.com` with your UPN, or put your own `webjea.json` and scripts in `scripts/`.
4. Start it:

   ```bash
   docker compose up -d
   ```

5. Browse to `http://localhost:8080`.

After changing a script, or to upgrade (change `WEBJEA_TAG`), run `docker compose up -d` again. `pull_policy: build` rebuilds the image every time. Add `--pull` (`docker compose build --pull`) to fetch a newer base image for the same tag.

On a Linux host, create `logs/` before the first `up` and let the container's `app` user write to it: `mkdir -p logs && sudo chown 1654 logs`.

## Options in docker-compose.yml

- **Graph certificate instead of a client secret.** WebJEA uses this credential to read users' groups from Graph. Create a PFX ([Option A](../../../docs/entra-appreg.md#option-a-certificate-recommended)), put it in `certs/graph.pfx`, uncomment the `AzureAd__ClientCredentials__0__*` lines and the `./certs` mount, and remove `AzureAd__ClientSecret`.
- **HTTPS from the container.** Uncomment the `ASPNETCORE_URLS` and `Kestrel__*` lines, the `8443` port and the `./https` mount, as in [02-https](../02-https/).
- **Live script editing.** Add `- ./scripts:/webjea/scripts:ro` under `volumes:` to use the host folder instead of the copy in the image.

## Commands

```bash
docker compose logs -f                                  # startup output
docker compose exec webjea cat /webjea/logs/webjea.log  # the application log
docker compose down                                     # stop and remove
```

## Next

[05-compose-nginx](../05-compose-nginx/) puts nginx in front to handle HTTPS.
