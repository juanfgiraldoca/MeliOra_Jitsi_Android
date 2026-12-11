#!/usr/bin/env bash
# MAINT-01 recovery-only. Not for the accepted current lab. No Git or npm.
set -euo pipefail
tools=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
lab="$HOME/meliora-a5-a6-prep-01"
src="$lab/source-original"
repo="$lab/maven-original"
evidence="$lab/evidence"
[[ $# -eq 0 || ( $# -eq 1 && "$1" == --build ) ]] || exit 2
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export ANDROID_HOME="$lab/android-sdk" ANDROID_SDK_ROOT="$lab/android-sdk"
export GRADLE_USER_HOME="$lab/gradle-home" npm_config_cache="$lab/npm-cache"
export PATH="$lab/node/bin:$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
for d in "$lab" "$src" "$evidence" "$lab/node" "$lab/android-sdk"; do [[ -d "$d" && ! -L "$d" && $(realpath "$d") == "$(realpath "$HOME")${d#"$HOME"}" ]] || exit 2; done
(cd "$tools/.." && sha256sum --quiet -c SHA256SUMS)
printf '%s  %s\n' d2e92431b16ee1e1c507c94033e343d5fc0f02d5916827e9dda7923fbe9816c5 "$lab/downloads/jitsi-meet.tar.gz" | sha256sum -c -
[[ ! -e "$evidence/maven-original.sha256" && ! -L "$evidence/maven-original.sha256" ]] || { echo 'Accepted Maven manifest exists; STOP'; exit 2; }
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || exit 2
[[ -d "$src" && ! -L "$src" && $(realpath "$src") == "$(realpath "$HOME")/meliora-a5-a6-prep-01/source-original" && "$src" != /mnt/* ]] || { echo 'Unexpected source path'; exit 2; }
[[ $(cat "$lab/evidence/source-commit.txt") == 1a308a6873098c038cf264f3d8f5378bb975601b ]] || exit 2
[[ $(node --version) == v24.16.0 && $(npm --version) == 11.13.0 ]] || { echo 'Use pinned Node 24.16.0/npm 11.13.0'; exit 2; }
[[ ${JAVA_HOME:-} != '' && -x "$JAVA_HOME/bin/java" ]] || { echo 'Set JAVA_HOME for Linux JDK17'; exit 2; }
"$JAVA_HOME/bin/java" -version 2>&1 | grep -Eq 'version "17[.\"]' || { echo 'JDK 17 required'; exit 2; }
: "${ANDROID_HOME:?Set isolated Android SDK path}"
[[ $(realpath "$ANDROID_HOME") == "$(realpath "$HOME")/meliora-a5-a6-prep-01/android-sdk" ]] || { echo 'Use isolated Android SDK'; exit 2; }
for p in platforms/android-35 build-tools/35.0.0 ndk/27.1.12297006 cmake/3.22.1; do [[ -d "$ANDROID_HOME/$p" ]] || { echo "Missing SDK component $p"; exit 2; }; done
cd "$src"
sha256sum -c "$lab/evidence/upstream-inputs.sha256"
sha256sum --quiet -c "$lab/evidence/source-tree.sha256"
[[ -f android/build/generated/autolinking/autolinking.json && -d node_modules ]] || { echo 'Run npm ci per guide first'; exit 2; }
node --input-type=module -e "import fs from 'node:fs'; for (const [p,v] of [['react-native','0.85.2'],['react-native-webrtc','124.0.8'],['hermes-compiler','0.16.0']]) { const a=JSON.parse(fs.readFileSync('node_modules/'+p+'/package.json','utf8')).version;if(a!==v)throw Error(p+' '+a); }"
[[ ! -e "$lab/maven-original" && ! -L "$lab/maven-original" ]] || { echo 'Maven output already exists; do not overwrite'; exit 2; }
echo 'PLAN: RECOVERY only. New maven-original; clean/assembleRelease once; guarded local publication R1.'
if [[ $# -eq 0 ]]; then echo 'PLAN OK'; exit 0; fi
mkdir "$repo"
attempt=$(mktemp -d "$evidence/rebuild-r1.XXXXXXXX")
echo "EVIDENCE=$attempt"
export MVN_REPO="file:$(realpath "$repo")" OVERRIDE_SDK_VERSION=13.1.1 LIBRE_BUILD=false
export MELIORA_EXPECTED_ANDROID_ROOT="$(realpath "$src/android")"
unset MVN_USER MVN_PASSWORD
cd "$src/android"
./gradlew --version 2>&1 | tee "$attempt/gradle-version.txt"
./gradlew --no-daemon --no-configuration-cache --console=plain clean 2>&1 | tee "$attempt/gradle-clean.log"
./gradlew --no-daemon --no-configuration-cache --console=plain assembleRelease 2>&1 | tee "$attempt/gradle-assembleRelease.log"
sha256sum sdk/build/outputs/aar/sdk-release.aar > "$attempt/sdk-before.sha256"
./gradlew --no-daemon --no-configuration-cache --console=plain -I "$tools/publish_local_only_R1.init.gradle" publish --dry-run 2>&1 | tee "$attempt/gradle-publish-plan.log"
grep -q '^PUBLISH_GUARD_ROOT_OK ' "$attempt/gradle-publish-plan.log"
[[ -z $(find "$repo" -mindepth 1 -print -quit) ]] || exit 2
./gradlew --no-daemon --no-configuration-cache --console=plain -I "$tools/publish_local_only_R1.init.gradle" publish 2>&1 | tee "$attempt/gradle-publish.log"
grep -q '^PUBLISH_GUARD_ROOT_OK ' "$attempt/gradle-publish.log"
cd "$src"
sha256sum -c "$evidence/upstream-inputs.sha256"
sha256sum --quiet -c "$evidence/source-tree.sha256"
python3 - "$repo" "$src/android/sdk/build/outputs/aar/sdk-release.aar" <<'PYVERIFY' | tee "$attempt/artifact-verification.txt"
import pathlib,sys,hashlib,xml.etree.ElementTree as ET,zipfile,re
root=pathlib.Path(sys.argv[1]); built=pathlib.Path(sys.argv[2])
ns={'m':'http://maven.apache.org/POM/4.0.0'}
def require(ok,msg):
    if not ok: raise SystemExit(msg)
def digest(p):
    with p.open('rb') as f: return hashlib.file_digest(f,'sha256').hexdigest()
def artifact(g,n,v):
    require(all(re.fullmatch(r'[A-Za-z0-9_.+-]+',x or '') and x not in ('.','..') for x in (g,n,v)), 'Invalid Maven coordinates')
    return root/g.replace('.','/')/n/v/(n+'-'+v)
seen=set(); bridge=[]
def verify(g,n,v):
    key=(g,n,v)
    if key in seen: return
    seen.add(key)
    stem=artifact(g,n,v); p=pathlib.Path(str(stem)+'.pom'); a=pathlib.Path(str(stem)+'.aar')
    require(p.is_file() and a.is_file(),f'Missing published artifact {g}:{n}:{v}')
    pom=ET.parse(p)
    require(tuple(pom.findtext('m:'+x,namespaces=ns) for x in ('groupId','artifactId','version'))==key,f'POM coordinates mismatch {p}')
    with zipfile.ZipFile(a) as z:
        require(z.testzip() is None and 'classes.jar' in z.namelist(),f'Invalid AAR {a}')
        if n=='jitsi-meet-sdk':
            require({'AndroidManifest.xml','assets/index.android.bundle','jni/arm64-v8a/libjitsisdkmodules.so'}.issubset(z.namelist()),'SDK AAR incomplete')
            require(digest(a)==digest(built),'Published SDK AAR differs from current build output')
        if n=='react-native-webrtc': bridge.append(v)
    print('VERIFIED', ':'.join(key), digest(a))
    for d in pom.findall('m:dependencies/m:dependency',ns):
        dg,dn,dv=[d.findtext('m:'+x,namespaces=ns) for x in ('groupId','artifactId','version')]
        if dg=='com.facebook.react' and dv and '-jitsi-' in dv:
            verify(dg,dn,dv)
verify('org.jitsi.react','jitsi-meet-sdk','13.1.1')
require(len(bridge)==1 and bridge[0].startswith('124.0.8-jitsi-'),'Missing or unexpected bridge version')
print('LOCAL_ARTIFACTS_VERIFIED='+str(len(seen)))
print('SDK_PUBLISHED_SHA256='+digest(pathlib.Path(str(artifact('org.jitsi.react','jitsi-meet-sdk','13.1.1'))+'.aar')))
require(len(seen)==27,'Expected 27 publications for this source')
PYVERIFY
[[ -z $(find "$repo" -type l -print -quit) ]] || exit 2
(cd "$repo" && find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$attempt/maven-original.sha256"
(cd "$repo" && sha256sum --quiet -c "$attempt/maven-original.sha256")
(set -o noclobber; cat "$attempt/maven-original.sha256" > "$evidence/maven-original.sha256")
echo "ORIGINAL_BUILD_OK=$repo"
echo 'MAVEN_HASHES_OK'
echo 'STOP: new reference build, re-audit hashes and qualifier; never treat as the accepted bytes automatically.'
