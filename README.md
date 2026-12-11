# MiTempMonitor — 米家蓝牙温湿度计 2 · macOS 桌面小工具

<p align="center">
  <img src="docs/icon-256.png" width="96" alt="App Icon" />
</p>

[![Release](https://img.shields.io/github/v/release/php737/MiTempMonitor?label=Release)](https://github.com/php737/MiTempMonitor/releases/latest)

<p align="center">
  <img src="docs/screenshot.png" width="320" alt="MiTempMonitor 界面截图" />
</p>

一个**纯 Swift 原生 macOS 桌面小窗口应用**，无需安装米家 App，直接通过低功耗蓝牙（BLE GATT）直连**米家蓝牙温湿度计 2（型号 `LYWSD03MMC`）**，实时显示温度、湿度、舒适度提示和电池电量。

- **毛玻璃天气小组件风**：基于 macOS 原生 `NSVisualEffectView` 毛玻璃背景，叠加随温度冷暖柔和变化的环境光晕，深浅色模式自适应
- **自定义刷新间隔**：`1 / 3 / 5 / 10 / 30 分钟`、`仅手动`、任意 `1–720 分钟`，读完立即断开蓝牙省纽扣电池
- **紧凑迷你模式 + 窗口置顶**：一键在迷你悬浮条和完整面板之间切换，适合放在屏幕角落随时瞄一眼
- **多设备扫描切换**：支持扫描并切换周围多台 `LYWSD03MMC`（按 MAC / UUID 区分），并记住上次选择的设备
- **舒适度与直观指标**：仿米家温湿度计屏幕逻辑，给出「舒适 / 偏冷 / 偏热 / 偏干 / 偏湿」状态、湿度舒适区间条与电池电量条

---

## 目录

- [下载](#下载)
- [快捷键](#快捷键)
- [演示图](#演示图)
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

## 快捷键

| 快捷键 | 功能 |
| --- | --- |
| `⌘R` | 立即刷新读数 |
| `⇧⌘S` | 扫描附近设备 |
| `⌘,` | 打开「刷新与显示设置」 |
| `⇧⌘M` | 切换紧凑迷你模式 |
| `⇧⌘P` | 切换窗口置顶 |
| `⌘W` | 关闭窗口（退出应用） |
| `⌘Q` | 退出 |

---

## 演示图

<p align="center">
  <img src="docs/icon-256.png" width="128" alt="App 图标" />
</p>

<p align="center">
  <img src="docs/screenshot.png" width="420" alt="MiTempMonitor 完整面板" />
</p>

> 深色模式下的完整面板：设备选择胶囊、52pt 大字温度、舒适度状态胶囊、湿度舒适区间条与电池电量条，右下角为刷新按钮，底部显示「每 5 分钟 · 下次刷新」倒计时。

---

## 效果预览

### 完整面板（320 × 356）

| 区域 | 内容 |
| --- | --- |
| 标题栏 | 扫描 / 迷你模式 / 置顶 / 设置 四个玻璃圆形图标按钮（右侧对齐，左侧留白给标题） |
| 设备选择 | 胶囊形下拉菜单：左侧状态指示点 + 当前设备名 + RSSI，右侧独立下拉箭头；菜单内可切换设备、重新扫描 |
| 主视觉 | 52pt 超大温度（保留两位小数）+ 独立 `°C` 单位、舒适度胶囊标签（图标 + 状态 + 说明，带同色描边） |
| 指标卡片 | 左「相对湿度」+ 湿度舒适区间条（40%–70% 为绿色舒适区，蓝色圆点指示当前位置）；右「电池电量」+ 电量条 + 电压 mV |
| 底部状态 | 状态点（灰/绿/橙）+ 当前状态文案 + 下次刷新倒计时 + 刷新按钮 |

### 紧凑迷你模式（276 × 94）

一条细长的悬浮条：左侧大号温度 + 舒适度图标，右侧湿度与电池百分比，顶部一行小图标（刷新 / 置顶 / 展开）。

**背景与光晕**：窗口本体就是一个 `NSVisualEffectView`（`.hudWindow` 材质 / `.behindWindow` 混合模式），SwiftUI 视图以约束方式嵌入其内，因此毛玻璃能真正透出**桌面背景**而不是一层近似色；其上再叠一层随温度变化的双 `RadialGradient` 环境光晕 ——

| 温度区间 | 光晕配色 |
| --- | --- |
| < 19°C（偏冷） | 冷蓝 → 靛蓝 |
| 19 – 27°C（舒适） | 青绿 → 天蓝 |
| > 27°C（偏热） | 橙 → 红 |

---

> ⚠️ 文档里的图标统一用 **PNG**（`docs/icon.png` / `docs/icon-256.png`）。`.icns` 是 macOS 专有的图标容器格式，GitHub README 和浏览器都不认，会显示成破图。改完 `Resources/generate_icon.swift` 后跑一次 `python tools/icns-to-png.py` 重新导出即可。

## 下载

从 [Releases](https://github.com/php737/MiTempMonitor/releases) 下载最新版本：

```bash
# 下载并解压
unzip MiTempMonitor-macos-universal.zip

# 移除 macOS 隔离属性（否则会提示"无法验证开发者"）
xattr -dr com.apple.quarantine MiTempMonitor.app

open MiTempMonitor.app
```

| 资产 | 架构 | 说明 |
| --- | --- | --- |
| `MiTempMonitor-macos-universal.zip` | arm64 + x86_64 | **推荐**，Apple Silicon 与 Intel 通用 |

> 资产由 GitHub Actions 在 macOS runner 上自动编译并 ad-hoc 签名。

首次启动需在 **系统设置 → 隐私与安全性 → 蓝牙** 中允许访问。

---

## 系统要求

- **macOS 13.0 Ventura 或更高**（`Info.plist` 中 `LSMinimumSystemVersion = 13.0`）
- 支持低功耗蓝牙的 Mac（Apple Silicon 与 Intel 均可，源码用 `swiftc` 直接编译，**零第三方依赖**）
- 硬件：米家蓝牙温湿度计 2（`LYWSD03MMC`）或兼容的 MiBeacon 广播设备

> 本项目不使用 Xcode 工程文件，直接用 `swiftc` 命令行编译打包，便于在任意一台 Mac 上快速重现。预编译版本在 [Releases](https://github.com/php737/MiTempMonitor/releases) 提供，是 **Universal**（arm64 + x86_64）架构。

---

## 快速开始

### 方式一：直接运行预编译版本

从 [Releases](https://github.com/php737/MiTempMonitor/releases) 下载 `MiTempMonitor-macos-universal.zip`（Universal，Apple Silicon 与 Intel 通用）：

```bash
unzip MiTempMonitor-macos-universal.zip

# 移除隔离属性（ad-hoc 签名）
xattr -dr com.apple.quarantine MiTempMonitor.app
open MiTempMonitor.app
```

如果 macOS 提示「无法打开，因为无法验证开发者」，就是少了上面那行 `xattr`。

### 方式二：从源码编译

```bash
git clone https://github.com/php737/MiTempMonitor.git
cd MiTempMonitor

./build.sh            # 当前机器的原生架构
./build-universal.sh  # Universal：arm64 + x86_64 通用二进制
```

`build.sh` 会依次完成四步：

1. 用 `Resources/generate_icon.swift` 动态生成 `AppIcon.icns`（无需准备图标素材）
2. 用 `swiftc` 编译 `Sources/*.swift`（`-O` 优化，链接 Foundation / CoreBluetooth / AppKit / SwiftUI）
3. 拷贝 `Resources/Info.plist` 到 App Bundle
4. 使用 `codesign --force --deep --sign -` 做 **ad-hoc 签名**，确保在本地可正常启动

编译产物：`MiTempMonitor.app`（位于仓库根目录）。脚本结束时通过 `trap` 自动清理临时 Swift module 缓存。

`build-universal.sh` 额外做两件事：用 `-target` 分别编译 `arm64` 与 `x86_64`，再用 `lipo` 合成一个通用二进制 —— 这样同一份包在 Apple Silicon 和 Intel Mac 上都能直接运行。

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
| 设备胶囊 | 在扫描到的多台 `LYWSD03MMC` 之间切换（切换后立即重新读取） |
| 天线图标 / `⇧⌘S` | 重新扫描附近设备 |
| 压缩图标 / `⇧⌘M` | 切换紧凑迷你模式（再点一次展开） |
| 图钉图标 / `⇧⌘P` | 切换窗口置顶（悬浮层），状态会被记住 |
| 齿轮图标 / `⌘,` | 打开「刷新与显示设置」浮层 |
| 刷新按钮 / `⌘R` | 立即重新连接读取一次 |
| 关闭窗口 | 退出应用（会主动断开 BLE 连接、停止全部定时器） |

### 「刷新与显示设置」浮层

点齿轮图标（或 `⌘,`）弹出，包含三块：

1. **自动刷新间隔** —— 预设 `1 / 3 / 5 / 10 / 30 分钟` 六宫格 + `仅手动`；也可在「自定义」输入框填 `1–720` 的任意分钟数后回车或点「应用」。
   - 间隔 **小于 3 分钟**时下方会提示「会略微增加温湿度计纽扣电池耗电」
   - 填了非整数或超出范围会给出红色错误提示
2. **窗口外观** —— 「窗口置顶」「紧凑迷你模式」两个开关
3. **当前设备** —— 显示设备名、MAC、信号强度，并提供「扫描附近设备」按钮

> 在迷你模式下点齿轮，会**先自动展开回完整面板**，再弹出设置浮层。

### 省电设计

温度计的电池很吃连接。应用采用「**读一次就断开**」策略：

- 读取完成后立即 `cancelPeripheralConnection`
- 下一次读取由定时器触发，间隔可配置（默认 5 分钟）
- 选择「仅手动」时**完全关闭自动轮询**，只在点击刷新时读取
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
- 由于 macOS 的 `CBPeripheral.identifier` 是 UUID 而非真实 MAC，设备菜单中会优先显示**解析出的 MAC 后 5 位**，便于区分多台设备

### 轮询与超时策略

```
启动 → 蓝牙就绪 → 连接已选设备 → 读取 → 断开 → 按配置间隔排下一轮
                ↘ 连接失败/超时 → 回退到扫描重试一次 → 仍失败则提示错误并排下轮
```

- 扫描超时：15 秒
- GATT 连接 / 读取超时：20 秒
- 每轮刷新中，连接失败或超时会**自动触发一次全量扫描重试**，仍失败才向用户报错
- 蓝牙关闭 / 权限缺失 / 设备不支持 BLE 等状态都会被翻译成明确的中文提示，而不是静默失败
- 刷新间隔与模式持久化在 `UserDefaults`（`refreshMode` / `refreshIntervalMinutes`），重启后保留

---

## 项目结构

```
MiTempMonitor/
├── README.md                  # 本文档
├── LICENSE                    # MIT 许可证
├── .gitignore                 # 忽略构建产物
├── build.sh                   # 一键编译 + 打包脚本（当前架构）
├── build-universal.sh         # 一键编译 Universal 版本（arm64 + x86_64）
├── docs/
│   ├── icon.png               # 应用图标 512px (PNG, 网页可用)
│   ├── icon-256.png           # 应用图标 256px (PNG, 网页可用)
│   └── screenshot.png         # 界面演示图
├── release-notes/             # 各版本 Release 说明
│   ├── v1.1.0.md
│   └── v1.2.0.md
├── Resources/
│   ├── AppIcon.icns           # 应用图标（build.sh 会重新生成）
│   ├── Info.plist             # App 元信息（名称、图标、蓝牙用途说明、最低系统版本）
│   └── generate_icon.swift    # 运行时绘制并导出 AppIcon.icns
├── tools/
│   └── icns-to-png.py         # 把 Resources/AppIcon.icns 转成 docs/*.png
└── Sources/
    ├── main.swift             # AppKit 入口：窗口、毛玻璃容器、菜单栏、置顶、迷你模式
    ├── ContentView.swift      # SwiftUI 界面（光晕 + 完整/迷你两套布局）
    ├── BLEManager.swift       # CoreBluetooth 扫描 / 连接 / 读帧 / 刷新调度
    └── Models.swift           # 数据模型、舒适度判定、环境色、刷新配置、MiBeacon 解析
```

> `MiTempMonitor.app/` 是构建产物，不入库（已加入 `.gitignore`）。预编译版本在 [Releases](https://github.com/php737/MiTempMonitor/releases) 下载。

---

## 源码导读

### `Sources/main.swift`

用纯 AppKit 启动（`NSApplication` + `NSHostingView` 承载 SwiftUI 视图）：

- 创建窗口，样式含 `.fullSizeContentView`，标题栏透明且 `titleVisibility = .hidden`，并开启 `hasShadow`
- **窗口本体就是一个 `NSVisualEffectView`**（`.hudWindow` 材质、`.behindWindow` 混合模式、`.active` 状态）作为 `contentView`；SwiftUI 的 `NSHostingView` 以 Auto Layout 约束（上下左右贴合）嵌在它内部，并设置 `sizingOptions = []` 避免自动改尺寸
  - 这样毛玻璃是**系统级真毛玻璃**——能透出桌面壁纸，而不是画一层近似色
- **两套尺寸**：`fullSize = 320×356`、`compactSize = 276×94`；切换迷你模式时用 `frameRect(forContentRect:)` 换算 frame 并保持**窗口底边不动**（顶部缩放动画）
- `WindowState` 通过 `UserDefaults` 持久化「窗口置顶」和「紧凑模式」，切换时动态修改 `NSWindow.level`（`.floating` ↔ `.normal`）
- 手动搭建菜单栏，提供「设置… / 立即刷新 / 扫描附近设备 / 切换迷你模式 / 切换窗口置顶」及对应快捷键

### `Sources/ContentView.swift`

纯 SwiftUI 界面，零第三方依赖。几个可复用的组件：

| 组件 | 作用 |
| --- | --- |
| `AmbientGlowLayer` | 双层 `RadialGradient` 环境光晕，颜色随温度变化，0.7s 缓动过渡；用 `ignoresSafeArea(.all)` 铺满整个窗口 |
| `GlassIconButton` | 玻璃圆形图标按钮，支持 active / disabled / tooltip 三态，带一圈半透明描边 |
| `HumidityComfortBar` | 湿度条：40%–70% 为绿色舒适区，蓝色圆点指示当前湿度 |
| `BatteryLevelBar` | 电量条，按电量着色 |
| `SettingsPopoverView` | 设置浮层：刷新间隔预设 / 自定义输入 / 外观开关 / 当前设备信息 |

温度用 `.rounded` 字体 + `monospacedDigit()` 保证读数不跳动。

设备选择胶囊是 `HStack` 手工拼的：左侧状态点（灰/绿/橙）+ `Menu`（`menuIndicator(.hidden)`，箭头单独画在右侧）+ 半透明填充 + 描边胶囊。

### `Sources/BLEManager.swift`

核心状态机，`NSObject + ObservableObject + CBCentralManagerDelegate + CBPeripheralDelegate`：

- `@Published` 暴露：`bluetoothState` / `devices` / `selectedDeviceID` / `reading` / `phase` / `nextPollDate` / `refreshConfig`
- 扫描时通过**广播名包含 `LYWSD03MMC`** 或 **`FE95` 帧 Product ID 匹配**两种方式识别目标设备
- 设备列表按 RSSI 降序排序，最强的排在最前；首个发现的设备自动选中
- `updateRefreshConfig(mode:minutes:)` 负责持久化新配置，并在「仅手动」时立刻停掉轮询定时器
- `UserDefaults` 保存 `selectedDeviceID` 与已知 MAC 表，重启后仍能定位到同一台设备

### `Sources/Models.swift`

- `TempReading`：温度、湿度、电压、电池百分比、时间戳、RSSI；附带 `ambientColors(for:)` 按温度返回环境光晕配色
- `ComfortStatus.evaluate(temperatureC:humidity:)`：判定阈值（温度 < 19℃ 偏冷、> 27℃ 偏热；湿度 < 40% 偏干、> 70% 偏湿），并组合出图标与文案
- `RefreshConfig`：刷新模式（auto / manual）、间隔分钟数（1–720 夹取）、预设数组 `[1, 3, 5, 10, 30]`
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
| 想在多台设备间切换 | 点设备胶囊下拉菜单，选择对应设备 |
| 想让窗口一直显示在最上层 | 点图钉按钮（会记住状态） |
| 迷你模式下找不到设置 | 点齿轮会自动先展开完整面板，再弹出设置 |
| 自定义分钟数没生效 | 输入必须是 1–720 的整数，回车或点「应用」；填错会红字提示 |

---

## 隐私与安全

- 应用**不联网、不上传任何数据**，所有读数仅在本地显示
- 只使用 macOS 标准的 CoreBluetooth API，未申请除「蓝牙」外的任何系统权限
- 设备 MAC、UUID 等标识仅保存在本机 `UserDefaults` 中，不同步到任何服务器
- 不含第三方依赖，无遥测、无广告、无自动更新

---

## 持续集成

仓库配置了 GitHub Actions 工作流：推送 `v*` tag 会自动在 macOS runner 上跑 `build-universal.sh` 构建通用二进制、用 `ditto` 打包成 zip、并发布为 GitHub Release（含本次发布的说明文件）。

```bash
git tag -a v1.2.0 -m "v1.2.0"
git push origin v1.2.0
```

也可以在 Actions 页面手动触发。

---

## License

MIT License — 详见 [LICENSE](LICENSE)。

自由使用、修改、再分发；米家、米家温湿度计 2 等商标归小米公司所有，本项目与小米无任何隶属关系。
