# The Linux image of free-disk-space's `free-disk-space` pipeline (zazzcat-zizd, pipelines/david-brandt-the-icelander/lzfse-compression/free-disk-space.json): one image for its steps
# (lint, test, msrv); run.sh runs the one ZAZZLE_STEP names. The toolchains are pinned as in zazzle's CI image,
# which ran these checks before free-disk-space left zazzle. It runs as the builder's uid with HOME=/tmp/home.
FROM ubuntu:noble-20261110

ARG RUST_STABLE=1.100.0
ARG RUST_MSRV=1.90
ARG RUST_NIGHTLY=nightly-2026-11-18
ARG CARGO_LLVM_COV=0.9.1
ARG TARGETARCH

ENV DEBIAN_FRONTEND=noninteractive \
    RUSTUP_HOME=/opt/rustup \
    CARGO_HOME=/opt/cargo \
    PATH=/opt/cargo/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    CARGO_TERM_COLOR=never

# Compilers (cc builds C for the crate) and git.
RUN apt-get update -qq \
 && apt-get install -y -qq --no-install-recommends \
      build-essential clang llvm libclang-rt-18-dev pkg-config git ca-certificates curl xz-utils procps \
 && rm -rf /var/lib/apt/lists/*

# Rust: the pinned stable as the default, the MSRV, and a pinned nightly renamed `nightly` for coverage.
RUN curl -sSf https://sh.rustup.rs | sh -s -- -y --no-modify-path --profile minimal --default-toolchain "$RUST_STABLE" \
 && rustup component add --toolchain "$RUST_STABLE" rustfmt clippy \
 && rustup toolchain install --profile minimal "$RUST_MSRV" \
 && rustup toolchain install --profile minimal "$RUST_NIGHTLY" --component llvm-tools-preview \
 && host=$(rustc -vV | sed -n 's/^host: //p') \
 && mv "$RUSTUP_HOME/toolchains/$RUST_NIGHTLY-$host" "$RUSTUP_HOME/toolchains/nightly-$host" \
 && mv "$RUSTUP_HOME/update-hashes/$RUST_NIGHTLY-$host" "$RUSTUP_HOME/update-hashes/nightly-$host" \
 && cargo +nightly --version

# cargo-llvm-cov from its release tarball, for the image's architecture.
RUN case "${TARGETARCH:-$(uname -m)}" in amd64|x86_64) a=x86_64 ;; arm64|aarch64) a=aarch64 ;; *) echo "unsupported ${TARGETARCH:-$(uname -m)}" >&2; exit 1 ;; esac \
 && curl -sSfL "https://github.com/taiki-e/cargo-llvm-cov/releases/download/v$CARGO_LLVM_COV/cargo-llvm-cov-$a-unknown-linux-gnu.tar.gz" \
    | tar -xz -C "$CARGO_HOME/bin"

# The step runs as the builder's uid, which owns nothing here.
RUN git config --system --add safe.directory '*' \
 && mkdir -p "$CARGO_HOME/registry" "$CARGO_HOME/git" \
 && chmod -R a+rwX "$RUSTUP_HOME" "$CARGO_HOME"

COPY run.sh /run.sh
CMD ["bash", "/run.sh"]
