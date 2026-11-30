# 02: HTTPS from the container

[01-run-env-file](../01-run-env-file/) plus a certificate: Kestrel, the web server inside WebJEA, serves HTTPS directly, with no proxy. You need this as soon as users browse to a real host name, because Entra accepts plain `http://` redirect URIs only for `localhost`.

To put a reverse proxy in front instead (nginx, Traefik, a load balancer), see [05-compose-nginx](../05-compose-nginx/).

## Before you start

You need a PFX file holding the certificate and its private key, for the host name users browse to.

- **For production,** use a certificate from your CA or ACME client, exported as a PFX.
- **To try it on your machine,** create a self-signed one for `localhost`:

  ```bash
  mkdir -p certs
  openssl req -x509 -newkey rsa:2048 -nodes -days 365 -keyout webjea.key -out webjea.crt \
      -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost"
  openssl pkcs12 -export -inkey webjea.key -in webjea.crt -out certs/webjea.pfx
  rm webjea.key webjea.crt
  ```

  `openssl pkcs12` asks for the PFX password. Your browser warns about the self-signed certificate; accept it to continue. On Windows, run these commands in WSL.

The container runs as the non-root `app` user (UID 1654), so the PFX must be readable by it (on a Linux host: `chmod 644 certs/webjea.pfx`; its password protects it).

In the app registration, add the HTTPS redirect URI (platform **Web**):

```text
https://localhost:8443/signin-oidc
```

For a real host name, use `https://<host>:8443/signin-oidc`, or `https://<host>/signin-oidc` if you publish the container on port 443.

## Run it

1. Copy `.env.example` to `.env`. Fill in the Entra values and the PFX password.
2. Start the container, publishing both ports and mounting `./certs` read-only:

   ```bash
   docker run -d --name webjea --env-file .env -p 8443:8443 -p 8080:8080 \
       -v ./certs:/https:ro ghcr.io/markdomansky/webjea:latest
   ```

3. Browse to `https://localhost:8443`, sign in, and run **Overview**. A request to `http://localhost:8080` is redirected there.

To serve on the standard port instead, publish `-p 443:8443` and set `ASPNETCORE_HTTPS_PORT=443` in `.env`, so that HTTP requests are redirected to the right port.

## Renewing the certificate

Replace `certs/webjea.pfx` with the new file. Kestrel watches the file and starts using the new certificate without a restart. See [TLS](../../../docs/Docker-Installation.md#tls) for the details.

## Next

[03-own-scripts](../03-own-scripts/) replaces the demo scripts with your own.
