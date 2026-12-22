# syntax=docker/dockerfile:1.7

FROM rust:1-bookworm AS build

WORKDIR /app
COPY Cargo.toml Cargo.lock ./
COPY src ./src
# Only the changed parts of our own code compile again. 16 parts are Cargo's default for a release.
# An incremental build would otherwise use 256, and the program would be less optimized.
ENV CARGO_INCREMENTAL=1 CARGO_PROFILE_RELEASE_CODEGEN_UNITS=16
# The cache mounts keep the compiled dependencies while the build server stays the same. Cargo compares
# file times only, and after a revert Docker reuses files that are older than the cached program. The touch
# makes Cargo look at all of our code, otherwise the image would contain the reverted code.
# The lock keeps two builds side by side from swapping their programs.
RUN --mount=type=cache,id=umamoe-embeds-registry,target=/usr/local/cargo/registry \
    --mount=type=cache,id=umamoe-embeds-target,target=/app/target,sharing=locked \
    find src -type f -exec touch {} + \
    && cargo build --release \
    && install -D -t /app/bin target/release/umamoe-embeds

FROM debian:bookworm-slim AS runtime

RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends ca-certificates chromium curl fonts-dejavu-core fonts-inter-variable fonts-noto-cjk; \
    rm -rf /var/lib/apt/lists/*; \
    mkdir -p /tmp/.cache/fontconfig; \
    chmod -R 1777 /tmp/.cache; \
    useradd --system --uid 10001 --home /nonexistent --shell /usr/sbin/nologin embeds

COPY --from=build /app/bin/umamoe-embeds /usr/local/bin/umamoe-embeds

ENV HOME=/tmp
ENV XDG_CACHE_HOME=/tmp/.cache
ENV UMAMOE_EMBEDS_BIND=0.0.0.0:8080
EXPOSE 8080

USER 10001

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
    CMD curl -fsS "http://127.0.0.1:8080/healthz" >/dev/null || exit 1

ENTRYPOINT ["/usr/local/bin/umamoe-embeds"]
