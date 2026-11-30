# Tips

General tips on how to do things that WebJEA doesn't currently support.

## Adding a password field

Sometimes you want a form field to be masked. WebJEA does not support `SecureString`/ `PSCredential` parameters, but you can protect user input on the screen with a small addition to `resources/startup.js` (in the site folder) and chosen fields can be switched to password inputs.


The form is rendered dynamically after the page loads, so the change has to be applied when the field appears rather than at document-ready:

```js
// startup.js — mask the listed parameter names wherever they appear
(function () {
    var maskedFields = ['Password']; // add each parameter name to mask

    function mask() {
        maskedFields.forEach(function (name) {
            var el = document.getElementById(name);
            if (el && el.tagName === 'INPUT' && el.type === 'text') {
                el.type = 'password';
            }
        });
    }

    var container = document.getElementById('divParameters');
    if (container) {
        new MutationObserver(mask).observe(container, { childList: true });
        mask();
    }
})();
```

If you use a generic name like `$Password` in all of your scripts, one entry in `maskedFields` covers every form.

> [!CAUTION]
> * Masking is cosmetic — the value still travels to the server as an ordinary string parameter. **Use HTTPS.**
> * Set `"LogParameters": false` on any command that takes a secret, or the value will be written to the audit log ([Usage](Usage.md)).
> * `startup.js` ships with the site files, so re-apply your customization after an upgrade.

## Testing a script as a gMSA

WebJEA runs scripts as its service account, so a script that works under your own account can still fail in WebJEA. To test a script with the [gMSA](Managed-Service-Account.md)'s permissions, use [PsExec](https://learn.microsoft.com/sysinternals/downloads/psexec) to open a PowerShell 7 shell as that account.

On the WebJEA server, run this from an elevated prompt in the folder containing `psexec.exe`:

```
.\psexec.exe -i -u DOMAIN\gMSA$ pwsh.exe
```

If you're prompted for a password, leave it blank and press Enter. Windows retrieves the gMSA's password from Active Directory.

In the new window, run `whoami` to confirm the account, then run your script.

> [!NOTE]
> WebJEA includes its own PowerShell engine, so `pwsh.exe` may not be on the server. Install PowerShell 7 to use this command.

