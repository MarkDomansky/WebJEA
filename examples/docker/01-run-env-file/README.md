# 01: Run the container with an .env file

The smallest working setup: one `docker run` command, your Entra values in an `.env` file, and the demo scripts that ship in the image. It serves plain HTTP on `http://localhost:8080`. That works only because Entra allows `http://` redirect URIs for `localhost`; for any other host name, use HTTPS ([02-https](../02-https/)).

## Before you start

Create an Entra app registration ([Entra App Registration](../../../docs/Entra-appreg.md)) with a client secret or certificate, and add this redirect URI (platform **Web**):

```text
http://localhost:8080/signin-oidc
```

## Run it

1. Copy `.env.example` to `.env` and fill in the tenant ID, client ID and client secret. To use a certificate instead of the secret, follow the comments in the file.
2. Start the container:

   ```bash
   docker run -d --name webjea --env-file .env -p 8080:8080 ghcr.io/markdomansky/webjea:latest
   ```

3. Browse to `http://localhost:8080` and sign in.

The dashboard shows **WebJEA is now installed!** and one command, **Overview**, which runs the demo scripts. The image's starter `webjea.json` opens Overview to any signed-in user, so you can check sign-in before setting up any groups, and grants everything else to `WebJEA.Admins` ([Starter permissions](../../../docs/Docker-Installation.md#starter-permissions)). [03-own-scripts](../03-own-scripts/) replaces it with your own `webjea.json`.

## Look around

```bash
docker logs webjea                                 # startup output
docker exec webjea cat /webjea/logs/webjea.log     # the application log
docker rm -f webjea                                # stop and remove the container
```

To keep the logs on the host, add `-v ./logs:/webjea/logs` to the `docker run` command. On a Linux host, create the folder first and let the container's `app` user (UID 1654) write to it: `mkdir -p logs && sudo chown 1654 logs`. Otherwise Docker creates it owned by root and WebJEA can't write its logs.

## Next

[02-https](../02-https/) serves the same container over HTTPS.
