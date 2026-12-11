import SwiftUI

struct ContentView: View {
    @ObservedObject var ble: BLEManager
    @ObservedObject var windowState: WindowState

    private var currentDevice: HygrometerDevice? {
        guard let id = ble.selectedDeviceID else { return nil }
        return ble.devices.first(where: { $0.id == id })
    }

    private var comfort: ComfortStatus? {
        guard let reading = ble.reading else { return nil }
        return ComfortStatus.evaluate(temperatureC: reading.temperatureC, humidity: reading.humidity)
    }

    var body: some View {
        VStack(spacing: 14) {
            headerBar
            heroCard
            metricsRow
            footerBar
        }
        .padding(16)
        .frame(width: 340, height: 355)
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            Menu {
                if ble.devices.isEmpty {
                    Text("尚未发现米家温湿度计 2")
                } else {
                    ForEach(ble.devices) { device in
                        Button {
                            ble.selectDevice(device.id)
                        } label: {
                            HStack {
                                Text(deviceMenuTitle(device))
                                if device.id == ble.selectedDeviceID {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
                Divider()
                Button("重新扫描附近设备") {
                    ble.scanForDevices()
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "thermometer.medium")
                        .foregroundColor(.accentColor)
                    Text(currentDevice?.displayName ?? "点击扫描设备")
                        .font(.system(size: 12.5, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(NSColor.controlBackgroundColor))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .disabled(ble.phase.isBusy)

            Button {
                ble.scanForDevices()
            } label: {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 12.5, weight: .medium))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.bordered)
            .help("扫描周围米家温湿度计 2")
            .disabled(ble.phase.isBusy)

            Button {
                windowState.isPinned.toggle()
            } label: {
                Image(systemName: windowState.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(windowState.isPinned ? .white : .primary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.borderedProminent)
            .tint(windowState.isPinned ? .accentColor : Color.secondary.opacity(0.22))
            .help(windowState.isPinned ? "取消窗口置顶" : "窗口置顶")
        }
    }

    private var heroCard: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if let reading = ble.reading {
                    Text(String(format: "%.2f", reading.temperatureC))
                        .font(.system(size: 48, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                    Text("°C")
                        .font(.system(size: 20, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                } else {
                    Text("--.--")
                        .font(.system(size: 48, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                    Text("°C")
                        .font(.system(size: 20, weight: .medium, design: .rounded))
                        .foregroundColor(.secondary)
                }
            }

            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    Image(systemName: "drop.fill")
                        .foregroundColor(.blue)
                        .font(.system(size: 14))
                    if let reading = ble.reading {
                        Text("\(reading.humidity)%")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    } else {
                        Text("--%")
                            .font(.system(size: 20, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                }

                Divider()
                    .frame(height: 18)

                if let comfort = comfort {
                    HStack(spacing: 6) {
                        Image(systemName: comfort.symbolName)
                            .foregroundColor(comfort.tone.color)
                            .font(.system(size: 15))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(comfort.label)
                                .font(.system(size: 13, weight: .semibold))
                            Text(comfort.detail)
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary)
                        }
                    }
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "face.smiling")
                            .foregroundColor(.secondary)
                            .font(.system(size: 14))
                        Text("等待读数")
                            .font(.system(size: 12.5))
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var metricsRow: some View {
        HStack(spacing: 10) {
            // Battery Card
            HStack(spacing: 8) {
                Image(systemName: batterySymbol(for: ble.reading?.batteryPercent))
                    .font(.system(size: 17))
                    .foregroundColor(batteryColor(for: ble.reading?.batteryPercent))
                VStack(alignment: .leading, spacing: 2) {
                    Text("电池电量")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                    if let reading = ble.reading {
                        Text("\(reading.batteryPercent)% · \(reading.voltageMv) mV")
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                    } else {
                        Text("--% · -- mV")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(NSColor.controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )

            // Signal & Time Card
            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 15))
                    .foregroundColor(.secondary)
                VStack(alignment: .leading, spacing: 2) {
                    if let rssi = ble.reading?.rssi ?? currentDevice?.rssi, rssi > -120 {
                        Text("信号 \(rssi) dBm")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                            .monospacedDigit()
                    } else {
                        Text("更新时间")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }

                    if let reading = ble.reading {
                        Text(Self.timeFormatter.string(from: reading.timestamp))
                            .font(.system(size: 12, weight: .medium))
                            .monospacedDigit()
                    } else {
                        Text("--:--:--")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(NSColor.controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            if ble.phase.isBusy {
                ProgressView()
                    .controlSize(.small)
                Text(ble.phase.statusText ?? "处理中...")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            } else if case .error(let msg) = ble.phase {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundColor(.orange)
                Text(msg)
                    .font(.system(size: 11))
                    .foregroundColor(.orange)
                    .lineLimit(2)
            } else if let next = ble.nextPollDate {
                Text("每 5 分钟自动刷新 · 下次 \(Self.shortTimeFormatter.string(from: next))")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            } else {
                Text("每 5 分钟自动刷新")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Spacer(minLength: 4)

            Button {
                ble.refreshNow()
            } label: {
                Label("刷新", systemImage: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(ble.phase.isBusy)
        }
    }

    private func deviceMenuTitle(_ device: HygrometerDevice) -> String {
        if device.rssi > -120 {
            return "\(device.displayName)  [\(device.rssi) dBm]"
        }
        return device.displayName
    }

    private func batterySymbol(for percent: Int?) -> String {
        guard let percent = percent else { return "battery.50" }
        switch percent {
        case 85...100: return "battery.100"
        case 60..<85: return "battery.75"
        case 35..<60: return "battery.50"
        case 15..<35: return "battery.25"
        default: return "battery.0"
        }
    }

    private func batteryColor(for percent: Int?) -> Color {
        guard let percent = percent else { return .secondary }
        if percent >= 40 { return .green }
        if percent >= 20 { return .orange }
        return .red
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    private static let shortTimeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()
}
