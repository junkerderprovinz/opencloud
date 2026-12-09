# syntax=docker/dockerfile:1@sha256:572cebbc2b15e6f84c077742952674889cb63cd5e9b80abdffcbe587b6f19183
# opencloud: one-click OpenCloud wrapper image for Unraid
#
# A thin wrapper around the official OpenCloud image. That image is Alpine-based
# and runs its `opencloud` binary directly with no PUID/PGID support, so on a
# fresh Unraid install (root-owned bind mounts) the first boot fails with
# "permission denied" writing /etc/opencloud/opencloud.yaml and
# /var/lib/opencloud/nats, and it never runs the required one-time
# `opencloud init`. This wrapper fixes both without forking OpenCloud:
#   * runs `opencloud init` once (writes the config on first boot, idempotent)
#   * heals bind-mount ownership so root-created appdata becomes writable
#   * honours Unraid's PUID / PGID (default 99:100 = nobody:users) and drops
#     privileges to that user for the server via a static, dependency-free gosu
#   * moves a search index the server cannot open aside and rebuilds it, where
#     OpenCloud would stop altogether
#
# The base is OpenCloud's rolling image, the line that stays public and gets
# every fix. Production releases need a subscription from April 2027
# (https://opencloud.eu/en/code-is-quick-to-generate-but-proper-maintenance-takes-time).
# It tracks a floating upstream tag without a version pin, and the weekly cron
# rebuild in build.yml republishes whatever that tag points to.
#
# Licensing: this wrapper (Dockerfile, scripts, banner, brandingd and the web
# extension) is AGPL-3.0-only; the OpenCloud binary in the base image is
# Apache-2.0. See LICENSE and NOTICE.

# Renovate leaves the floating tag alone, see renovate.json.
ARG BASE=opencloudeu/opencloud-rolling:latest

# Static gosu for the privilege drop, copied from the upstream multi-arch image
# so the build does not depend on the base image having apk or apt.
FROM tianon/gosu:1.20@sha256:3a2f8fe61c750041c211d8dc25d80370de3be31bd79270a504cdde9bd003a4a8 AS gosu

# Base theme of the bundled OpenCloud version, for brandingd's dark-mode logo.
# hadolint ignore=DL3006
FROM --platform=$BUILDPLATFORM ${BASE} AS basetheme
RUN opencloud version --skip-services > /tmp/opencloud-version \
 && version="$(awk '/^Version:/ {print $2; exit}' /tmp/opencloud-version)" \
 && for attempt in 1 2 3; do \
        wget -q -O /tmp/base-theme.json "https://raw.githubusercontent.com/opencloud-eu/opencloud/v${version}/services/web/assets/themes/opencloud/theme.json" && break; \
        echo "base theme download failed (attempt ${attempt} of 3)"; \
        rm -f /tmp/base-theme.json; \
        if [ "$attempt" -lt 3 ]; then sleep 5; fi; \
    done \
 && test -s /tmp/base-theme.json \
 && grep -q '"themes"' /tmp/base-theme.json

# brandingd and logintemplate are static, so they cross-compile on the build host.
FROM --platform=$BUILDPLATFORM golang:1.27-alpine@sha256:cf2fc05a29c7c40e7e14c6528ed5ca016d2b82daa1104c8004d9679589c7ed4d AS brandingd
ARG TARGETOS
ARG TARGETARCH
WORKDIR /src
COPY branding/server/ ./
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -ldflags="-s -w" -o /out/ ./cmd/brandingd ./cmd/logintemplate

# searchindex sets aside a search index the server cannot open, see the entrypoint.
FROM --platform=$BUILDPLATFORM golang:1.27-alpine@sha256:cf2fc05a29c7c40e7e14c6528ed5ca016d2b82daa1104c8004d9679589c7ed4d AS searchindex
ARG TARGETOS
ARG TARGETARCH
WORKDIR /src
COPY searchindex/ ./
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -ldflags="-s -w" -o /out/searchindex .

# The web extension is plain JS and CSS, so one build serves every platform.
FROM --platform=$BUILDPLATFORM node:24-alpine@sha256:c20202e30389495313c0525dea9595a486ff2b09dda6bdf40bf95706e2498a54 AS brandingweb
WORKDIR /src
ENV COREPACK_ENABLE_DOWNLOAD_PROMPT=0
RUN corepack enable
COPY branding/web/package.json branding/web/pnpm-lock.yaml branding/web/pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile
COPY branding/web/ ./
RUN pnpm build

# hadolint ignore=DL3006
FROM ${BASE}

# The published base image runs as a non-root user (uid 1000). Root is needed so
# the build can write under /usr/local, and so the entrypoint starts privileged
# to heal ownership before dropping to PUID:PGID with gosu.
# hadolint ignore=DL3002
USER root

# Upstream rebuilds the base less often than Alpine ships security fixes, so
# take the current packages before anything is layered on top.
RUN apk upgrade --no-cache

LABEL org.opencontainers.image.title="opencloud (Unraid wrapper)" \
      org.opencontainers.image.description="One-click OpenCloud for Unraid: auto-init, permission heal, PUID/PGID." \
      org.opencontainers.image.source="https://github.com/junkerderprovinz/opencloud" \
      org.opencontainers.image.licenses="AGPL-3.0-only" \
      org.opencontainers.image.vendor="junkerderprovinz"

# Dashboards that read container labels list OpenCloud with these. The address
# depends on the host, so the template sets homepage.href.
LABEL homepage.group="Cloud" \
      homepage.name="OpenCloud" \
      homepage.icon="https://raw.githubusercontent.com/junkerderprovinz/unraid-apps/main/opencloud/icon.png?v=2" \
      homepage.description="File sync and share" \
      glance.name="OpenCloud" \
      glance.icon="https://raw.githubusercontent.com/junkerderprovinz/unraid-apps/main/opencloud/icon.png?v=2" \
      glance.description="File sync and share"

COPY --from=gosu /gosu /usr/local/bin/gosu
COPY --from=searchindex /out/searchindex /usr/local/bin/searchindex
COPY entrypoint.sh print-banner.sh /usr/local/bin/
COPY .github/assets/banner-raw.txt /usr/local/share/banner-raw.txt

# Optional branding admin app (BRANDING_APP=true), installed by the entrypoint.
COPY --from=brandingd /out/brandingd /usr/local/bin/brandingd
COPY --from=brandingweb /src/dist/ /usr/local/share/opencloud-branding/app/
COPY --from=basetheme /tmp/base-theme.json /usr/local/share/opencloud-branding/base-theme.json

# The sign-in page names the hashed bundles of the binary it ships in, so the
# copy that loads the branding script comes from that binary.
RUN --mount=type=bind,from=brandingd,source=/out,target=/tmp/branding-build \
    /tmp/branding-build/logintemplate /usr/bin/opencloud /usr/local/share/opencloud-branding/idp/identifier/index.html

# A stray CR in the banner art would show up in the log. BusyBox in the base
# provides tr and chmod, so no package manager is needed.
RUN tr -d '\r' < /usr/local/share/banner-raw.txt > /usr/local/share/banner.txt \
 && rm /usr/local/share/banner-raw.txt \
 && chmod +x /usr/local/bin/entrypoint.sh /usr/local/bin/print-banner.sh /usr/local/bin/gosu /usr/local/bin/brandingd /usr/local/bin/searchindex

# OpenCloud config and data; the Unraid template bind-mounts these two paths.
VOLUME ["/etc/opencloud", "/var/lib/opencloud"]
# HTTPS WebUI / API. With PROXY_TLS=true the OpenCloud proxy serves TLS on 9200.
EXPOSE 9200

# The wrapper replaces the base ENTRYPOINT and execs the server itself, so the
# base CMD (["server"]) is ignored.
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
