<#
.SYNOPSIS
    Interactive step-by-step manual test guide for deploying WebJEA to each supported
    target environment.

.DESCRIPTION
    Walks a tester through setting up and verifying WebJEA on:

      1. ServerWithIIS    - Windows Server that is already running IIS
                            (verifies the Deploy.ps1 port-conflict guard + coexistence)
      2. ServerDesktop    - Windows Server (Desktop Experience), no IIS
      3. ServerCore       - Windows Server Core (shell only), no IIS
      4. LinuxContainer   - Linux container on WSL (wslc), built from the working tree

    Each step prints the exact commands to run and a verification checklist.
    Press Enter to advance, Q to quit. Run with -NoPause to print an entire
    scenario without stopping (useful for capturing to a file with *> guide.txt).

    The guide itself runs anywhere PowerShell 5.1+ is available (including the
    target servers); the commands inside the steps say where they must be run.

.PARAMETER Scenario
    One or more scenarios to display, or 'All'. If omitted, an interactive menu
    is shown.

.PARAMETER NoPause
    Print all steps of the selected scenario(s) without pausing between them.

.PARAMETER List
    List the available scenarios and exit.

.EXAMPLE
    .\Show-ManualTestGuide.ps1
    Interactive menu, then paged step-by-step guide.

.EXAMPLE
    .\Show-ManualTestGuide.ps1 -Scenario ServerCore

.EXAMPLE
    .\Show-ManualTestGuide.ps1 -Scenario All -NoPause *> webjea-test-guide.txt
#>
#Requires -Version 5.1
[CmdletBinding()]
param(
    [Parameter()]
    [ValidateSet('ServerWithIIS', 'ServerDesktop', 'ServerCore', 'LinuxContainer', 'All')]
    [string[]]$Scenario,

    [Parameter()]
    [switch]$NoPause,

    [Parameter()]
    [switch]$List
)

$ErrorActionPreference = 'Stop'

#region Shared step builders (Windows-service scenarios share most of their steps)

function Step_BuildPackage
{
    @{
        Title  = 'Build (or download) the release package'
        Body   = @(
            'On your dev workstation, from the repository root. The build needs the'
            '.NET 10 SDK, Node.js/npm, and PowerShell 7. The publish is SELF-CONTAINED'
            'win-x64, so the target server does NOT need a .NET runtime installed.'
        )
        Code   = @(
            'cd <repo-root>'
            'pwsh -File .github\workflows\build.ps1 -OutputPath .\build-output -CreateZip'
        )
        Note   = 'Alternatively, download a published release zip from GitHub Releases and unzip it.'
        Verify = @(
            'build-output\ contains Deploy.ps1, settings.template.json, site\WebJEA.exe, scripts\'
            'A zip of the package was created (if -CreateZip was used)'
        )
    }
}

function Step_ServerPrereqs([bool]$Core, [bool]$ExpectIIS)
{
    $body = @()
    if ($Core)
    {
        $body += 'Target: Windows Server 2019+ installed WITHOUT Desktop Experience (Server Core).'
        $body += 'Work at the console (cmd -> powershell), or remote in from your workstation:'
    }
    elseif ($ExpectIIS)
    {
        $body += 'Target: Windows Server 2019+ (Desktop Experience) with the Web Server (IIS)'
        $body += 'role installed and at least one site bound to ports 80/443 (the Default Web'
        $body += 'Site is fine). This scenario tests coexistence, so leave IIS running.'
    }
    else
    {
        $body += 'Target: Windows Server 2019+ (Desktop Experience) with NO IIS role installed.'
    }
    $body += ''
    $body += 'Requirements on the target:'
    $body += '  - Local admin access. NO internet access required: Deploy.ps1 needs no'
    $body += '    PowerShell Gallery modules, no DSC and no WinRM - it uses in-box tooling'
    $body += '    only (robocopy, sc.exe, secedit.exe, setspn.exe, firewall cmdlets).'
    $body += '  - Domain-joined if you want to test Kerberos; a workgroup box works for a'
    $body += '    quick lab (local service account, NTLM only).'
    $body += '  - Nothing to install: Deploy.ps1 declares #Requires -Version 5.1, so the in-box'
    $body += '    Windows PowerShell is enough (it also runs unchanged under pwsh if present),'
    $body += '    and the PowerShell 7 engine used by WebJEA to run scripts ships inside the app.'
    $body += '    Worth running once each way to cover both editions.'

    $code = @()
    if ($Core)
    {
        $code += '# From your workstation (or skip and use the server console directly):'
        $code += 'Enter-PSSession -ComputerName <server> -Credential (Get-Credential)'
        $code += ''
    }
    $code += '# Confirm which edition the elevated session is (either is supported):'
    $code += '$PSVersionTable.PSVersion'

    $verify = @('$PSVersionTable.PSVersion reports 5.1.x (or 7.x) in the elevated session on the target server')
    if ($ExpectIIS)
    {
        $verify += 'Get-Service W3SVC shows Running, and http://localhost/ serves the IIS site'
    }
    else
    {
        $verify += "Get-Service W3SVC errors with 'Cannot find any service' (IIS absent)"
    }
    if ($Core)
    {
        $verify += 'You have a working console or Enter-PSSession session on the server'
    }

    @{
        Title  = 'Prepare the target server'
        Body   = $body
        Code   = $code
        Verify = $verify
    }
}

function Step_DnsAndCert([bool]$Core)
{
    $body = @(
        'Pick the FQDN the site will answer on (settings.json SiteFQDNs), make it resolve'
        'to the server from your test client, and stage a certificate for HTTPS.'
        'Deploy.ps1 checks the certificate before running, so create it first. Either'
        'leave it in LocalMachine\My (settings.json CertSubject), or export it to a PFX'
        'file (settings.json CertPath) - the mode for ACME certificates.'
    )
    if ($Core)
    {
        $body += ''
        $body += 'Server Core has no browser - you will do the browser-based verification from'
        $body += 'a second machine, so set up DNS/hosts on THAT machine.'
    }
    @{
        Title  = 'Choose the site FQDN, DNS, and certificate'
        Body   = $body
        Code   = @(
            '# DNS: create an A record for webjea-test.corp.example.com, OR add a hosts'
            '# entry on the client machine you will browse from (elevated):'
            'Add-Content C:\Windows\System32\drivers\etc\hosts "<server-ip>  webjea-test.corp.example.com"'
            ''
            '# Self-signed certificate for testing (on the TARGET server, elevated):'
            "`$cert = New-SelfSignedCertificate -DnsName 'webjea-test.corp.example.com' -CertStoreLocation Cert:\LocalMachine\My"
            '$cert.Subject    # CN=webjea-test.corp.example.com -> settings.json CertSubject'
            ''
            '# Optional - PFX file mode instead (settings.json CertPath; empty CertSubject):'
            'New-Item -ItemType Directory C:\webjea\tls'
            "icacls C:\webjea\tls /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)(F)' '*S-1-5-32-544:(OI)(CI)(F)'"
            "`$pfxPassword = Read-Host -AsSecureString 'PFX password'"
            'Export-PfxCertificate -Cert $cert -FilePath C:\webjea\tls\webjea.pfx -Password $pfxPassword'
            'Remove-Item "Cert:\LocalMachine\My\$($cert.Thumbprint)" -DeleteKey    # the PFX is now the only copy'
        )
        Note   = 'A self-signed certificate is not trusted by the server: Deploy.ps1 warns (UntrustedRoot) and carries on. Browsers will warn on it too - expected in a lab. HTTP-only test: set HttpsPort to 0 and skip the certificate - HTTP is only redirected to HTTPS when there is an HTTPS listener, so leaving HttpsPort at 0 is enough. Deploy.ps1 will refuse an HTTP-only install unless you pass -AllowHttpWithoutRedirect.'
        Verify = @(
            'From the test client: ping/nslookup of the FQDN reaches the server'
            'Store mode: the certificate exists in LocalMachine\My with the FQDN as its subject'
            'File mode: C:\webjea\tls\webjea.pfx exists, and icacls shows only SYSTEM and Administrators on the folder'
        )
    }
}

function Step_ServiceAccount
{
    @{
        Title  = 'Create the service account'
        Body   = @(
            'A gMSA is the recommended production account. For a quick lab you can use a'
            'domain user with a password, or a local user on a workgroup server.'
            'Deploy.ps1 grants the Logon-as-a-Service right itself. For Windows'
            'authentication the account needs READ access to AD to resolve groups.'
        )
        Code   = @(
            '# Option A - gMSA (from a domain-admin session; requires a KDS root key):'
            "New-ADServiceAccount -Name webjea-svc -DNSHostName webjea-svc.corp.example.com ``"
            "    -PrincipalsAllowedToRetrieveManagedPassword '<SERVERNAME>$'"
            '# then on the target server (needs the RSAT ActiveDirectory module):'
            'Install-ADServiceAccount -Identity webjea-svc'
            'Test-ADServiceAccount -Identity webjea-svc    # expect True'
            ''
            '# Option B - local lab account (workgroup server):'
            "net user webjeasvc 'P@ssw0rd!123' /add"
        )
        Note   = "settings.json: gMSA -> ServiceUserName 'DOMAIN\webjea-svc$'; user account -> 'DOMAIN\user' or '<COMPUTERNAME>\webjeasvc', with its password passed to Deploy.ps1 as -ServicePassword (never in settings.json - Deploy.ps1 rejects a ServicePassword there)."
        Verify = @(
            'gMSA: Test-ADServiceAccount returns True on the target server'
            'ServiceUserName decided and recorded (and the password, if not a gMSA)'
        )
    }
}

function Step_CopyAndSettings([int]$HttpPort, [int]$HttpsPort, [string]$PortNote)
{
    $body = @(
        'Copy the build output to the server, then create settings.json from the'
        'template and fill in your values:'
        ''
        '  SiteFQDNs           = the FQDN from the DNS/cert step, as a one-element array'
        '  ServiceUserName     = account from the previous step (no password here)'
        "  HttpPort            = $HttpPort"
        "  HttpsPort           = $HttpsPort"
        '  CertSubject         = the FQDN from the cert step (when HttpsPort > 0;'
        '                        HTTP is then redirected to HTTPS automatically)'
        '  CertPath            = C:\webjea\tls\webjea.pfx instead, for PFX file mode'
        '                        (set exactly one of CertSubject / CertPath)'
        '  SitePath            = C:\inetpub\webjea   (app binaries; default is fine)'
        '  ScriptsPath         = C:\webjea           (webjea.json + your .ps1 scripts)'
        '  LogPath             = C:\webjea           (webjea.log / webjea-usage.log)'
    )
    if ($PortNote) { $body += ''; $body += $PortNote }
    @{
        Title  = 'Copy the package and create settings.json'
        Body   = $body
        Code   = @(
            '# From the workstation:'
            'Copy-Item .\build-output \\<server>\c$\deploy -Recurse'
            '# On the server:'
            'Copy-Item C:\deploy\settings.template.json C:\deploy\settings.json'
            'notepad C:\deploy\settings.json    # Server Core: no notepad - edit remotely, or with (Get-Content ...) -replace ... | Set-Content ...'
            ''
            '# Sanity-check the file parses and shows your values:'
            'powershell.exe -File C:\deploy\Deploy.ps1 -SettingsFile C:\deploy\settings.json -OnlyReturnSettings'
        )
        Verify = @(
            '-OnlyReturnSettings prints the settings object with your edited values'
            'The old IIS-era keys (SiteName, AppPoolName, ...) are NOT present - this version rejects them'
        )
    }
}

function Step_TestOnlyDeploy
{
    @{
        Title  = 'Dry run: Deploy.ps1 -TestOnly'
        Body   = @(
            'Run the deployment in test-only mode first. It validates settings (account'
            'format, cert coverage, port rules) and reports every step as [OK] /'
            '[CHANGE] / [SKIP] without changing the server.'
        )
        Code   = @(
            '# Elevated Windows PowerShell 5.1 session on the server:'
            'Set-Location C:\deploy'
            'pwsh -File .\Deploy.ps1 -SettingsFile .\settings.json -TestOnly'
        )
        Verify = @(
            'Validation passes (no thrown error about account/cert/ports)'
            'Steps report [CHANGE] (fresh box) - nothing was actually modified'
        )
    }
}

function Step_RealDeploy([string[]]$ExtraNotes)
{
    $body = @(
        'Run the real deployment. It copies the site to SitePath and starter scripts'
        'to ScriptsPath, creates the'
        'WebJEA Windows service, opens firewall ports, writes'
        'appsettings.Production.json, registers HTTP/<fqdn> SPNs, then starts the'
        'service and smoke-probes every FQDN/port combination.'
    )
    if ($ExtraNotes) { $body += ''; $body += $ExtraNotes }
    @{
        Title  = 'Deploy'
        Body   = $body
        Code   = @(
            'powershell.exe -File .\Deploy.ps1 -SettingsFile .\settings.json'
            ''
            '# Regular (non-gMSA) account and/or password-protected PFX: passwords are'
            '# SecureString parameters, so run from the elevated session itself, not -File:'
            ".\Deploy.ps1 -SettingsFile .\settings.json -ServicePassword (Read-Host -AsSecureString 'Service password') -CertPassword `$pfxPassword"
            ''
            '# If SPN registration fails (no AD write access) or setspn.exe is missing'
            '# and you accept NTLM-only authentication:'
            'pwsh -File .\Deploy.ps1 -SettingsFile .\settings.json -SkipSpnCheck'
        )
        Verify = @(
            'Every step ends [OK] / [DONE]; the run finishes without a thrown error'
            "Final step 'Deployed site responds on its configured ports' passes"
        )
    }
}

function Step_VerifyService([int]$HttpPort, [int]$HttpsPort, [bool]$Core)
{
    $fqdn = 'webjea-test.corp.example.com'
    $httpsUrl = "https://${fqdn}$(if ($HttpsPort -ne 443) { ":$HttpsPort" })/"
    $httpUrl = "http://${fqdn}$(if ($HttpPort -ne 80) { ":$HttpPort" })/"
    $body = @(
        'Confirm the service end to end. The starter config permits the local'
        'Administrators group (PermittedGroups ".\Administrators"), so test with an'
        'account in that group or edit C:\webjea\webjea.json PermittedGroups first.'
    )
    if ($Core)
    {
        $body += ''
        $body += 'Run the curl checks on the server itself; do the browser checks from your'
        $body += 'second machine (Server Core has no browser).'
    }
    @{
        Title  = 'Verify the deployment'
        Body   = $body
        Code   = @(
            '# On the server:'
            'Get-Service WebJEA                      # Running, StartType Automatic (delayed)'
            "Get-NetFirewallRule -DisplayName 'WebJEA*'"
            "curl.exe -k -s -o NUL -w `"%{http_code}``n`" --negotiate -u : $httpsUrl"
            ''
            '# Legacy URLs must permanently redirect (301/308) to the new endpoint:'
            "curl.exe -k -s -o NUL -w `"%{http_code} -> %{redirect_url}``n`" $($httpUrl)webjea/"
            "curl.exe -k -s -o NUL -w `"%{http_code} -> %{redirect_url}``n`" $($httpUrl)default.aspx"
            ''
            '# Logs:'
            'Get-Content C:\webjea\webjea.log -Tail 20'
            'Get-Content C:\webjea\webjea-usage.log -Tail 5   # exists after you run a script'
        )
        Verify = @(
            "Browser: $httpUrl redirects to HTTPS (automatic - both HttpPort and HttpsPort are set)"
            "Browser: $httpsUrl signs you in and shows the dashboard"
            "The 'Overview' command loads; its onload script INTENTIONALLY raises errors"
            '  (12/0, Write-Error) - the page must still return HTTP 200 and render the'
            '  error text inline (errors no longer change the HTTP status)'
            'Run the Overview/validate.ps1 command; output renders; usage log gains a line'
            'On the client, klist shows an HTTP/<fqdn> ticket = Kerberos (absent = NTLM'
            '  fallback; expected with -SkipSpnCheck or a non-domain account)'
            'Legacy /webjea/, /default.aspx, /command.aspx return 301/308 redirects'
        )
    }
}

function Step_RerunAndTests
{
    @{
        Title  = 'Idempotency re-run and (optional) automated integration tests'
        Body   = @(
            'A second deploy over a healthy install must make no changes - this validates'
            'the desired-state logic. Then, optionally, point the automated integration'
            'suite at the site from your workstation.'
        )
        Code   = @(
            '# On the server - expect every testable step to report [OK]:'
            'powershell.exe -File .\Deploy.ps1 -SettingsFile .\settings.json'
            ''
            '# Optional, from the repo on your workstation (see Test\Integration\config.json):'
            'Set-Location <repo-root>\Test\Integration'
            '.\Invoke-IntegrationTests.ps1'
        )
        Verify = @(
            'Re-run reports [OK] on all state-checked steps (copy/restart steps always run)'
            'Integration tests pass (if run)'
        )
    }
}

function Step_ServerCleanup
{
    @{
        Title  = 'Cleanup (optional)'
        Body   = @('To return the server to a clean state after testing:')
        Code   = @(
            'Stop-Service WebJEA'
            'sc.exe delete WebJEA'
            'Remove-Item C:\inetpub\webjea, C:\webjea, C:\deploy -Recurse -Force'
            "Get-NetFirewallRule -DisplayName 'WebJEA*' | Remove-NetFirewallRule"
            '# Remove the test cert (subject from settings.json CertSubject) and any hosts entries:'
            "Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq 'CN=<CertSubject>' | Remove-Item"
        )
        Verify = @('Service, folders, firewall rules, and test cert are gone')
    }
}

#endregion Shared step builders

#region Container step builders

function Step_EntraAppRegistration([string]$RedirectUri)
{
    @{
        Title  = 'Create the Entra ID app registration'
        Body   = @(
            'The Linux container uses Entra ID authentication (Windows/Negotiate auth'
            'needs a Windows host).'
            ''
            'Follow docs/Entra-appreg.md:'
            '  1. New app registration in your tenant; record Tenant ID and Client ID.'
            "  2. Add a Web redirect URI: $RedirectUri"
            '  3. Enable ID tokens; add the groups claim.'
            '  4. Add a client credential: upload a certificate (Option A; for the'
            '     container, keep its .pfx) or create a client secret (Option B).'
            '  5. Grant GroupMember.Read.All (delegated) with admin consent.'
        )
        Verify = @(
            'Tenant ID, Client ID, and client credential (certificate or secret) recorded'
            "Redirect URI $RedirectUri saved on the registration"
        )
    }
}

function Step_ContainerContent([string]$BasePath)
{
    @{
        Title  = 'Prepare the scripts and logs folders'
        Body   = @(
            'Start-IntegrationContainer.ps1 mounts .\scripts and .\logs from'
            'Test\Integration\docker into the container. scripts\ is committed with a'
            'container-ready webjea.json and the starter scripts; only PermittedGroups'
            'needs your Entra values.'
        )
        Code   = @(
            'cd <repo-root>\Test\Integration\docker'
            'mkdir logs -Force'
        )
        Note   = ('Edit scripts\webjea.json: confirm "BasePath": "{0}" and change PermittedGroups from ".\\Administrators" to Entra values - a group object ID, app role value, or user UPN, or "*" for any signed-in user (lab only). See docs/Authentication-Entra.md "Authorizing users". Do not commit your tenant''s IDs.' -f $BasePath)
        Verify = @(
            'Test\Integration\docker\scripts contains webjea.json, overview.ps1, validate.ps1'
            "webjea.json BasePath is $BasePath"
            'PermittedGroups contains your Entra group ID / UPN (or "*" for the lab)'
        )
    }
}

function Step_ContainerVerify([string]$OsNote)
{
    @{
        Title  = 'Verify the container'
        Body   = @(
            'Confirm the app serves, authenticates via Entra, and runs scripts.'
            $OsNote
        )
        Code   = @(
            'wslc list                                   # webjea-integration running'
            'wslc logs -f webjea-integration             # container output; Ctrl+C to detach'
            'Get-Content .\logs\webjea.log -Tail 40       # app startup log'
            'curl.exe -s -o NUL -w "%{http_code}`n" http://localhost:8080/   # 302 to Entra sign-in'
            'curl.exe -s -o NUL -w "%{http_code}`n" http://localhost:8080/api/menu   # 401 (API never redirects)'
            'curl.exe -s -o NUL -w "%{http_code} -> %{redirect_url}`n" http://localhost:8080/webjea/'
        )
        Verify = @(
            'Browser: http://localhost:8080/ redirects to login.microsoftonline.com and'
            '  signs you in, landing on the dashboard'
            'The Overview command runs; error/verbose/warning formatting renders'
            'Legacy /webjea/ URL returns a permanent redirect (301/308)'
            '.\logs on the host gains webjea.log (and webjea-usage.log after a run)'
            'Restart test: wslc restart webjea-integration -> site returns, session is invalidated'
            '  (in-container session state is ephemeral - expected)'
        )
    }
}

function Step_EntraBearerApi([string]$BaseUrl)
{
    @{
        Title  = 'Call the API with an app-only bearer token (automation)'
        Body   = @(
            'Follow docs/Entra-appreg.md "Optional: API access for automation":'
            '  1. On the WebJEA registration: Expose an API -> set the Application ID URI'
            '     (api://<client-id>); App roles -> create WebJEA.Automation, member type'
            '     Applications.'
            '  2. New "webjea-test-client" app registration with a client secret; API'
            '     permissions -> WebJEA -> Application permissions -> WebJEA.Automation ->'
            '     Grant admin consent.'
            '  3. scripts\webjea.json: add "WebJEA.Automation" to the Overview command''s'
            '     PermittedGroups (replace "*" so the role is what grants access).'
            '  4. A second client registration with NO role assigned, for the 401 check.'
            'Then run the docs/API.md script (or the lines below) from any machine.'
        )
        Code   = @(
            '$tenant = "<tenant-id>"; $webjea = "<webjea-client-id>"'
            '$body = @{ client_id = "<client-id>"; client_secret = "<secret>"; grant_type = "client_credentials"; scope = "api://$webjea/.default" }'
            '$token = (Invoke-RestMethod -Method Post -Uri "https://login.microsoftonline.com/$tenant/oauth2/v2.0/token" -Body $body).access_token'
            '$h = @{ Authorization = "Bearer $token" }'
            ('Invoke-RestMethod -Uri "{0}/api/menu" -Headers $h' -f $BaseUrl)
            ('Invoke-RestMethod -Uri "{0}/api/config" -Headers $h | Select-Object userName' -f $BaseUrl)
            ('Invoke-RestMethod -Method Post -Uri "{0}/api/execute" -Headers $h -ContentType "application/json" -Body ''{{"cmdid":"overview","parameters":{{}}}}''' -f $BaseUrl)
        )
        Verify = @(
            '/api/menu lists the Overview command (and any "*" commands), nothing else'
            '/api/config userName is app:<client-id>'
            'execute returns status 200; webjea-usage.log shows User=app:<client-id>'
            'Token from the no-role client: 401 JSON; webjea.log shows IDW10201'
            'Token for another resource (scope=https://graph.microsoft.com/.default): 401'
            'A browser user signed in at the same time can still browse and run commands'
            '  (no 503 "Couldn''t verify your sign-in" - Graph revalidation still works)'
        )
    }
}

#endregion Container step builders

#region Scenario definitions

function Get-Scenarios
{
    $scenarios = [ordered]@{}

    $scenarios['ServerWithIIS'] = @{
        Name    = 'Windows Server already running IIS'
        Summary = 'Port-conflict guard fires on 80/443, then coexistence on alternate ports.'
        Steps   = @(
            @{
                Title = 'What this scenario tests'
                Body  = @(
                    'This version of WebJEA is a self-hosted Kestrel Windows service - it no'
                    'longer installs into IIS. On a server where IIS is serving sites, the'
                    'deployment must:'
                    '  1. REFUSE to deploy onto ports IIS is bound to (a clear, actionable error'
                    '     is the expected/passing result), and'
                    '  2. Deploy cleanly alongside IIS on non-conflicting ports, leaving the'
                    '     existing IIS sites untouched.'
                )
            }
            Step_BuildPackage
            (Step_ServerPrereqs -Core:$false -ExpectIIS:$true)
            (Step_DnsAndCert -Core:$false)
            Step_ServiceAccount
            (Step_CopyAndSettings -HttpPort 80 -HttpsPort 443 -PortNote 'Deliberately start with 80/443 - the SAME ports IIS is using - to exercise the conflict guard.')
            @{
                Title  = 'Negative test: deploy onto the IIS ports and expect a refusal'
                Body   = @(
                    'With HttpPort 80 / HttpsPort 443 while IIS holds those bindings, the deploy'
                    'must stop BEFORE changing anything.'
                )
                Code   = @(
                    '# Elevated Windows PowerShell 5.1 on the server:'
                    'Set-Location C:\deploy'
                    'powershell.exe -File .\Deploy.ps1 -SettingsFile .\settings.json'
                )
                Verify = @(
                    'The script throws: message names the conflicting port(s), explains the move'
                    '  to a self-hosted service, points at docs/Migration.md and'
                    '  docs/Docker-Installation.md, and mentions -IgnoreExistingIIS'
                    'No WebJEA service was created (Get-Service WebJEA errors)'
                    'IIS sites still serve normally'
                )
            }
            @{
                Title  = 'Reconfigure for coexistence and deploy'
                Body   = @(
                    'Move WebJEA to free ports and deploy again. The guard only fires on actual'
                    'conflicts, so no -IgnoreExistingIIS is needed once the ports differ.'
                    ''
                    'Edit C:\deploy\settings.json:'
                    '  HttpPort  = 8080'
                    '  HttpsPort = 8443   (redirects 8080 -> the HTTPS port automatically,'
                    '                      since there is an HTTPS listener)'
                )
                Code   = @(
                    'pwsh -File .\Deploy.ps1 -SettingsFile .\settings.json -TestOnly   # review'
                    'powershell.exe -File .\Deploy.ps1 -SettingsFile .\settings.json'
                )
                Note   = '-IgnoreExistingIIS exists for servers where IIS is installed but you have confirmed the bindings do not really conflict (or W3SVC is stopped/disabled). Do NOT use it while IIS actively holds the same ports - HTTP.sys and Kestrel would fight over them.'
                Verify = @(
                    'Deploy completes without the IIS guard firing'
                    'Final smoke probe passes on 8080/8443'
                )
            }
            (Step_VerifyService -HttpPort 8080 -HttpsPort 8443 -Core:$false)
            @{
                Title  = 'Confirm IIS is unaffected'
                Body   = @('The original IIS sites must still work exactly as before.')
                Code   = @(
                    'curl.exe -s -o NUL -w "%{http_code}`n" http://localhost/    # IIS site'
                    'Get-Service W3SVC                                           # still Running'
                )
                Verify = @(
                    'IIS default site still answers on 80/443'
                    'WebJEA answers on 8080/8443 at the same time'
                )
            }
            Step_RerunAndTests
            Step_ServerCleanup
        )
    }

    $scenarios['ServerDesktop'] = @{
        Name    = 'Windows Server (Desktop Experience), no IIS'
        Summary = 'The mainline clean install: full deploy + end-to-end verification.'
        Steps   = @(
            @{
                Title = 'What this scenario tests'
                Body  = @(
                    'The mainline path: a clean Windows Server with a GUI and no IIS. Deploy.ps1'
                    'should take the box from bare OS - no prerequisites installed - to a running,'
                    'authenticated WebJEA service in one run.'
                )
            }
            Step_BuildPackage
            (Step_ServerPrereqs -Core:$false -ExpectIIS:$false)
            (Step_DnsAndCert -Core:$false)
            Step_ServiceAccount
            (Step_CopyAndSettings -HttpPort 80 -HttpsPort 443 -PortNote $null)
            Step_TestOnlyDeploy
            (Step_RealDeploy -ExtraNotes $null)
            (Step_VerifyService -HttpPort 80 -HttpsPort 443 -Core:$false)
            Step_RerunAndTests
            Step_ServerCleanup
        )
    }

    $scenarios['ServerCore'] = @{
        Name    = 'Windows Server Core (shell only), no IIS'
        Summary = 'Headless install: remoting/console only, RSAT-absent SPN path, remote verification.'
        Steps   = @(
            @{
                Title = 'What this scenario tests'
                Body  = @(
                    'Server Core has no browser, no RSAT by default, and often no setspn.exe.'
                    'This scenario proves the deploy works entirely from a shell, that the'
                    'SPN/RSAT guards degrade to warnings instead of crashing, and that the site'
                    'can be verified from a second machine.'
                )
            }
            Step_BuildPackage
            (Step_ServerPrereqs -Core:$true -ExpectIIS:$false)
            (Step_DnsAndCert -Core:$true)
            Step_ServiceAccount
            (Step_CopyAndSettings -HttpPort 80 -HttpsPort 443 -PortNote 'No notepad on some Core installs - edit settings.json on your workstation and copy it over, or use pwsh: (Get-Content ...) -replace ... | Set-Content ...')
            Step_TestOnlyDeploy
            (Step_RealDeploy -ExtraNotes @(
                'Server Core specifics to observe:'
                '  - Without RSAT, Get-ADServiceAccount is unavailable: gMSA validation degrades'
                '    to a WARNING (format checks only) instead of failing.'
                '  - Without setspn.exe, the SPN steps WARN that Kerberos cannot be verified'
                '    instead of crashing mid-deploy. Install RSAT AD tools to test the full SPN'
                '    path, or use -SkipSpnCheck to accept NTLM.'
            ))
            (Step_VerifyService -HttpPort 80 -HttpsPort 443 -Core:$true)
            Step_RerunAndTests
            Step_ServerCleanup
        )
    }

    $scenarios['LinuxContainer'] = @{
        Name    = 'Linux container on WSL (wslc)'
        Summary = 'Dockerfile (Linux), built from the working tree, run with wslc and Entra ID auth.'
        Steps   = @(
            @{
                Title = 'What this scenario tests'
                Body  = @(
                    'Builds docker/Dockerfile from the working tree (the code under test, not'
                    'a published image) and runs it with wslc, the container CLI that ships'
                    'with WSL - no Docker Desktop needed. Test/Integration/docker/'
                    'Start-IntegrationContainer.ps1 does the build and run (wslc has no'
                    'compose). Linux hosting REQUIRES Entra ID'
                    'authentication - Windows/Negotiate auth needs a Windows host. The'
                    'PowerShell 7 engine ships inside the app, but scripts run on LINUX:'
                    'Windows-only modules/cmdlets are unavailable.'
                )
            }
            @{
                Title  = 'Prepare the host'
                Body   = @('WSL with the wslc container CLI (WSL 3.x).')
                Code   = @(
                    'wsl --update                 # installs/updates WSL, including wslc'
                    'wslc version'
                )
                Verify = @('wslc version reports WSL 3.x')
            }
            (Step_EntraAppRegistration -RedirectUri 'http://localhost:8080/signin-oidc')
            (Step_ContainerContent -BasePath '/webjea/scripts')
            @{
                Title  = 'Fill in the Entra values and start the container'
                Body   = @(
                    'The container reads its Entra values from .env (gitignored) in'
                    'Test\Integration\docker. Copy the committed .env.example and fill in'
                    'the values from the app registration step. For a certificate instead'
                    'of a secret, use the commented AzureAd__ClientCredentials__0__* lines'
                    '(docs/Docker-Installation.md) and mount the PFX (add a --volume to the script).'
                    'Start-IntegrationContainer.ps1 rebuilds the image from the working tree'
                    'and replaces the container on every run, so re-run it after any code'
                    'change.'
                )
                Code   = @(
                    'cd <repo-root>\Test\Integration\docker'
                    'Copy-Item .env.example .env    # first time only; never commit .env'
                    'notepad .env                   # fill in TenantId, ClientId, ClientSecret'
                    '.\Start-IntegrationContainer.ps1'
                )
                Verify = @(
                    'Build succeeds (multi-stage: sdk:10.0 build, aspnet:10.0 runtime + pwsh)'
                    'wslc list shows webjea-integration (image webjea:integration) running, 8080->8080'
                )
            }
            (Step_ContainerVerify -OsNote 'Note: the starter overview.ps1 calls Get-Process svchost, which does not exist on Linux - it will surface as a script ERROR in the output. That is fine here: it doubles as the error-rendering check (page still returns HTTP 200).')
            (Step_EntraBearerApi -BaseUrl 'http://localhost:8080')
            @{
                Title  = 'Cleanup'
                Body   = @('Stop and remove the container (and optionally the image).')
                Code   = @(
                    '.\Start-IntegrationContainer.ps1 -Stop -RemoveImage'
                )
                Verify = @('wslc list --all no longer lists webjea-integration')
            }
        )
    }

    $scenarios
}

#endregion Scenario definitions

#region Rendering

function Show-Step([hashtable]$Step, [int]$Number, [int]$Total)
{
    Write-Host ''
    Write-Host ("=" * 78) -ForegroundColor DarkGray
    Write-Host ("Step {0} of {1}: {2}" -f $Number, $Total, $Step.Title) -ForegroundColor Yellow
    Write-Host ("=" * 78) -ForegroundColor DarkGray

    if ($Step.Body)
    {
        Write-Host ''
        foreach ($line in $Step.Body) { Write-Host "  $line" }
    }
    if ($Step.Code)
    {
        Write-Host ''
        foreach ($line in $Step.Code) { Write-Host "    $line" -ForegroundColor Cyan }
    }
    if ($Step.Note)
    {
        Write-Host ''
        Write-Host "  NOTE: $($Step.Note)" -ForegroundColor DarkYellow
    }
    if ($Step.Verify)
    {
        Write-Host ''
        Write-Host '  Verify before moving on:' -ForegroundColor Green
        foreach ($item in $Step.Verify) { Write-Host "    [ ] $item" -ForegroundColor Green }
    }
}

function Show-Scenario([string]$Key, [hashtable]$Def, [bool]$Paused)
{
    Write-Host ''
    Write-Host ("#" * 78) -ForegroundColor Magenta
    Write-Host ("# SCENARIO: {0}" -f $Def.Name) -ForegroundColor Magenta
    Write-Host ("# {0}" -f $Def.Summary) -ForegroundColor Magenta
    Write-Host ("#" * 78) -ForegroundColor Magenta

    $steps = @($Def.Steps)
    for ($i = 0; $i -lt $steps.Count; $i++)
    {
        Show-Step -Step $steps[$i] -Number ($i + 1) -Total $steps.Count
        if ($Paused -and $i -lt ($steps.Count - 1))
        {
            Write-Host ''
            $answer = Read-Host 'Enter = next step, Q = quit'
            if ($answer -match '^q') { return $false }
        }
    }
    Write-Host ''
    Write-Host ("Scenario '{0}' complete." -f $Def.Name) -ForegroundColor Magenta
    return $true
}

#endregion Rendering

#region Main

$allScenarios = Get-Scenarios

if ($List)
{
    $i = 0
    foreach ($key in $allScenarios.Keys)
    {
        $i++
        Write-Host ("{0}. {1,-16} {2}" -f $i, $key, $allScenarios[$key].Name)
        Write-Host ("   {0,-16} {1}" -f '', $allScenarios[$key].Summary) -ForegroundColor DarkGray
    }
    return
}

if ($Scenario)
{
    $selected = if ($Scenario -contains 'All') { @($allScenarios.Keys) } else { $Scenario }
    foreach ($key in $selected)
    {
        if (-not (Show-Scenario -Key $key -Def $allScenarios[$key] -Paused (-not $NoPause))) { return }
    }
    return
}

# Interactive menu
while ($true)
{
    Write-Host ''
    Write-Host 'WebJEA manual test guide - pick a target environment:' -ForegroundColor Yellow
    $keys = @($allScenarios.Keys)
    for ($i = 0; $i -lt $keys.Count; $i++)
    {
        Write-Host ("  {0}. {1}" -f ($i + 1), $allScenarios[$keys[$i]].Name)
        Write-Host ("     {0}" -f $allScenarios[$keys[$i]].Summary) -ForegroundColor DarkGray
    }
    Write-Host '  Q. Quit'
    $choice = Read-Host 'Choice'
    if ($choice -match '^q') { break }
    $index = 0
    if ([int]::TryParse($choice, [ref]$index) -and $index -ge 1 -and $index -le $keys.Count)
    {
        $null = Show-Scenario -Key $keys[$index - 1] -Def $allScenarios[$keys[$index - 1]] -Paused (-not $NoPause)
    }
    elseif ($allScenarios.Contains($choice))
    {
        $null = Show-Scenario -Key $choice -Def $allScenarios[$choice] -Paused (-not $NoPause)
    }
    else
    {
        Write-Host 'Unrecognized choice.' -ForegroundColor Red
    }
}

#endregion Main
