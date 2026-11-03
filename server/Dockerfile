# syntax=docker/dockerfile:1.7
#
# Dalil API image. Build context: this `server/` directory.
#   docker build -t dalil-server:dev server/
# Production uses the image CI pushes to GHCR (see .github/workflows/deploy.yml, docs/DEPLOYMENT.md).

ARG SWIFT_VERSION=6.2

# ---------- Build ----------
FROM swift:${SWIFT_VERSION}-noble AS build

RUN export DEBIAN_FRONTEND=noninteractive \
    && apt-get -q update \
    && apt-get -q install -y --no-install-recommends libjemalloc-dev \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /build

# Resolve dependencies first so this layer is cached until Package.* changes.
COPY Package.swift Package.resolved ./
RUN --mount=type=cache,id=dalil-spm,target=/build/.build \
    swift package resolve --force-resolved-versions

# Tests/ is copied because the manifest declares the test target (SwiftPM validates every target).
COPY Sources ./Sources
COPY Tests ./Tests

# Build + stage in one step: `.build` lives in a cache mount and is not part of the layer.
#  - static Swift stdlib -> the runtime image needs no Swift toolchain
#  - SwiftPM resource bundle `DalilServer_App.resources/` (holds AppleRootCA-G3.pem, loaded via
#    `Bundle.module`). On Linux `Bundle.module` looks next to the executable, so it is copied to
#    /app alongside `App`. The build fails here if the PEM is missing, rather than at boot.
#  - static backtracer, referenced by SWIFT_BACKTRACE below
RUN --mount=type=cache,id=dalil-spm,target=/build/.build \
    swift build -c release --product App --static-swift-stdlib -Xlinker -ljemalloc \
    && BIN_PATH="$(swift build -c release --show-bin-path)" \
    && mkdir -p /staging/Storage \
    && cp "${BIN_PATH}/App" /staging/ \
    && find -L "${BIN_PATH}" -maxdepth 1 -regex '.*\.resources$' -exec cp -Ra {} /staging/ \; \
    && cp /usr/libexec/swift/linux/swift-backtrace-static /staging/ \
    && test -f /staging/DalilServer_App.resources/AppleRootCA-G3.pem

# ---------- Runtime ----------
FROM ubuntu:noble

# ca-certificates: TLS to Apple/Google JWKS, OCSP and R2. curl: container health check.
RUN export DEBIAN_FRONTEND=noninteractive \
    && apt-get -q update \
    && apt-get -q dist-upgrade -y \
    && apt-get -q install -y --no-install-recommends libjemalloc2 ca-certificates tzdata curl \
    && rm -rf /var/lib/apt/lists/*

RUN useradd --user-group --create-home --system --skel /dev/null --home-dir /app vapor
WORKDIR /app
COPY --from=build --chown=vapor:vapor /staging /app

ENV SWIFT_BACKTRACE=enable=yes,sanitize=yes,threads=all,images=all,interactive=no,swift-backtrace=./swift-backtrace-static
USER vapor:vapor
EXPOSE 8080

HEALTHCHECK --interval=10s --timeout=3s --start-period=20s --retries=3 \
    CMD curl -fsS http://127.0.0.1:8080/health || exit 1

ENTRYPOINT ["./App"]
CMD ["serve", "--env", "production", "--hostname", "0.0.0.0", "--port", "8080"]
