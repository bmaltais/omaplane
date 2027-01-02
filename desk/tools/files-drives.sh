#!/usr/bin/env bash
# The drives not mounted in a Files window, in a hidden sway, with made-up drives and a stand-in for `lsblk` and
# `udisksctl`: they are listed, one pressed is refused and says so, another is mounted and opened; pictures.
# No drive of this computer is looked at or touched.
#   tools/files-drives.sh [OUT [glass|sky|plain]]
# shellcheck disable=SC2329  # `stop` is run by the trap
set -u
cd "$(dirname "$0")/.." || exit 1
# shellcheck source-path=SCRIPTDIR source=fresh.sh
source tools/fresh.sh
if [ -z "${OMAPLANE_HEADLESS:-}" ]; then
  out=$(realpath -m "${1:-$(fresh_out files-drives)}")
  mkdir -p "$out"
  [ -x build/desk ] || tools/build.sh
  clang -O1 -I c/gen tools/pointer.c c/gen/wlr-virtual-pointer-protocol.c -lwayland-client -o "$out/pointer" || exit 1
  exec nice tools/headless.sh timeout 120 "$PWD/tools/files-drives.sh" "$out" "${2:-glass}"
fi
out=$1
case ${2:-glass} in
  sky) look=Skylight ;;
  plain) look=Moulded ;;
  *) look=Glass ;;
esac
name=${2:-glass}
S=$OMAPLANE_HEADLESS
export HOME=$S/home XDG_CACHE_HOME=$S/cache
[ -d "$S" ] && [ "${XDG_DATA_HOME:-}" = "$S/data" ] || { echo "files-drives: not a scratch home"; exit 9; }

mkdir -p "$S/desktop" "$HOME/Documents" "$HOME/Downloads" "$S/media/Archive/Photos"
echo made up >"$S/media/Archive/notes.txt"
printf '%s\n' '/dev/x /run/media/robin/Backup\040Drive vfat rw 0 0' >"$S/mounts"
# one stand-in for both programs (named like neither): `mount -b DEVICE` refuses sdy1 as a closed password window
# does, and mounts sdz1 after a while
cat >"$S/drives" <<'STAND'
#!/usr/bin/env bash
S=${0%/*}
if [ "${1:-}" = mount ]; then
  echo "$*" >>"$S/calls"
  sleep 2
  if [ "$3" = /dev/sdz1 ]; then : >"$S/mounted"; echo "Mounted $3 at $S/media/Archive"; exit 0; fi
  echo "Error mounting $3: GDBus.Error:org.freedesktop.UDisks2.Error.NotAuthorizedDismissed: The authentication dialog was dismissed" >&2
  exit 1
fi
at=null
[ -e "$S/mounted" ] && at="\"$S/media/Archive\""
printf '{"blockdevices":[{"kname":"sdy1","type":"part","size":250059350016,"fstype":"ntfs","uuid":"A","label":null,"mountpoints":[null],"parttype":null,"maj:min":"250:901"},{"kname":"sdz1","type":"part","size":960197124096,"fstype":"ext4","uuid":"B","label":"Archive","mountpoints":[%s],"parttype":null,"maj:min":"250:902"}]}\n' "$at"
STAND
chmod +x "$S/drives"

mkfifo "$S/p.fifo"
"$out/pointer" <"$S/p.fifo" &
ptr=$!
exec 3>"$S/p.fifo"
desk=
stop() {
  [ -z "$desk" ] || { kill "$desk" 2>/dev/null; wait "$desk" 2>/dev/null; }
  tools/end-shells.sh >/dev/null 2>&1
  kill "$ptr" 2>/dev/null
}
trap stop EXIT
failed=0
fail() { echo "files-drives: FAILED: $*"; failed=1; }
log=$out/$name.log
OMAPLANE_FILES_MOUNTS=$S/mounts OMAPLANE_FILES_DRIVES=$S/drives build/desk --demo-sound --stats --app-wait 2 --preset "$look" --do 'app.close console' --do "files.open $HOME/Documents" >"$log" 2>&1 &
desk=$!
point() { echo "$*" >&3; sleep 0.1; }
files() { grep '^files:' "$log" | tail -1; }
says() { # name, pattern
  for _ in $(seq 60); do files | grep -qE "$2" && { echo "  ok: $1"; return; }; sleep 0.1; done
  fail "$1: wanted /$2/, got $(files | cut -c1-400)"
}
at() { files | NAME="$1" N="$2" python3 -I -c 'import os,re,sys; m=re.findall(r"\["+re.escape(os.environ["NAME"])+r" (-?\d+),(-?\d+)\]", sys.stdin.read()); n=int(os.environ["N"]); print(*m[n]) if len(m) > n else print("")'; }
press() { # part, which of that name
  local x y
  for _ in $(seq 30); do read -r x y <<<"$(at "$1" "$2")"; [ -n "${x:-}" ] && break; sleep 0.1; done
  [ -n "${x:-}" ] || { fail "no part $1 $2 in $(files | cut -c1-400)"; return; }
  point "to $x $y"; point down; point up; sleep 0.15
}
shot() { grim "$out/$name-$1.png"; }
calls() { cat "$S/calls" 2>/dev/null | tr '\n' ';'; }

says "it opens" ' ready view '
says "both drives are listed" '\[side:unmounted .*\[side:unmounted '
sleep 1; shot listed
press side:unmounted 0
sleep 0.6; shot asked
press side:unmounted 0
sleep 2.2; shot refused
if [ "$(calls)" = "mount -b /dev/sdy1;" ]; then echo "  ok: asked once, by its device"; else fail "asked: $(calls)"; fi
says "refused, it stays where it was" 'folder <[^>]*/Documents>.*\[side:unmounted .*\[side:unmounted '
# as the system would list it once mounted
printf '%s\n' '/dev/x /run/media/robin/Archive ext4 rw 0 0' >>"$S/mounts"
sleep 3
press side:unmounted 1
says "mounted, it is opened" 'ready view .*items 2 .*folder <[^>]*/media/Archive>'
sleep 0.8; shot opened
if files | grep -q '\[side:unmounted .*\[side:unmounted '; then fail "the mounted one is still listed as not mounted"; else echo "  ok: listed as not mounted no more"; fi
if [ "$(calls)" = "mount -b /dev/sdy1;mount -b /dev/sdz1;" ]; then echo "  ok: each asked once"; else fail "asked: $(calls)"; fi

grep -E 'panic|error:' "$log" | head -5
[ "$failed" = 0 ] && echo "files-drives: ok ($name), pictures in $out"
exit "$failed"
