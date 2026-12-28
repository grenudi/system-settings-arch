# system-settings-arch - one system setting per package

Small Arch Linux packages (for CachyOS, Manjaro, ...) that each turn on one setting of the system, so it is
installed, updated and removed by pacman instead of written into /etc by hand. They are served signed from
`[grenudi]`, the shared pacman repository of [grenudi/arch-repository](https://github.com/grenudi/arch-repository).

| Package | What it does |
|---|---|
| `btrfs-dynamic-reclaim` | btrfs's dynamic reclaim of data block groups, on for every btrfs mounted at boot: one line in `/usr/lib/tmpfiles.d/btrfs-dynamic-reclaim.conf` (Linux 6.11 or newer) |

## btrfs-dynamic-reclaim

btrfs gives its device to data and metadata in chunks (block groups). Deleting files empties chunks only partly,
so a full-looking filesystem can have its whole device handed to data chunks with room inside them, and no
unallocated room left for metadata to grow into: writes then fail with ENOSPC while `df` still shows free space.
The usual cure is a `btrfs balance -dusage=N`, by hand or scheduled (btrfsmaintenance).

Since Linux 6.11 the kernel can do it itself when it is needed (sysfs `allocation/data/dynamic_reclaim`,
Documentation: [btrfs sysfs](https://btrfs.readthedocs.io/en/latest/ch-sysfs.html)): with dynamic reclaim on, it
relocates data chunks once unallocated room falls under about ten chunks, the emptiest first and more eagerly the
less room is left, and stops by itself when the room is back. With plenty of room it does nothing. This package
turns it on for data only; `periodic_reclaim` stays off (on kernels before its fix, 9caa079fe66b, its gate never
opens on a growing filesystem). The kernel counts what it did in `allocation/data/reclaim_count` and
`reclaim_bytes`.

- **When it applies:** pacman's tmpfiles hook applies it on install, and `systemd-tmpfiles-setup` at each boot, to
  every btrfs mounted then. A filesystem mounted later (a USB disk, an encrypted volume opened after boot), or
  mounted again, starts with it off until `sudo systemd-tmpfiles --create btrfs-dynamic-reclaim.conf`.
- **Only some filesystems, or none:** a file of the same name in `/etc/tmpfiles.d/` takes its place (tmpfiles.d(5)):
  empty to turn it off, or one line naming a filesystem's UUID,
  `w /sys/fs/btrfs/UUID/allocation/data/dynamic_reclaim - - - - 1`.
- **Removing it:** `sudo pacman -R btrfs-dynamic-reclaim` takes the file away; the setting stays on until the next
  boot (nothing writes 0, so a value an admin set by hand is not overridden).
- **Kernel:** on a kernel without the knob (before 6.11) the line matches nothing and does nothing.

## Install

On Arch, CachyOS, Manjaro and the like, with `[grenudi]` added as its
[README](https://github.com/grenudi/arch-repository#use-it) says:

```sh
sudo pacman -Syu btrfs-dynamic-reclaim
```

`-Syu`, not `-Sy`: refreshing the package lists without upgrading is a partial upgrade on Arch.

## How it is built and proven

Each package is in `packaging/arch/NAME/`. A pull request builds it in a clean Arch container, lints the PKGBUILD
and the package with namcap, checks the PKGBUILD fetches its files by URL as the conveyor will, and proves it in a
container booted with systemd (`packaging/test/prove.sh`: installed by pacman, its line read by tmpfiles, a loop
btrfs's data knob turned from 0 to 1 and metadata's left alone, masked by an empty /etc file, gone after
`pacman -R`). A merged change to a package releases it as `NAME-vPKGVER-PKGREL`, built and attached by the
[package conveyor](https://github.com/linux-package-distribution-oco/conveyor); arch-repository takes it, signs
it and serves it.
