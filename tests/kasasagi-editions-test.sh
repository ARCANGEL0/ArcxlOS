#!/usr/bin/env bash

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

bash -n "${ROOT}/build.sh"
bash -n "${ROOT}/bin/build.sh"
bash -n "${ROOT}/bin/lib/common.sh"

help="$(${ROOT}/build.sh --fallen-kasasagi --help 2>&1)" || fail "fallen-kasasagi flag rejected"
grep -q -- '--fallen-kasasagi' <<<"${help}" || fail "fallen-kasasagi missing from help"
help="$(${ROOT}/build.sh --gaming-kasasagi --help 2>&1)" || fail "gaming-kasasagi flag rejected"
grep -q -- '--gaming-kasasagi' <<<"${help}" || fail "gaming-kasasagi missing from help"

. "${ROOT}/bin/lib/common.sh"
[ "$(ax_min_free_gb fallen-kasasagi)" = 40 ] || fail "fallen-kasasagi free space"
[ "$(ax_min_free_gb gaming-kasasagi)" = 25 ] || fail "gaming-kasasagi free space"
ax_editions_list | grep -qx 'fallen-kasasagi' || fail "fallen-kasasagi missing from registry"
ax_editions_list | grep -qx 'gaming-kasasagi' || fail "gaming-kasasagi missing from registry"

shim="$(${ROOT}/bin/build.sh fallen-kasasagi --no-stage 2>&1 || true)"
grep -q 'deprecated' <<<"${shim}" || fail "fallen-kasasagi shim rejected"
shim="$(${ROOT}/bin/build.sh gaming-kasasagi --no-stage 2>&1 || true)"
grep -q 'deprecated' <<<"${shim}" || fail "gaming-kasasagi shim rejected"

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
mkdir -p "${work}/system/common/airootfs/usr/share/archangelos/shell"
mkdir -p "${work}/system/common/airootfs/usr/bin"
mkdir -p "${work}/system/kasasagi/airootfs/usr/lib/archangelos"
mkdir -p "${work}/system/fallen-kasasagi/airootfs"
mkdir -p "${work}/system/fallen/airootfs"
mkdir -p "${work}/assets/wallpapers"
printf 'arc\n' > "${work}/system/common/airootfs/usr/share/archangelos/shell/marker"
printf 'update\n' > "${work}/system/common/airootfs/usr/bin/archangelos-update"
printf 'usr/share/archangelos/shell\n' > "${work}/system/kasasagi/remove-paths"
printf '#!/bin/sh\n' > "${work}/system/kasasagi/airootfs/usr/lib/archangelos/kasasagi-setup"
AX_ROOT="${work}"
AX_VERSION="test"
ax_stage fallen-kasasagi >/dev/null
[ ! -e "${work}/system/fallen-kasasagi/airootfs/usr/share/archangelos/shell/marker" ] || fail "staging left ArcShell in variant"
[ -x "${work}/system/fallen-kasasagi/airootfs/usr/lib/archangelos/kasasagi-setup" ] || fail "Kasasagi layer not staged"
[ -f "${work}/system/fallen-kasasagi/airootfs/usr/bin/archangelos-update" ] || fail "staging removed updater"
[ "$(cat "${work}/system/fallen-kasasagi/airootfs/etc/archangelos/edition")" = fallen-kasasagi ] || fail "edition stamp"
ax_stage fallen >/dev/null
[ -f "${work}/system/fallen/airootfs/usr/share/archangelos/shell/marker" ] || fail "staging removed original ArcShell"
[ ! -e "${work}/system/fallen/airootfs/usr/lib/archangelos/kasasagi-setup" ] || fail "Kasasagi layer leaked into original"

printf 'PASS: Kasasagi build registry and staging\n'

for edition in fallen-kasasagi gaming-kasasagi; do
  profile="${ROOT}/system/${edition}"
  bash -n "${profile}/profiledef.sh"
  bash -n "${profile}/airootfs/root/customize_airootfs.sh"
  bash -n "${profile}/airootfs/usr/bin/archangelos-installer"
  python3 -I -c 'import ast,sys; ast.parse(open(sys.argv[1]).read())' "${profile}/airootfs/usr/bin/archangelos-gui-installer"
  while IFS= read -r path; do
    [ -n "${path}" ] || continue
    [ ! -e "${profile}/airootfs/${path}" ] || fail "${edition} contains removed ${path}"
  done < "${ROOT}/system/kasasagi/remove-paths"
  for path in \
    usr/lib/archangelos/kasasagi-setup \
    usr/share/kasasagi/LICENSE \
    usr/share/kasasagi/CREDITS.md \
    usr/share/kasasagi/UPSTREAM \
    usr/share/kasasagi/home/.config/quickshell/shell.qml \
    usr/share/kasasagi/home/.config/hypr/hyprland.lua \
    usr/share/kasasagi/share/sddm/replika/Main.qml \
    usr/share/kasasagi/share/plymouth/replika/replika.script \
    usr/share/plymouth/themes/replika/replika.plymouth \
    usr/share/plymouth/themes/replika/replika.script \
    usr/share/plymouth/themes/replika/logo.png \
    usr/share/plymouth/themes/replika/title.png \
    etc/skel/.local/share/fonts/kasasagi/unscii-16.otf \
    etc/skel/.local/share/icons/Bibata-Modern-Ice; do
    [ -e "${profile}/airootfs/${path}" ] || fail "${edition} missing ${path}"
  done
  [ -x "${profile}/airootfs/usr/lib/archangelos/kasasagi-setup" ] || fail "${edition} setup not executable"
  grep -q 'kasasagi-setup' "${profile}/airootfs/root/customize_airootfs.sh" || fail "${edition} setup not called"
  ! grep -q 'archangelos-engine-init' "${profile}/airootfs/root/customize_airootfs.sh" || fail "${edition} engine bake remains"
  ! grep -q 'archangelos-engine-init' "${profile}/airootfs/usr/bin/archangelos-installer" || fail "${edition} CLI bake remains"
  ! grep -q 'archangelos-engine-init' "${profile}/airootfs/usr/bin/archangelos-gui-installer" || fail "${edition} GUI bake remains"
  ! grep -q 'libastal\|aylurs-gtk-shell' "${profile}/airootfs/root/customize_airootfs.sh" || fail "${edition} ArcShell AUR deps remain"
  grep -q 'Current=replika' "${profile}/airootfs/usr/bin/archangelos-installer" || fail "${edition} CLI SDDM theme"
  grep -q 'Current=replika' "${profile}/airootfs/usr/bin/archangelos-gui-installer" || fail "${edition} GUI SDDM theme"
  grep -q 'quiet splash' "${profile}/airootfs/usr/bin/archangelos-installer" || fail "${edition} CLI splash argument"
  grep -q 'quiet splash' "${profile}/airootfs/usr/bin/archangelos-gui-installer" || fail "${edition} GUI splash argument"
  grep -q "archangelos-${edition}" "${profile}/profiledef.sh" || fail "${edition} ISO name"
  grep -q "VARIANT_ID=${edition}" "${profile}/airootfs/etc/os-release" || fail "${edition} variant ID"
  label="$(bash -c 'declare -A file_permissions=(); . "$1"; printf %s "$iso_label"' _ "${profile}/profiledef.sh")"
  [ "${#label}" -le 32 ] || fail "${edition} ISO label exceeds 32 characters"
  grep -q 'Theme=replika' "${profile}/airootfs/etc/plymouth/plymouthd.conf" || fail "${edition} Plymouth theme"
  grep -q 'ColorScheme=Replika' "${profile}/airootfs/etc/skel/.config/kdeglobals" || fail "${edition} KDE colour scheme"
  grep -q 'widgetStyle=kvantum' "${profile}/airootfs/etc/skel/.config/kdeglobals" || fail "${edition} KDE widget style"
  grep -q 'Theme=Pixelitos-Replika' "${profile}/airootfs/etc/skel/.config/kdeglobals" || fail "${edition} KDE icon theme"
  ! grep -q 'Arcanum\|BreezeDark' "${profile}/airootfs/etc/skel/.config/kdeglobals" || fail "${edition} ArcShell KDE defaults remain"
  ! grep -q '@SPECS@\|@SPEC_N@\|@DISK@\|@CODE@\|@out@' "${profile}/airootfs/usr/share/plymouth/themes/replika/replika.script" || fail "${edition} unexpanded Plymouth placeholders"
  ! grep -q '@out@' "${profile}/airootfs/usr/share/plymouth/themes/replika/replika.plymouth" || fail "${edition} unexpanded Plymouth path"
  ! grep -q 'build.py' "${profile}/airootfs/usr/lib/archangelos/kasasagi-setup" || fail "${edition} late Plymouth generation"
done

bash -n "${ROOT}/system/kasasagi/airootfs/usr/lib/archangelos/kasasagi-setup"
bash -n "${ROOT}/system/common/airootfs/usr/bin/archangelos-update"
grep -q 'system/kasasagi/airootfs' "${ROOT}/system/common/airootfs/usr/bin/archangelos-update" || fail "updater lacks Kasasagi layer"
grep -q 'remove-paths' "${ROOT}/system/common/airootfs/usr/bin/archangelos-update" || fail "updater lacks ArcShell removal"

python3 -I -c 'from pathlib import Path
import sys
root=Path(sys.argv[1])
deps=[]
for name in ("deps","deps-entrench"):
 for line in (root/"system/kasasagi/airootfs/usr/share/kasasagi/share"/name).read_text().splitlines():
  if not line or line.startswith("#"): continue
  package=line.split()[0]
  if package != "-": deps.append(package.split("|")[0])
for ed in ("fallen-kasasagi","gaming-kasasagi"):
 have=set((root/"system"/ed/"packages.x86_64").read_text().split())
 missing=[p for p in deps if p not in have]
 if missing:
  print(ed+" missing: "+" ".join(missing),file=sys.stderr)
  sys.exit(1)' "${ROOT}" || fail "Kasasagi package dependencies"

for edition in fallen-kasasagi gaming-kasasagi; do
  grep -q -- "- ${edition}" "${ROOT}/.github/workflows/build-release.yml" || fail "${edition} missing CI option"
  grep -q "\"${edition}\"" "${ROOT}/.github/workflows/build-release.yml" || fail "${edition} missing CI matrix"
  grep -q "${edition}) base=\"archangelos-${edition}\"" "${ROOT}/.github/workflows/build-release.yml" || fail "${edition} asset mapping"
done

git -C "${ROOT}" diff --quiet -- system/fallen system/gaming system/home system/netinstall || fail "original edition modified"
git -C "${ROOT}" diff --check || fail "whitespace errors"

printf 'PASS: Kasasagi profiles dependencies installers updater and originals\n'
