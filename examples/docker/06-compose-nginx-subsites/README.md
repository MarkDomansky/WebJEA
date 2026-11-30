# 06: Several instances behind one nginx

[05-compose-nginx](../05-compose-nginx/) with two independent WebJEA instances behind one nginx, routed by path. This replaces the old IIS sub-application installs.

```text
https://<host>/hr/       ->  webjea-hr        hr/scripts, hr/logs, HR app registration
https://<host>/finance/  ->  webjea-finance   finance/scripts, finance/logs, Finance app registration
```

Each instance has its own scripts, logs and Entra app registration, so each can grant different people access and hold different Graph permissions.

## What's here

- `docker-compose.yml`: `nginx` and one service per instance. Each instance's image is built from the same `Dockerfile` with a different scripts folder (the `SCRIPTS` build arg).
- `nginx.conf`: HTTPS, routing by path, and sticky sessions.
- `hr/scripts/` and `finance/scripts/`: each instance's `webjea.json` and scripts.
- `.env.example`, `Dockerfile`, `Dockerfile.dockerignore`.

## Before you start

1. **Certificate.** As in [05-compose-nginx](../05-compose-nginx/#before-you-start): `certs/webjea.crt` and `certs/webjea.key`. One certificate covers every instance, since they share a host name.
2. **One app registration per instance**, each with its own path in the redirect URI:
   - HR: `https://<host>/hr/signin-oidc`
   - Finance: `https://<host>/finance/signin-oidc`
3. Copy `.env.example` to `.env` and fill it in.
4. In `hr/scripts/webjea.json` and `finance/scripts/webjea.json`, replace `you@contoso.com` with your UPN, or use each instance's own `webjea.json` and scripts.

## Run it

```bash
docker compose up -d
```

Browse to `https://localhost/hr/` and `https://localhost/finance/`.

## How the routing works

- Each instance gets its prefix from `WebJEA__PathBase` (`/hr`) and serves every page under it, so nginx passes the path through unchanged: `proxy_pass http://webjea_hr;` with no URI after the upstream name. A trailing `/` there would strip the prefix and break the app.
- To add an instance, copy a service in `docker-compose.yml` (new name, `SCRIPTS` folder, `WebJEA__PathBase`, client ID and secret), then add an `upstream` block and a `location` to `nginx.conf`.
- **Host routing instead of paths:** give each instance its own host name (`hr.webjea.contoso.com`), one nginx `server` block per name with a plain `proxy_pass`, and no `WebJEA__PathBase`. It's simpler if you control DNS and can get a certificate covering each name.

## More than one replica

WebJEA keeps session state in memory in each container. To run several replicas of one instance (`docker compose up -d --scale webjea-hr=3`), the proxy must keep each user on the same replica. The `upstream` blocks use `ip_hash` for that. See [Scaling replicas](../../../docs/Docker-Installation.md#scaling-replicas).

## Next

[07-powershell-modules](../07-powershell-modules/) goes back to the single container from 04 and adds PowerShell modules to its image.
