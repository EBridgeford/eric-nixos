# Draft upstream issue for 0xtlt/forge (not filed; needs approval)

**Title:** Store never reflinks between btrfs subvolumes: `st_dev` mismatch is treated as a different filesystem

**Forge:** v0.2.4 (`8df6d5b`, nix channel; also seen in v0.2.3, `f1f01fa`), Linux x86-64, btrfs (`compress=zstd:3`), kernel 7.x

### What happens

On btrfs, every subvolume reports its own `st_dev`, even when nested in one mount. A common layout keeps
caches in a nested subvolume excluded from snapshots, e.g. the store in `~/.cache-subvol/forge/store` while
projects live in the parent subvolume `~/projects`. There Forge copies every restored file instead of cloning it:

```
$ forge doctor
warn  store      .../forge/store: 4004 units, 11900 files (5.73 GB), reused 12585 times (default); store and /home/user/projects/app/target are on different filesystems (reflinks disabled)
                 move the store onto the same filesystem: `forge store config set --project <path>` (or `forge store config set <path>`)
$ forge store status
note             store and /home/user/projects/app/target are on different filesystems; reflinks disabled
```

But the two paths are on one filesystem and clone fine:

```
$ stat -c '%d %n' ~/projects/app/target ~/.cache-subvol/forge/store
55 /home/user/projects/app/target
57 /home/user/.cache-subvol/forge/store
$ cp --reflink=always ~/.cache-subvol/f ~/projects/f && echo cloned
cloned
```

`BTRFS_IOC_FS_INFO` (unprivileged) returns the same filesystem UUID for both, and for every other subvolume of
that filesystem.

### Where

`crates/forge-tool/src/store.rs`:

- `different_filesystems()` compares `st_dev` (used by `forge doctor`, `forge store status` and
  `Store::prefers_buffered_ingest`).
- `Store::clone_into()` returns `EXDEV` before trying `FICLONE` whenever `st_dev` differs.
- The restore path computes `same_fs = blob_dev == target_dev` and skips the reflink attempt when it is false.

Cloning across subvolumes works with `FICLONE` (`ioctl_ficlone(2)`), and across separate mounts of the same
btrfs since Linux 5.18. Hard links still fail with `EXDEV` across subvolumes, so those checks are right to
stay on `st_dev`.

### Suggested fix

Either of these:

1. **Probe, don't predict:** attempt `FICLONE` and fall back on `EXDEV`/`EOPNOTSUPP`, caching the result per
   `(src_dev, dst_dev)` pair, which `reflink_cache` already does for unsupported filesystems.
2. **Compare filesystem identity on btrfs:** when `st_dev` differs and both sides have `f_type ==
   BTRFS_SUPER_MAGIC`, compare the `fsid` from `BTRFS_IOC_FS_INFO`. Keep hard-link eligibility on `st_dev`.

A local patch doing (2) is attached (about 60 lines in `store.rs`: `same_clone_domain()` + `btrfs_fsid()`, used by
`different_filesystems`, `clone_into` and the restore path, with hard links still gated on `st_dev`). With it,
`forge doctor` no longer warns, and restores into the parent subvolume are clones (`FIEMAP_EXTENT_SHARED`).

### Related

`forge worktree seed` refuses when any cargo config sets `build.build-dir`, including `~/.cargo/config.toml`
(found through the ancestors of a worktree under `$HOME`): "a cargo config sets the target directory". When
`build-dir` uses `{workspace-path-hash}`, the per-worktree directory is still private, so seeding could resolve it
(as `cargo metadata` reports it in `build_directory`) instead of refusing.