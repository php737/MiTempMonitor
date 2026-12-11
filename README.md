# MiTempMonitor — 米家蓝牙温湿度计 2 · macOS 桌面小工具

<p align="center">
  <img src="Resources/AppIcon.icns" width="96" alt="App Icon" />
</p>

一个**纯 Swift 原生 macOS 桌面小窗口应用**，无需安装米家 App，直接通过低功耗蓝牙（BLE GATT）直连**米家蓝牙温湿度计 2（型号 `LYWSD03MMC`）**，实时显示温度、湿度、舒适度提示和电池电量。

- 窗口常驻桌面右上角，**可一键置顶**（悬浮在其他窗口之上）
- **省电轮询**：每 5 分钟自动连接读取一次，读完立即断开，避免持续占用 BLE 连接
- **多设备支持**：可扫描周围多台 `LYWSD03MMC`，按 MAC / UUID 区分，并记住上次选中的设备
- **舒适度判定**：仿米家 App 屏幕逻辑，给出「舒适 / 偏冷 / 偏热 / 偏干 / 偏湿」状态与配色

---

## 目录

- [效果预览](#效果预览)
- [系统要求](#系统要求)
- [快速开始](#快速开始)
  - [方式一：直接运行预编译版本](#方式一直接运行预编译版本)
  - [方式二：从源码编译](#方式二从源码编译)
- [权限设置](#权限设置)
- [使用说明](#使用说明)
- [工作原理](#工作原理)
  - [BLE 协议细节](#ble-协议细节)
  - [MiBeacon 广播帧解析](#mibeacon-广播帧解析)
  - [轮询与超时策略](#轮询与超时策略)
- [项目结构](#项目结构)
- [源码导读](#源码导读)
- [常见问题排查](#常见问题排查)
- [隐私与安全](#隐私与安全)
- [License](#license)

---

## 效果预览

主界面固定为 340 × 355 pt 的小窗口，包含：

| 区域 | 内容 |
| --- | --- |
| 顶部栏 | 设备下拉菜单（含 RSSI）、扫描按钮、窗口置顶按钮 |
| 主卡片 | 大字号温度（保留两位小数）、湿度百分比、舒适度图标与文案 |
| 次级卡片 | 电池电量（百分比 + 电压 mV）、信号强度（dBm）、最近更新时间 |
| 底部栏 | 当前状态（扫描中 / 连接中 / 读取中 / 错误提示）、下次自动刷新时间、**刷新** 按钮 |

颜色规则：舒适=绿色、偏冷=青色、偏热=橙色、偏干=黄色、偏湿=蓝色；电池 ≥ 40% 绿色、≥ 20% 橙色、其余红色。

---

## 系统要求

- **macOS 13.0 Ventura 或更高**（`Info.plist` 中 `LSMinimumSystemVersion = 13.0`）
- 支持低功耗蓝牙的 Mac（Apple Silicon 与 Intel 均可，源码用 `swiftc` 直接编译，无第三方依赖）
- 硬件：米家蓝牙温湿度计 2（`LYWSD03MMC`）或兼容的 MiBeacon 广播设备

> 本项目不使用 Xcode 工程文件，直接用 `swiftc` 命令行编译打包，便于在任意一台 Mac 上快速重现。预编译的 `MiTempMonitor.app` 为 **arm64** 架构（Apple Silicon 原生）。

---

## 快速开始

### 方式一：直接运行预编译版本

仓库中已包含编译好的 `MiTempMonitor.app`（Apple Silicon / arm64）。下载或克隆后：

```bash
# 克隆仓库
git clone https://github.com/php737/MiTempMonitor.git
cd MiTempMonitor

# 运行
open MiTempMonitor.app
```

如果 macOS 提示「无法打开，因为无法验证开发者」：

```bash
# 移除隔离属性（ad-hoc 签名）
xattr -dr com.apple.quarantine MiTempMonitor.app
open MiTempMonitor.app
```

### 方式二：从源码编译

```bash
git clone https://github.com/php737/MiTempMonitor.git
cd MiTempMonitor
./build.sh
```

`build.sh` 会依次完成四步：

1. 用 `Resources/generate_icon.swift` 动态生成 `AppIcon.icns`（无需准备图标素材）
2. 用 `swiftc` 编译 `Sources/*.swift`（`-O` 优化，链接 Foundation / CoreBluetooth / AppKit / SwiftUI）
3. 拷贝 `Resources/Info.plist` 到 App Bundle
4. 使用 `codesign --force --deep --sign -` 做 **ad-hoc 签名**，确保在本地可正常启动

编译产物：`MiTempMonitor.app`（位于仓库根目录）。

手动编译等价命令：

```bash
swiftc -swift-version 5 -O \
  -framework Foundation -framework CoreBluetooth -framework AppKit -framework SwiftUI \
  Sources/Models.swift Sources/BLEManager.swift Sources/ContentView.swift Sources/main.swift \
  -o MiTempMonitor.app/Contents/MacOS/MiTempMonitor
```

---

## 权限设置

首次启动时 macOS 会弹出**蓝牙权限**请求，请点击「允许」。

如果误点了「拒绝」，或换了机器后读不到数据：

> **系统设置 → 隐私与安全性 → 蓝牙** → 找到「米家温湿度计 2」/ `MiTempMonitor` → 打开开关。

权限被拒时应用底部会显示明确提示：「缺少蓝牙权限，请在 系统设置 → 隐私与安全性 → 蓝牙 中允许」。

---

## 使用说明

### 日常操作

| 操作 | 效果 |
| --- | --- |
| 打开应用 | 自动连接已选设备并读取一次数据 |
| 顶部下拉菜单 | 在扫描到的多台 `LYWSD03MMC` 之间切换（切换后立即重新读取） |
| 天线图标按钮 / `⌘S` | 重新扫描附近设备 |
| 图钉按钮 | 切换窗口置顶（悬浮层）状态，状态会被记住 |
| 底部「刷新」按钮 / `⌘R` | 立即重新连接读取一次 |
| 关闭窗口 | 退出应用（会主动断开 BLE 连接、停止全部定时器） |

### 菜单栏快捷键

- `⌘R` — 立即刷新
- `⌘S` — 扫描附近设备
- `⌘W` — 关闭窗口
- `⌘Q` — 退出

### 省电设计

温度计的电池很吃连接。应用采用「**读一次就断开**」策略：

- 读取完成后立即 `cancelPeripheralConnection`
- 下一次读取由 5 分钟定时器触发
- 因此整机待机时几乎不占用 BLE 资源，Mac 的蓝牙也不会被持续占用

---

## 工作原理

### BLE 协议细节

米家蓝牙温湿度计 2 使用 **MiBeacon（Xiaomi 自定义广播 + GATT）** 协议，本项目用到的关键参数：

| 项目 | 值 |
| --- | --- |
| Service UUID | `EBE0CCB0-7A0A-4B0C-8A1A-6FF2997DA3A6` |
| Characteristic UUID | `EBE0CCC1-7A0A-4B0C-8A1A-6FF2997DA3A6`（notify） |
| 广播 Service Data UUID | `FE95`（MiBeacon 广播帧） |
| Product ID | `0x055B`（`LYWSD03MMC`） |

数据帧为小端结构：

```
Byte 0-1 : Frame Control (little-endian)
Byte 2-3 : Product ID  (0x055B = LYWSD03MMC)
Byte 4   : Battery (0x00-0x64 = 0-100%, 0x64 = 100%)
Byte 5-10: MAC address (big-endian, 仅当 Frame Control bit0x10 置位时存在)
Byte 11  : Temperature (0.1°C 定点，高 4 位有符号)
Byte 12  : Humidity (0.1% 定点)
```

应用从 notify 特征读到的帧中解析出**温度 / 湿度 / 电池百分比 / 电压**，并把 RSSI 一起记录用于信号展示。

### MiBeacon 广播帧解析

`MiBeaconParser` 解析 `FE95` Service Data：

- 读取 `frameControl`，若 `bit 0x10` 置位则帧内携带 MAC 地址（**逆序**存放，需 `reversed()` 还原）
- 读取 `productID`，等于 `0x055B` 即认定为 `LYWSD03MMC`
- 由于 macOS 的 `CBPeripheral.identifier` 是 UUID 而非真实 MAC，设备下拉菜单中会优先显示**解析出的 MAC 后 5 位**，便于区分多台设备

### 轮询与超时策略

```
启动 → 蓝牙就绪 → 连接已选设备 → 读取 → 断开 → 排定 5 分钟后下次刷新
                ↘ 连接失败/超时 → 回退到扫描重试一次 → 仍失败则提示错误并排下轮
```

- 扫描超时：15 秒
- GATT 连接 / 读取超时：20 秒
- 每轮刷新中，连接失败或超时会**自动触发一次全量扫描重试**，仍失败才向用户报错
- 蓝牙关闭 / 权限缺失 / 设备不支持 BLE 等状态都会被翻译成明确的中文提示，而不是静默失败

---

## 项目结构

```
MiTempMonitor/
├── README.md                  # 本文档
├── LICENSE                    # MIT 许可证
├── .gitignore                 # 忽略构建产物
├── build.sh                   # 一键编译 + 打包脚本
├── MiTempMonitor.app/         # 预编译产物（arm64, ad-hoc 签名）
│   └── Contents/
│       ├── Info.plist
│       ├── MacOS/MiTempMonitor
│       └── Resources/AppIcon.icns
├── Resources/
│   ├── Info.plist             # App 元信息（名称、图标、蓝牙用途说明、最低系统版本）
│   └── generate_icon.swift    # 运行时绘制并导出 AppIcon.icns
└── Sources/
    ├── main.swift             # AppKit 入口：窗口、菜单栏、置顶逻辑
    ├── ContentView.swift      # SwiftUI 界面
    ├── BLEManager.swift       # CoreBluetooth 扫描 / 连接 / 读帧核心逻辑
    └── Models.swift           # 数据模型、舒适度判定、MiBeacon 解析
```

---

## 源码导读

### `Sources/main.swift`

用纯 AppKit 启动（`NSApplication` + `NSHostingController` 承载 SwiftUI 视图）：

- 创建 340 × 355 的无标题栏透明小窗，`isMovableByWindowBackground = true`（可拖动背景移动）
- `WindowState` 通过 `UserDefaults` 持久化「窗口置顶」开关，切换时动态修改 `NSWindow.level`（`.floating` ↔ `.normal`）
- 手动搭建菜单栏，提供「立即刷新 / 扫描附近设备」快捷键
- `applicationWillTerminate` 时调用 `bleManager.shutdown()`，断开连接并清理定时器

### `Sources/BLEManager.swift`

核心状态机，`NSObject + ObservableObject + CBCentralManagerDelegate + CBPeripheralDelegate`：

- `@Published` 暴露：`bluetoothState` / `devices` / `selectedDeviceID` / `reading` / `phase` / `nextPollDate`
- 扫描时通过**广播名包含 `LYWSD03MMC`** 或 **`FE95` 帧 Product ID 匹配**两种方式识别目标设备
- 设备列表按 RSSI 降序排序，最强的排在最前；首个发现的设备自动选中
- `UserDefaults` 保存 `selectedDeviceID` 与已知 MAC 表，重启后仍能定位到同一台设备

### `Sources/ContentView.swift`

纯 SwiftUI 界面，无第三方依赖。温度用 `.rounded` 字体 + `monospacedDigit()` 保证读数不跳动。

### `Sources/Models.swift`

- `TempReading`：温度、湿度、电压、电池百分比、时间戳、RSSI
- `ComfortStatus.evaluate(temperatureC:humidity:)`：判定阈值（温度 < 19℃ 偏冷、> 27℃ 偏热；湿度 < 40% 偏干、> 70% 偏湿），并组合出图标与文案
- `HygrometerDevice`：设备标识与显示名（优先用 MAC 后 5 位）
- `MiBeaconParser`：MiBeacon 广播帧解析

---

## 常见问题排查

| 现象 | 可能原因与处理 |
| --- | --- |
| 一直显示「正在扫描附近的温湿度计…」 | 温湿度计电量耗尽；或手机正连着它（部分型号不允许多设备连接） |
| 「蓝牙未开启，请先打开 Mac 蓝牙」 | Mac 蓝牙被关闭 |
| 「缺少蓝牙权限…」 | 见上文「权限设置」，在系统设置里重新允许 |
| 「连接超时，请确认温湿度计在附近且未连手机」 | 距离太远（建议 1 米内）、设备休眠未广播，或已被手机占用 |
| 读到温度明显偏高/偏低 | 设备放在窗口、阳光直射或热源旁 |
| 湿度显示 0% 或异常值 | 设备电量过低，MiBeacon 返回的默认填充值 |
| 想在多台设备间切换 | 点顶部温度条左侧的下拉菜单，选择对应设备 |
| 想让窗口一直显示在最上层 | 点顶部图钉按钮（会记住状态） |

---

## 隐私与安全

- 应用**不联网、不上传任何数据**，所有读数仅在本地显示
- 只使用 macOS 标准的 CoreBluetooth API，未申请除「蓝牙」外的任何系统权限
- 设备 MAC、UUID 等标识仅保存在本机 `UserDefaults` 中，不同步到任何服务器
- 不含第三方依赖，无遥测、无广告、无自动更新

---

## License

MIT License — 详见 [LICENSE](LICENSE)。

自由使用、修改、再分发；米家、米家温湿度计 2 等商标归小米公司所有，本项目与小米无任何隶属关系。
