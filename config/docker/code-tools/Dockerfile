# Combined "toolbox" image (code-tools) for this repo's cross-language QA
# tools — formatters AND linters: shellcheck, shfmt, hadolint, markdownlint,
# prettier, ruff, vale, lychee, actionlint, zizmor. One image holds many
# tools; there is NO ENTRYPOINT, so
# bin/docker_wrapper invokes each by name (`docker run <image> shellcheck ...`)
# — the same model as config/docker/perl-tools and python-tools. See ADR-0005
# (and its rename + ADR-0006 hook-consolidation updates).
#
# No Python runtime: a tool that needs one belongs in config/docker/
# python-tools (ADR-0005, #370). ruff is here because it is a static binary.
#
# Multi-stage: each static binary is COPYed straight from its official pinned
# image (no compiling); the Node runtime (node:22-slim) is the final base since
# prettier/markdownlint need Node >= 20. Only artifacts land in the final image
# — no compilers, no package caches (docker.md).
#
# `run-tools` is a non-entrypoint on-PATH helper (ADR-0006) for a batched CI
# pass — it runs several tool invocations in one container; the tool-by-name
# path above is unaffected.
#
# Built + pushed to ghcr.io/harleypig/code-tools by
# .github/workflows/publish-tool-images.yml (public package). The image is
# versioned independently of the tools it holds (a changed pin publishes the
# next patch tag on its own); the tool versions are the ARGs + FROM tags here,
# kept in SYNC with the docker_wrapper image[] pins and the pre-commit hooks
# when consumers are re-pointed (ADR-0005 Phase 2 / ADR-0006).

FROM koalaman/shellcheck:v0.11.0@sha256:61862eba1fcf09a484ebcc6feea46f1782532571a34ed51fedf90dd25f925a8d AS shellcheck
FROM mvdan/shfmt:v3.13.1@sha256:f22f3936140be1ba02d493b5d2b91d0e8b4af93fd903e7f46c477822bca4a3be AS shfmt
FROM hadolint/hadolint:v2.15.1-alpine@sha256:a1d49ae1a4e83c1dbad26b8c1ad7588c8bd1e04f4866b34ad3cac50335198552 AS hadolint
FROM ghcr.io/astral-sh/ruff:0.16.0@sha256:66bbffafa6a7c4c8aa59801497d15f9acfcc35078b266976d2c73524ebad71fb AS ruff
# GitHub Actions linters (#482). actionlint checks workflow syntax,
# expressions and types, and runs the shellcheck above over `run:` scripts
# when it finds it on PATH. zizmor audits workflows and dependabot.yml for
# security defects (template injection, persisted credentials, cooldowns);
# its image is a glibc build, which runs on this base.
FROM rhysd/actionlint:1.7.12@sha256:b1934ee5f1c509618f2508e6eb47ee0d3520686341fec936f3b79331f9315667 AS actionlint
FROM ghcr.io/zizmorcore/zizmor:1.30.1@sha256:a2eb396d886c053073405c7a980f2139ba2248ec172243cfa3841e57196e8101 AS zizmor

# Vale (prose linter, #385) plus the proselint style its config names. The
# official jdkato/vale image ships a musl-linked binary that will not run on
# this glibc base, so the glibc release tarball is fetched instead. The style
# is baked in rather than fetched by `vale sync`, so a hook run needs no
# network and the style version is pinned here with the binary. Every
# download is checksum-verified (ADD --checksum): bump a version together
# with its sha256.
FROM busybox:1.37.0@sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec AS vale
ARG VALE_VERSION=3.29.0
ARG PROSELINT_VERSION=0.3.4
ADD --checksum=sha256:00356ae1bacd1160aa415664f3ed0d34ce9ef5319c61d31123a97366ea1a2f64 \
  https://github.com/vale-cli/vale/releases/download/v${VALE_VERSION}/vale_${VALE_VERSION}_Linux_64-bit.tar.gz \
  /tmp/vale.tar.gz
ADD --checksum=sha256:48b1fb481ba44f6505d44346b283f6cdc74efd234f913bbdb09bf34420fab81c \
  https://github.com/vale-cli/proselint/releases/download/v${PROSELINT_VERSION}/proselint.zip \
  /tmp/proselint.zip
RUN mkdir -p /out/styles \
  && tar -xzf /tmp/vale.tar.gz -C /out vale \
  && unzip -q /tmp/proselint.zip -d /out/styles \
  && chmod -R a+rX /out

# lychee (link checker, #452). The musl release tarball: unlike Vale's, it is
# static-pie linked, so it runs on this base — whose glibc (2.36) is too old
# for the gnu build (needs 2.39). Checksum-verified like Vale's above.
FROM busybox:1.37.0@sha256:a7dbc319b1438115a207e11930dc4bb3e643dcb3ec0bdd694bb36cd8fad289ec AS lychee
ARG LYCHEE_VERSION=0.24.2
ADD --checksum=sha256:73657a111819a30c47c08352896796f23d64e4eb2b3ed39b6d32149241566fc5 \
  https://github.com/lycheeverse/lychee/releases/download/lychee-v${LYCHEE_VERSION}/lychee-x86_64-unknown-linux-musl.tar.gz \
  /tmp/lychee.tar.gz
RUN mkdir -p /out \
  && tar -xzf /tmp/lychee.tar.gz -C /tmp \
  && mv /tmp/lychee-x86_64-unknown-linux-musl/lychee /out/lychee \
  && chmod a+rx /out/lychee

FROM node:22-slim@sha256:be979e5523c76fa4d5ca4ebd3099078f220aa47ec39c48ad5b5df9314debd6eb

# Tool version pins (SYNC target — see header). shellcheck/shfmt/hadolint/ruff/
# actionlint/zizmor are pinned by their FROM tags above.
ARG PRETTIER_VERSION=3.9.6
ARG MARKDOWNLINT_VERSION=0.50.1
# The npm that node:22-slim bundles has fixable CVEs in its own dependencies
# (#746), so it is replaced by a pinned release.
ARG NPM_VERSION=11.21.3

COPY --from=shellcheck /bin/shellcheck /usr/local/bin/shellcheck
COPY --from=shfmt /bin/shfmt /usr/local/bin/shfmt
COPY --from=hadolint /bin/hadolint /usr/local/bin/hadolint
COPY --from=ruff /ruff /usr/local/bin/ruff
COPY --from=actionlint /usr/local/bin/actionlint /usr/local/bin/actionlint
COPY --from=zizmor /usr/bin/zizmor /usr/local/bin/zizmor
COPY --from=vale /out/vale /usr/local/bin/vale
COPY --from=vale /out/styles /opt/vale/styles
COPY --from=lychee /out/lychee /usr/local/bin/lychee
# lychee builds its HTTP client at startup and exits without a CA bundle,
# even under --offline, and node:22-slim ships none. The alpine hadolint
# stage already carries the Mozilla bundle, at the path rustls probes.
COPY --from=hadolint /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt

# One layer: npm, the two Node tools, cache cleanup, and the non-root user
# (docker.md). npm's global prefix is /usr/local, so the tool bins land on
# PATH. DL3016 is ignored because the npm versions ARE pinned via ARG
# interpolation, which hadolint can't see as a literal pin.
# hadolint ignore=DL3016
RUN npm install -g "npm@${NPM_VERSION}" \
  && npm install -g "prettier@${PRETTIER_VERSION}" "markdownlint-cli@${MARKDOWNLINT_VERSION}" \
  && npm cache clean --force \
  && useradd --create-home --shell /bin/bash tool

# The batched-CI runner (ADR-0006). Non-entrypoint, on PATH; world-executable
# so it works under the wrapper's --user (arbitrary host uid).
COPY --chmod=755 run-tools /usr/local/bin/run-tools

# VALE_STYLES_PATH is Vale's default StylesPath when a .vale.ini sets none,
# so a repo config can name the baked styles without knowing where they live.
ENV VALE_STYLES_PATH=/opt/vale/styles
USER tool
WORKDIR /mnt
