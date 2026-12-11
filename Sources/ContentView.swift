import AppKit
import SwiftUI

struct VisualEffectBackground: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

struct AmbientGlowLayer: View {
    let temperatureC: Double?

    var body: some View {
        let colors = TempReading.ambientColors(for: temperatureC)
        ZStack {
            RadialGradient(
                colors: [colors[0].opacity(0.24), colors[0].opacity(0.06), .clear],
                center: .topTrailing,
                startRadius: 10,
                endRadius: 240
            )
            RadialGradient(
                colors: [colors[1].opacity(0.18), .clear],
                center: .bottomLeading,
                startRadius: 10,
                endRadius: 220
            )
        }
        .animation(.easeInOut(duration: 0.7), value: temperatureC)
        .allowsHitTesting(false)
    }
}

struct GlassIconButton: View {
    let symbol: String
    var isActive: Bool = false
    var isDisabled: Bool = false
    var tooltip: String = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(isActive ? .white : (isDisabled ? .secondary.opacity(0.5) : .primary.opacity(0.85)))
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(isActive ? Color.accentColor : Color.primary.opacity(0.07))
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .help(tooltip)
    }
}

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
        ZStack {
            VisualEffectBackground(material: .hudWindow, blendingMode: .behindWindow)
            AmbientGlowLayer(temperatureC: ble.reading?.temperatureC)

            if windowState.isCompact {
                compactLayout
            } else {
                fullLayout
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Full Weather Card Layout (320 x 372)

    private var fullLayout: some View {
        VStack(spacing: 0) {
            titleBarFull
            VStack(spacing: 12) {
                deviceSelectorPill
                heroWeatherSection
                metricCardsRow
                Spacer(minLength: 0)
                footerStatusBar
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 14)
        }
    }

    private var titleBarFull: some View {
        HStack(spacing: 6) {
            Spacer()
            GlassIconButton(
                symbol: "antenna.radiowaves.left.and.right",
                isDisabled: ble.phase.isBusy,
                tooltip: "扫描附近温湿度计 (⇧⌘S)"
            ) {
                ble.scanForDevices()
            }

            GlassIconButton(
                symbol: "rectangle.compress.vertical",
                tooltip: "切换紧凑迷你模式 (⇧⌘M)"
            ) {
                windowState.isCompact = true
            }

            GlassIconButton(
                symbol: windowState.isPinned ? "pin.fill" : "pin",
                isActive: windowState.isPinned,
                tooltip: windowState.isPinned ? "取消窗口置顶 (⇧⌘P)" : "窗口置顶 (⇧⌘P)"
            ) {
                windowState.isPinned.toggle()
            }

            GlassIconButton(
                symbol: "gearshape",
                isActive: windowState.showSettings,
                tooltip: "刷新与显示设置 (⌘,)"
            ) {
                windowState.showSettings.toggle()
            }
            .popover(isPresented: $windowState.showSettings, arrowEdge: .bottom) {
                SettingsPopoverView(ble: ble, windowState: windowState)
            }
        }
        .padding(.leading, 72)
        .padding(.trailing, 12)
        .frame(height: 34)
    }

    private var deviceSelectorPill: some View {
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
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 6, height: 6)
                Text(currentDevice?.displayName ?? "点击扫描温湿度计")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.primary.opacity(0.9))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(Color.primary.opacity(0.06))
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: true)
        .disabled(ble.phase.isBusy)
    }

    private var heroWeatherSection: some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                if let reading = ble.reading {
                    Text(String(format: "%.2f°", reading.temperatureC))
                        .font(.system(size: 54, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                } else {
                    Text("--.--°")
                        .font(.system(size: 54, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                }
                Text("C")
                    .font(.system(size: 18, weight: .regular, design: .rounded))
                    .foregroundColor(.secondary)
                    .padding(.leading, 1)
            }
            .padding(.top, 4)

            if let comfort = comfort {
                HStack(spacing: 6) {
                    Image(systemName: comfort.symbolName)
                        .font(.system(size: 13))
                        .foregroundColor(comfort.tone.color)
                    Text(comfort.label)
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("·")
                        .foregroundColor(.secondary)
                    Text(comfort.detail)
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(comfort.tone.color.opacity(0.14))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(comfort.tone.color.opacity(0.25), lineWidth: 0.75)
                )
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "face.smiling")
                        .font(.system(size: 12.5))
                        .foregroundColor(.secondary)
                    Text("等待连接读取")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule(style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
    }

    private var metricCardsRow: some View {
        HStack(spacing: 10) {
            // Humidity Card
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "drop.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.blue)
                    Text("相对湿度")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    Spacer()
                }

                if let reading = ble.reading {
                    Text("\(reading.humidity)%")
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                } else {
                    Text("--%")
                        .font(.system(size: 24, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.secondary)
                }

                HumidityComfortBar(humidity: ble.reading?.humidity)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
            )

            // Battery Card
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: batterySymbol(for: ble.reading?.batteryPercent))
                        .font(.system(size: 12.5))
                        .foregroundColor(batteryColor(for: ble.reading?.batteryPercent))
                    Text("电池电量")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    Spacer()
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let reading = ble.reading {
                        Text("\(reading.batteryPercent)%")
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                        Text("\(reading.voltageMv)mV")
                            .font(.system(size: 10, weight: .regular))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    } else {
                        Text("--%")
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                }

                BatteryLevelBar(
                    percent: ble.reading?.batteryPercent,
                    tint: batteryColor(for: ble.reading?.batteryPercent)
                )
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.primary.opacity(0.055))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 0.75)
            )
        }
    }

    private var footerStatusBar: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                if ble.phase.isBusy {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                        Text(ble.phase.statusText ?? "处理中...")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                } else if case .error(let msg) = ble.phase {
                    HStack(spacing: 4) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.orange)
                        Text(msg)
                            .font(.system(size: 10.5))
                            .foregroundColor(.orange)
                            .lineLimit(2)
                    }
                } else {
                    HStack(spacing: 5) {
                        if let reading = ble.reading {
                            Text("更新于 \(Self.timeFormatter.string(from: reading.timestamp))")
                                .monospacedDigit()
                            if let rssi = reading.rssi {
                                Text("·")
                                Text("\(rssi) dBm")
                                    .monospacedDigit()
                            }
                        } else {
                            Text("就绪")
                        }
                    }
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)

                    Text(nextPollSubtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary.opacity(0.85))
                        .monospacedDigit()
                }
            }

            Spacer(minLength: 4)

            Button {
                ble.refreshNow()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                    Text("刷新")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(
                    Capsule(style: .continuous)
                        .fill(ble.phase.isBusy ? Color.secondary.opacity(0.15) : Color.accentColor)
                )
                .foregroundColor(ble.phase.isBusy ? .secondary : .white)
            }
            .buttonStyle(.plain)
            .disabled(ble.phase.isBusy)
            .help("立即刷新读数 (⌘R)")
        }
        .padding(.top, 2)
    }

    // MARK: - Compact Mini Layout (276 x 96)

    private var compactLayout: some View {
        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Spacer()
                if ble.phase.isBusy {
                    ProgressView()
                        .controlSize(.mini)
                        .padding(.trailing, 2)
                } else if case .error(let msg) = ble.phase {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                        .help(msg)
                }

                GlassIconButton(
                    symbol: "arrow.clockwise",
                    isDisabled: ble.phase.isBusy,
                    tooltip: "立即刷新 (⌘R)"
                ) {
                    ble.refreshNow()
                }

                GlassIconButton(
                    symbol: windowState.isPinned ? "pin.fill" : "pin",
                    isActive: windowState.isPinned,
                    tooltip: windowState.isPinned ? "取消置顶 (⇧⌘P)" : "窗口置顶 (⇧⌘P)"
                ) {
                    windowState.isPinned.toggle()
                }

                GlassIconButton(
                    symbol: "rectangle.expand.vertical",
                    tooltip: "展开完整面板 (⇧⌘M)"
                ) {
                    windowState.isCompact = false
                }
            }
            .padding(.leading, 68)
            .padding(.trailing, 10)
            .frame(height: 28)

            HStack(spacing: 12) {
                HStack(alignment: .center, spacing: 6) {
                    if let reading = ble.reading {
                        Text(String(format: "%.2f°", reading.temperatureC))
                            .font(.system(size: 28, weight: .medium, design: .rounded))
                            .monospacedDigit()
                    } else {
                        Text("--.--°")
                            .font(.system(size: 28, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }

                    if let comfort = comfort {
                        Image(systemName: comfort.symbolName)
                            .font(.system(size: 13))
                            .foregroundColor(comfort.tone.color)
                            .help("\(comfort.label) · \(comfort.detail)")
                    }
                }

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 4) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.blue)
                        Text(ble.reading.map { "\($0.humidity)%" } ?? "--%")
                            .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                    }
                    HStack(spacing: 4) {
                        Image(systemName: batterySymbol(for: ble.reading?.batteryPercent))
                            .font(.system(size: 11))
                            .foregroundColor(batteryColor(for: ble.reading?.batteryPercent))
                        Text(ble.reading.map { "\($0.batteryPercent)%" } ?? "--%")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 68)
        }
    }

    // MARK: - Helpers

    private var statusDotColor: Color {
        if ble.phase.isBusy { return .accentColor }
        if case .error = ble.phase { return .orange }
        return ble.reading != nil ? .green : .secondary
    }

    private var nextPollSubtitle: String {
        if ble.refreshConfig.mode == .manual {
            return "仅手动刷新"
        }
        if let next = ble.nextPollDate {
            return "\(ble.refreshConfig.shortLabel) · 下次 \(Self.shortTimeFormatter.string(from: next))"
        }
        return "\(ble.refreshConfig.shortLabel)自动刷新"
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

// MARK: - Metric Progress Subviews

struct HumidityComfortBar: View {
    let humidity: Int?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let zoneStart = w * 0.40
            let zoneWidth = w * 0.30

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.09))
                    .frame(height: 5)

                Capsule()
                    .fill(Color.green.opacity(0.35))
                    .frame(width: zoneWidth, height: 5)
                    .offset(x: zoneStart)

                if let h = humidity {
                    let ratio = min(1.0, max(0.0, Double(h) / 100.0))
                    let dotX = max(0, min(w - 7, w * ratio - 3.5))
                    Circle()
                        .fill(Color.blue)
                        .frame(width: 7, height: 7)
                        .shadow(color: .blue.opacity(0.4), radius: 2)
                        .offset(x: dotX)
                }
            }
        }
        .frame(height: 7)
    }
}

struct BatteryLevelBar: View {
    let percent: Int?
    let tint: Color

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let ratio = percent.map { min(1.0, max(0.0, Double($0) / 100.0)) } ?? 0.0

            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.09))
                    .frame(height: 5)

                if percent != nil {
                    Capsule()
                        .fill(tint)
                        .frame(width: max(6, w * ratio), height: 5)
                }
            }
        }
        .frame(height: 7)
    }
}

// MARK: - Settings Popover

struct SettingsPopoverView: View {
    @ObservedObject var ble: BLEManager
    @ObservedObject var windowState: WindowState

    private var currentDevice: HygrometerDevice? {
        guard let id = ble.selectedDeviceID else { return nil }
        return ble.devices.first(where: { $0.id == id })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("刷新与显示设置")
                .font(.system(size: 13.5, weight: .semibold))

            VStack(alignment: .leading, spacing: 8) {
                Text("自动刷新间隔")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.secondary)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3),
                    spacing: 6
                ) {
                    ForEach(RefreshConfig.presets, id: \.self) { minutes in
                        let isSelected = ble.refreshConfig.mode == .auto && ble.refreshConfig.intervalMinutes == minutes
                        presetChip(title: "\(minutes) 分钟", selected: isSelected) {
                            windowState.validationError = nil
                            windowState.customMinutesText = "\(minutes)"
                            ble.updateRefreshConfig(mode: .auto, minutes: minutes)
                        }
                    }

                    let isManual = ble.refreshConfig.mode == .manual
                    presetChip(title: "仅手动", selected: isManual) {
                        windowState.validationError = nil
                        ble.updateRefreshConfig(mode: .manual, minutes: ble.refreshConfig.intervalMinutes)
                    }
                }

                HStack(spacing: 6) {
                    Text("自定义")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)

                    TextField("1-720", text: $windowState.customMinutesText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 62)
                        .multilineTextAlignment(.center)
                        .onSubmit {
                            applyCustomMinutes()
                        }

                    Text("分钟")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)

                    Spacer()

                    Button("应用") {
                        applyCustomMinutes()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.top, 2)

                if let err = windowState.validationError {
                    Text(err)
                        .font(.system(size: 10.5))
                        .foregroundColor(.red)
                } else if ble.refreshConfig.mode == .auto && ble.refreshConfig.intervalMinutes < 3 {
                    Text("提示：间隔小于 3 分钟会略微增加温湿度计纽扣电池耗电")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text("窗口外观")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.secondary)

                Toggle("窗口置顶", isOn: $windowState.isPinned)
                    .font(.system(size: 12))
                Toggle("紧凑迷你模式", isOn: $windowState.isCompact)
                    .font(.system(size: 12))
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("当前设备")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundColor(.secondary)

                if let dev = currentDevice {
                    Text(dev.displayName)
                        .font(.system(size: 12, weight: .medium))
                    HStack(spacing: 8) {
                        if let mac = dev.mac {
                            Text("MAC \(mac)")
                        }
                        if dev.rssi > -120 {
                            Text("信号 \(dev.rssi) dBm")
                        }
                    }
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .monospacedDigit()
                } else {
                    Text("尚未选择设备")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                }

                Button("扫描附近设备") {
                    windowState.showSettings = false
                    ble.scanForDevices()
                }
                .controlSize(.small)
                .disabled(ble.phase.isBusy)
                .padding(.top, 2)
            }
        }
        .padding(14)
        .frame(width: 260)
        .onAppear {
            windowState.customMinutesText = "\(ble.refreshConfig.intervalMinutes)"
            windowState.validationError = nil
        }
    }

    private func presetChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: selected ? .semibold : .regular))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(selected ? Color.accentColor : Color.primary.opacity(0.07))
                )
                .foregroundColor(selected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private func applyCustomMinutes() {
        let trimmed = windowState.customMinutesText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let val = Int(trimmed), val >= RefreshConfig.minMinutes, val <= RefreshConfig.maxMinutes else {
            windowState.validationError = "请输入 \(RefreshConfig.minMinutes)–\(RefreshConfig.maxMinutes) 之间的整数分钟"
            return
        }
        windowState.validationError = nil
        ble.updateRefreshConfig(mode: .auto, minutes: val)
    }
}
