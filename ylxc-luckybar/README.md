# ylxc/luckybar —— LuckyBar 的 Linux / Noctalia 实现

把 macOS 的 [LuckyBar](https://github.com/KirinAu/LuckyBar) 搬到 Linux 桌面：**一个合成栏图标 = CPU 柱 · 电池环（环内 Wi-Fi）· 音量点 · 内存柱**，左键点开详情面板（CPU / 内存 / 存储 / 网络 / 电池 / 音量与输出设备 / Wi-Fi 列表与连接），另带一个可选的实时网速栏组件。

数据全部来自 Linux 的现成接口，不依赖 macOS 的 `NSStatusItem` / CoreWLAN / CoreAudio / IOKit：

| 功能 | 数据来源 |
| --- | --- |
| CPU、内存、交换、网速、温度 | `noctalia.systemStats()`；宿主没开系统监控时回退 `noctalia.readFile` 读 `/proc/stat`、`/proc/meminfo`、`/proc/net/dev` |
| 电池电量 / 充电状态 / 剩余时间 / 外接电源 | `/sys/class/power_supply/BAT*/` 的 `capacity`、`status`、`energy_now`、`power_now`；`Mains`/`USB`/`Wireless` 的 `online` |
| 低电量模式 | `/sys/firmware/acpi/platform_profile`（`low-power`/`quiet`），否则 `powerprofilesctl get` 为 `power-saver` |
| 内存压力 | `/proc/pressure/memory` 的 `some avg10`（<10 正常、10–30 偏高、≥30 告急） |
| GPU 使用率 | `noctalia.systemStats().gpu`；宿主没给时退回 Intel i915 的 `/sys/class/drm/card*/gt_act_freq_mhz` 与 `gt_max_freq_mhz` 的比值（近似） |
| 根文件系统占用 | `noctalia.diskStats("/")`（宿主 statvfs 快照） |
| 屏幕亮度 | `/sys/class/backlight/*/brightness` 与 `max_brightness` |
| 音量、静音、输出设备切换 | `wpctl get-volume @DEFAULT_AUDIO_SINK@`、`wpctl set-volume`、`wpctl set-mute`、`pactl list/show sinks`、`pactl set-default-sink` |
| Wi-Fi 当前连接、附近网络、连接 | `LC_ALL=C nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list`、`nmcli device wifi connect`（argv 数组，不经过 shell） |
| 存储占用 | `noctalia.diskStats("/")`（宿主 statvfs 快照） |

## 效果

![合成图标三种状态](docs/icon.png)

图标几何直接取自上游 `StatusIcon.swift` / `ActivityMeter.swift`（20×20 网格），由 `lib/icon.luau` 生成 SVG 后写进插件数据目录，再交给 `ui.image` 渲染：

- **电池环**：圆心 (10,10)、半径 8.7、线宽 1.9、圆头，从 212° 顺时针扫 244°，底部 116° 缺口正好放音量点；外接电源绿、低电量模式黄、≤20% 红，其余跟随主题文字色
- **环顶**：充电显示闪电、接通电源未充电显示插头、用电池显示电量数字（矢量笔画，环上自动挖出等宽缺口）
- **布局**：从左到右依次是「GPU、磁盘、圆图标、CPU、内存」，任一竖条都可在设置里单独关闭
- **环内 Wi-Fi**：圆点 + 两道 ±45° 弧（半径 3.3 / 6.0，线宽 1.6），信号不足的弧用 0.28 透明度，断网时画斜线
- **音量点**：4 个点沿半径 8.7 的环排在底部（237°/259°/281°/303°），按 `level*4` 连续渐亮，静音时全部 0.28；**点的颜色表示屏幕亮度**，亮度 0 → 0.5 → 1 线性插值 `#7a5a00`（暗黄）→ `#ffcc00`（亮黄）→ `#ffffff`（白）
- **活动竖条**：共四根（4pt×17pt、圆角 2pt、间距 2.5pt、距图标 4pt），自下而上填充
  - 左侧：GPU（最外）、根文件系统 `/` 占用（靠图标）；GPU ≥75% 橙、≥90% 红；磁盘 ≥80% 橙、≥90% 红
  - 右侧：CPU（靠图标）、内存（最外）；CPU ≥75% 橙、≥90% 红，内存按 PSI 压力 ≥2 橙、≥4 红
- 任一元素都能在设置里关掉，剩余元素自动左移补位

## 文件结构

```
plugin.toml            清单：7 个插件设置、2 个栏组件、1 个后台服务、1 个面板
bar.luau               栏组件：合成图标（SVG → ui.image），左键面板、右键刷新
netspeed.luau          栏组件：实时网速条（↓ 下载 / ↑ 上传，可选加进栏）
service.luau           后台服务：每 1s 采样快照 → noctalia.state("luckybar.snap")
panel.luau             详情面板：概览 + 音量/输出设备 + Wi-Fi 列表与密码输入
lib/luckybar.luau      共享：设置兜底、单位换算、图标量化、命令输出解析
lib/icon.luau          SVG 合成图标生成（纯函数）
tests/                 luau CLI 离线测试（假宿主，不碰本机音量 / Wi-Fi）
docs/icon.png          图标预览（由 lib/icon.luau 生成）
```

## 安装与启用

1. 把本目录放到 `~/.local/share/noctalia/plugins/ylxc-luckybar/`。
2. **设置 → 插件** → 启用 **LuckyBar**（`ylxc/luckybar`）。命令：`noctalia msg plugins enable ylxc/luckybar`。
3. 把组件加进栏：**设置 → 栏** → 添加组件 → `ylxc` / `luckybar` / `icon`；需要网速条再加 `netspeed`。
   也可以手写配置（`~/.local/state/noctalia/settings.toml`）：

   ```toml
   [bar.default]
   center = ["disk", "luckybar", "clock"]   # 名字随你，位置随你

   [widget.luckybar]
   type = "ylxc/luckybar:icon"

   [widget.luckybar_speed]
   type = "ylxc/luckybar:netspeed"
   ```

   改完执行 `noctalia msg config-reload`。
4. 左键图标打开面板（组件手势里默认绑定 `panel-toggle ylxc/luckybar:panel`）；右键立刻重新采样。

## 配置（设置 → 插件 → LuckyBar 的齿轮）

| 键 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `show_cpu_bars` | bool | `true` | 合成图标左侧的 CPU 柱 |
| `show_mem_bars` | bool | `true` | 合成图标右侧的内存柱（高占用转色） |
| `show_gpu_bars` | bool | `true` | 合成图标左侧最外的 GPU 竖条 |
| `show_disk_bars` | bool | `true` | 合成图标左侧靠图标的根文件系统 `/` 占用竖条 |
| `show_wifi` | bool | `true` | 电池环中间的 Wi-Fi 弧线 |
| `show_volume_dots` | bool | `true` | 电池环右侧的 4 个音量点 |
| `icon_height` | int（10–32） | `20` | 整个图标在栏内的高度（像素），宽度按比例自动算 |
| `show_speed_rx` | bool | `true` | 网速组件里显示下载速率 |
| `show_speed_tx` | bool | `true` | 网速组件里显示上传速率 |

## 面板操作

- **标题**：面板顶部**水平居中**显示与栏图标同几何的**大号合成图标**（40px 高，随快照实时更新），不再显示文字标题；刷新/关闭按钮仍在右上角。
- **概览**：每项一行，格式为「图标 · 名称 · 占用条 · 百分比」：CPU、内存、存储 `/`、电池、屏幕亮度；网络为「图标 · 名称 · 下行/上行速率」并放在最后。名称使用定宽容器，占用条起点对齐；百分比按阈值变色，占用条跟随主题色。
- **音量**：滑块拖动时只做本地预览，松手（`onDragEnd`）才执行一次 `wpctl set-volume`；喇叭按钮切换静音；「输出设备 · N」标题行可点击折叠/展开输出设备列表，列表项点击即 `pactl set-default-sink`。
- **Wi-Fi**：「附近网络 · N」标题行可点击折叠/展开网络列表；点网络行先尝试直接连接（已保存的配置会直接连上）；`nmcli` 返回需要密码时展开密码输入框，密码以 argv 传给 `nmcli device wifi connect <ssid> password <pw>`，不经过 shell。
- 面板打开期间每秒随快照重绘；关闭后忽略更新。

## 与 macOS 原版的差异

- **刘海两侧的黑色网速条**：Wayland 没有刘海概念，改成独立的 `netspeed` 栏组件（可放栏的任意位置）。
- **蓝牙耳机蓝色图标**：未实现；需要时可另加一条 `bluetoothctl devices Connected` 采样。
- **到 100% 的充电/插头语义**：`/sys` 里 `status=Not charging` 且 `online=1` 按原版「插头」处理。
- **记住 Wi-Fi 密码**：由 NetworkManager 自己管理，插件不落盘任何密码。
- **钥匙串 / Location 权限 / DMG 公证**：Linux 上不需要。

## 自检

```bash
# 清单 / 翻译 / 设置键交叉校验（不启动 shell）
noctalia plugins lint ~/.local/share/noctalia/plugins/ylxc-luckybar

# luau 离线测试：lib / icon / bar / panel / service 五组
bash ~/.local/share/noctalia/plugins/ylxc-luckybar/tests/run.sh
```

## License

MIT
