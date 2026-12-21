# HassleKamIOS — Hassle Kam 8.0 Noel CN（iOS 原生重构版）

基于 [Bai-2008/Hassle-Kam-CN](https://github.com/Bai-2008/Hassle-Kam-CN)（原作者 Yume. System / Đỗ Đạt）完整重构的 **iOS 16+ 原生 SwiftUI + AVFoundation + Core Image + Metal + Vision + WidgetKit** 专业相机工程，零第三方依赖。

## 完整复刻功能清单（8.0 Noel CN）

- **11 款官方应用图标**：默认图标 + 10 款 Noel 限定图标（圣诞帽、落雪、松枝、暖灯、北欧红、雪花、围巾、驯鹿、冰霜、月桂），启动引导页与设置页均可一键切换。
- **双机身 · 双气质**：**XPAN（65:24 原生宽幅电影画幅）** 与 **X2D II（4:3 / 16:9，苔绿 / 曜石黑机身）** 一键切换，带胶片负片快门闪动与镜头切换模糊转场。
- **9 大拍摄模式**：普通（LUNA.4I）、HQ（多帧降噪合成）、HQ RAW（DNG + 成品图）、UP（LUNA Zoom SR 超高像素）、快速拍摄（低延迟 ISP）、夜景 ART（光轨 / 弱光合成）、Live Art（3s 动态视频 + 全套相框）、双重曝光（滤色 / 柔光 / 正片叠底实时叠影）、XPAN 全景（陀螺仪引导扫拍拼接）。
- **LUNA.4I AI HDR & LUNA.FR 实时构图助手**：常驻高光抑制 + 暗部提亮降噪；基于 Vision 的主体识别、构图建议与 AI 色彩推荐（人像优先推荐 `vivo 蔡司`）。
- **光学光圈星芒（60 FPS）**：`f/1.48` – `f/4.0` 四档模拟，6 / 8 / 12 道光学星芒实时跟随。
- **AI 音量按键**：音量加切换光圈星芒，音量减触发快门拍照（可在设置中开关）。
- **19 款内置色彩风格 + 自定义 3D LUT**：哈苏电影、鲜艳、真实色彩、原图、自然、人像、风光、XPAN 正片、黄金时刻、黑白、富士胶片、徕卡 M9、vivo 蔡司、vivo 胶片、Portra 400、Ektar 100、Velvia 50、Tri-X 400、CineStill 800T；支持单次最多导入 10 个 `.cube` 3D LUT 文件并持久化管理。
- **10 款相框水印（4 大类别）**：无相框、哈苏经典白框、XPAN 电影黑框（带齿孔）、专业参数条、LUNA.4I 标志，以及 5 款圣诞限定相框（圣诞彩晕、冬日落雪、松枝红果、北欧红韵、星芒金夜）；成片预览页支持无损换框与 Live Art 视频播放。
- **6 款桌面小部件（WidgetKit）**：XPAN 胶片条（深色 / 浅色）、快捷栏 XPAN / X2D II / PANO / NIGHT（深色 / 浅色）、快门拨盘色彩直达（深色 / 浅色）。
- **仪式感与音效**：8.0 Noel 互动飘雪启动动画、长按快门触发 X2D II 金属光影开机动画、5 组机械合成音效（快门 / 对焦 / 定时 / 开机）与触感震动反馈。

## 安装方式

本工程产出的 `HassleKamIOS-8.0-Noel-CN.ipa` 为未签名 ARM64 真机安装包，可使用以下任意工具安装到 iPhone：
- **Sideloadly**（Windows / macOS，Apple ID 免费自签）
- **AltStore / SideStore**（Apple ID 自签与自动续签）
- **TrollStore**（巨魔设备永久直装）

> 提示：使用免费 Apple ID 自签时，系统可能会限制主应用与小部件之间的 App Group 共享（App 内置安全回退机制，不会闪退）；使用付费开发者证书或 TrollStore 安装可获得完整的小部件照片/参数实时同步能力。
