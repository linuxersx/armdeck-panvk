# mesa-main：上游 Mesa main + Bifrost 补丁

KPA（MT6785 / Mali-G76）从 2026-11-28 起默认使用的 PanVK 构建方式。

与仓库根目录的旧方案（JimVulkan/mali-panvk fork 的完整源码树）相比，这里
直接取**上游 Mesa main**（27.0.0-devel）覆盖三个补丁，不需要 fork 的裁剪，
也更容易跟上上游。

## 补丁

```text
0001  v7 启用 robustness2 / nullDescriptor，并去掉
      PAN_I_WANT_A_BROKEN_VULKAN_DRIVER 门槛
0002  WSI 不暴露显式 dma-buf modifier（先只走线性）
0003  Wayland WSI 单 GPU 场景 same_gpu = true
```

每个补丁头部有中文说明。

## 构建

```sh
./mesa-main/build.sh          # 已有产物则跳过
./mesa-main/build.sh force    # 重新编译
```

脚本会下载并校验 `mesa-main.tar.gz`（默认 sha256
`d6843abdf15cd1b918693e35da6b2e51437f7031d7310654b9fbe15501451753`）。
上游 main 更新后校验会失败，提醒重新确认补丁；确认后可传 `MESA_SHA256=`
跳过。

关键 meson 选项：

```text
-Dplatforms=wayland,x11        # Steam 走 X11/Xwayland，两个 WSI 都要
-Dvulkan-drivers=panfrost
-Dgallium-drivers=
-Ddisplay-info=disabled        # 否则依赖 libdisplay-info.so.3，Steam 运行时没有
-Dpanfrost-rust=false          # 否则 meson 会去找 rustc
```

## 产物

```text
out/libvulkan_panfrost.so
  md5    b7ca6f3541de3c3517253db2fa1b1340
  sha256 bcf6e3e2bdb48a78b9b2e7a66afecb63ae0db61b8af1a807a2f5048b94d7ce89
  14725560 字节
out/panfrost_icd.aarch64.json   # api_version 1.3.0
```

同一份 tarball + 补丁 + 上面选项从零重编，产物与作者在 KPA 上验证过的
二进制**逐字节一致**（`cmp -l` 0 行差异），所以这套补丁是可信的。

安装位置：

```text
/usr/lib/libvulkan_panfrost.so
/usr/share/vulkan/icd.d/panfrost_icd.aarch64.json
```

只替换 panfrost 的 Vulkan ICD，高通机型仍走 Turnip/freedreno，不受影响。

## 验证记录（KPA）

- `vkcube`（Wayland / xcb）0 次 GPU page fault；
- 真实 Steam 会话（gamescope + steam + 7 个 webhelper）0 次新 fault；
- 去掉 `--steam` 起不来的真因不是 WSI/DRM，而是
  `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER` 门槛（补丁 0001）；
- `gamescope` 的 60fps/合成问题另见 armdeck 项目内的 gamescope 补丁，
  与本驱动无关。
