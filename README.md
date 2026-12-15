# lzfse-compression

An LZFSE implementation that is faster than Apple's — written from scratch in C.

LZFSE is Apple's compression format: `libcompression`'s `COMPRESSION_LZFSE`, Apple Archive, and APFS
transparent file compression all use it. This library (`lzfse-zazzcat`) reads and writes the same streams. Apple's
decoder reads what it writes and it decodes what Apple's encoder writes; CI checks both directions against
`libcompression` on Apple Silicon and against Apple's open-source reference on Linux.

```c
#include "lzfse_zazzcat.h"

lzfse_zazzcat_buffer packed = {0}, unpacked = {0};
lzfse_zazzcat_encode(data, data_length, NULL, &packed);   // NULL: default options
lzfse_zazzcat_decode(packed.data, packed.length, data_length, &unpacked);
lzfse_zazzcat_buffer_free(&packed);
lzfse_zazzcat_buffer_free(&unpacked);
```

Build with `make` (C11, a C compiler and `make`; no other dependencies). The API is documented in
[`include/lzfse_zazzcat.h`](include/lzfse_zazzcat.h).

The project started in Rust and was converted to C on 2026-11-14. The C encoder produces byte-identical streams to
the Rust one.

## Why it is faster

Measured against `libcompression` in the same process on the owner's M1 Pro (10 threads). The full tables and
method are in [`docs/benchmarks`](docs/benchmarks/2026-11-15-owner-m1-pro-main.md).

- **Every core.** `encode_chunks` compresses independent chunks on all cores, which is how APFS stores files
  (64 KiB chunks). The chunks are separate streams, so they decode in parallel too. Apple's API is
  single-threaded. On plain text, 10 threads encode 12.9–13.2× faster than Apple's and decode 6.5–7.8× faster; on a
  real Claude Code session log, 8.8–11.0× and 6.7–6.9×.
- **Faster on one core too.** Every input encodes and decodes faster than with Apple's code:
  - plain text encodes 77–82% faster, decodes 29–35% faster, and comes out 8–10% smaller;
  - binaries encode 18–32% faster, decode 9–15% faster, and come out 2–3% smaller;
  - the session log encodes 25–67% faster and decodes 8% faster, with output as small or up to 1% smaller;
  - many small files (512 B to 256 KiB) encode 55% faster and decode 16% faster, and the one-shot API costs
    nothing over reusing an encoder.
- **Long repeats are found.** A second match-finder table keyed on 8 bytes keeps track of where long repeats
  start. On logs that re-send long earlier context, the output is up to 69% smaller than Apple's.
- **Incompressible data is stored, not coded.** Blocks that do not shrink become raw blocks:
  - media and already-compressed files decode 81–86× faster than Apple's, because decoding a raw block is a copy;
  - they encode 3.1× faster;
  - and they end up 1% smaller.
- **Cheap where Apple is expensive.**
  - Long runs (zeros, padding) encode 45–154× faster.
  - JSON with base64 attachments encodes 1.5–3.0× faster and decodes 11–12% faster.

## What is in the box

| Path | What it is |
|---|---|
| `include/lzfse_zazzcat.h`, `src/` | The codec: LZFSE and LZVN, encoder and decoder (`build/liblzfse_zazzcat.a`) |
| `lzfse_zazzcat_encode_chunks` | Parallel chunked compression on a persistent pthread pool, written straight into the APFS resource-fork layout; no allocations once warmed up |
| `lzfse_zazzcat_decmpfs_*` | APFS transparent compression containers (types 7, 8, 11, 12) |
| `tools/cli.c` | `build/lzfse-zazzcat encode|decode|inspect` |
| `bench/bench.c` | In-process benchmark against `libcompression` (`build/lzfse-bench`) |
| `tests/` | Unit, round-trip, hostile-input, allocation and (on macOS) Apple interoperability tests |
| `fuzz/` | libFuzzer targets for every decoder entry point |
| `free-disk-space/` | A Rust program that frees disk space on a Mac and compresses files with this library (see [free-disk-space](#free-disk-space)) |

## How it is checked

- **Interoperability:** CI round-trips a corpus through Apple's `libcompression` in both directions (LZFSE and
  raw LZVN), and through Apple's BSD reference on Linux.
- **The kernel:** CI writes files with our decmpfs containers, sets the compressed flag, and reads them back through
  the macOS kernel; it also decodes thousands of files macOS itself compressed and compares them byte for byte.
- **Hostile input:** the decoder never crashes or reads or writes out of bounds. That is covered by randomized
  tests, truncation and bit-flip sweeps run under AddressSanitizer and UndefinedBehaviorSanitizer, and four fuzz
  targets run on every push.
- **Wide copies:** the decoder's fast copies check their room once per token and are tested against byte-by-byte
  versions, including that they never write past their slack.

## free-disk-space

[`free-disk-space/`](free-disk-space/) is a command-line program for macOS (APFS) that shows where the space goes,
cleans caches and build output, deduplicates identical files into APFS clones, and compresses files in place with this
library's decmpfs containers, verifying every file before it swaps the result in. It is this library's main user.

Build, run and install on a Mac (Apple Silicon, Rust 1.90 or later; its `build.rs` compiles this repository's `src/`
and `include/`, so nothing is fetched or vendored):

```sh
cd free-disk-space
cargo build --release
cp target/release/free-disk-space ~/.local/bin/    # any folder on your PATH
free-disk-space top                                 # largest folders and files under ~, read-only
free-disk-space clean all                           # dry run; add --apply to delete
free-disk-space compress --sample 5                 # verify on a few files first
```

The [command reference](free-disk-space/README.md) lists every command. The crate is separate from the Makefile
(`cargo test` in its folder runs its tests, on Linux too), and there is no release tarball or CI for it yet. Its agent
skill is [`agents/skills/free-disk-space/SKILL.md`](agents/skills/free-disk-space/SKILL.md).

## Design

[`docs/DESIGN.md`](docs/DESIGN.md) has the goals, the format notes (block types, FSE tables, LZVN opcodes,
decmpfs), the architecture and the benchmark method. The format was implemented from public descriptions and
black-box tests. Apple's BSD-licensed reference was consulted for format facts and, later, studied for its encoder's
design; none of its code was copied.

## License

[BSD-3-Clause](LICENSE). The separate free-disk-space tool uses third-party Rust dependencies;
see its [dependency license audit](free-disk-space/DEPENDENCY_LICENSE_AUDIT.md), including the note on Apple SDK bindings.
