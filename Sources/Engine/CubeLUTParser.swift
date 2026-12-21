import Foundation
import CoreImage

/// Parsed 3D LUT ready to feed into `CIColorCubeWithColorSpace`.
struct ParsedCubeLUT {
    let name: String
    let dimension: Int
    let cubeData: Data
}

enum CubeLUTError: LocalizedError {
    case unreadableFile
    case missingSize
    case unsupportedSize(Int)
    case invalidDataCount(expected: Int, actual: Int)

    var errorDescription: String? {
        switch self {
        case .unreadableFile:
            return "无法读取 .cube 文件"
        case .missingSize:
            return "缺少 LUT_3D_SIZE 字段"
        case .unsupportedSize(let size):
            return "不支持的 LUT 维度：\(size)（仅支持 2~64）"
        case .invalidDataCount(let expected, let actual):
            return "LUT 数据点数不匹配（期望 \(expected)，实际 \(actual)）"
        }
    }
}

/// Spec-compliant parser for Adobe/Resolve `.cube` 3D LUT files.
final class CubeLUTParser {
    static func parse(url: URL) throws -> ParsedCubeLUT {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }

        guard let content = try? String(contentsOf: url, encoding: .utf8) else {
            throw CubeLUTError.unreadableFile
        }

        var size: Int?
        var domainMin: (Float, Float, Float) = (0, 0, 0)
        var domainMax: (Float, Float, Float) = (1, 1, 1)
        var title = url.deletingPathExtension().lastPathComponent
        var values: [Float] = []

        for rawLine in content.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if line.uppercased().hasPrefix("TITLE") {
                let cleaned = line.dropFirst(5)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
                if !cleaned.isEmpty { title = cleaned }
                continue
            }

            if line.uppercased().hasPrefix("LUT_3D_SIZE") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 2, let parsed = Int(parts[1]) {
                    size = parsed
                }
                continue
            }

            if line.uppercased().hasPrefix("DOMAIN_MIN") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 4,
                   let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]) {
                    domainMin = (r, g, b)
                }
                continue
            }

            if line.uppercased().hasPrefix("DOMAIN_MAX") {
                let parts = line.split(whereSeparator: { $0.isWhitespace })
                if parts.count >= 4,
                   let r = Float(parts[1]), let g = Float(parts[2]), let b = Float(parts[3]) {
                    domainMax = (r, g, b)
                }
                continue
            }

            // Skip other metadata keywords
            if line.first?.isLetter == true { continue }

            let parts = line.split(whereSeparator: { $0.isWhitespace })
            if parts.count >= 3,
               let r = Float(parts[0]), let g = Float(parts[1]), let b = Float(parts[2]) {
                let nr = normalize(r, min: domainMin.0, max: domainMax.0)
                let ng = normalize(g, min: domainMin.1, max: domainMax.1)
                let nb = normalize(b, min: domainMin.2, max: domainMax.2)
                values.append(nr)
                values.append(ng)
                values.append(nb)
                values.append(1.0)
            }
        }

        guard let dim = size else { throw CubeLUTError.missingSize }
        guard dim >= 2 && dim <= 64 else { throw CubeLUTError.unsupportedSize(dim) }

        let expectedEntries = dim * dim * dim
        let actualEntries = values.count / 4
        guard actualEntries == expectedEntries else {
            throw CubeLUTError.invalidDataCount(expected: expectedEntries, actual: actualEntries)
        }

        let cubeData = values.withUnsafeBufferPointer { Data(buffer: $0) }
        return ParsedCubeLUT(name: title, dimension: dim, cubeData: cubeData)
    }

    private static func normalize(_ v: Float, min: Float, max: Float) -> Float {
        let span = max - min
        guard span > 0.0001 else { return Swift.min(Swift.max(v, 0), 1) }
        return Swift.min(Swift.max((v - min) / span, 0), 1)
    }
}
