#!/usr/bin/env bash
set -euo pipefail

# 用法: scripts/build_kernels.sh <输出 bin 目录>
OUT_DIR="${1:?请指定输出 bin 目录}"
mkdir -p "${OUT_DIR}" third_party

N2N_V26_REPO="${N2N_V26_REPO:-https://github.com/sinnerliu/n2n6.git}"
N2N_V26_REF="${N2N_V26_REF:-lucktu_2.3_7.8}"
N2N_V2_REPO="${N2N_V2_REPO:-https://github.com/lucktu/cnn2n.git}"
N2N_V2_REF="${N2N_V2_REF:-v2.8.2_r558_7e32ff0}"

build_one() {
  local name="$1"
  local repo="$2"
  local ref="$3"
  local src="third_party/${name}"
  local build="third_party/build_${name}"

  if [ ! -d "${src}" ]; then
    git clone --depth 1 --branch "${ref}" "${repo}" "${src}"
  fi

  local out_bin="${OUT_DIR}/edge_${name}"
  if [ -f "${src}/CMakeLists.txt" ]; then
    echo "==> 使用 CMake 构建 ${name} (${ref})"
    cmake -S "${src}" -B "${build}" \
      -DCMAKE_BUILD_TYPE=Release \
      -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
      -DN2N_OPTION_USE_OPENSSL=OFF \
      -DN2N_OPTION_USE_ZSTD=OFF
    cmake --build "${build}" --target edge -j
    local found
    found="$(find "${build}" -maxdepth 3 -type f -name edge | head -n 1 || true)"
    if [ -n "${found}" ]; then
      cp "${found}" "${out_bin}"
      chmod +x "${out_bin}"
      echo "==> 已产出 ${out_bin}"
      return 0
    fi
  fi

  if [ -f "${src}/Makefile" ]; then
    echo "==> 使用 Makefile 构建 ${name} (${ref})"
    make -C "${src}" -j edge
    local found
    found="$(find "${src}" -maxdepth 3 -type f -name edge | head -n 1 || true)"
    if [ -n "${found}" ]; then
      cp "${found}" "${out_bin}"
      chmod +x "${out_bin}"
      echo "==> 已产出 ${out_bin}"
      return 0
    fi
  fi

  echo "错误: 未能构建 ${name} 的 edge 二进制" >&2
  return 1
}

build_one "v26" "${N2N_V26_REPO}" "${N2N_V26_REF}"
build_one "v2" "${N2N_V2_REPO}" "${N2N_V2_REF}"
ls -lh "${OUT_DIR}"
