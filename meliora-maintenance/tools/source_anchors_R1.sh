#!/usr/bin/env bash
# MAINT inventory: original source_anchors.sh had obsolete ReactInstanceManagerHolder.
set -euo pipefail
lab="${1:-$HOME/meliora-a5-a6-prep-01}"
cd "$lab/source-original"
sha256sum --quiet -c "$lab/evidence/source-tree.sha256"
for f in react/features/toolbox/components/native/ToggleCameraButton.ts react/features/base/media/actions.ts react/features/base/tracks/middleware.any.ts react/features/base/tracks/middleware.native.ts react/features/base/tracks/actions.any.ts android/sdk/src/main/java/org/jitsi/meet/sdk/ReactHostHolder.java node_modules/react-native-webrtc/android/src/main/java/com/oney/WebRTCModule/{WebRTCModule,GetUserMediaImpl,CameraCaptureController,AbstractVideoCaptureController,WebRTCModuleOptions}.java node_modules/react-native-webrtc/src/MediaStreamTrack.ts node_modules/lib-jitsi-meet/dist/esm/modules/RTC/JitsiLocalTrack.js; do
  printf '\n--- %s ---\n' "$f"; sha256sum "$f"
  grep -nE 'ToggleCameraButton|toggleCameraFacingMode|TOGGLE_CAMERA_FACING_MODE|replaceLocalTrack|replaceTrack|_switchCamera|getReactNativePackages|setMuted\(|mediaStreamTrackApplyConstraints|createVideoTrack|createVideoSource|createVideoCapturer|applyConstraints|switchCamera|CapturerObserver|startCapture|stopCapture|dispose\(' "$f" || true
done
printf '\n--- lock and patches ---\n';sha256sum package-lock.json node_modules/react-native-webrtc/package.json
find patches -maxdepth 1 -type f -name '*.patch' -print0 | sort -z | xargs -0 -r sha256sum
