# syntax=docker/dockerfile:1
# WebJEA with extra PowerShell modules and the scripts in ./scripts.
# docker-compose.yml builds it on every `docker compose up`; to build it on its
# own, from this folder:
#
#   docker build --build-arg WEBJEA_TAG=alpha -t webjea-modules .
ARG WEBJEA_IMAGE=ghcr.io/markdomansky/webjea
ARG WEBJEA_TAG=latest

# The published image has no pwsh to install modules with, so download them in
# the .NET SDK image, which has one. Save-PSResource also downloads each module's
# dependencies. Add a Save-PSResource line for each module you need, with a
# -Version so that a rebuild can't change it.
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:10.0 AS modules
RUN mkdir /modules \
    && pwsh -NoLogo -NoProfile -Command ' \
        $ErrorActionPreference = "Stop"; \
        Save-PSResource -Name powershell-yaml -Version 0.4.12 -Repository PSGallery -Path /modules -TrustRepository'

FROM ${WEBJEA_IMAGE}:${WEBJEA_TAG}
USER root

# /usr/local/share/powershell/Modules (the AllUsers location on Linux) is on the
# module path of the PowerShell engine inside WebJEA. The modules stay root-owned,
# so the app can't change them.
COPY --from=modules /modules/ /usr/local/share/powershell/Modules/

# Replace the demo scripts with ./scripts, root-owned and read-only to the app.
RUN rm -rf /webjea/scripts/*
COPY scripts/ /webjea/scripts/
RUN chown -R root:root /webjea/scripts \
    && find /webjea/scripts -type d -exec chmod 755 {} + \
    && find /webjea/scripts -type f -exec chmod 644 {} +
USER $APP_UID
