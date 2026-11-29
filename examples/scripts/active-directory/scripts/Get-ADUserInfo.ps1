<#
.SYNOPSIS
    Shows an Active Directory user's account details and groups.
.PARAMETER SamAccountName
    The user's logon name, for example jsmith.
#>
param(
    [Parameter(Mandatory)]
    [string]$SamAccountName
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Connect-Ldap.ps1')

try {
    $filter = "(&(objectCategory=person)(objectClass=user)(sAMAccountName=$(ConvertTo-LdapFilterValue $SamAccountName)))"
    $attributes = 'displayName', 'userPrincipalName', 'mail', 'title', 'department',
        'userAccountControl', 'lockoutTime', 'pwdLastSet', 'lastLogonTimestamp', 'memberOf'
    $request = [System.DirectoryServices.Protocols.SearchRequest]::new(
        $ldapBaseDN, $filter, [System.DirectoryServices.Protocols.SearchScope]::Subtree, [string[]]$attributes)
    $response = [System.DirectoryServices.Protocols.SearchResponse]$ldap.SendRequest($request)

    if ($response.Entries.Count -eq 0) {
        Write-Warning "No user with logon name '$SamAccountName' under $ldapBaseDN."
        return
    }
    $user = $response.Entries[0]

    # Large-integer times are Windows FILETIMEs; 0 means never.
    function ConvertFrom-FileTime([string]$Value) {
        if ($Value -and $Value -ne '0') { [datetime]::FromFileTimeUtc([long]$Value).ToLocalTime() }
    }
    $uac = [int](Get-LdapValue $user 'userAccountControl')
    $groups = if ($user.Attributes.Contains('memberOf')) {
        $user.Attributes['memberOf'].GetValues([string]) | ForEach-Object { ($_ -split ',', 2)[0] -replace '^CN=' } | Sort-Object
    }

    [pscustomobject][ordered]@{
        DisplayName       = Get-LdapValue $user 'displayName'
        UserPrincipalName = Get-LdapValue $user 'userPrincipalName'
        Mail              = Get-LdapValue $user 'mail'
        Title             = Get-LdapValue $user 'title'
        Department        = Get-LdapValue $user 'department'
        Enabled           = -not ($uac -band 0x2)
        LockedOut         = [bool](ConvertFrom-FileTime (Get-LdapValue $user 'lockoutTime'))
        PasswordLastSet   = ConvertFrom-FileTime (Get-LdapValue $user 'pwdLastSet')
        LastLogon         = ConvertFrom-FileTime (Get-LdapValue $user 'lastLogonTimestamp')
        DistinguishedName = $user.DistinguishedName
    } | Format-List

    Write-Host "Groups ($(@($groups).Count)):"
    $groups | ForEach-Object { Write-Host "  $_" }
}
finally {
    $ldap.Dispose()
}
