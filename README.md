# HassleKamIOS — 哈苏风格 iOS 原生相机

面向 iPhone（iOS 16+）的纯原生 SwiftUI + AVFoundation + Core Image + Metal 相机工程，零第三方依赖，复刻哈苏 X2D II / XPAN 拍摄体验。

## 已实现功能

- **双机身画幅**：一键切换 **X2D II（4:3）** 与 **XPAN（65:24 宽幅电影画幅）**，取景器实时遮罩 + 输出精准裁切。
- **实时 Metal 滤镜与自定义 3D LUT**：
  - 内置 6 套预设：HNCS 自然、XPAN 黑白、Portra 胶片、800T 夜景、经典负片、高反差黑白。
  - 支持直接导入任意 `.cube` 3D LUT 文件（最高 64³），支持实时取景预览与 0~100% 滤镜强度调节。
- **专业手动参数**：支持 EV 曝光补偿、手动 ISO、手动快门速度、手动色温（2500K–8500K）、手动对焦（MF）与点击测光对焦，随时一键复位 `AUTO`。
- **多摄镜头切换**：自动探测当前 iPhone 物理镜头（13mm 超广角 / 24mm 主摄 / 48mm 2× / 77mm 长焦）。
- **三种拍摄模式**：标准拍摄、**双重曝光**（第 1 张锁定后取景器实时叠影构图，拍第 2 张自动合成）、**RAW**（同时保存 RAW/DNG 与成品图）。
- **哈苏风格相框水印**：支持无相框、哈苏经典白框、XPAN 电影黑框，自动写入焦段、光圈、快门、ISO 与色彩预设。
- **辅助构图**：三分线网格 + 60Hz 陀螺仪实时水平仪（水平时变橙提示）。

---

## 如何打包成 iPhone 可安装的 `.ipa`

### 方式一：没有 Mac（推荐，用 GitHub Actions 云端免费编译）

1. 在 GitHub 新建一个仓库（公开或私有均可），把本压缩包解压后的全部文件上传到仓库根目录（包含 `.github/workflows/build-ipa.yml`）。
2. 打开仓库顶部的 **Actions** 页面，等待 `Build Unsigned iOS IPA` 工作流自动运行完成（约 2–3 分钟）。
3. 在运行结果底部的 **Artifacts** 中下载 `HassleKamIOS-unsigned-ipa`，解压即得到 `HassleKamIOS-unsigned.ipa`。
4. 在 Windows 上使用 **Sideloadly**、**AltStore / SideStore**（Apple ID 自签）或 **TrollStore**（巨魔设备直装）安装到 iPhone。

### 方式二：有 Mac 本地编译

```bash
brew install xcodegen
xcodegen generate
open HassleKamIOS.xcodeproj
```

在 Xcode 中选择 `HassleKamIOS` Target -> `Signing & Capabilities` 选择你的 Apple ID / Team，连接 iPhone 直接 `Cmd + R` 运行，或通过 `Product -> Archive` 导出 `.ipa`。
