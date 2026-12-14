# Same multi-stage shape as flagd-testbed: take the vendor's own image as the base and add a
# launchpad binary as PID 1. The launchpad supervises the vendor process, which keeps POST /stop
# meaning "kill the backend process" rather than "stop the container" -- the control API requires
# that, because dynamically mapped host ports do not survive a container restart.

# Both bases are pinned by tag AND digest, so a build is reproducible and Renovate can still read
# the tag to propose upgrades (it bumps tag and digest together).
#
# The launchpad is cross-compiled on the build host's native platform rather than built under QEMU:
# Go cross-compiles natively, so a multi-arch build only emulates the final stage's RUN.
FROM --platform=$BUILDPLATFORM golang:1.27-alpine@sha256:70bd7ddea8b6cbe5d6943cde279d6b67feb10cc924fb9100d1d8757c1575b280 AS builder
ARG TARGETOS
ARG TARGETARCH
WORKDIR /src
COPY launchpad/ ./
RUN CGO_ENABLED=0 GOOS=$TARGETOS GOARCH=$TARGETARCH go build -trimpath -o /launchpad .

FROM flagsmith/edge-proxy:2.24.1@sha256:a5802242e1d70a6dd8d8cc3ce6c84b21fef0490c2a9e2f97006ba10b6af728e5
USER root
COPY --from=builder /launchpad /launchpad
COPY flags/ /flags/
COPY configs/ /configs/
# The launchpad renders the Edge Proxy's config.json at startup, so /app must be writable by the
# unprivileged user the base image runs as.
RUN mkdir -p /app && chown -R nobody /app /flags /configs
USER nobody
# 8000: Edge Proxy (what the provider under test talks to)
# 8080: launchpad -- control API, and the environment-document endpoint the proxy polls
EXPOSE 8000 8080
ENTRYPOINT ["/launchpad"]
