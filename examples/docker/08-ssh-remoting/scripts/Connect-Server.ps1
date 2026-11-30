<#
.SYNOPSIS
    Opens a PowerShell remoting session to a server over SSH.
.DESCRIPTION
    Dot-source it near the top of a script, with the server to connect to:

        . (Join-Path $PSScriptRoot 'Connect-Server.ps1') -ComputerName $ComputerName

    It leaves the session in $session. Pass that to Invoke-Command, and remove it
    with Remove-PSSession when the script is done with it.

    It signs in as the account in the SSH_REMOTE_USER environment variable, with
    the key in /ssh/id_ed25519. It only connects to servers whose host keys are in
    /ssh/known_hosts.

    It isn't listed in webjea.json, so users can't run it on its own.
#>
param(
    [Parameter(Mandatory)]
    [string]$ComputerName
)

if (-not $env:SSH_REMOTE_USER) {
    throw 'SSH_REMOTE_USER is not set.'
}

$sshParams = @{
    HostName          = $ComputerName
    UserName          = $env:SSH_REMOTE_USER
    KeyFilePath       = '/ssh/id_ed25519'
    ConnectingTimeout = 15000   # milliseconds
    Options           = @{
        # Fail instead of prompting: nobody can answer a prompt here.
        BatchMode             = 'yes'
        # Use only the key above.
        IdentitiesOnly        = 'yes'
        # Refuse servers whose host key isn't in this file.
        StrictHostKeyChecking = 'yes'
        UserKnownHostsFile    = '/ssh/known_hosts'
    }
}
$session = New-PSSession @sshParams -ErrorAction Stop
