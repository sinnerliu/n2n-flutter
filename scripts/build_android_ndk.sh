#!/usr/bin/env bash
set -euo pipefail

OUT_JNI_DIR="${1:-android/app/src/main/jniLibs}"
N2N_V26_REPO="${N2N_V26_REPO:-https://github.com/sinnerliu/n2n6.git}"
N2N_V26_REF="${N2N_V26_REF:-lucktu_2.3_7.8}"
N2N_V2_REPO="${N2N_V2_REPO:-https://github.com/lucktu/cnn2n.git}"
N2N_V2_REF="${N2N_V2_REF:-v2.8.2_r558_7e32ff0}"

mkdir -p third_party "${OUT_JNI_DIR}"
[ -d third_party/v26 ] || git clone --depth 1 --branch "${N2N_V26_REF}" "${N2N_V26_REPO}" third_party/v26
[ -d third_party/v2 ]  || git clone --depth 1 --branch "${N2N_V2_REF}" "${N2N_V2_REPO}" third_party/v2

# 查找 GitHub Actions 预装的 Android NDK
SDK_ROOT="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
NDK_DIR=""
if [ -n "${ANDROID_NDK_HOME:-}" ] && [ -d "${ANDROID_NDK_HOME}" ]; then
  NDK_DIR="${ANDROID_NDK_HOME}"
elif [ -n "${SDK_ROOT}" ] && [ -d "${SDK_ROOT}/ndk" ]; then
  NDK_DIR="$(ls -1d "${SDK_ROOT}/ndk/"* | sort -V | tail -n 1)"
fi

if [ -z "${NDK_DIR}" ]; then
  echo "未检测到 Android NDK，跳过 .so 构建" >&2
  exit 1
fi
echo "==> 使用 Android NDK: ${NDK_DIR}"

TOOLCHAIN="${NDK_DIR}/build/cmake/android.toolchain.cmake"
V26_ABS="$(cd third_party/v26 && pwd)"
V2_ABS="$(cd third_party/v2 && pwd)"

for ABI in arm64-v8a armeabi-v7a; do
  echo "==> 编译 Android ${ABI} 双内核..."
  BLD="third_party/build_android_${ABI}"
  cmake -S native/android/cpp -B "${BLD}" \
    -DCMAKE_TOOLCHAIN_FILE="${TOOLCHAIN}" \
    -DANDROID_ABI="${ABI}" \
    -DANDROID_PLATFORM=android-24 \
    -DCMAKE_BUILD_TYPE=Release \
    -DN2N_V26_SRC="${V26_ABS}" \
    -DN2N_V2_SRC="${V2_ABS}"
  cmake --build "${BLD}" -j
  mkdir -p "${OUT_JNI_DIR}/${ABI}"
  cp "${BLD}/libn2n_v26.so" "${OUT_JNI_DIR}/${ABI}/"
  cp "${BLD}/libn2n_v2.so" "${OUT_JNI_DIR}/${ABI}/"
  ls -lh "${OUT_JNI_DIR}/${ABI}"
done
