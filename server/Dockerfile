# syntax=docker/dockerfile:1

# ---------- Build ----------
FROM swift:6.2-noble AS build
WORKDIR /build

RUN apt-get update && apt-get install -y --no-install-recommends libjemalloc-dev \
    && rm -rf /var/lib/apt/lists/*

# Resolve dependencies first for better layer caching.
COPY Package.swift Package.resolved ./
RUN swift package resolve --skip-update

COPY Sources ./Sources
RUN swift build -c release --product App --static-swift-stdlib -Xlinker -ljemalloc

WORKDIR /staging
RUN cp "$(swift build --package-path /build -c release --show-bin-path)/App" ./ \
    && find -L "$(swift build --package-path /build -c release --show-bin-path)" -regex '.*\.resources$' -exec cp -Ra {} ./ \; \
    && mkdir -p Storage

# ---------- Runtime ----------
FROM ubuntu:noble
RUN export DEBIAN_FRONTEND=noninteractive \
    && apt-get update && apt-get -q dist-upgrade -y \
    && apt-get -q install -y --no-install-recommends libjemalloc2 ca-certificates tzdata \
    && rm -rf /var/lib/apt/lists/*

RUN useradd --user-group --create-home --system --skel /dev/null --home-dir /app vapor
WORKDIR /app
COPY --from=build --chown=vapor:vapor /staging /app

ENV SWIFT_BACKTRACE=enable=yes,sanitize=yes,threads=all,images=all,interactive=no,swift-backtrace=./swift-backtrace-static
USER vapor:vapor
EXPOSE 8080

ENTRYPOINT ["./App"]
CMD ["serve", "--env", "production", "--hostname", "0.0.0.0", "--port", "8080"]
