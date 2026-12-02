FROM --platform=$BUILDPLATFORM rust:1.100.1-trixie AS builder
WORKDIR /app
ARG BUILDARCH
ARG TARGETARCH
RUN if [ "$BUILDARCH" != "$TARGETARCH" ]; then \
        test "$TARGETARCH" = arm64 && apt-get update \
        && apt-get install -y --no-install-recommends gcc-aarch64-linux-gnu libc6-dev-arm64-cross \
        && rustup target add aarch64-unknown-linux-gnu; \
    fi

COPY Cargo.toml Cargo.lock ./
COPY crates ./crates
COPY server/sync-server/Cargo.toml ./server/sync-server/Cargo.toml
COPY server/sync-server/src ./server/sync-server/src

RUN --mount=type=cache,target=/usr/local/cargo/registry,sharing=locked \
    --mount=type=cache,target=/app/target,sharing=locked \
    set -eu; \
    target=$(rustc -vV | sed -n 's/^host: //p'); \
    if [ "$BUILDARCH" != "$TARGETARCH" ]; then \
        target=aarch64-unknown-linux-gnu; \
        export CC_aarch64_unknown_linux_gnu=aarch64-linux-gnu-gcc; \
        export CARGO_TARGET_AARCH64_UNKNOWN_LINUX_GNU_LINKER=aarch64-linux-gnu-gcc; \
    fi; \
    # Cargo compares mtimes with the shared target cache, including when deploying an older checkout.
    find crates server -type f -exec touch {} +; \
    cargo build --locked --release -p sterm-sync-server --target "$target"; \
    cp "target/$target/release/sterm-sync-server" /app/server-bin

FROM debian:trixie-slim
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /srv
COPY --from=builder /app/server-bin /usr/local/bin/sterm-sync-server
ENV STERM_SYNC_BIND=0.0.0.0:8787
ENV STERM_SYNC_DB=/data/sterm-sync.db
VOLUME ["/data"]
EXPOSE 8787
HEALTHCHECK --interval=30s --timeout=3s --retries=3 CMD curl -fsS http://127.0.0.1:8787/health || exit 1
CMD ["sterm-sync-server"]
