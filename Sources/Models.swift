import Foundation
import SwiftUI

struct TempReading: Equatable {
    let temperatureC: Double
    let humidity: Int
    let voltageMv: Int
    let batteryPercent: Int
    let timestamp: Date
    let rssi: Int?

    static func ambientColors(for temperatureC: Double?) -> [Color] {
        guard let temp = temperatureC else {
            return [
                Color(red: 0.45, green: 0.56, blue: 0.74),
                Color(red: 0.34, green: 0.44, blue: 0.62)
            ]
        }
        if temp < 19.0 {
            return [
                Color(red: 0.22, green: 0.68, blue: 0.98),
                Color(red: 0.32, green: 0.48, blue: 0.95)
            ]
        } else if temp <= 27.0 {
            return [
                Color(red: 0.16, green: 0.78, blue: 0.64),
                Color(red: 0.20, green: 0.66, blue: 0.88)
            ]
        } else {
            return [
                Color(red: 0.98, green: 0.55, blue: 0.22),
                Color(red: 0.94, green: 0.36, blue: 0.34)
            ]
        }
    }
}

struct RefreshConfig: Equatable {
    enum Mode: String {
        case auto
        case manual
    }

    static let presets: [Int] = [1, 3, 5, 10, 30]
    static let minMinutes = 1
    static let maxMinutes = 720

    var mode: Mode
    var intervalMinutes: Int

    init(mode: Mode = .auto, intervalMinutes: Int = 5) {
        self.mode = mode
        self.intervalMinutes = min(Self.maxMinutes, max(Self.minMinutes, intervalMinutes))
    }

    var intervalSeconds: TimeInterval {
        TimeInterval(intervalMinutes) * 60.0
    }

    var shortLabel: String {
        mode == .manual ? "仅手动刷新" : "每 \(intervalMinutes) 分钟"
    }
}

enum ComfortTone {
    case comfortable
    case cool
    case warm
    case dry
    case humid

    var color: Color {
        switch self {
        case .comfortable: return .green
        case .cool: return .cyan
        case .warm: return .orange
        case .dry: return .yellow
        case .humid: return .blue
        }
    }
}

struct ComfortStatus {
    let label: String
    let detail: String
    let symbolName: String
    let tone: ComfortTone

    static func evaluate(temperatureC: Double, humidity: Int) -> ComfortStatus {
        let isCold = temperatureC < 19.0
        let isHot = temperatureC > 27.0
        let isDry = humidity < 40
        let isHumid = humidity > 70

        if !isCold && !isHot && !isDry && !isHumid {
            return ComfortStatus(
                label: "舒适",
                detail: "温湿度适宜",
                symbolName: "face.smiling.fill",
                tone: .comfortable
            )
        }

        var parts: [String] = []
        if isCold { parts.append("偏冷") }
        if isHot { parts.append("偏热") }
        if isDry { parts.append("偏干") }
        if isHumid { parts.append("偏湿") }

        let symbol: String
        let tone: ComfortTone
        if isCold {
            symbol = "snowflake"
            tone = .cool
        } else if isHot {
            symbol = "flame.fill"
            tone = .warm
        } else if isHumid {
            symbol = "humidity.fill"
            tone = .humid
        } else {
            symbol = "sun.max.fill"
            tone = .dry
        }

        let detailText: String
        if parts.count == 1 {
            switch parts[0] {
            case "偏冷": detailText = "温度偏低 · 湿度适宜"
            case "偏热": detailText = "温度偏高 · 湿度适宜"
            case "偏干": detailText = "空气较干燥"
            default: detailText = "空气较潮湿"
            }
        } else {
            detailText = parts.joined(separator: "且")
        }

        return ComfortStatus(
            label: parts.joined(),
            detail: detailText,
            symbolName: symbol,
            tone: tone
        )
    }
}

struct HygrometerDevice: Identifiable, Equatable {
    let id: String
    var name: String
    var mac: String?
    var rssi: Int
    var lastSeen: Date

    var displayName: String {
        if let mac = mac, mac.count >= 5 {
            let suffix = String(mac.suffix(5))
            return "米家温湿度计 2 (\(suffix))"
        }
        let shortID = String(id.suffix(4))
        return "\(name) (\(shortID))"
    }
}

enum ManagerPhase: Equatable {
    case idle
    case scanning
    case connecting
    case reading
    case error(String)

    var isBusy: Bool {
        switch self {
        case .scanning, .connecting, .reading:
            return true
        case .idle, .error:
            return false
        }
    }

    var statusText: String? {
        switch self {
        case .idle:
            return nil
        case .scanning:
            return "正在扫描附近的温湿度计..."
        case .connecting:
            return "正在连接温湿度计..."
        case .reading:
            return "正在读取温湿度数据..."
        case .error(let msg):
            return msg
        }
    }
}

enum MiBeaconParser {
    static let lywsd03mmcProductID: UInt16 = 0x055B

    struct ParsedInfo {
        let productID: UInt16
        let mac: String?
    }

    static func parse(_ data: Data) -> ParsedInfo? {
        let bytes = [UInt8](data)
        guard bytes.count >= 5 else { return nil }

        let frameControl = UInt16(bytes[0]) | (UInt16(bytes[1]) << 8)
        let productID = UInt16(bytes[2]) | (UInt16(bytes[3]) << 8)
        let hasMAC = (frameControl & 0x0010) != 0

        var mac: String? = nil
        if hasMAC && bytes.count >= 11 {
            let macBytes = bytes[5..<11].reversed()
            mac = macBytes.map { String(format: "%02X", $0) }.joined(separator: ":")
        }

        return ParsedInfo(productID: productID, mac: mac)
    }
}
