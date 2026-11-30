# 05: nginx in front, handling HTTPS

[04-compose](../04-compose/) with nginx as a reverse proxy. nginx handles HTTPS on port 443 (and redirects port 80 to it), then forwards to WebJEA over plain HTTP. WebJEA publishes no ports, so nginx is the only way in. The same setup works with another proxy or load balancer; [What the proxy must do](#what-the-proxy-must-do) lists what to configure.

## What's here

- `docker-compose.yml`: the `nginx` and `webjea` services.
- `nginx.conf`: HTTPS, the HTTP redirect, and the forwarding settings WebJEA needs.
- `.env.example`, `Dockerfile`, `Dockerfile.dockerignore`, `scripts/`: the same as in 04.

## Before you start

1. **Certificate.** nginx reads PEM files: `certs/webjea.crt` (the certificate, followed by any intermediate certificates) and `certs/webjea.key` (its private key). To try it on your machine, create a self-signed one for `localhost`:

   ```bash
   mkdir -p certs
   openssl req -x509 -newkey rsa:2048 -nodes -days 365 -keyout certs/webjea.key -out certs/webjea.crt \
       -subj "/CN=localhost" -addext "subjectAltName=DNS:localhost"
   ```

   On Windows, run it in WSL.

2. **Redirect URI.** In the app registration, add `https://<host>/signin-oidc` (platform **Web**), with the host name users browse to: `https://localhost/signin-oidc` for the self-signed certificate above.
3. Copy `.env.example` to `.env` and fill it in. In `scripts/webjea.json`, replace `you@contoso.com` with your UPN.

## Run it

```bash
docker compose up -d
```

Browse to `https://localhost`. If ports 80 or 443 are already in use on the host, change the `ports:` mapping, for example to `"8443:443"`, and register `https://localhost:8443/signin-oidc` instead. nginx forwards the port in the `Host` header, so the redirect URI WebJEA sends matches. The port-80 redirect assumes 443, so with a different port, browse to the HTTPS URL directly.

## What the proxy must do

These apply to any reverse proxy, not just nginx:

- **Forward `X-Forwarded-Proto`** (and `X-Forwarded-For`). WebJEA builds the Entra redirect URI from it. Without it, the redirect URI starts with `http://`, and Entra rejects the sign-in with `AADSTS50011`. The image sets `ASPNETCORE_FORWARDEDHEADERS_ENABLED=true`, so WebJEA trusts these headers. Make sure only the proxy can reach the container, as it is here.
- **Pass the original `Host` header** (`$http_host` in nginx), so the redirect URI has the host name users browse to.
- **Allow large headers.** The sign-in cookies can add up to well over the default 4–8 KB buffer. See the buffer settings in `nginx.conf`.
- **Allow long requests.** A script's result comes back only when the script finishes. `proxy_read_timeout 300s` allows five minutes; raise it if your scripts run longer.
- **Use sticky sessions with more than one replica.** WebJEA keeps session state in memory in each container. See [06-compose-nginx-subsites](../06-compose-nginx-subsites/) and [Scaling replicas](../../../docs/Docker-Installation.md#scaling-replicas).

## Next

[06-compose-nginx-subsites](../06-compose-nginx-subsites/) runs several WebJEA instances behind the same nginx.
