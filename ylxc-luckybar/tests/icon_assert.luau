--!nocheck
-- lib/icon.luau 的 SVG 生成断言

local palette = {
    on_surface = "#ffffff",
    accent = "#ffffff",
    tertiary = "#d29922",
    error = "#f85149",
    green = "#3fb950",
}

-- 全元素：宽 8 + 4 + 19 + 4 + 15 + 4 + 8 = 62，高 24
local svg, w, h = icon.build({
    palette = palette,
    cpuBars = 2,
    memBars = 1,
    volumeDots = 3,
    wifiBars = 2,
    battery = { percent = 67, charging = false, plug = false },
    batteryColor = "#ffffff",
})
eq(w, 62, "icon full width")
eq(h, 24, "icon height")
contains(svg, 'viewBox="0 0 62 24"', "icon viewBox")
eq(countOf(svg, "<rect "), 6, "icon rect count (cpu 3 + mem 3)")
eq(countOf(svg, '<path d="M'), 2, "icon wifi arc count")
eq(countOf(svg, "stroke-dasharray"), 1, "icon ring progress arc")
contains(svg, 'stroke-dasharray="34.52 51.52"', "icon ring dash for 67%")
contains(svg, 'fill="#d29922"', "icon mem bars color tertiary")
eq(countOf(svg, 'fill-opacity="1"'), 7, "icon lit elements (2 cpu + 1 mem + 3 dots + wifi dot)")

-- 充电：多一个闪电（绿色）
local chargingSvg = icon.build({
    palette = palette,
    cpuBars = 0,
    memBars = 0,
    volumeDots = 0,
    wifiBars = 3,
    battery = { percent = 80, charging = true, plug = true },
    batteryColor = "#3fb950",
})
eq(countOf(chargingSvg, '<path d="M'), 4, "charging icon has bolt path (3 arcs + bolt)")
contains(chargingSvg, 'fill="#3fb950"', "charging bolt green")
contains(chargingSvg, 'stroke="#3fb950"', "charging ring green")

-- 没有电池：没有进度弧
local noBattery = icon.build({ palette = palette, battery = nil })
eq(countOf(noBattery, "stroke-dasharray"), 0, "no battery no ring arc")
eq(countOf(noBattery, '<path d="M'), 0, "no wifi no arcs")

local _, noCpuW = icon.build({ palette = palette, showCpu = false, battery = nil })
eq(noCpuW, 50, "icon width without CPU bars")
local _, noVolW = icon.build({ palette = palette, showVolume = false, battery = nil })
eq(noVolW, 43, "icon width without volume dots")
local _, noMemW = icon.build({ palette = palette, showMem = false, battery = nil })
eq(noMemW, 50, "icon width without memory bars")
local _, ringOnlyW = icon.build({
    palette = palette,
    showCpu = false,
    showVolume = false,
    showMem = false,
    battery = nil,
})
eq(ringOnlyW, 19, "icon width ring only")
local noWifiSvg = icon.build({ palette = palette, showWifi = false, wifiBars = 3 })
eq(countOf(noWifiSvg, '<path d="M'), 0, "showWifi=false draws no arcs")
