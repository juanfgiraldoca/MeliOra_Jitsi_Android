#!/usr/bin/env bash
# A5-A6-PREP-01: resume the original SDK publication after a successful assembleRelease.
# Does NOT run clean, assembleRelease, npm ci, git or release-sdk.sh.
# No changes to original source files or the original kit. No global Maven publication.
set -euo pipefail
script_path=$(realpath -- "${BASH_SOURCE[0]}")
fail() { echo "STOP: $*" >&2; exit 1; }
[[ $# -eq 0 || ( $# -eq 1 && "$1" == --publish ) ]] || fail 'Usage: bash RESUME_ORIGINAL_PUBLISH_R1.sh [--publish]'
[[ $(uname -s) == Linux && $(uname -m) == x86_64 ]] || fail 'Linux x86_64 required'
lab="$HOME/meliora-a5-a6-prep-01"
src="$lab/source-original"
evidence="$lab/evidence"
repo="$lab/maven-original"
for d in "$lab" "$src" "$evidence" "$repo" "$lab/gradle-home" "$lab/android-sdk" "$lab/node"; do
  [[ -d "$d" && ! -L "$d" && $(realpath "$d") == "$(realpath "$HOME")${d#"$HOME"}" ]] || fail "Unexpected lab path: $d"
done
[[ $(realpath "$lab") != /mnt/* ]] || fail 'Use Linux filesystem'
[[ -z $(find "$repo" -mindepth 1 -print -quit) ]] || fail 'maven-original is not empty; preserve it and report contents'
[[ ! -e "$evidence/maven-original.sha256" && ! -L "$evidence/maven-original.sha256" ]] || fail 'Final Maven manifest already exists'
[[ $(cat "$evidence/source-commit.txt") == 1a308a6873098c038cf264f3d8f5378bb975601b ]] || fail 'Unexpected source commit'
grep -q '^BUILD SUCCESSFUL' "$evidence/gradle-assembleRelease.log" || fail 'Previous successful assembleRelease not recorded'
grep -q 'SDK publication absent' "$evidence/gradle-publish.log" || fail 'Expected original publication guard failure not recorded'
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export ANDROID_HOME="$lab/android-sdk" ANDROID_SDK_ROOT="$lab/android-sdk"
export GRADLE_USER_HOME="$lab/gradle-home" npm_config_cache="$lab/npm-cache"
export PATH="$lab/node/bin:$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
export MVN_REPO="file:$(realpath "$repo")" OVERRIDE_SDK_VERSION=13.1.1 LIBRE_BUILD=false
export MELIORA_EXPECTED_ANDROID_ROOT="$(realpath "$src/android")"
unset MVN_USER MVN_PASSWORD
[[ $(node --version) == v24.16.0 && $(npm --version) == 11.13.0 ]] || fail 'Unexpected Node/npm version'
"$JAVA_HOME/bin/java" -version 2>&1 | grep -Eq 'version "17[.\"]' || fail 'JDK17 required'
for p in platforms/android-35 build-tools/35.0.0 ndk/27.1.12297006 cmake/3.22.1; do
  [[ -d "$ANDROID_HOME/$p" ]] || fail "Missing SDK component $p"
done
cd "$src"
sha256sum -c "$evidence/upstream-inputs.sha256"
sha256sum --quiet -c "$evidence/source-tree.sha256"
[[ -f android/build/generated/autolinking/autolinking.json && -d node_modules ]] || fail 'Missing npm/autolinking outputs'
node --input-type=module -e "import fs from 'node:fs'; for (const [p,v] of [['react-native','0.85.2'],['react-native-webrtc','124.0.8'],['hermes-compiler','0.16.0']]) { const a=JSON.parse(fs.readFileSync('node_modules/'+p+'/package.json','utf8')).version;if(a!==v)throw Error(p+' '+a); }"
[[ -f android/sdk/build/outputs/aar/sdk-release.aar && ! -L android/sdk/build/outputs/aar/sdk-release.aar ]] || fail 'Previous SDK AAR missing'
python3 - android/sdk/build/outputs/aar/sdk-release.aar <<'PY'
import sys,zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    if z.testzip() is not None: raise SystemExit('Invalid compiled AAR')
    required={'AndroidManifest.xml','classes.jar','assets/index.android.bundle','jni/arm64-v8a/libjitsisdkmodules.so'}
    if not required.issubset(z.namelist()): raise SystemExit('Incomplete compiled AAR')
print('PREVIOUS_SDK_AAR_OK')
PY
printf 'PLAN: reuse compiled original SDK; publish only to %s\n' "$repo"
printf 'PLAN: original source and lockfile hashes verified; previous successful build log and AAR present\n'
printf 'PLAN: require main SDK and bridge publication; reject publication in included builds, remote repositories and global Maven local\n'
if [[ $# -eq 0 ]]; then
  echo 'PLAN OK. Run again with --publish.'
  exit 0
fi
attempt=$(mktemp -d "$evidence/publish-r1.XXXXXXXX")
echo "PUBLISH_EVIDENCE=$attempt"
sha256sum "$script_path" > "$attempt/resume-script.sha256"
sha256sum android/sdk/build/outputs/aar/sdk-release.aar > "$attempt/sdk-before.sha256"
guard="$attempt/publish_local_only_R1.init.gradle"
cat > "$guard" <<'GROOVY'
import org.gradle.api.publish.maven.tasks.PublishToMavenRepository
import org.gradle.api.publish.maven.tasks.PublishToMavenLocal

// The original guard required :sdk even in the included RN plugin build.
// Require it only in the expected top-level build; never permit publication
// from an included build. Every Maven destination must be the lab repository.
def currentBuild = gradle
currentBuild.taskGraph.whenReady { graph ->
    def uri = new URI(System.getenv('MVN_REPO'))
    if (uri.scheme != 'file') throw new GradleException('Only file: repository permitted')
    def expected = new File(uri).canonicalFile
    def expectedRoot = new File(System.getenv('MELIORA_EXPECTED_ANDROID_ROOT')).canonicalFile
    def actualRoot = currentBuild.rootProject.projectDir.canonicalFile
    def tasks = graph.allTasks.findAll { it instanceof PublishToMavenRepository }
    graph.allTasks.each { t ->
        if (t instanceof PublishToMavenLocal) throw new GradleException('Global mavenLocal prohibited: ' + t.path)
        if (t instanceof PublishToMavenRepository) {
            def u = t.repository.url
            if (u.scheme != 'file' || new File(u).canonicalFile != expected)
                throw new GradleException('Non-lab Maven publication prohibited: ' + t.path)
            if (t.project.rootProject.projectDir.canonicalFile != expectedRoot)
                throw new GradleException('Publication outside expected build prohibited: ' + t.path)
        }
    }
    if (currentBuild.parent != null) {
        if (!tasks.isEmpty()) throw new GradleException('Included-build publication prohibited: ' + actualRoot)
        println 'PUBLISH_GUARD_INCLUDED_OK root=' + actualRoot + ' tasks=' + graph.allTasks.size()
        return
    }
    if (actualRoot != expectedRoot) throw new GradleException('Unexpected top-level build: ' + actualRoot)
    def sdk = tasks.findAll { t -> t.project.path == ':sdk' && t.publication.groupId == 'org.jitsi.react' && t.publication.artifactId == 'jitsi-meet-sdk' && t.publication.version == '13.1.1' }
    if (sdk.size() != 1) throw new GradleException('Expected one SDK 13.1.1 publication; found ' + sdk.size())
    if (!tasks.any { t -> t.project.path == ':react-native-webrtc' && t.publication.groupId == 'com.facebook.react' && t.publication.artifactId == 'react-native-webrtc' && t.publication.version.startsWith('124.0.8-jitsi-') })
        throw new GradleException('Expected RN WebRTC bridge publication absent')
    tasks.each { t -> println 'PUBLISH_LOCAL_TASK ' + t.path + ' ' + t.publication.groupId + ':' + t.publication.artifactId + ':' + t.publication.version + ' -> ' + t.repository.url }
    println 'PUBLISH_GUARD_ROOT_OK publications=' + tasks.size() + ' root=' + actualRoot
}
GROOVY
sha256sum "$guard" > "$attempt/guard.sha256"
cd "$src/android"
# Configuration cache disabled so guard executes on both task graphs.
# Dry run verifies destination and publication presence before real publication.
./gradlew --no-daemon --no-configuration-cache --console=plain -I "$guard" publish --dry-run 2>&1 | tee "$attempt/gradle-publish-plan.log"
grep -q '^PUBLISH_GUARD_ROOT_OK ' "$attempt/gradle-publish-plan.log" || fail 'No validated top-level publication plan'
[[ -z $(find "$repo" -mindepth 1 -print -quit) ]] || fail 'Maven output changed during dry run'
./gradlew --no-daemon --no-configuration-cache --console=plain -I "$guard" publish 2>&1 | tee "$attempt/gradle-publish.log"
grep -q '^PUBLISH_GUARD_ROOT_OK ' "$attempt/gradle-publish.log" || fail 'Missing validated top-level publication'
cd "$src"
sha256sum -c "$evidence/upstream-inputs.sha256"
sha256sum --quiet -c "$evidence/source-tree.sha256"
python3 - "$repo" "$src/android/sdk/build/outputs/aar/sdk-release.aar" <<'PY' | tee "$attempt/artifact-verification.txt"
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
PY
sha256sum android/sdk/build/outputs/aar/sdk-release.aar > "$attempt/sdk-after.sha256"
# An incremental task may regenerate the AAR. Record this, do not confuse with a remote mismatch.
if cmp -s "$attempt/sdk-before.sha256" "$attempt/sdk-after.sha256"; then
  echo 'PREVIOUS_AAR_UNCHANGED' | tee -a "$attempt/artifact-verification.txt"
else
  echo 'PREVIOUS_AAR_REGENERATED_DURING_PUBLISH' | tee -a "$attempt/artifact-verification.txt"
fi
[[ -z $(find "$repo" -type l -print -quit) ]] || fail 'Unexpected symlink in published repository'
(cd "$repo" && find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$attempt/maven-original.sha256"
(cd "$repo" && sha256sum --quiet -c "$attempt/maven-original.sha256")
# Do not overwrite an existing final manifest.
(set -o noclobber; cat "$attempt/maven-original.sha256" > "$evidence/maven-original.sha256")
echo "ORIGINAL_BUILD_OK=$repo"
echo 'MAVEN_HASHES_OK'
echo "PUBLISH_EVIDENCE=$attempt"
echo 'STOP. Do not configure MeliOra to use this repository.'
