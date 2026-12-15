--!nocheck
-- ══════════════════════════════════════════════════════════════════════════
-- lib/icon.luau —— 把 LuckyBar 的合成图标画成 SVG
--
-- 宿主只有 ui.glyph / ui.label / ui.box / ui.progress，没有弧线原语，所以电池环、
-- 环内的 Wi-Fi 弧线和充电闪电都用 SVG 画，写好文件后交给 ui.image 渲染。
--
-- 一个 24 单位高的横向图标，从左到右依次是：
--   CPU 柱（3 根）· 电池环（中间是 Wi-Fi）· 音量点（4 个）· 内存柱（3 根）
-- 任一元素都可以用设置关掉；关掉后右侧元素自动左移，不留下空洞。
--
-- 只负责生成 SVG 文本，不碰文件系统（tests/ 里直接断言输出字符串）。
-- ══════════════════════════════════════════════════════════════════════════

local M = {}

local HEIGHT = 24
local GAP = 4

local CPU_WIDTH = 8
local RING_WIDTH = 19
local DOTS_WIDTH = 15
local MEM_WIDTH = 8

-- 电池环几何
local RING_R = 8.2
local RING_STROKE = 2

local function num(v)
    return string.format("%.2f", v)
end

--- 3 根柱子：高度 9 / 13 / 17，底部对齐在 y=20；亮的柱不透明，未亮的 22%
local function barsSvg(x, lit, color)
    local out = {}
    for i = 1, 3 do
        local h = 5 + i * 4
        local opacity = "0.22"
        if i <= lit then
            opacity = "1"
        end
        out[#out + 1] = string.format(
            '<rect x="%s" y="%s" width="2" height="%d" rx="1" fill="%s" fill-opacity="%s"/>',
            num(x + (i - 1) * 3),
            num(20 - h),
            h,
            color,
            opacity
        )
    end
    return table.concat(out)
end

--- 4 个音量点：半径 1.4，间距 4，垂直居中在 y=12
local function dotsSvg(x, filled, color)
    local out = {}
    for i = 1, 4 do
        local opacity = "0.22"
        if i <= filled then
            opacity = "1"
        end
        out[#out + 1] = string.format(
            '<circle cx="%s" cy="12" r="1.4" fill="%s" fill-opacity="%s"/>',
            num(x + 1.4 + (i - 1) * 4),
            color,
            opacity
        )
    end
    return table.concat(out)
end

--- Wi-Fi 的弧线：以底部圆点为圆心，左右各 45°，画在环内部
local function wifiArc(cx, dotY, r, color)
    local dx = r * 0.70710678
    return string.format(
        '<path d="M %s %s A %s %s 0 0 1 %s %s" fill="none" stroke="%s" stroke-width="1.5" stroke-linecap="round"/>',
        num(cx - dx),
        num(dotY - dx),
        num(r),
        num(r),
        num(cx + dx),
        num(dotY - dx),
        color
    )
end

--- 充电闪电：压在电池环顶部的小图形（局部坐标，相对环心）
local function boltSvg(cx, cy, color)
    local pts = {
        { 1.3, -11.2 },
        { -1.6, -7.2 },
        { 0.3, -7.2 },
        { -0.6, -4.2 },
        { 2.2, -8.4 },
        { 0.2, -8.4 },
    }
    local parts = {}
    for i, p in ipairs(pts) do
        parts[#parts + 1] = string.format("%s %s", num(cx + p[1]), num(cy + p[2]))
    end
    return string.format('<path d="M %s Z" fill="%s"/>', table.concat(parts, " L "), color)
end

--- 电池环：底环 + 按电量画出的进度弧 + 环内 Wi-Fi + 充电闪电
local function ringSvg(x, opts, palette)
    local cx = x + RING_WIDTH / 2
    local cy = HEIGHT / 2
    local out = {}

    local track = palette.on_surface or "#e6e6e6"
    local accent = palette.accent or track

    -- 底环
    out[#out + 1] = string.format(
        '<circle cx="%s" cy="%s" r="%s" fill="none" stroke="%s" stroke-opacity="0.22" stroke-width="%d"/>',
        num(cx),
        num(cy),
        num(RING_R),
        track,
        RING_STROKE
    )

    -- 进度弧（顺时针，从 12 点开始）
    local battery = opts.battery
    if type(battery) == "table" and type(battery.percent) == "number" then
        local frac = math.max(0, math.min(1, battery.percent / 100))
        if frac > 0.002 then
            local circumference = 2 * math.pi * RING_R
            local dash = math.max(0.01, circumference * frac)
            local ringColor = opts.batteryColor or track
            out[#out + 1] = string.format(
                '<circle cx="%s" cy="%s" r="%s" fill="none" stroke="%s" stroke-width="%d" stroke-linecap="round" stroke-dasharray="%s %s" transform="rotate(-90 %s %s)"/>',
                num(cx),
                num(cy),
                num(RING_R),
                ringColor,
                RING_STROKE,
                num(dash),
                num(circumference),
                num(cx),
                num(cy)
            )
        end
    end

    -- 环内的 Wi-Fi
    local dotY = cy + 4.6
    local wifiOn = opts.showWifi ~= false
    local bars = wifiOn and (opts.wifiBars or 0) or 0
    if bars > 0 then
        local radii = { 2.4, 4.0, 5.6 }
        for i = 1, math.min(3, bars) do
            local r = radii[i]
            out[#out + 1] = wifiArc(cx, dotY, r, accent)
        end
    end
    out[#out + 1] = string.format(
        '<circle cx="%s" cy="%s" r="1.1" fill="%s" fill-opacity="%s"/>',
        num(cx),
        num(dotY),
        accent,
        bars > 0 and "1" or "0.3"
    )

    -- 充电闪电
    if type(battery) == "table" and battery.charging then
        out[#out + 1] = boltSvg(cx, cy, palette.green or "#3fb950")
    end

    return table.concat(out)
end

--- 生成图标 SVG
--- opts:
---   showCpu, showMem, showWifi, showVolume  bool
---   cpuBars, memBars    0..3      （见 luckybar.bars）
---   volumeDots          0..4      （见 luckybar.volumeDots）
---   wifiBars            0..3      （见 luckybar.signalBars）
---   battery             { percent, charging, plug } 或 nil
---   batteryColor        十六进制颜色（见 luckybar.batteryColor）
---   memColor            内存柱颜色
---   palette             { on_surface, tertiary, error, green }
--- 返回 svg 文本、宽、高（宽随显示的元素变化）
function M.build(opts)
    opts = opts or {}
    local palette = opts.palette or {}
    local onSurface = palette.on_surface or "#e6e6e6"
    local memColor = opts.memColor or palette.tertiary or onSurface

    local cursor = 0
    local parts = {}

    local function place(width, draw)
        if cursor > 0 then
            cursor += GAP
        end
        parts[#parts + 1] = draw(cursor)
        cursor += width
    end

    if opts.showCpu ~= false then
        place(CPU_WIDTH, function(x)
            return barsSvg(x, opts.cpuBars or 0, onSurface)
        end)
    end

    place(RING_WIDTH, function(x)
        return ringSvg(x, opts, palette)
    end)

    if opts.showVolume ~= false then
        place(DOTS_WIDTH, function(x)
            return dotsSvg(x, opts.volumeDots or 0, onSurface)
        end)
    end

    if opts.showMem ~= false then
        place(MEM_WIDTH, function(x)
            return barsSvg(x, opts.memBars or 0, memColor)
        end)
    end

    local width = cursor
    if width <= 0 then
        width = 1
    end

    local svg = string.format(
        '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>',
        width,
        HEIGHT,
        width,
        HEIGHT,
        table.concat(parts)
    )
    return svg, width, HEIGHT
end

return M
