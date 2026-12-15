--!nocheck
-- lib/icon.luau 的 SVG 生成断言（几何对齐原版 StatusIcon.swift / ActivityMeter.swift）

local palette = {
    on_surface = "#e6e6e6",
    green = "#34c759",
    red = "#ff3b30",
    yellow = "#ffcc00",
}

-- 全部元素：左侧 GPU 30% + 磁盘 98%，右侧 CPU 45% + 内存 82%，
-- 接通电源但未充电（插头）、80%、Wi-Fi 满格、音量 75%
-- 宽度 = 左 12.0833 + 图标 20 + 右 12.0833 = 44.1667
local svg, w, h = icon.build({
    palette = palette,
    gpu = 0.3,
    disk = 0.98,
    cpu = 0.45,
    mem = 0.82,
    gpuColor = "#e6e6e6",
    diskColor = "#ff9500",
    cpuColor = "#e6e6e6",
    memColor = "#ff9500",
    volume = 0.75,
    wifi = { connected = true, bars = 3 },
    battery = { percent = 80, charging = false, plug = true },
})
eq(h, 20, "icon height")
ok(math.abs(w - 44.1667) < 0.01, "icon width with two bars on each side")
contains(svg, 'viewBox="0 0 44.167 20.000"', "icon viewBox")
contains(svg, 'A 8.700 8.700', "battery ring radius 8.7")
contains(svg, 'stroke="#34c759"', "plugged ring is green")
eq(countOf(svg, 'stroke-opacity="0.280"'), 2, "ring track split around the top gap")
contains(svg, '<rect x="7.7" y="1.700" width="4.6" height="2.9" rx="1.1"', "plug body from original geometry")
eq(countOf(svg, '<rect x="8.5"') + countOf(svg, '<rect x="10.6"'), 2, "plug prongs")
contains(svg, 'A 3.300 3.300', "wifi inner arc r=3.3")
contains(svg, 'A 6.000 6.000', "wifi outer arc r=6.0")
eq(countOf(svg, 'r="1.1"'), 4, "four volume dots on ring")

-- 左侧两根竖条：GPU 在最外（x=0），磁盘靠图标（x=5.417）
contains(svg, '<rect x="0.000" y="2.917" width="3.333" height="14.167" rx="1.667"', "gpu outer bar track")
contains(svg, '<rect x="5.417" y="2.917" width="3.333" height="14.167" rx="1.667"', "disk inner bar track")
contains(svg, '<path d="M 0.000 12.833', "gpu fill 30% (bottom-up)")
contains(svg, '<path d="M 5.417 3.200', "disk fill 98% (bottom-up)")
contains(svg, '<g transform="translate(12.083 0)">', "round icon shifted right by the left bars")
-- 右侧 CPU/内存竖条仍在图标右侧
contains(svg, '<rect x="35.417"', "cpu bar right of icon")
contains(svg, '<rect x="40.833"', "memory bar right of icon")
-- 4 根轨道 + 4 个插头矩形 = 8 个 rect（四根条的填充都是部分高度 → path）
eq(countOf(svg, '<rect '), 8, "4 bar tracks + 4 plug rects")
contains(svg, 'fill="#ff9500"', "disk/memory bar orange")
contains(svg, 'fill="#e6e6e6"', "plug + gpu/cpu fill ink")

-- 充电：环顶是闪电（不是插头），环仍为绿色
local chargingSvg = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    cpu = 0.82,
    mem = 0.92,
    cpuColor = "#ff9500",
    memColor = "#ff3b30",
    volume = 0.5,
    wifi = { connected = true, bars = 2 },
    battery = { percent = 62, charging = true, plug = true },
})
contains(chargingSvg, 'stroke="#34c759"', "charging ring green")
contains(chargingSvg, 'fill="#e6e6e6"/>', "bolt filled with ink (not green)")
eq(countOf(chargingSvg, '<rect '), 2, "no plug; only 2 bar tracks remain rects")
eq(countOf(chargingSvg, '<path d="M'), 9, "2 track + 2 progress + bolt + 2 wifi arcs + 2 partial bar fills")

-- 用电池：环顶显示电量数字（矢量笔画，不是插头/闪电）
local batterySvg, bw = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    cpu = 0.1,
    mem = 0.5,
    cpuColor = "#e6e6e6",
    memColor = "#e6e6e6",
    volume = 0.3,
    wifi = { connected = true, bars = 3 },
    battery = { percent = 67, charging = false, plug = false },
})
ok(math.abs(bw - 32.0833) < 0.01, "on-battery width with two right bars")
contains(batterySvg, 'translate(6.500 0.800) scale(1.000)', "67 first digit position")
contains(batterySvg, 'translate(10.200 0.800) scale(1.000)', "67 second digit position")
eq(countOf(batterySvg, 'stroke-linejoin="round"'), 2, "two vector digits drawn")
eq(countOf(batterySvg, '<rect '), 2, "no plug rects: only two bar tracks")
contains(batterySvg, 'stroke="#e6e6e6"', "normal ring uses ink")
contains(batterySvg, 'A 8.700 8.700', "ring still split around percentage gap")

-- 100% 时数字缩小到 6.2/7.2
local fullSvg = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    showCpu = false,
    showMem = false,
    battery = { percent = 100, charging = false, plug = false },
})
contains(fullSvg, 'scale(0.861)', "100% digits scaled down")

-- 低电量（<=20%）红环；低电量模式（power-saver）黄环
local lowSvg = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    showCpu = false,
    showMem = false,
    battery = { percent = 15, charging = false, plug = false },
})
contains(lowSvg, 'stroke="#ff3b30"', "low battery ring red")
local yellowSvg = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    showCpu = false,
    showMem = false,
    battery = { percent = 50, charging = false, plug = false, lowPower = true },
})
contains(yellowSvg, 'stroke="#ffcc00"', "low power mode ring yellow")

-- 没有电池：整圈（无缺口），文字色
local noBattery = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    showCpu = false,
    showMem = false,
    showWifi = false,
    showVolume = false,
})
contains(noBattery, 'viewBox="0 0 20.000 20.000"', "icon only width 20")
eq(countOf(noBattery, 'stroke-linejoin="round"'), 0, "no percentage digits without battery")
eq(countOf(noBattery, 'stroke-opacity="0.280"'), 1, "full track arc without top gap")

-- 断网：画斜线，Wi-Fi 点/弧全部 0.28 透明度
local offlineSvg = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    showCpu = false,
    showMem = false,
    battery = nil,
    wifi = { connected = false, bars = 0 },
})
ok(countOf(offlineSvg, 'fill-opacity="0.280"') >= 3, "wifi dot and arcs dim when disconnected")
contains(offlineSvg, 'L 13.800 14.200', "wifi slash endpoint from original geometry")

-- 关闭元素：宽度收缩
local _, onlyCpuW = icon.build({ palette = palette, showGpu = false, showDisk = false, showMem = false, battery = nil })
ok(math.abs(onlyCpuW - 26.6667) < 0.01, "width with one right bar")
local _, onlyLeftW = icon.build({ palette = palette, showCpu = false, showMem = false, showDisk = false, battery = nil })
ok(math.abs(onlyLeftW - 26.6667) < 0.01, "width with one left bar (gpu)")
local _, bothLeftW = icon.build({ palette = palette, showCpu = false, showMem = false, battery = nil })
ok(math.abs(bothLeftW - 32.0833) < 0.01, "width with two left bars, no right bars")
local _, noBarsW = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    showCpu = false,
    showMem = false,
    battery = nil,
})
ok(math.abs(noBarsW - 20) < 0.01, "width with no bars at all")
local noWifiSvg = icon.build({ palette = palette, showWifi = false, wifi = { connected = true, bars = 3 } })
eq(countOf(noWifiSvg, 'A 3.300 3.300'), 0, "showWifi=false removes wifi arcs")
eq(countOf(noWifiSvg, 'r="1.15"'), 0, "showWifi=false removes wifi dot")
local noDots = icon.build({ palette = palette, showVolume = false, volume = 1 })
eq(countOf(noDots, 'r="1.1"'), 0, "showVolume=false removes volume dots")

-- 活动条填充高度随负载变化（至少 2pt）：全满用圆角矩形，部分用路径
local barsSvg = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    cpu = 1,
    mem = 0.25,
    cpuColor = "#e6e6e6",
    memColor = "#ff9500",
    battery = nil,
})
contains(barsSvg, 'rx="1.667"', "bar corner radius 2pt scaled")
eq(countOf(barsSvg, '<rect '), 3, "2 bar tracks + 1 full cpu fill rect")
contains(barsSvg, '<path d="M 28.750', "partial memory bar uses bottom-rounded path")

-- 音量点颜色由 dotColor 决定（屏幕亮度色），未给时跟随文字色
local dimDotSvg = icon.build({
    palette = palette,
    showGpu = false,
    showDisk = false,
    showCpu = false,
    showMem = false,
    showWifi = false,
    volume = 1,
    dotColor = "#ffcc00",
    battery = nil,
})
eq(countOf(dimDotSvg, 'fill="#ffcc00"'), 4, "four volume dots use dotColor")
eq(countOf(dimDotSvg, 'r="1.1"'), 4, "four volume dots still present")
