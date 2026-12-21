# 参与贡献 (Contributing)

感谢关注 **HassleKamIOS**！欢迎通过 Issue 或 Pull Request 一起完善这款哈苏风格的 iOS 原生相机。

## 开发环境要求

- **有 Mac（本地调试）**：macOS 14+、Xcode 15+、`xcodegen`（`brew install xcodegen`）、真机 iPhone（iOS 16.0+）
- **无 Mac（Windows / Linux）**：可以直接在 GitHub Fork 本仓库后修改源码，推送至 `main` 分支后由 GitHub Actions `macos-15` 自动生成未签名 `.ipa`

## 本地构建步骤

```bash
git clone https://github.com/tony-wang1992/HassleKamIOS.git
cd HassleKamIOS
xcodegen generate
open HassleKamIOS.xcodeproj
```

在 Xcode 中为 `HassleKamIOS` 与 `HassleKamWidgets` 两个 Target 选择你的 Apple ID / Development Team，连接 iPhone 即可 `Cmd + R` 运行。

## 代码与兼容性规范

1. **最低兼容 iOS 16.0 / Swift 5.9**：
   - 请勿使用未加 `#available(iOS 17.0, *)` 判断的 iOS 17+ 专属 API（例如双参数 `.onChange(of:) { old, new in }`、无保护的 `.containerBackground(for: .widget)` 或 `Button(intent:)`）。
2. **App Group 安全回退**：
   - 主 App 与小部件共享数据必须通过 `SharedStore`，确保在免费 Apple ID 自签环境下 `containerURL` 返回 `nil` 时仍不崩溃。
3. **App Icon 资源规范**：
   - 所有 `.appiconset` PNG 必须为 `1024×1024` **纯 RGB 无透明通道（Alpha）** 图片。
4. **保持零第三方依赖**：
   - 优先使用 SwiftUI、AVFoundation、Core Image、Metal、Vision、CoreMotion、WidgetKit 等系统原生框架。

## 提交与 PR 约定

- 修改 Swift / 资源 / `project.yml` 后请确认 GitHub Actions `Build Unsigned iOS IPA` 通过。
- 提交说明推荐简明描述改动范围（例如 `feat(camera): ...`、`fix(widget): ...`、`docs: ...`）。
