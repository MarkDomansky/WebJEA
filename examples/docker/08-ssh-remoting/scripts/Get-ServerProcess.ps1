<#
.SYNOPSIS
    Shows a server's details and the processes using the most memory.
.PARAMETER ComputerName
    The server to connect to.
.PARAMETER ProcessName
    Only show processes with this name. Wildcards work, for example sql*.
#>
param(
    # The servers users can choose from. Use the same names as in known_hosts.
    [Parameter(Mandatory)]
    [ValidateSet('server01.contoso.com', 'server02.contoso.com')]
    [string]$ComputerName,

    [string]$ProcessName = '*'
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Connect-Server.ps1') -ComputerName $ComputerName

try {
    # This block runs on the server. $using: passes the user's input as a value.
    # Never build the script block from text that a user typed.
    $result = Invoke-Command -Session $session -ScriptBlock {
        [pscustomobject]@{
            Server     = [Environment]::MachineName
            OS         = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
            PowerShell = $PSVersionTable.PSVersion.ToString()
            RunningAs  = [Environment]::UserName
            Processes  = @(Get-Process -Name $using:ProcessName -ErrorAction SilentlyContinue |
                    Sort-Object -Property WorkingSet64 -Descending |
                    Select-Object -First 10 -Property Id, ProcessName,
                        @{ Name = 'MemoryMB'; Expression = { [math]::Round($_.WorkingSet64 / 1MB, 1) } })
        }
    }

    $result | Select-Object -Property Server, OS, PowerShell, RunningAs | Format-List
    if ($result.Processes) {
        $result.Processes | Format-Table -Property Id, ProcessName, MemoryMB -AutoSize
    }
    else {
        Write-Warning "No processes match '$ProcessName'."
    }
}
finally {
    Remove-PSSession -Session $session
}
