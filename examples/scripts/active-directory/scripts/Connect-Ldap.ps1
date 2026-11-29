<#
.SYNOPSIS
    Opens an LDAPS connection to Active Directory, on Windows or in a Linux container.
.DESCRIPTION
    The ActiveDirectory module exists only on Windows, so this uses
    System.DirectoryServices.Protocols, which ships with WebJEA on both platforms.
    Dot-source it near the top of a script:

        . (Join-Path $PSScriptRoot 'Connect-Ldap.ps1')

    It leaves a bound connection in $ldap and the search base in $ldapBaseDN.
    Dispose $ldap when the script is done with it.

    It reads ad.settings.json from the same folder:

        Server   A domain controller's name, or the domain name, matching the name
                 on the DCs' LDAPS certificates.
        Port     636 (LDAPS), or 3269 for the global catalog over LDAPS.
        BaseDN   Where searches start, e.g. DC=contoso,DC=com.

    How it signs in:

        AD_USERNAME and AD_PASSWORD set   A simple bind over LDAPS as that account, e.g.
                                          svc-webjea-ldap@contoso.com. Use this in
                                          containers, which aren't domain members.
        Not set                           Negotiate (Kerberos) as the account WebJEA
                                          runs as. On a domain-joined Windows server
                                          that is the service account (e.g. its gMSA),
                                          so no password is stored anywhere.

    It isn't listed in webjea.json, so users can't run it on its own.
#>

Add-Type -AssemblyName System.DirectoryServices.Protocols

$ldapSettings = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot 'ad.settings.json') | ConvertFrom-Json
$ldapBaseDN = $ldapSettings.BaseDN

$ldap = [System.DirectoryServices.Protocols.LdapConnection]::new(
    [System.DirectoryServices.Protocols.LdapDirectoryIdentifier]::new($ldapSettings.Server, [int]$ldapSettings.Port))
$ldap.SessionOptions.ProtocolVersion = 3
$ldap.SessionOptions.SecureSocketLayer = $true
# Referrals to other domains would need their own credentials; don't follow them.
$ldap.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
$ldap.Timeout = [timespan]::FromSeconds(30)

if ($env:AD_USERNAME) {
    $ldap.AuthType = [System.DirectoryServices.Protocols.AuthType]::Basic
    $ldap.Bind([System.Net.NetworkCredential]::new($env:AD_USERNAME, $env:AD_PASSWORD))
}
else {
    $ldap.AuthType = [System.DirectoryServices.Protocols.AuthType]::Negotiate
    $ldap.Bind()
}

# Escapes a value for use inside an LDAP filter (RFC 4515), so user input can't
# change the filter: (sAMAccountName=$(ConvertTo-LdapFilterValue $name)).
function ConvertTo-LdapFilterValue {
    param([Parameter(Mandatory)][string]$Value)
    $escaped = [System.Text.StringBuilder]::new()
    foreach ($char in $Value.ToCharArray()) {
        switch ($char) {
            '\' { [void]$escaped.Append('\5c') }
            '*' { [void]$escaped.Append('\2a') }
            '(' { [void]$escaped.Append('\28') }
            ')' { [void]$escaped.Append('\29') }
            ([char]0) { [void]$escaped.Append('\00') }
            default { [void]$escaped.Append($char) }
        }
    }
    $escaped.ToString()
}

# The first value of an attribute on a search result entry, as a string, or $null.
function Get-LdapValue {
    param(
        [Parameter(Mandatory)][System.DirectoryServices.Protocols.SearchResultEntry]$Entry,
        [Parameter(Mandatory)][string]$Name
    )
    if ($Entry.Attributes.Contains($Name)) { $Entry.Attributes[$Name].GetValues([string])[0] }
}
