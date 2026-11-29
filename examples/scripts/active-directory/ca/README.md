# Domain CA certificates

Put your domain's root CA certificate here, as a PEM file ending in `.crt` (for example `contoso-root-ca.crt`), plus any intermediate CA that issued the domain controllers' certificates. The `Dockerfile` adds every `*.crt` file in this folder to the container's trusted CAs, so LDAPS can verify the domain controllers.

To export it on a domain-joined Windows machine, find the root CA in `certlm.msc` → **Trusted Root Certification Authorities** → **Certificates** → **All Tasks** → **Export** → **Base-64 encoded X.509 (.CER)**, then rename the file to `.crt`.

These are public certificates, not secrets. A Windows server doesn't need this folder: domain members already trust the domain's CA.
