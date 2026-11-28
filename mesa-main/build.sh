#!/usr/bin/env bash
# 构建上游 Mesa main 的 PanVK（KPA / MT6785 当前默认驱动）。
#
# 与仓库根目录的 fork 源码树不同：这里不保存整棵 Mesa，只下载上游 main
# tarball 并叠加 patches/ 里的三个 Bifrost 补丁。产物与作者在 KPA 上验证
# 过的二进制逐字节一致（见 README）。
#
# 依赖（aarch64 Arch Linux ARM）：base-devel meson ninja python-mako
# python-yaml glslang vulkan-headers llvm clang libdrm expat zlib libxcb
# libxshmfence xorgproto wayland wayland-protocols libx11 libxrandr libxfixes
#
# 用法：./build.sh [force]
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MESA_URL="${MESA_URL:-https://gitlab.freedesktop.org/mesa/mesa/-/archive/main/mesa-main.tar.gz}"
# 2026-11-27 下载的 main tarball（VERSION 27.0.0-devel）。
MESA_SHA256="${MESA_SHA256:-d6843abdf15cd1b918693e35da6b2e51437f7031d7310654b9fbe15501451753}"
SRC="${SRC:-$ROOT/mesa-src}"
BUILD="${BUILD:-$SRC/build}"
OUT="${OUT:-$ROOT/out}"
CACHE="${CACHE:-$ROOT/mesa-main.tar.gz}"
PATCHES="${PATCHES:-$ROOT/patches}"

if [ -f "$OUT/libvulkan_panfrost.so" ] && [ "${1:-}" != "force" ]; then
    echo ">> 产物已存在：$OUT/libvulkan_panfrost.so（./build.sh force 重编）"
    exit 0
fi

if [ ! -f "$SRC/meson.build" ]; then
    if [ ! -f "$CACHE" ]; then
        echo ">> 下载 Mesa main"
        curl -4 -fL --retry 3 --max-time 3600 -o "$CACHE.part" "$MESA_URL"
        mv "$CACHE.part" "$CACHE"
    fi
    if [ -n "$MESA_SHA256" ] && command -v sha256sum >/dev/null; then
        echo "$MESA_SHA256  $CACHE" | sha256sum -c - || {
            echo "!! tarball sha256 不匹配。上游 main 已更新时请重新确认补丁是否仍然适用；" >&2
            echo "   确认后可用 MESA_SHA256= 跳过校验。" >&2
            exit 1
        }
    fi
    mkdir -p "$SRC"
    tar -xzf "$CACHE" -C "$SRC" --strip-components=1
fi

# meson 以当前目录为源码目录。
cd "$SRC"

# 先用反向 dry-run 判断补丁是否已应用，便于增量重建。
for p in "$PATCHES"/*.patch; do
    if patch -p1 -R --dry-run -s < "$p" >/dev/null 2>&1; then
        echo ">> 已应用：$(basename "$p")"
    else
        echo ">> 应用：$(basename "$p")"
        patch -p1 -N -s < "$p"
    fi
done

if [ ! -f "$BUILD/build.ninja" ]; then
    # 上次配置被中断时可能留下半成品目录。
    rm -rf "$BUILD"
    echo ">> meson setup"
    # 关键选项：
    #   platforms=wayland,x11   两个 WSI 都要（Steam 走 X11/Xwayland）
    #   display-info=disabled   否则依赖 libdisplay-info.so.3，
    #                           Steam 运行时里没有，loader 会找不到 GPU
    #   panfrost-rust=false     否则 meson 会去找 rustc
    meson setup "$BUILD" \
        --buildtype=release \
        -Dstrip=true \
        -Dllvm=enabled \
        -Dshared-llvm=enabled \
        -Dmesa-clc=enabled \
        -Dprecomp-compiler=enabled \
        -Dplatforms=wayland,x11 \
        -Dvulkan-drivers=panfrost \
        -Dgallium-drivers= \
        -Dglx=disabled \
        -Degl=disabled \
        -Dgles1=disabled \
        -Dgles2=disabled \
        -Dgbm=disabled \
        -Ddisplay-info=disabled \
        -Dvideo-codecs= \
        -Dpanfrost-rust=false \
        -Dgallium-rusticl=false \
        -Dvulkan-beta=false \
        -Db_ndebug=if-release
fi

echo ">> ninja"
ninja -C "$BUILD"

mkdir -p "$OUT"
cp -f "$BUILD/src/panfrost/vulkan/libvulkan_panfrost.so" "$OUT/"
cp -f "$ROOT/panfrost_icd.aarch64.json" "$OUT/"

echo ">> 完成：$OUT/libvulkan_panfrost.so"
ls -lh "$OUT/libvulkan_panfrost.so"
