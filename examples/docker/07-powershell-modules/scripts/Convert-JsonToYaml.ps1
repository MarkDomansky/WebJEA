<#
.SYNOPSIS
    Converts JSON to YAML with the powershell-yaml module.
.PARAMETER Json
    The JSON to convert, for example {"name":"web01","roles":["web","app"]}.
#>
param(
    [Parameter(Mandatory)]
    [string]$Json
)

$ErrorActionPreference = 'Stop'

# Each run starts in a new runspace. PowerShell would load the module the first
# time one of its commands is used, but importing it here fails straight away,
# with a clear message, if it isn't in the image.
Import-Module powershell-yaml

$Json | ConvertFrom-Json -AsHashtable | ConvertTo-Yaml

$module = Get-Module powershell-yaml
Write-Host "Converted with $($module.Name) $($module.Version) from $($module.ModuleBase)."
