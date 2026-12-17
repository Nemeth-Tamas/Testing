# caskdb — Log-Structured Key-Value Store (Bitcask)

## Milestone 0: Repo & Nix Bootstrap
- [ ] Set up `flake.nix` with Rust devShell (`rustc`, `cargo`, `clippy`, `rustfmt`, `rust-analyzer`)
- [ ] Initialize Cargo crate (`caskdb`) and `.gitignore`
- [ ] Verify `pre-push` hook syncs `Testing.txt` to Google Drive

## Milestone 1: Binary Record Format & Framing
- [ ] Define on-disk record layout: `[crc32: u32][timestamp: u64][key_len: u32][val_len: u32][key][value]`
- [ ] Implement serialization & deserialization with `crc32fast` checksum verification
- [ ] Handle tombstones (deleted keys) cleanly in the record format
- [ ] Unit tests for round-trip encoding, corruption detection, and truncated reads

## Milestone 2: Append-Only Log & KeyDir Index
- [ ] Implement append-only active data file (`BufWriter` + explicit offset tracking)
- [ ] Build in-memory `KeyDir` (`HashMap<Vec<u8>, LogPointer>`) storing file ID, offset, and size
- [ ] Implement `set`, `get`, and `delete` with `Seek` + `Read`
- [ ] Rebuild `KeyDir` on startup by scanning existing log segments

## Milestone 3: File Rotation & Compaction
- [ ] Rotate active segment when it exceeds a configurable max byte size
- [ ] Implement log compaction (merge immutable segments, drop overwritten/deleted keys)
- [ ] Write `.hint` files alongside compacted segments for fast startup recovery
- [ ] Crash-recovery tests (corrupted tail record, interrupted compaction)

## Milestone 4: CLI & Interactive REPL
- [ ] Add `clap` CLI (`caskdb --dir ./data set|get|del|compact|repl`)
- [ ] Build a minimal interactive REPL for manual testing

## Milestone 5: Async TCP Server (`tokio`)
- [ ] Design a simple line/length-prefixed wire protocol (`GET`, `SET`, `DEL`, `PING`)
- [ ] Wrap the engine in `Arc<RwLock<CaskDb>>` (or actor channel) behind a `tokio::net::TcpListener`
- [ ] Add concurrent client integration tests

## Milestone 6: Nix Packaging & Reproducible Checks
- [ ] Wire up `crane` in `flake.nix` for cached dependency builds
- [ ] Add `nix flake check` (`cargo fmt --check`, `cargo clippy -- -D warnings`, `cargo test`)
- [ ] Verify `nix run .` works cleanly from a fresh shell
