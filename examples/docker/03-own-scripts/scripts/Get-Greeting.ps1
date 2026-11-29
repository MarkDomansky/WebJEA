<#
.SYNOPSIS
    Greets the user and shows where the script ran.
.PARAMETER Name
    The name to greet.
#>
param(
    [Parameter(Mandatory)]
    [string]$Name
)

Write-Host "Hello, $Name."
Write-Host "You are signed in as $env:WebJEAUserName."
Write-Host "This ran on $([Environment]::MachineName) under PowerShell $($PSVersionTable.PSVersion)."
