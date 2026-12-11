#!/usr/bin/env bash
# Only download a pinned public source archive. No git, npm, build or APK changes.
set -euo pipefail
commit=1a308a6873098c038cf264f3d8f5378bb975601b
lab="$HOME/meliora-a5-a6-prep-01"
if [[ $# -eq 0 ]]; then
  printf 'PLAN: new lab %s, source commit %s\n' "$lab" "$commit"
  printf 'Run with --download-source only in WSL2/Linux, never inside MeliOra.\n'; exit 0
fi
[[ $# -eq 1 && "$1" == --download-source ]] || exit 2
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || { echo 'Expected Linux x86_64'; exit 2; }
[[ ! -e "$lab" && ! -L "$lab" ]] || { echo 'Lab already exists; do not overwrite'; exit 2; }
[[ $(realpath "$HOME") != /mnt/* ]] || { echo 'Use WSL Linux filesystem, not Windows-mounted path'; exit 2; }
mkdir -m 700 "$lab"
mkdir "$lab/downloads" "$lab/evidence" "$lab/source-original"
cd "$lab/downloads"
curl --proto '=https' --tlsv1.2 --fail --location --retry 2 --output jitsi-meet.tar.gz "https://codeload.github.com/jitsi/jitsi-meet/tar.gz/$commit"
sha256sum jitsi-meet.tar.gz | tee "$lab/evidence/source-archive.sha256"
# Refuse non-regular/non-directory tar entries and traversal before extraction.
python3 - jitsi-meet.tar.gz "jitsi-meet-$commit" <<'PY'
import sys,tarfile,pathlib
with tarfile.open(sys.argv[1],'r:gz') as z:
 for m in z:
  p=pathlib.PurePosixPath(m.name)
  if not p.parts or p.is_absolute() or p.parts[0]!=sys.argv[2] or '..' in p.parts or not (m.isfile() or m.isdir()):
   raise SystemExit('Unexpected archive member '+m.name)
PY
tar --extract --gzip --file jitsi-meet.tar.gz --strip-components=1 --directory "$lab/source-original" --no-same-owner --no-same-permissions
cd "$lab/source-original"
grep -qx 'sdkVersion=13.1.1' android/gradle.properties
sha256sum package.json package-lock.json .npmrc android/build.gradle android/gradle.properties android/gradle/wrapper/gradle-wrapper.properties android/sdk/build.gradle android/scripts/release-sdk.sh > "$lab/evidence/upstream-inputs.sha256"
find . -type f -print0 | sort -z | xargs -0 sha256sum > "$lab/evidence/source-tree.sha256"
printf '%s\n' "$commit" > "$lab/evidence/source-commit.txt"
printf 'SOURCE_READY=%s\n' "$PWD"
printf 'STOP: review lockfile and run npm ci manually per BUILD_WSL2.md.\n'
