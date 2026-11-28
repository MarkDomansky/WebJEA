# syntax=docker/dockerfile:1
# Your WebJEA image: the published image with your own webjea.json and
# PowerShell scripts baked in. The compose files in this folder (and
# docker/docker-compose.yml) build it; you can also build it directly:
#
#   docker build -f Dockerfile --build-arg SCRIPTS=scripts -t my-webjea .
#
# The published image ships the demo webjea.json, overview.ps1 and validate.ps1
# in /webjea/scripts. The two steps marked below delete them and copy in the
# contents of the SCRIPTS folder (relative to the build context) instead.
# Comment out both steps to run the container with the default demo scripts.
#
# Build args (set under build.args in the compose files):
# WEBJEA_TAG picks the release (e.g. 2100.0.0, alpha, latest-pwsh);
# WEBJEA_IMAGE switches registry (docker.io/markdomansky/webjea for the Docker
# Hub mirror); SCRIPTS is the source folder.
ARG WEBJEA_IMAGE=ghcr.io/markdomansky/webjea
ARG WEBJEA_TAG=latest
FROM ${WEBJEA_IMAGE}:${WEBJEA_TAG}
ARG SCRIPTS=scripts
USER root

# --- Replace the demo scripts with your own (comment out both to keep them) ---
RUN rm -rf /webjea/scripts/*
COPY ${SCRIPTS}/ /webjea/scripts/
# ---

# Root-owned and world-readable, as in the published image: the app only reads
# its scripts, so it must not be able to rewrite them.
RUN chown -R root:root /webjea/scripts \
    && find /webjea/scripts -type d -exec chmod 755 {} + \
    && find /webjea/scripts -type f -exec chmod 644 {} +
USER $APP_UID
