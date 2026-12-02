# AGENTS.md

LZFSE (Apple's compression format) implemented from scratch in C (C11), aiming to beat Apple's `libcompression` on Apple Silicon. Plan and format notes: `docs/DESIGN.md`.

Target: Apple Silicon (M1 and later) on macOS. Linux builds and tests only so the code can be worked on in the cloud; no other platform is supported. Code may rely on what both share, such as a null pointer being all zero bits (checked by `test_null_pointer_is_all_zero_bits`).

## Rules
- `free-disk-space/` is a Rust program (macOS, APFS) that compiles this library's `src/` and `include/` in through its `build.rs` and uses it to compress files; it moved here from the zazzle repository on 2026-12-02 (owner's decision). It is a Cargo project of its own, outside the Makefile: a change to the library's API or build flags needs the crate to build and test too. The crate must not change the library. The C rules below are for the C code; the Rust crate follows the style it came with (`free-disk-space/rustfmt.toml`) and keeps one plain-sentence `//` comment per file, struct, enum and function.
- Never copy or translate Apple's reference code (`lzfse/lzfse`, BSD-3-Clause). Consulting it for format facts and studying its encoder's design is allowed (owner's decision, 2026-11-14); say so in the commit message.
- Every function, struct, enum and macro gets one short comment; public API comments live in `include/lzfse_zazzcat.h`.
- Public names start with `lzfse_zazzcat_` (macros `LZFSE_ZAZZCAT_`); internal names are plain and live in `src/` headers.
- Decoding handles untrusted input: return a status, never crash, never read or write out of bounds. Wide copies check their room once per token (`decode_token_fast`); anything rare goes to a cold, exact path. The sanitizer build (`make test-sanitize`) and the fuzz targets must stay clean.
- The library allocates only through `zz_malloc`/`zz_calloc`/`zz_realloc` (see `src/memory_allocation.h`), so the allocation tests can count it; reused encoders and decoders must not allocate.
- A speed change lands only with a measurement showing the gain (the benchmark, or callgrind instruction counts for small changes) and with the round-trip and compatibility tests passing.
- Never call `memcpy`, `memmove`, `memset`, `memcmp`, `malloc`, `calloc`, `realloc` or `free` directly, anywhere (library, tests, tools, benchmark, fuzz). Use `copy_bytes`, `move_bytes`, `fill_bytes`, `clear_bytes` (zero-fill), `compare_bytes`, `equal_bytes` (equality checks) and `raw_malloc`/`raw_calloc`/`raw_realloc`/`raw_free` from `src/memory_operations.h` (byte functions) and `src/memory_allocation.h` (allocation), the only files that include the C library versions; library code uses `zz_*` for allocation. A new memory function gets a wrapper in one of them first.
- Never ignore a return value or out value, and never write `(void)call()`. Call the `bare_` version from `src/bare_functions.h` (named `bare_` + the real function's name, same arguments, returns nothing), which discards the result in one place. A function defined outside `src/` (a test or tool helper) gets its `bare_` version defined right beside it. A new function whose result callers drop gets a `bare_` wrapper first.
- Never commit `build/`, corpora or benchmark inputs.

## Commands
- Build: `make` (library `build/liblzfse_zazzcat.a`, CLI `build/lzfse-zazzcat`, benchmark `build/lzfse-bench`).
- Branch coverage (clang): `LLVM_BIN=<dir of clang and llvm-cov> scripts/branch_coverage.sh` (about 97%; what is left cannot be reached without changing the library: checks that an earlier check makes redundant, system calls that do not fail, a one-CPU machine).
- Before committing: `make format && make all test test-alloc test-sanitize` (on macOS `make test` also runs the libcompression and kernel tests; `make test-alloc` also runs the out-of-memory tests, which fail each allocation in turn).
- No-threads build: `make DEFINES=-DLZFSE_ZAZZCAT_NO_THREADS`.
- CLI: `build/lzfse-zazzcat encode|decode <in> <out>`, `build/lzfse-zazzcat inspect <in>`.
- Benchmarks: `build/lzfse-bench --help` (compares against `libcompression` on macOS; `--stats` compares the encoders' choices). Tune with `make CPU_FLAGS=-mcpu=apple-m1`.
- Small files and allocators: the benchmark ends with a many-small-files table (one-shot calls against reused encoders and decoders; `--small-files` runs only that). To try another allocator, build a second copy that links it, e.g. `make BUILD=build/mimalloc LDFLAGS=-lmimalloc build/mimalloc/lzfse-bench` (on macOS add `-L$(brew --prefix mimalloc)/lib`); the report's Allocator line says whether it replaced malloc.
- Fuzzing (clang with libFuzzer): `make fuzz FUZZ_SECONDS=60`.
- free-disk-space (in `free-disk-space/`): `cargo fmt --check && cargo clippy --all-targets -- -D warnings && cargo test` (run the tests as a non-root user so its permission tests can fail the way they should); `cargo build --release` builds the binary. Bump the crate's version in `free-disk-space/Cargo.toml` in the commit that changes it. Its skill is `agents/skills/free-disk-space/SKILL.md`.
- Zspace: `.zazzcat-com/zspace.json` (directory form, documents in `.zazzcat-com/parts/`) describes free-disk-space and its skill; update its documents in the same commit as the code and check them with the zspace standard's checker (`python3 docs/standard/tools/check.py <this repository>/.zazzcat-com/zspace.json` in the cyberspace-explorer repository, with `jsonschema` installed).

## Skills
- Reclaim disk space on a Mac (largest folders, cache/dev/docker cleanup, compression scan, dedupe): `agents/skills/free-disk-space/SKILL.md`
