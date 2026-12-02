#!/usr/bin/env bash
# free-disk-space's Linux CI as zizd steps: the step named by ZAZZLE_STEP (lint, test, msrv) is one stage of the checks zazzle's CI
# ran on free-disk-space before it moved here on 2026-12-02. Linux only: the macOS-only paths are tested on a Mac.
# Leaves nothing in /zazzle/output: the log is the step's log.
set -uo pipefail
# HOME is a folder of its own, not /tmp itself, so tests that make files under the temp folder never write into HOME.
export HOME=/tmp/home
mkdir -p "$HOME"
step=${ZAZZLE_STEP:?ZAZZLE_STEP names the stage}
src=$(ls -d /zazzle/input/repos/*/lzfse-compression | head -1)
repo=/tmp/lzfse-compression
rm -rf "$repo" && cp -R "$src" "$repo" || exit 1
export RUSTFLAGS="-D warnings" CARGO_INCREMENTAL=0

# Formatting and clippy, warnings as errors.
stage_lint() {
  cd "$repo/free-disk-space" && cargo fmt --check && cargo clippy --all-targets --locked -- -D warnings
}

# The tests (as the builder's own, non-root uid, so the permission tests fail the way they should), a release build and
# its help.
stage_test() {
  cd "$repo/free-disk-space" && cargo test --locked && cargo build --release --locked && ./target/release/free-disk-space --help >/dev/null &&
    ./target/release/free-disk-space clean caches
}

# The crate builds with its rust-version.
stage_msrv() {
  cd "$repo/free-disk-space" || return 1
  local v
  v=$(sed -n 's/^rust-version = "\(.*\)"$/\1/p' Cargo.toml)
  [ -n "$v" ] || { echo "no rust-version in Cargo.toml"; return 1; }
  rustup run "$v" rustc --version >/dev/null 2>&1 || rustup toolchain install --profile minimal "$v" || return 1
  cargo +"$v" check --locked
}

fn=stage_${step//-/_}
declare -F "$fn" >/dev/null || { echo "unknown step '$step': this image runs lint test msrv" >&2; exit 2; }
echo "== free-disk-space $step at $(git -C "$repo" rev-parse --short HEAD), $(rustc --version)"
start=$(date +%s)
("$fn"); rc=$?
echo "== $step $([ $rc -eq 0 ] && echo pass || echo FAIL) in $(($(date +%s) - start))s"
exit $rc
