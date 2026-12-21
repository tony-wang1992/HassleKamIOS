<p align="center">
  <img src="docs/assets/readme-hero.png" alt="Hassle Kam. 8.0 Noel CN · iOS 原生版" width="100%">
</p>

<h1 align="center">Hassle Kam. 8.0 Noel CN · iOS 原生版</h1>

<p align="center">
  <strong>把一台哈苏风格的专业相机，装进你的 iPhone。</strong><br>
  <sub>XPAN 65:24 宽幅 · X2D II 双画幅 · LUNA.4I AI HDR · LUNA.FR 构图助手 · 19 款胶片色彩 · 3D LUT · 11 款官方图标 · 6 款桌面小部件</sub>
</p>

<p align="center">
  <a href="https://github.com/tony-wang1992/HassleKamIOS/releases/latest">
    <img src="https://img.shields.io/badge/Release-v1.0.2%20(Build%2078)-ff6a00?style=for-the-badge" alt="Release v1.0.2">
  </a>
  <a href="https://tony-wang1992.github.io/HassleKamIOS/">
    <img src="https://img.shields.io/badge/%E5%9C%A8%E7%BA%BF%E9%A2%84%E8%A7%88-GitHub%20Pages-f4cf8d?style=for-the-badge&logoColor=090909" alt="在线网页预览">
  </a>
  <img src="https://img.shields.io/badge/iOS-16.0%2B%20ARM64-000000?style=for-the-badge&logo=apple" alt="iOS 16.0+">
  <img src="https://img.shields.io/badge/Swift-5.9%20%7C%20Metal%20%7C%20WidgetKit-f05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 5.9">
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-2ea44f?style=for-the-badge" alt="MIT License">
  </a>
</p>

<p align="center">
  <a href="https://tony-wang1992.github.io/HassleKamIOS/"><strong>🌐 在线交互预览网页 →</strong></a>
  &nbsp;&nbsp;·&nbsp;&nbsp;
  <a href="https://github.com/tony-wang1992/HassleKamIOS/releases/download/v1.0.2/HassleKamIOS-1.0.2.ipa"><strong>📲 直接下载 IPA（20.83 MB）→</strong></a>
  &nbsp;&nbsp;·&nbsp;&nbsp;
  <a href="https://github.com/Bai-2008/Hassle-Kam-CN"><strong>🤖 安卓原版（Bai-2008/Hassle-Kam-CN）→</strong></a>
</p>

---

## ✨ 项目简介

**HassleKamIOS** 是基于开源安卓项目 [Bai-2008/Hassle-Kam-CN](https://github.com/Bai-2008/Hassle-Kam-CN)（原作者 [Yume. System / Đỗ Đạt](https://github.com/minhdat5122010-dev/XPAN-MODE.)）完整重构的 **纯原生 iOS 16+ 相机应用**，使用 **SwiftUI + AVFoundation + Core Image + Metal + Vision + WidgetKit** 双目标架构编写，**零第三方依赖**。

## 🚀 核心特性一览

- **双机身 · 双气质**：一键切换极简 **XPAN（65:24 宽幅电影画幅，带胶片负片快门闪动）** 与沉稳 **X2D II（4:3 / 16:9 双画幅、苔绿 / 曜石黑机身、镜头切换模糊转场）**。
- **横屏拍摄与三栏式专业界面**：支持跟随手机自动旋转左右横屏与工具栏一键横竖屏切换（即使系统开启竖排方向锁定也可一键进入横屏）；横屏切换为左侧工具条 + 居中大取景器（悬浮滑杆）+ 右侧拇指快门区，并适配全 9 模式方向感知裁切、点击对焦、60 Hz 水平仪及启动页 / 图库 / 预览页横屏布局。
- **LUNA.4I AI HDR 影像引擎**：常驻多层次高光保护、暗部提亮与阴影降噪，强光灯泡、白底文字与深邃暗部层次兼得。
- **LUNA.FR 实时构图助手（Apple Vision）**：实时识别人脸、人物与视觉显著主体，给出机位微调提示与色彩推荐（人像优先推荐 `vivo 蔡司`）。
- **60 FPS 光学光圈星芒**：`f/1.48` – `f/4.0` 四档模拟，实时渲染 6 / 8 / 12 道光学星芒与微光晕染。
- **AI 音量按键**：音量加循环切换光圈星芒，音量减触发拍照（可在设置中关闭）。
- **19 款内置色彩风格 + 自定义 3D LUT**：哈苏电影、鲜艳、真实色彩、原图、自然、人像、风光、XPAN 正片、黄金时刻、黑白、富士胶片、徕卡 M9、vivo 蔡司、vivo 胶片、Portra 400、Ektar 100、Velvia 50、Tri-X 400、CineStill 800T；支持单次批量导入最多 10 个 `.cube` 文件并持久化管理。
- **10 款相框水印（4 大类别）**：无相框、哈苏经典白框、XPAN 电影黑框（带 35mm 齿孔）、专业参数条、LUNA.4I 标志，以及 5 款圣诞限定相框（圣诞彩晕、冬日落雪、松枝红果、北欧红韵、星芒金夜）；成片预览页支持无损换框重新导出。
- **默认 App 内存储 & 图库编辑管理**：拍摄照片默认仅保存在 App 沙盒内，不主动写入系统相册；可在「相机设置 → 照片存储」切换为「App 内存储」或「本机相册」，左下角常驻图库入口支持多选/单张删除（含系统相册直接删除）、10 款相框无损切换与手动导出。
- **仪式感与机械音效**：首次安装专属 11 款图标引导页（后续在设置内更改）、每次冷启动自动播放 `X2D II` 金属光影开机动画（长按快门或设置内可重播）、5 组合成机械 WAV 音效与触感震动反馈。

## 🧭 9 大拍摄模式

| 模式 | 说明 | iOS 实现 |
| :--- | :--- | :--- |
| **普通 · LUNA.4I** | 日常全场景拍摄，自动平衡高光、降噪与色彩 | AVFoundation + Core Image HDR |
| **HQ** | 多帧降噪合成，画质更纯净、细节更扎实 | 多帧采集 + Metal 均值融合锐化 |
| **HQ RAW** | 高质量成片之外同步保存 DNG 原始数据 | `AVCapturePhotoOutput` RAW/ProRAW |
| **UP** | LUNA Zoom SR 超高像素输出 | Lanczos 高分放大 + 内存安全上限 |
| **快速** | 优先响应速度，按下即拍 | ISP `.speed` 低延迟管线 |
| **夜景 ART** | 长曝光光轨 / 弱光合成，实时进度环 | `CILightenBlendMode` / 均值累积 |
| **Live Art** | 拍摄附带约 3 秒动态视频（支持全套相框） | `AVAssetWriter` H.264 3s 录制 |
| **双重曝光** | 两次快门叠进同一画面，取景器实时叠影 | 滤色 / 柔光 / 正片叠底混合 |
| **XPAN 全景** | 陀螺仪引导水平扫拍，拼接超宽幅 65:24 全景 | CoreMotion + 横向切片拼接 |

## 🎄 11 款官方应用图标

首次安装进入 App 时可挑选专属图标，后续在「相机设置」内随时切换（全部裁切为纯 RGB 无透明通道 `1024×1024` 图标）：

<p align="center">
  <img src="docs/assets/readme-icons-grid.png" alt="11 款官方应用图标" width="100%">
</p>

## 🧩 6 款 iOS 桌面小部件（WidgetKit）

返回主屏幕长按空白处 → 点击左上角 **`+`** → 搜索 **`Hassle Kam`** 即可添加：

<p align="center">
  <img src="docs/assets/readme-widgets-preview.png" alt="6 款 WidgetKit 桌面小部件" width="100%">
</p>

| 小部件 | 主题 | 功能 | Deep Link |
| :--- | :---: | :--- | :--- |
| **XPAN 胶片条** | 深色 / 浅色 | 展示最近一张 65:24 作品与 EXIF 参数 | `hasslekam://launch?body=xpan&mode=normal` |
| **模式快捷栏** | 深色 / 浅色 | 一键直达 XPAN / X2D II / PANO / NIGHT | `hasslekam://launch?body=...&mode=...` |
| **快门拨盘** | 深色 / 浅色 | 机械拨盘展示与常用胶片色彩快速启动 | `hasslekam://launch?preset=...` |

---

## 📲 下载与安装 IPA

<p align="center">
  <a href="https://github.com/tony-wang1992/HassleKamIOS/releases/download/v1.0.2/HassleKamIOS-1.0.2.ipa">
    <img src="https://img.shields.io/badge/%E4%B8%8B%E8%BD%BD-HassleKamIOS--1.0.2.ipa-2ea44f?style=for-the-badge" alt="下载 IPA">
  </a>
</p>

| 项目 | 信息 |
| :--- | :--- |
| **版本号** | `v1.0.2 (Build 78)` · Tag [`v1.0.2`](https://github.com/tony-wang1992/HassleKamIOS/releases/tag/v1.0.2) |
| **安装包** | `HassleKamIOS-1.0.2.ipa`（`20.83 MB` / `21,841,161` bytes） |
| **Bundle ID** | 主程序 `com.hasslekam.ios` · 小部件 `com.hasslekam.ios.widgets` |
| **系统要求** | iOS 16.0+（ARM64 iPhone 真机） |
| **SHA-256** | `4c77aceb75defd3c3c33c13c183b1dae9297d1e73a12bddf9f6112e35cb0da20` |
| **校验文件** | [`SHA256SUMS.txt`](SHA256SUMS.txt) |

- **下载线路**：[GitHub 原链](https://github.com/tony-wang1992/HassleKamIOS/releases/download/v1.0.2/HassleKamIOS-1.0.2.ipa) · [镜像加速（gh-proxy.com）](https://gh-proxy.com/https://github.com/tony-wang1992/HassleKamIOS/releases/download/v1.0.2/HassleKamIOS-1.0.2.ipa) · [备用镜像（gh-proxy.org）](https://gh-proxy.org/https://github.com/tony-wang1992/HassleKamIOS/releases/download/v1.0.2/HassleKamIOS-1.0.2.ipa)

### 安装方式

1. **Sideloadly（Windows / macOS 推荐）**：连接 iPhone → 拖入 `.ipa` → 输入 Apple ID → 点击 `Start` 安装 → 在手机「设置 → 通用 → VPN 与设备管理」中信任证书。
2. **TrollStore（巨魔商店）**：下载 `.ipa` 后用 TrollStore 直接永久安装，无 7 天续签限制，完整支持 App Group 小部件实时同步。
3. **AltStore / SideStore**：导入 `.ipa` 至 `My Apps` 安装并自动续签。

> **提示**：免费 Apple ID 自签时 iOS 会限制主 App 与小部件的 App Group 共享目录（代码已内置安全回退，不会闪退）；使用 TrollStore 或付费开发者证书可获得完整的小部件照片与 EXIF 实时同步能力。

---

## 🛠️ 源码架构与构建

```text
HassleKamIOS/
├── project.yml                         # XcodeGen 双目标配置（App + WidgetKit）
├── .github/workflows/build-ipa.yml     # macOS-15 云端编译未签名 ARM64 IPA
├── Sources/
│   ├── Shared/                         # 主程序与小部件共享模型与 App Group 存储
│   │   ├── SharedModels.swift
│   │   └── SharedStore.swift
│   ├── App/
│   │   ├── HassleKamApp.swift          # 入口、Deep Link 路由、启动动画容器
│   │   ├── Engine/                     # 相机、Metal 滤镜、Vision AI、LUT、音效、音量键
│   │   └── Views/                      # SwiftUI 主界面、设置页、预览页、飘雪与开机动画
│   └── Widgets/
│       └── HassleKamWidgets.swift      # 6 款 WidgetKit 桌面小部件
├── Resources/
│   ├── Assets.xcassets/                # 11 套 1024×1024 AppIcon + 11 套圆角预览图
│   ├── Sounds/                         # 5 组合成机械 WAV 音效
│   ├── HassleKamIOS.entitlements
│   └── HassleKamWidgets.entitlements
├── docs/                               # GitHub Pages 在线交互预览网站
└── scripts/                            # 图标、音效与文档视觉资源生成脚本
```

### 本地编译（Mac + Xcode 15+）

```bash
git clone https://github.com/tony-wang1992/HassleKamIOS.git
cd HassleKamIOS
brew install xcodegen
xcodegen generate
open HassleKamIOS.xcodeproj
```

### 云端自动编译（Windows / 无 Mac）

Fork 本仓库后推送 Swift 或资源改动至 `main` 分支，GitHub Actions（`macos-15`）会自动编译并在 **Actions → Artifacts** 输出 `HassleKamIOS-1.0.2.ipa`。更多说明见 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [CHANGELOG.md](CHANGELOG.md)。

---

## 🙏 致谢、开源协议与免责声明

- **原作者 / 原始设计**：Yume. System · Đỗ Đạt（[minhdat5122010-dev/XPAN-MODE.](https://github.com/minhdat5122010-dev/XPAN-MODE.)）
- **中文本地化参考**：[Bai-2008/Hassle-Kam-CN](https://github.com/Bai-2008/Hassle-Kam-CN)
- **开源协议**：本项目 iOS 重构源码采用 [MIT License](LICENSE) 开源。
- **免责声明**：`Hasselblad`、`XPAN`、`X2D` 等名称与相关标识归各自权利人所有。本应用是非官方开源个人项目，不隶属于 Hasselblad 或任何影像品牌；展示样张均来自上游项目公开素材。

<p align="center"><sub>如果这个项目对你有帮助，欢迎点一个 Star ⭐ 支持持续更新。</sub></p>
