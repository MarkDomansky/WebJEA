# syntax=docker/dockerfile:1
# WebJEA with what LDAPS to Active Directory needs on Linux, and the scripts in
# ./scripts. docker-compose.yml builds it on every `docker compose up`; to build
# it on its own, from this folder:
#
#   docker build --build-arg WEBJEA_TAG=alpha -t webjea-ad .
ARG WEBJEA_IMAGE=ghcr.io/markdomansky/webjea
ARG WEBJEA_TAG=latest
FROM ${WEBJEA_IMAGE}:${WEBJEA_TAG}
USER root

# System.DirectoryServices.Protocols calls the native OpenLDAP client on Linux,
# which the published image doesn't include. libldap-common adds
# /etc/ldap/ldap.conf, which points it at the system CA bundle. (Package names
# are for the image's Ubuntu 24.04 base.)
RUN apt-get update \
    && apt-get install -y --no-install-recommends libldap2 libldap-common \
    && rm -rf /var/lib/apt/lists/*

# Trust your domain's root CA, so LDAPS can verify the domain controllers'
# certificates. update-ca-certificates picks up every *.crt (PEM) file in ./ca.
COPY ca/ /usr/local/share/ca-certificates/webjea/
RUN update-ca-certificates

# Replace the demo scripts with ./scripts, root-owned and read-only to the app.
RUN rm -rf /webjea/scripts/*
COPY scripts/ /webjea/scripts/
RUN chown -R root:root /webjea/scripts \
    && find /webjea/scripts -type d -exec chmod 755 {} + \
    && find /webjea/scripts -type f -exec chmod 644 {} +
USER $APP_UID
