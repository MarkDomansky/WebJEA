# Entra App Registration

WebJEA needs one app registration in your Entra ID tenant. This page walks through creating it. All five steps are required.

App roles, groups assigned to the application, and required assignment need extra steps that are covered in [Advanced Entra Options](Entra-advanced.md). Do those after this page. To let scripts and services call WebJEA's API without a user, also follow [API access for automation](#optional-api-access-for-automation-app-only) at the end of this page.

> [!TIP]
> You can reuse one registration across environments (dev, staging, production) by adding one redirect URI per host.

## Before you start

You'll need:

- **The host name(s) users browse to.** For example, `webjea.contoso.com` or each `SiteFQDNs` entry from the Windows installer. Each one becomes a redirect URI: `https://<host>/signin-oidc`. Entra requires `https://`; only `http://localhost` is exempt. Behind a reverse proxy or load balancer, use the **external** host name.
- **Admin roles in the tenant:**
  - **Application Developer** (or higher) to create the app registration.
  - **Privileged Role Administrator**, **Cloud Application Administrator**, or **Application Administrator** to grant admin consent for Microsoft Graph ([Step 5](#step-5-grant-microsoft-graph-permission)).

## What you'll collect

Write these down as you go. They go into `appsettings.Production.json` (or environment variables) and `webjea.json`. See [Configure WebJEA](Authentication-Entra.md#configure-webjea).

| Value | Where you get it | Goes into |
|---|---|---|
| Directory (tenant) ID | [Step 1](#step-1-create-the-app-registration), **Overview** page | `appsettings.Production.json` `AzureAd:TenantId` |
| Application (client) ID | [Step 1](#step-1-create-the-app-registration), **Overview** page | `appsettings.Production.json` `AzureAd:ClientId` |
| Client credential: certificate subject (recommended) **or** client secret **Value** | [Step 4](#step-4-add-a-client-credential) | `appsettings.Production.json` `AzureAd:ClientCredentials` (certificate) or `AzureAd:ClientSecret` |
| Group object IDs | **Entra ID** → **Groups** → the group → **Overview** → **Object ID** | `webjea.json` `PermittedGroups` |
| Automation only: Application ID URI, e.g. `api://<client-id>` | [Automation step 1](#optional-api-access-for-automation-app-only) | The client's token request (`scope=api://<client-id>/.default`) |
| Automation only: app role value, e.g. `WebJEA.Automation` | [Automation step 2](#optional-api-access-for-automation-app-only) | `webjea.json` `PermittedGroups` |
| Automation only: the **client** app's tenant ID, client ID and credential | [Automation step 3](#optional-api-access-for-automation-app-only) | The calling script or service ([API access](API.md)), never WebJEA's config |

## Step 1: Create the app registration

1. Sign in to [entra.microsoft.com](https://entra.microsoft.com).
2. Navigate to **Entra ID** → **App registrations** → **+ New registration**.
3. **Name**: e.g., "WebJEA". Users may see this name on the sign-in page.
4. **Supported account types**: leave as **Accounts in this organizational directory only** (single tenant). WebJEA authorizes against your tenant's groups and roles; multi-tenant sign-in is not supported.
5. Under **Redirect URI**, select **Web** and enter `https://<your-host>/signin-oidc`, using the exact host name users browse to.
6. Click **Register**.
7. On the **Overview** page, copy the **Application (client) ID** → `AzureAd:ClientId` and the **Directory (tenant) ID** → `AzureAd:TenantId`.

For more hosts or environments, go to **Authentication** → **+ Add URI** and add one per host. Behind a reverse proxy, the proxy must also forward `X-Forwarded-Proto`/`X-Forwarded-For` (see [Docker-Installation.md](Docker-Installation.md#configuration)).

## Step 2: Enable ID tokens

1. Go to **Authentication** → scroll to **Implicit grant and hybrid flows**.
2. Check **ID tokens (used for implicit and hybrid flows)**.
3. Click **Save**.

> [!WARNING]
> Without this, sign-in can fail with `AADSTS700054: response_type 'id_token' is not enabled for the application`.

## Step 3: Add the groups claim

This puts the user's groups in the sign-in token, where WebJEA matches them against `PermittedGroups`.

1. Go to **Token configuration** → **+ Add groups claim**. If a `groups` claim already exists, click its **⋯** → **Edit** instead.
2. Select **Security groups**. This sends every security group the user belongs to, **including nested groups**.
3. Expand **ID** and leave the format as **Group ID** (the default). WebJEA matches group object IDs, and reads the ID token, so the Access and SAML settings don't apply.
4. Leave **Emit groups as role claims** unchecked. It would hide app roles from the token.
5. Click **Add** (or **Save**). Users get the new claim at their next sign-in.

## Step 4: Add a client credential

WebJEA proves its identity to Entra with a client credential when it calls Microsoft Graph ([Step 5](#step-5-grant-microsoft-graph-permission)). Choose **one**:

| | [Option A: Certificate](#option-a-certificate-recommended) | [Option B: Client secret](#option-b-client-secret) |
|---|---|---|
| Recommended for | Production | Labs, quick evaluation |
| What WebJEA holds | A private key that never leaves the server | A shared password |
| Renewal | Import a new certificate with the same subject; no config change | Paste a new value into the config |

Set only one of them. If both are configured, the certificate is used.

### Option A: Certificate (recommended)

A self-signed certificate is fine. Entra only checks that the public key matches one uploaded to the app registration.

1. **Create the certificate.**

   **Windows service:** on the WebJEA server, in an elevated PowerShell:

   ```powershell
   $cert = New-SelfSignedCertificate -Subject 'CN=WebJEA-Graph' -CertStoreLocation 'Cert:\LocalMachine\My' `
       -KeySpec Signature -KeyAlgorithm RSA -KeyLength 2048 -KeyExportPolicy NonExportable `
       -NotAfter (Get-Date).AddYears(2)
   Export-Certificate -Cert $cert -FilePath .\WebJEA-Graph.cer
   ```

   **Docker:** create a PFX file instead, e.g. with OpenSSL:

   ```bash
   openssl req -x509 -newkey rsa:2048 -nodes -keyout graph.key -out WebJEA-Graph.cer -subj "/CN=WebJEA-Graph" -days 730
   openssl pkcs12 -export -inkey graph.key -in WebJEA-Graph.cer -out graph.pfx
   rm graph.key
   ```

2. **Upload the public key.** In the app registration, go to **Certificates & secrets** → **Certificates** → **Upload certificate**, select `WebJEA-Graph.cer`, and click **Add**. The `.cer` holds only the public key, so it's safe to copy around.

3. **Tell `Deploy.ps1` about it** (Windows service). Put the subject in your settings file and re-run `Deploy.ps1`:

   ```json
   "GraphCertSubject": "CN=WebJEA-Graph",
   ```

   `Deploy.ps1` writes `AzureAd:ClientCredentials` for you and grants the service account **Read** on the certificate's private key. Windows otherwise grants that only to SYSTEM and Administrators, and Graph calls fail with `Keyset does not exist` ([Troubleshooting](Authentication-Entra.md#troubleshooting)). It repeats the grant on every deploy, so a renewed certificate, which has a new key file, is covered by re-running it.

   To keep the certificate in a PFX file instead of the machine store, set `"GraphCertPath": "C:\\webjea\\tls\\webjea-graph.pfx"` and pass its password with `-GraphCertPassword`. `Deploy.ps1` then grants read access to the file's folder instead ([settings reference](Windows-Installation.md#settings-reference)).

   <details>
   <summary>Granting the key permission by hand (without <code>Deploy.ps1</code>)</summary>

   - **GUI:** run `certlm.msc` → **Personal** → **Certificates** → right-click **WebJEA-Graph** → **All Tasks** → **Manage Private Keys** → **Add** the WebJEA service account (for a gMSA, include the trailing `$` and select **Service Accounts** under **Object Types**) → allow **Read** only.
   - **PowerShell**, for a certificate created with the command above:

     ```powershell
     $account = 'CONTOSO\gmsa-webjea$'   # the WebJEA service account
     $cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq 'CN=WebJEA-Graph' |
         Sort-Object NotBefore -Descending | Select-Object -First 1
     $key  = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
     $file = "$env:ProgramData\Microsoft\Crypto\Keys\$($key.Key.UniqueName)"
     $acl  = Get-Acl $file
     $acl.AddAccessRule([System.Security.AccessControl.FileSystemAccessRule]::new($account, 'Read', 'Allow'))
     Set-Acl $file $acl
     ```

   Repeat it after every renewal, because a renewed certificate has a new key file. Then add `AzureAd:ClientCredentials` yourself ([Configure WebJEA](Authentication-Entra.md#configure-webjea)).

   </details>

4. **Record the subject** (`CN=WebJEA-Graph`). For Docker, it's the PFX you'll mount ([Configure WebJEA](Authentication-Entra.md#configure-webjea)); keep `graph.pfx` and its password out of version control.

**Renewal:** before the certificate expires, create a new one with the **same subject**, upload its `.cer`, and re-run `Deploy.ps1` to grant key access to it. WebJEA uses the newest valid certificate with a matching subject, so the configuration doesn't change; restart WebJEA to switch to the new certificate. For a `GraphCertPath` PFX or Docker, replace the PFX and restart the service or container. Delete the old certificate from the app registration once it has expired. See [Certificate Renewal](Certificates.md#graph-client-certificate).

### Option B: Client secret

1. Go to **Certificates & secrets** → **Client secrets** → **+ New client secret**.
2. Enter a description (e.g., "WebJEA prod") and an expiration (e.g., 12–24 months). Put a reminder in your calendar, because Graph lookups break when it lapses.
3. Click **Add** and **copy the Value column immediately** (not the Secret ID). It is never shown again. It becomes `AzureAd:ClientSecret`.

Keep the secret out of version control: use environment variables, a compose `.env` file, or a secret store.

## Step 5: Grant Microsoft Graph permission

WebJEA uses Graph, authenticating with the credential from [Step 4](#step-4-add-a-client-credential), to look up a user's groups when they're missing from the token, and to recheck the user before every script run (see the note below).

1. Go to **API permissions** → **+ Add a permission** → **Microsoft Graph** → **Delegated permissions**.
2. Search for and select **GroupMember.Read.All**.
3. Click **Add permissions**.
4. Click **Grant admin consent for [Your Tenant]**.
5. Confirm the **Status** column shows a green check and **Granted for [Your Tenant]**.

> [!IMPORTANT]
>
> - **Why Graph is required: the ~200-group limit.** Entra omits the `groups` claim entirely for a user in more than 200 groups, counting nested groups. Without Graph, every group entry fails for that user, even groups they are a direct member of. This happens silently, and large or long-lived tenants hit it more often than you might expect. With Graph, WebJEA fetches the user's full membership instead. See [Group overage](Authentication-Entra.md#group-overage-users-in-more-than-200-groups).
> - **Why Graph is required: revoking access.** Without Graph, a disabled or revoked user, or one removed from a group, can keep running scripts until their session ends. With Graph, WebJEA rechecks the user before every script run and blocks them within minutes. See [Near-real-time revocation](Authentication-Entra.md#near-real-time-revocation).
> - **Admin consent is required, not optional.** WebJEA acquires the Graph token silently in the background, so users never see a consent prompt, and `GroupMember.Read.All` needs admin consent anyway. Without consent, sign-in still succeeds, but every Graph call fails. Menus fall back to token-only matching, so users see a partial menu or the "Not available" message, and scripts are refused with "Couldn't verify your sign-in." See [Troubleshooting](Authentication-Entra.md#troubleshooting).

## Next

Put the values you collected into WebJEA's configuration. See [Configure WebJEA](Authentication-Entra.md#configure-webjea).

## Optional: API access for automation (app-only)

Scripts, scheduled tasks and pipelines can call WebJEA's API as **themselves**, with no user signed in. Each caller gets its own **client** app registration, and Entra issues it an app-only token through the client credentials flow. WebJEA accepts these tokens alongside browser sign-in, with no WebJEA configuration change. A caller's token must carry an **app role** from WebJEA's registration, and that role value goes in `PermittedGroups` like any other entry. To call the API once this is set up, see [API access](API.md).

Steps 1 and 2 change the **WebJEA** app registration and are done once. Steps 3–5 are repeated for each calling app.

1. **Set the Application ID URI.** In the WebJEA app registration, go to **Expose an API** → **Application ID URI** → **Add** (or **Set**), accept the default `api://<client-id>`, and click **Save**. Callers request tokens for `api://<client-id>/.default`. You don't need to add a scope: scopes are for user (delegated) tokens, which WebJEA's API doesn't accept.

2. **Create an app role for applications.** Go to **App roles** → **+ Create app role**:
   - **Display name**: e.g., "WebJEA Automation".
   - **Allowed member types**: **Applications** (or **Both (Users/Groups + Applications)** to reuse a role you already give users, see [App roles](Entra-advanced.md#app-roles)).
   - **Value**: e.g., `WebJEA.Automation`. This exact string goes in `PermittedGroups`. If you've set an [`AppRolePrefix`](Entra-advanced.md#set-the-app-role-prefix), start the value with it.
   - **Description**: e.g., "Unattended callers of the WebJEA API".
   - Click **Apply**.

   Create more roles if different callers should run different commands, e.g. `WebJEA.Automation.HR`.

3. **Create the client app registration.** Go to **App registrations** → **+ New registration**, name it after the caller (e.g., "Payroll sync → WebJEA"), leave it single tenant with **no** redirect URI, and click **Register**. Copy its **Application (client) ID**. Then add a credential under **Certificates & secrets**, as in [Step 4](#step-4-add-a-client-credential): a certificate is recommended, and the calling machine holds its private key. This credential belongs to the caller; WebJEA never sees it.

4. **Give the client the role.** In the **client** registration, go to **API permissions** → **+ Add a permission** → **APIs my organization uses**, search for the WebJEA app, select **Application permissions**, check the role (e.g. `WebJEA.Automation`), and click **Add permissions**. Then click **Grant admin consent for [Your Tenant]** and confirm the green check. Until consent is granted, the client's tokens carry no `roles` claim and WebJEA rejects them.

5. **Permit the role in `webjea.json`.** Add the role value to the `PermittedGroups` of each command the caller may run, or to the global `PermittedGroups` to allow every command:

   ```json
   {
     "Id": "payroll-sync",
     "Script": "payroll-sync.ps1",
     "PermittedGroups": [ "<hr-group-object-id>", "WebJEA.Automation" ]
   }
   ```

   > [!WARNING]
   > A command whose `PermittedGroups` contains `*` is open to **every** caller with **any** WebJEA app role, as well as to every signed-in user. Give commands that automation must not reach an explicit list.

How app callers differ from users:

> [!NOTE]
>
> - Entra issues app-only tokens to any app in the tenant that asks, but a token with no WebJEA app role is rejected (HTTP 401). Setting **Assignment required?** ([Require assignment](Entra-advanced.md#require-assignment)) doesn't affect app callers that were granted a role.
> - Removing the role, or deleting the client's credential, takes effect when the caller's current token expires, usually within 60–90 minutes. App callers aren't [revalidated](Authentication-Entra.md#near-real-time-revocation) before each script run.
> - Scripts see the caller as `app:<client-id>` in `WEBJEAUSERNAME` ([WEBJEAUSERNAME](Authentication-Entra.md#webjeausername)).
