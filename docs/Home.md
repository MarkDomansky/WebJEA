# WebJEA Documentation

WebJEA dynamically builds web forms for any PowerShell script — parsing the script for description, parameters, and validation — and runs it under a controlled service identity for users you authorize.

## Getting started

* [Requirements and Installation](Home.md#requirements-and-installation)
* [Usage](Usage.md)
* [Tips](Tips.md)

## Requirements and Installation

System Requirements and Installation depend on the deployment method you choose and features you need.

* Limitations documented in [PowerShell 7](Powershell7.md) may guide chosen your deployment.
* Description of [Authentication Methods](Authentication.md) and impacts

| Authentication | Platform | Requirements | Installation |
| --- | --- | --- | --- |
| Windows Integrated Authentication | Windows OS | [Requirements](Windows-Requirements.md) | [Installation](Windows-Installation.md) |
| Entra Authentication | Windows OS | [Requirements](Windows-Requirements.md) | [Installation](Windows-Installation.md) |
| Entra Authentication | Docker | [Requirements](Docker-Requirements.md) | [Installation](Docker-Installation.md) |

## Deployment and hosting

* [Deployment guide](Migration.md) — the Windows service (`Deploy.ps1`) and migrating from the classic IIS/WebForms releases
* [Managed Service Account](Managed-Service-Account.md) — creating a gMSA to run the WebJEA Windows service
* [Certificates](Certificates.md) — PFX file (`CertPath`, for ACME clients) or machine store (`CertSubject`): checks, selection, key permissions and renewal
* [Docker](Docker-Installation.md) — Linux container images

## Authentication

* [Overview](Authentication.md) — choosing between Windows and Entra ID modes
* [Windows mode](Authentication-Windows.md) — Kerberos/NTLM, SPNs, AD group resolution
* [Entra ID mode](Authentication-Entra.md) — OIDC sign-in, authorizing by groups, users, and app roles
* [Entra App Registration](Entra-appreg.md) — step-by-step portal setup for Entra ID mode
* [Advanced Entra Options](Entra-advanced.md) — app roles, groups assigned to the application, required assignment
* [API access](API.md) — calling WebJEA from scripts and services: app-only Entra tokens, Windows credentials, endpoint reference
* [Development auto-login](Dev.md) — local testing without an identity provider

## Scripts

* [PowerShell 7 compatibility](Powershell7.md) — differences from Windows PowerShell 5.1 for scripts you expose through WebJEA

## Contributing

* [Releasing](Releasing.md) — release lines (`alpha`, `beta`, `master`, `beta-2026`), how PR titles decide versions, promotions and back-merges

## About these documents

This folder is the source of truth for WebJEA's documentation. The [project wiki](https://github.com/markdomansky/WebJEA/wiki) is a generated, read-only mirror of this folder as it stands on `master`, republished automatically by `.github/workflows/wiki-sync.yml` — so it shows the docs for the release you can actually download. **Edit the files here, not the wiki**; wiki edits are overwritten by the next sync. See [Documentation](../CONTRIBUTING.md#documentation) in CONTRIBUTING.md.
