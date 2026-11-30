# 08: PowerShell remoting over SSH

[04-compose](../04-compose/) with a script that runs commands on other servers, using PowerShell remoting. The servers can run Windows or Linux. Because the commands run on the server, they can use what's installed there, including Windows-only modules.

PowerShell remoting normally uses WinRM, but WebJEA's container has no WinRM client. `New-PSSession -ComputerName` fails there with `no supported WSMan client library was found`. This example uses SSH instead, with `New-PSSession -HostName`.

## What's here

- `Dockerfile` and `Dockerfile.dockerignore`: build an image with the SSH client and `./scripts`.
- `scripts/Connect-Server.ps1`: the connection helper. Each remoting script dot-sources it. It opens a session and leaves it in `$session`. It isn't listed in `webjea.json`, so users can't run it on its own.
- `scripts/Get-ServerProcess.ps1`: the command. It shows a server's details and the processes using the most memory.
- `scripts/webjea.json`: one command, **Server processes**.
- `docker-compose.yml` and `.env.example`: the service, with the `ssh` folder mounted read-only.
- `ssh/`: you create this. It holds the private key and the servers' host keys, and it's gitignored here.

## Before you start

- **Use a dedicated account** on the servers, for example `svc-webjea`, with only the rights the scripts need. Every user who can run a script uses this account's rights on the server, so `PermittedGroups` and the script's parameters control what they can do. WebJEA sets `$env:WebJEAUserName` in the container, not on the server. If the remote commands need the user's name, pass it with `$using:env:WebJEAUserName`.
- **JEA endpoints don't work over SSH**, and neither do other custom session configurations. If you need one, run WebJEA [on Windows](../../../docs/Windows-Installation.md) and use WinRM.
- **The session can't sign in to a second server.** With key sign-in, Windows has no credentials to pass on, so remote commands can't reach file shares or other systems as that account.

## 1. Create the key

In this folder:

```bash
mkdir -p ssh
ssh-keygen -t ed25519 -N "" -C webjea -f ssh/id_ed25519
```

On Windows, run the commands in this README in PowerShell 7 or Git Bash, not Windows PowerShell 5.1, which saves redirected output as UTF-16.

The key has no passphrase because nobody is there to type it. Anyone who has `id_ed25519` can sign in as the account, so protect it like a password. Only `id_ed25519.pub` goes on the servers.

## 2. Set up each server

Each server needs PowerShell 7, an SSH server, and a PowerShell subsystem in its SSH configuration. For full instructions, see Microsoft's [PowerShell remoting over SSH](https://learn.microsoft.com/powershell/scripting/security/remoting/ssh-remoting-in-powershell).

### Windows

1. Install PowerShell 7 in the default folder. Then install and start OpenSSH Server in an elevated PowerShell:

   ```powershell
   Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
   Set-Service -Name sshd -StartupType Automatic
   Start-Service sshd
   ```

   Allow inbound TCP port 22 from the container host in the firewall.

2. In `C:\ProgramData\ssh\sshd_config`, add this line below the existing `Subsystem sftp` line. Keep it above any `Match` block. `progra~1` is the short name for `Program Files`, because the path can't contain spaces:

   ```text
   Subsystem powershell c:/progra~1/powershell/7/pwsh.exe -sshs
   ```

3. Run `Restart-Service sshd`.
4. Sign in to the server once as the account, so that its profile folder exists. Then add the contents of `id_ed25519.pub` as one line in the right file:

   | Account | File |
   | --- | --- |
   | Standard user (recommended) | `C:\Users\<account>\.ssh\authorized_keys` |
   | Member of Administrators | `C:\ProgramData\ssh\administrators_authorized_keys` |

   Only Administrators and SYSTEM may have access to the administrators file:

   ```powershell
   icacls.exe "$env:ProgramData\ssh\administrators_authorized_keys" /inheritance:r /grant "Administrators:F" /grant "SYSTEM:F"
   ```

   > [!WARNING]
   > A key in `administrators_authorized_keys` can sign in as **any** administrator on that server, not just this account.

### Linux

1. Install PowerShell 7 and the OpenSSH server.
2. Add this line to `/etc/ssh/sshd_config`, above any `Match` block, then restart the SSH service. Use the path that `which pwsh` shows:

   ```text
   Subsystem powershell /usr/bin/pwsh -sshs -NoLogo
   ```

3. Add the contents of `id_ed25519.pub` to the account's `~/.ssh/authorized_keys`. The account must own the file and the `.ssh` folder, and nobody else should have access (`chmod 700 ~/.ssh && chmod 600 ~/.ssh/authorized_keys`).

## 3. Trust the servers' host keys

The script only connects to servers listed in `ssh/known_hosts`, so another machine can't pretend to be one of them. Add each server, using the exact name the script uses:

```bash
ssh-keyscan -t ed25519 server01.contoso.com >> ssh/known_hosts
ssh-keygen -lf ssh/known_hosts
```

`ssh-keyscan` trusts whatever answers, so check each fingerprint before you use the file. Compare it with the one shown on the server itself:

```powershell
ssh-keygen -lf C:\ProgramData\ssh\ssh_host_ed25519_key.pub   # Windows
ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub             # Linux
```

## 4. Set the key's permissions (Linux hosts)

On a Linux host, the container's `app` user (UID 1654) must own the private key, and nobody else may read it. Otherwise SSH can't read it or ignores it:

```bash
chmod 755 ssh && chmod 644 ssh/known_hosts
sudo chown 1654 ssh/id_ed25519 && sudo chmod 400 ssh/id_ed25519
mkdir -p logs && sudo chown 1654 logs
```

The last line lets WebJEA write its logs. With Docker Desktop on Windows, skip this step.

## 5. Run it

1. Set up WebJEA's app registration as in [01-run-env-file](../01-run-env-file/) (redirect URI `http://localhost:8080/signin-oidc`).
2. Copy `.env.example` to `.env` and fill it in. `SSH_REMOTE_USER` is the account on the servers. For a domain account, use `user@domain`.
3. In `scripts/Get-ServerProcess.ps1`, replace the names in `ValidateSet` with your servers, spelled as in `known_hosts`.
4. In `scripts/webjea.json`, replace both `you@contoso.com` entries with your UPN.
5. Start it:

   ```bash
   docker compose up -d
   ```

6. Browse to `http://localhost:8080`, run **Server processes**, and choose a server. **RunningAs** in the output shows the account on the server.

The container must be able to resolve the servers' names and reach them on TCP port 22. If Docker's DNS can't resolve them, uncomment `dns:` in `docker-compose.yml` and list your DNS servers.

To replace the key, put the new public key on every server, replace `ssh/id_ed25519`, and repeat step 4. The next script run uses it, with no restart. Then remove the old public key from the servers.

## Writing more remoting scripts

- Start each one with `$ErrorActionPreference = 'Stop'` and dot-source `Connect-Server.ps1` with the server name. Remove `$session` in a `finally` block, as `Get-ServerProcess.ps1` does, so the connection closes even if the script fails.
- Let users choose from a fixed list of servers (`ValidateSet`) instead of typing a name.
- Pass user input into the remote script block with `$using:` or `-ArgumentList`. Never build a script block or command line from text a user typed, because that could let them run their own commands on the server.
- Objects returned from the server are copies: you can read their properties, but not call their methods. Do that work inside the script block.
- Remote commands use the server's PowerShell 7, so any modules they need must be installed there and work in PowerShell 7.

Scripts run inside the WebJEA process, so every script can read the private key. That's fine for scripts you wrote and reviewed; don't add scripts you don't trust to the scripts folder.

## Troubleshooting

WebJEA shows the same error for most connection problems: `The SSH transport process has abruptly terminated causing this remote session to break.` To see the actual cause, make the same connection with `ssh` in the container, using your server's name:

```bash
docker compose exec webjea sh -c 'ssh -n -s -i /ssh/id_ed25519 -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/ssh/known_hosts -o ConnectTimeout=15 $SSH_REMOTE_USER@server01.contoso.com powershell'
```

| `ssh` shows | Fix |
| --- | --- |
| `An unknown element "" was received` | Nothing: the connection works. PowerShell started on the server and reported that this test sent it no input. If the script still fails, check the server name it uses. |
| `Could not resolve hostname` | Check the name, and `dns:` in `docker-compose.yml`. |
| `Connection timed out` or `Connection refused` | Check that the SSH server is running and that the firewall allows port 22. |
| `No ED25519 host key is known for ...` | Add the server to `known_hosts` with the same name (step 3). |
| `REMOTE HOST IDENTIFICATION HAS CHANGED` | The server's host key isn't the one in `known_hosts`. Find out why (for example, the server was rebuilt) before you replace the entry. |
| `Load key ...: Permission denied` or `bad permissions` | Fix the key's owner and permissions (step 4). |
| `Permission denied (publickey...)`, with no `Load key` error | Check `SSH_REMOTE_USER`, and that the public key is in the right file with the right permissions (step 2). |
| `subsystem request failed` | Add the `Subsystem powershell` line on the server and restart its SSH service (step 2). |

If WebJEA shows one of these instead:

| WebJEA shows | Fix |
| --- | --- |
| `Cannot find path '/ssh/id_ed25519'` | Create the key (step 1), and check the `./ssh` mount in `docker-compose.yml`. |
| `An error has occurred which PowerShell cannot handle.` | One cause is an image without the SSH client. Make sure the container uses the image built from this `Dockerfile`. |
| `SSH_REMOTE_USER is not set.` | Set it in `.env`, then run `docker compose up -d`. |
