# caskdb design decisions

Decided in Milestone 1. Change a decision here first, then update `TODO.md` and the code.

## Decided

| Topic | Decision | Why |
| --- | --- | --- |
| Allocation | Own bump/arena allocator from day one. `core` uses the built-in `alloc` crate (not a Cargo package) for `Vec`/`Box`; the allocator is ours. `HashMap` is not in `alloc`, so the index is our own hash table. | Learn how allocation works and keep the path to a fully `no_std` binary open. |
| OS access | Raw x86_64 Linux syscalls with `core::arch::asm!` in the `sys` crate. No libc. | Matches the zero-dependency, no-`std` goal. Linux x86_64 only. |
| Deletes | A `flags` byte in every record; bit 0 = tombstone. | Room for future flags without changing the layout again. |
| Durability | `fsync` after every write by default, through a `SyncPolicy` enum (`Always`, `EveryN(u32)`, `Manual`). | Safe default, relaxable later. |

## Consequences of the bump allocator

A bump allocator never frees individual allocations. That shapes the rest of the design:
- **`dealloc` is a no-op.** Memory is reclaimed only when a whole arena is reset.
- **Index growth** allocates a new, larger table from the arena. The old table is dead space until the next reset.
- **Compaction** builds the new index in a fresh arena, swaps it in, then resets the old arena. Overwrites and deletes between compactions leak arena space, so the engine must track arena usage and trigger compaction (or refuse writes) before the arena fills.
- **`realloc` of the most recent allocation** can grow in place; anything else copies.
- **`#[global_allocator]` is declared only in binaries**, never in a library crate. `core` and `sys` stay allocator-agnostic. Under `cargo test` the tests use the standard allocator.
- **Backing memory:** a static BSS array first. Later an `mmap`-backed region from `sys`, which is where growth by chunks belongs.
- **Thread safety:** `GlobalAlloc` requires `Sync`, so the bump pointer is advanced with an atomic compare-and-swap even though the server is single-threaded.

## Proposed defaults (not yet confirmed, change freely)

- **Byte order:** little-endian for every integer on disk.
- **Segment header:** 8 bytes: magic `CASK`, format version `1`, 3 reserved zero bytes.
- **Record layout:** `[crc32: u32][timestamp: u64][flags: u8][key_len: u32][val_len: u32][key][value]`. The header is 21 bytes. The CRC covers every byte after the crc field.
- **Timestamp:** the engine supplies a `u64`. `core` has no clock, so it is a logical sequence number that only ever increases. Wall-clock time can be added in `sys` later.
- **Limits:** key up to 1 KiB, value up to 1 MiB, segment rotation at 64 MiB.
- **Tombstone record:** `flags & 1`, `val_len = 0`, no value bytes.
