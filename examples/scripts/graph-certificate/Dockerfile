# syntax=docker/dockerfile:1
# WebJEA with the Microsoft Graph PowerShell modules and the scripts in ./scripts.
# docker-compose.yml builds it on every `docker compose up`; to build it on its
# own, from this folder:
#
#   docker build --build-arg WEBJEA_TAG=alpha -t webjea-graph .
ARG WEBJEA_IMAGE=ghcr.io/markdomansky/webjea
ARG WEBJEA_TAG=latest

# The published image has no pwsh to install modules with, so download them in
# the .NET SDK image, which has one. Save only the Graph modules the scripts use:
# the full Microsoft.Graph set is far larger. Add -Version to pin them.
FROM --platform=$BUILDPLATFORM mcr.microsoft.com/dotnet/sdk:10.0 AS modules
RUN mkdir /modules \
    && pwsh -NoLogo -NoProfile -Command 'Save-PSResource -Name Microsoft.Graph.Authentication, Microsoft.Graph.Users -Path /modules -TrustRepository'

FROM ${WEBJEA_IMAGE}:${WEBJEA_TAG}
USER root

# /usr/local/share/powershell/Modules (the AllUsers location on Linux) is on the
# module path of the PowerShell engine inside WebJEA.
COPY --from=modules /modules/ /usr/local/share/powershell/Modules/

# Replace the demo scripts with ./scripts, root-owned and read-only to the app.
RUN rm -rf /webjea/scripts/*
COPY scripts/ /webjea/scripts/
RUN chown -R root:root /webjea/scripts \
    && find /webjea/scripts -type d -exec chmod 755 {} + \
    && find /webjea/scripts -type f -exec chmod 644 {} +
USER $APP_UID
