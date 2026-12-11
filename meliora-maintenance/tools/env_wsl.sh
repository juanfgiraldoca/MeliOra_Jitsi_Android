#!/usr/bin/env bash
# Source explicitly in a WSL terminal: source /absolute/path/tools/env_wsl.sh
# No persistent edits, no npm, no build. Default exact lab; optional LAB path argument.
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then echo 'Source this file, do not execute: source /path/env_wsl.sh'; exit 2; fi
if [[ $(uname -s) != Linux || $(uname -m) != x86_64 || -z "${WSL_DISTRO_NAME:-}" ]]; then echo 'STOP: expected WSL x86_64'; return 2; fi
export LAB="${1:-$HOME/meliora-a5-a6-prep-01}"
if [[ ! -d "$LAB" || -L "$LAB" || $(realpath "$LAB") == /mnt/* ]]; then echo 'STOP: unexpected lab path'; return 2; fi
export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
export ANDROID_HOME="$LAB/android-sdk" ANDROID_SDK_ROOT="$LAB/android-sdk"
export GRADLE_USER_HOME="$LAB/gradle-home" npm_config_cache="$LAB/npm-cache"
export PATH="$LAB/node/bin:$JAVA_HOME/bin:$ANDROID_HOME/cmdline-tools/latest/bin:$ANDROID_HOME/platform-tools:$PATH"
if [[ $(node --version) != v24.16.0 || $(npm --version) != 11.13.0 ]]; then echo 'STOP: unexpected Node/npm'; return 2; fi
printf 'ENV_WSL_OK=%s\n' "$LAB"
