# syntax=docker/dockerfile:1
# WebJEA with an SSH client, for PowerShell remoting over SSH, and the scripts in
# ./scripts. docker-compose.yml builds it on every `docker compose up`; to build
# it on its own, from this folder:
#
#   docker build --build-arg WEBJEA_TAG=alpha -t webjea-ssh .
ARG WEBJEA_IMAGE=ghcr.io/markdomansky/webjea
ARG WEBJEA_TAG=latest
FROM ${WEBJEA_IMAGE}:${WEBJEA_TAG}
USER root

# New-PSSession -HostName starts the ssh program, which the published image
# doesn't include. The SSH key isn't built in: docker-compose.yml mounts it.
RUN apt-get update \
    && apt-get install -y --no-install-recommends openssh-client \
    && rm -rf /var/lib/apt/lists/*

# Replace the demo scripts with ./scripts, root-owned and read-only to the app.
RUN rm -rf /webjea/scripts/*
COPY scripts/ /webjea/scripts/
RUN chown -R root:root /webjea/scripts \
    && find /webjea/scripts -type d -exec chmod 755 {} + \
    && find /webjea/scripts -type f -exec chmod 644 {} +
USER $APP_UID
