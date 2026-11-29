<#
.SYNOPSIS
    Shows a user's Entra ID account details from Microsoft Graph.
.PARAMETER UserPrincipalName
    The user's sign-in name, for example alex@contoso.com.
#>
param(
    [Parameter(Mandatory)]
    [string]$UserPrincipalName
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Connect-Graph.ps1')

$properties = 'DisplayName', 'UserPrincipalName', 'Mail', 'JobTitle', 'Department',
    'AccountEnabled', 'CreatedDateTime', 'LastPasswordChangeDateTime'
Get-MgUser -UserId $UserPrincipalName -Property $properties |
    Select-Object -Property $properties |
    Format-List
