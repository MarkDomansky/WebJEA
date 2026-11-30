# Managed Service Account

Group Managed Service Accounts provide significant benefits over *traditional* user object-based service accounts.

* No password to manage (AD manages the paassword and rotates is on the computer account rotation schedule)
* A gMSA can only log into designated computers.  This does not prevent accessing other systems in the domain.

## Creating a gMSA

gMSAs require a KDS root key (one per forest). Create one if it doesn't already exist:

```powershell
# Once per forest; the -10 hours trick makes the key usable immediately in a lab.
# In production, run without it and wait up to 10 hours for AD replication.
if ((Get-KdsRootKey)) {
    write-host "Your forest already has a KDS Root Key! No changes made."
} else {
    Add-KdsRootKey #-EffectiveTime ((Get-Date).AddHours(-10)) #use only in a lab
    write-host "KDS Root Key created, allow 10 hours for AD replication."
}
```

Then create the account and install it on the WebJEA server:

```powershell
# On a machine with the AD PowerShell module; WEBJEA1 is the server that runs WebJEA
New-ADServiceAccount -Name <gmsa1> -DNSHostName <gmsa1>.<domain1.local> `
    -PrincipalsAllowedToRetrieveManagedPassword <Computer1$>

# On the WebJEA server
Install-ADServiceAccount <gmsa1>
```

Grant the gMSA whatever permissions your scripts will need (start with none and add as required). In your settings file, use `"ServiceUserName": "<domain1>\\<gmsa1$>"`, and don't pass `-ServicePassword`.
