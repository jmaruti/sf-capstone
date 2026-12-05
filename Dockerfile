# Salesforce CLI image for local use and CI (GitHub Actions in week 2).
FROM node:22-bookworm-slim

# Pin this to a specific version (e.g. 2.x.y) once your pipeline is stable.
ARG SF_CLI_VERSION=latest

ENV SF_AUTOUPDATE_DISABLE=true \
    SF_DISABLE_TELEMETRY=true \
    SF_USE_GENERIC_UNIX_KEYCHAIN=true \
    SF_CONTAINER_MODE=true

RUN apt-get update \
 && apt-get install -y --no-install-recommends git jq ca-certificates openssl \
 && rm -rf /var/lib/apt/lists/* \
 && npm install --global "@salesforce/cli@${SF_CLI_VERSION}" \
 && npm cache clean --force \
 && sf --version

COPY scripts/sf-validate.sh /usr/local/bin/sf-validate
RUN chmod 0755 /usr/local/bin/sf-validate

# Run as the unprivileged "node" user that ships with the base image.
USER node
WORKDIR /workspace

CMD ["sf", "--version"]
