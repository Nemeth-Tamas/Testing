# caskdb — Log-Structured Key-Value Store (Bitcask), from scratch

Ground rules:
- **Zero external crates.** No `[dependencies]` in any `Cargo.toml`. Cargo is only the build driver.
- **`no_std` where possible.** The engine lives in a `#![no_std]` core crate. Only the thin outer layers may use `std`, and the goal is to shrink those until nothing needs it.
- **Learn by writing it.** CRC, hash table, syscalls, CLI parsing and event loop are all hand-written.
- Every milestone ends green on `cargo fmt --check`, `cargo clippy -- -D warnings` and `cargo test`.

## Workspace layout (target)

```
caskdb/
├── flake.nix
├── Cargo.toml            # workspace, no dependencies anywhere
├── core/                 # caskdb-core: #![no_std], the whole engine
│   └── src/
│       ├── lib.rs
│       ├── crc32.rs
│       ├── codec.rs      # little-endian helpers, record encode/decode
│       ├── table.rs      # own hash table (KeyDir)
│       ├── storage.rs    # trait Storage + MemStorage
│       └── engine.rs     # set/get/delete, recovery, compaction
├── sys/                  # raw Linux syscalls + FileStorage + sockets
└── cli/                  # binary: argv parsing, REPL, later the TCP server
```

Rule: `core` never touches the OS. It talks to bytes through `trait Storage`, so it is fully testable in memory.

## Milestone 0: Repo & Nix Bootstrap
- [x] `flake.nix` with Rust devShell (`rustc`, `cargo`, `clippy`, `rustfmt`, `rust-analyzer`)
- [ ] Add `target/` to `.gitignore`
- [ ] Create the Cargo workspace (`core`, `sys`, `cli`) with no dependencies
- [ ] `core` is `#![cfg_attr(not(test), no_std)]` so `cargo test` still works
- [ ] A `check.sh` that runs fmt, clippy (`-D warnings`) and test and prints PASS/FAIL per step
- [ ] Verify the `pre-push` hook that syncs `Testing.txt` to Google Drive (not in the repo, so it only exists locally)

## Milestone 1: Design decisions (write them down before coding)
Record each answer in `DESIGN.md`.
- [ ] **Allocation:** (a) `core` only, fixed-capacity buffers, no heap; (b) own bump/arena allocator behind `GlobalAlloc` plus the `alloc` crate (shipped with Rust, not a Cargo package); (c) `alloc` with the system allocator. Pick one.
- [ ] **File I/O:** raw Linux x86_64 syscalls with inline `asm!`, or `extern "C"` libc declarations. Syscalls are the pure option.
- [ ] **Byte order and format version:** little-endian fixed-width fields, with a magic and version byte at the start of each segment file
- [ ] **Durability policy:** fsync on every write, every N writes, or on demand
- [ ] **Limits:** max key length, max value length, max segment size
- [ ] **Tombstone encoding:** a `flags` byte, or the `val_len == u32::MAX` sentinel

## Milestone 2: Primitives & Record Format (all in `core`, no allocation needed)
- [ ] `crc32.rs`: table-driven CRC-32 (IEEE polynomial), table built in a `const fn`; check against the known vector `"123456789"` -> `0xCBF43926`
- [ ] `codec.rs`: little-endian read/write helpers for `u32`/`u64` over `&[u8]` / `&mut [u8]` (no `unsafe`, no panics on short input)
- [ ] Record layout: `[crc32: u32][timestamp: u64][key_len: u32][val_len: u32][key][value]`, CRC covers everything after the crc field
- [ ] `encode_record(&mut [u8], ...) -> Result<usize, Error>` and `decode_record(&[u8]) -> Result<(Record, usize), Error>`
- [ ] Own `Error` enum (no `std::error::Error`): `ShortBuffer`, `BadCrc`, `Truncated`, `KeyTooLong`, ...
- [ ] Tombstone support in the record format
- [ ] Unit tests: round trip, flipped bit detection, truncated tail, zero-length key/value, max-size boundaries

## Milestone 3: Memory & Index
- [ ] Hash function: FNV-1a first, optionally replace it with something stronger (e.g. SipHash) later
- [ ] `table.rs`: open-addressing hash table (linear probing or Robin Hood) mapping key bytes to `LogPointer { file_id, offset, size, timestamp }`
- [ ] Resize/growth strategy appropriate to the Milestone 1 allocation decision
- [ ] Deletion with tombstones in the table (or backward-shift deletion)
- [ ] Unit tests, including heavy collision and growth cases, plus a differential test against a naive linear-scan table
- [ ] Decide how the table stores keys: copy into an arena, or reference the log

## Milestone 4: Storage Trait & Engine over Memory
- [ ] `trait Storage { read_at, append, len, sync }` with `Result` and your own error type
- [ ] `MemStorage` backed by a growable or fixed buffer
- [ ] `Engine<S: Storage>`: `set`, `get`, `delete`
- [ ] Rebuild the index on open by scanning the log, stopping cleanly at a corrupt or truncated tail record
- [ ] Tests: overwrite, delete, reopen, truncated tail, many keys

## Milestone 5: Syscall Layer & Real Files (`sys` crate)
- [ ] `syscall0..syscall6` wrappers using `core::arch::asm!` (x86_64 Linux)
- [ ] Wrappers: `open`, `close`, `read`, `write`, `pread64`, `pwrite64`, `lseek`, `fsync`, `fstat`, `ftruncate`, `rename`, `unlink`, `mkdir`, `getdents64`
- [ ] Errno handling: map negative return values to an `Errno` type
- [ ] `FileStorage` implementing `Storage`
- [ ] Segment file naming (`000001.data`) and directory scanning
- [ ] Integration tests against a temp directory (tests may use `std`)

## Milestone 6: Rotation, Compaction, Hint Files
- [ ] Rotate the active segment when it exceeds a configurable max byte size
- [ ] Compaction: merge immutable segments, dropping overwritten and deleted keys
- [ ] Write `.hint` files next to compacted segments for fast startup
- [ ] Crash-recovery tests: corrupted tail record, interrupted compaction (write to a temp name, then atomic `rename`)
- [ ] Fault-injecting `Storage` wrapper (fails the Nth write) to test recovery paths deterministically

## Milestone 7: CLI & REPL (no `clap`)
- [ ] Hand-written argv parser: `caskdb --dir ./data set|get|del|compact|repl`
- [ ] Minimal REPL reading lines from stdin
- [ ] Stretch: make the binary itself `#![no_std]` + `#![no_main]` with its own `_start`, panic handler, `panic = "abort"`, and `-nostartfiles` / static linking, so `std` is gone completely

## Milestone 8: TCP Server (no `tokio`)
- [ ] Wire protocol: length-prefixed frames, commands `GET`, `SET`, `DEL`, `PING`
- [ ] Syscall wrappers: `socket`, `bind`, `listen`, `accept4`, `setsockopt`, `epoll_create1`, `epoll_ctl`, `epoll_wait`
- [ ] Single-threaded epoll event loop (nonblocking sockets, per-connection read/write buffers)
- [ ] Concurrent-client integration tests
- [ ] Optional: threads via the `clone` syscall, only if the single-threaded loop is not enough

## Milestone 9: Nix Packaging & Reproducible Checks
- [ ] Package with `rustPlatform.buildRustPackage` (no dependency vendoring needed, so no `crane`)
- [ ] `nix flake check` runs `cargo fmt --check`, `cargo clippy -- -D warnings`, `cargo test`
- [ ] `nix run .` works from a fresh shell
- [ ] Review the README and docs before tagging `v0.1.0`
