#!/usr/bin/env bash
# Proves what btrfs-dynamic-reclaim promises, in a clean Arch system booted with systemd, as root:
#   - pacman installs it, and it owns exactly /usr/lib/tmpfiles.d/btrfs-dynamic-reclaim.conf and its licence;
#   - systemd-tmpfiles reads its one line, and --create with no btrfs mounted writes nothing and succeeds;
#   - on a btrfs mounted here (a loop file), --create turns its data dynamic_reclaim from 0 to 1 and leaves
#     metadata's alone - when the kernel has the knob (Linux 6.11+); an older kernel is said, not passed over;
#   - an admin's empty /etc/tmpfiles.d/btrfs-dynamic-reclaim.conf masks it;
#   - pacman -R takes the file away.
# usage: prove.sh DIR   (DIR holds btrfs-dynamic-reclaim-*.pkg.tar.zst)
set -euo pipefail
[ $# -eq 1 ] || { echo "usage: prove.sh DIR" >&2; exit 2; }
conf=/usr/lib/tmpfiles.d/btrfs-dynamic-reclaim.conf
line='w /sys/fs/btrfs/*/allocation/data/dynamic_reclaim - - - - 1'
failed=0
ok() { echo "  ok    $*"; }
bad() { echo "  FAIL  $*" >&2; failed=1; }
expect() { if [ "$2" = "$3" ]; then ok "$1: $2"; else bad "$1: '$2', not '$3'"; fi; }

pacman -Syu --noconfirm --needed btrfs-progs >/dev/null
pacman -U --noconfirm "$1"/btrfs-dynamic-reclaim-*.pkg.tar.zst >/dev/null
expect "owner of $conf" "$(pacman -Qqo "$conf" 2>/dev/null || echo nobody)" btrfs-dynamic-reclaim
expect "files" "$(pacman -Qlq btrfs-dynamic-reclaim | grep -v '/$' | tr '\n' ' ')" \
	"/usr/lib/tmpfiles.d/btrfs-dynamic-reclaim.conf /usr/share/licenses/btrfs-dynamic-reclaim/LICENSE "
expect "its line, as tmpfiles reads it" "$(systemd-tmpfiles --cat-config | grep -c -xF "$line")" 1
if systemd-tmpfiles --create "$conf"; then ok "--create with no btrfs mounted"; else bad "--create with no btrfs mounted failed"; fi

img=$(mktemp /var/tmp/btrfs.XXXXXX) mnt=$(mktemp -d)
truncate -s 1G "$img"
mkfs.btrfs -q "$img"
if mount -o loop "$img" "$mnt"; then
	fs=/sys/fs/btrfs/$(blkid -s UUID -o value "$img")
	if [ -e "$fs/allocation/data/dynamic_reclaim" ]; then
		expect "data dynamic_reclaim before" "$(cat "$fs/allocation/data/dynamic_reclaim")" 0
		systemd-tmpfiles --create "$conf"
		expect "data dynamic_reclaim after --create" "$(cat "$fs/allocation/data/dynamic_reclaim")" 1
		expect "metadata dynamic_reclaim after --create" "$(cat "$fs/allocation/metadata/dynamic_reclaim")" 0
	else
		echo "  --    kernel $(uname -r) has no allocation/data/dynamic_reclaim (Linux 6.11+): the knob is not proven here"
	fi
	umount "$mnt"
else
	bad "a loop btrfs could not be mounted: the knob is not proven"
fi
rm -f "$img"

touch /etc/tmpfiles.d/btrfs-dynamic-reclaim.conf
expect "its line, masked by an empty /etc file" "$(systemd-tmpfiles --cat-config | grep -c -xF "$line" || true)" 0
rm /etc/tmpfiles.d/btrfs-dynamic-reclaim.conf

pacman -R --noconfirm btrfs-dynamic-reclaim >/dev/null
if [ -e "$conf" ]; then bad "$conf left after pacman -R"; else ok "$conf gone after pacman -R"; fi

[ "$failed" -eq 0 ] || { echo "FAIL" >&2; exit 1; }
echo "PASS"
