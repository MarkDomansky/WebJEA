# 07: Add PowerShell modules

[04-compose](../04-compose/) with a PowerShell module built into the image. Scripts run inside the container, so every module they use must be in it. The published image only has the modules that come with PowerShell.

This example adds [powershell-yaml](https://www.powershellgallery.com/packages/powershell-yaml) from the PowerShell Gallery. Replace it with the modules your scripts need.

## What's here

- `Dockerfile` and `Dockerfile.dockerignore`: download the module, then build an image with it and `./scripts`.
- `scripts/Convert-JsonToYaml.ps1`: a script that uses the module.
- `scripts/webjea.json`: one command, **Convert JSON to YAML**.
- `docker-compose.yml` and `.env.example`: the same setup as 04, without the optional settings.

## Run it

1. Set up the app registration as in [01-run-env-file](../01-run-env-file/) (redirect URI `http://localhost:8080/signin-oidc`).
2. Copy `.env.example` to `.env` and fill it in.
3. In `scripts/webjea.json`, replace both `you@contoso.com` entries with your UPN.
4. On a Linux host, create the logs folder: `mkdir -p logs && sudo chown 1654 logs`.
5. Start it:

   ```bash
   docker compose up -d
   ```

6. Browse to `http://localhost:8080`, run **Convert JSON to YAML**, and enter `{"name":"web01","roles":["web","app"]}`. Below the YAML, the output shows which module version ran and where it was loaded from.

The build needs access to the PowerShell Gallery. The running container doesn't.

## How it works

The published image has no `pwsh`, so it can't run `Install-PSResource`. The `Dockerfile` has two stages instead:

1. The first stage uses the .NET SDK image, which has `pwsh`, to download the module and its dependencies with `Save-PSResource`.
2. The second stage starts from the WebJEA image and copies the modules to `/usr/local/share/powershell/Modules`, which is on the module path of WebJEA's PowerShell engine. Nothing else from the SDK image is kept.

Each script run starts in a new PowerShell runspace, so the files are already there but the module is imported again on each run. PowerShell does this the first time a script uses one of the module's commands. An explicit `Import-Module` at the top of the script, as in this example, makes a missing module fail straight away.

## Use your own modules

**From the PowerShell Gallery:** add a `Save-PSResource` line to the `Dockerfile` for each module. End every line except the last with `; \`:

```dockerfile
        Save-PSResource -Name powershell-yaml -Version 0.4.12 -Repository PSGallery -Path /modules -TrustRepository; \
        Save-PSResource -Name ImportExcel -Version 7.8.10 -Repository PSGallery -Path /modules -TrustRepository'
```

Always set `-Version`, so a rebuild doesn't change the module. To upgrade, change the version and run `docker compose up -d`. Dependencies aren't pinned this way: to pin one, save it on its own line too.

**Modules you wrote:** put each one in its own folder under `modules/`, with the same name as the module (for example `modules/MyTools/MyTools.psd1`). Add `!modules/` to `Dockerfile.dockerignore`, and add this to the `Dockerfile` after the existing `COPY --from=modules` line:

```dockerfile
COPY modules/ /usr/local/share/powershell/Modules/
RUN chown -R root:root /usr/local/share/powershell/Modules \
    && chmod -R u=rwX,go=rX /usr/local/share/powershell/Modules
```

The `RUN` line makes the files readable by the app, but not writable.

**Check that each module supports Linux.** Windows-only modules, such as ActiveDirectory, don't work in the container even if they're in the image. To use one, run it on a Windows server through [08-ssh-remoting](../08-ssh-remoting/), or install WebJEA [on Windows](../../../docs/Windows-Installation.md).

## Troubleshooting

| Message | Fix |
| --- | --- |
| `The specified module '...' was not loaded because no valid module file was found in any module directory.` | The module isn't in the image. Check its name in the `Dockerfile`, then run `docker compose up -d` to rebuild. |
| `The term '...' is not recognized ...` | The same, for a script without `Import-Module`. Or the module doesn't export that command on Linux. |

To list the modules in the image:

```bash
docker compose exec webjea ls /usr/local/share/powershell/Modules
```

## Next

[08-ssh-remoting](../08-ssh-remoting/) runs commands on other servers with PowerShell remoting.
