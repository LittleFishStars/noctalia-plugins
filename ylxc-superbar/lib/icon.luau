--!nocheck
-- ══════════════════════════════════════════════════════════════════════════
-- lib/icon.luau —— 按原版 LuckyBar 的几何画合成图标（SVG）
--
-- 几何直接取自 KirinAu/LuckyBar 的 Sources/LuckyBar/StatusIcon.swift 与
-- ActivityMeter.swift（20 x 20 网格，AppKit 的 y 轴向上；这里统一换算成 y 向下）：
--
--   * 电池环：圆心 (10,10)，半径 8.7，线宽 1.9，圆头；从 212° 顺时针扫 244°，
--     底部留 116° 缺口给音量点
--   * 环顶：充电显示闪电、接通电源未充电显示插头、用电池显示电量数字，
--     并在环上挖出等宽的缺口（原版用 clear 混合擦除，这里改成把弧切成两段）
--   * Wi-Fi：顶点 (10, 6.7)，圆点半径 1.15，两道弧半径 3.3 / 6.0、±45°、
--     线宽 1.6 圆头；信号不足的弧用 0.28 透明度，断网时画斜线
--   * 音量点：在半径 8.7 的环上，角度 237° / 259° / 281° / 303°，半径 1.1，
--     透明度 0.28 + 0.72 * clamp(level*4 - i)（连续渐亮，不是按格跳）
--   * 活动竖条：在图标右侧（原版 ActivityMeter），宽 4pt、高 17pt、圆角 2pt、
--     间距 2.5pt、距图标 4pt；轨道 0.28 透明度，填充自下而上（至少 2pt）
--
-- 只负责生成 SVG 文本，不碰文件系统。
-- ══════════════════════════════════════════════════════════════════════════

local M = {}

local SIDE = 20
local CENTER = 10
local RADIUS = 8.7
local RING_WIDTH = 1.9
local DIM = 0.28
local SWEEP = 244
local START = 212

-- ActivityMeter 的尺寸（原版单位 pt；图标 20 单位 = 24pt，按 20/24 换算成 20 网格单位）
local PT = 20 / 24
local BAR_LEADING = 4 * PT
local BAR_WIDTH = 4 * PT
local BAR_GAP = 2.5 * PT
local BAR_HEIGHT = 17 * PT
local BAR_RADIUS = 2 * PT
local BAR_TOP = (SIDE - BAR_HEIGHT) / 2
local BAR_BOTTOM = BAR_TOP + BAR_HEIGHT

local function f(v)
    return string.format("%.3f", v)
end

-- 20 网格里 AppKit 坐标 (x,y) → SVG (x, 20-y)
local function p(x, y)
    return f(x), f(SIDE - y)
end

-- ── 环 ───────────────────────────────────────────────────────────────────

--- 角度参数 t（0..1）→ 圆上坐标（SVG y 向下）；角度从 212° 顺时针扫 244°
local function ringPoint(r, t)
    local deg = START - SWEEP * t
    local rad = math.rad(deg)
    return CENTER + r * math.cos(rad), CENTER - r * math.sin(rad)
end

--- t 区间 [a,b] 与顶部缺口 [g0,g1] 求差，返回若干连续段
local function subtractGap(a, b, g0, g1, hasGap)
    local out = {}
    if b <= a then
        return out
    end
    if not hasGap then
        out[#out + 1] = { a, b }
        return out
    end
    if b <= g0 or a >= g1 then
        out[#out + 1] = { a, b }
        return out
    end
    if a < g0 then
        out[#out + 1] = { a, math.min(b, g0) }
    end
    if b > g1 then
        out[#out + 1] = { math.max(a, g1), b }
    end
    return out
end

local function arcSegments(r, color, opacity, width, t0, t1, g0, g1, hasGap)
    local out = {}
    for _, seg in ipairs(subtractGap(t0, t1, g0, g1, hasGap)) do
        local a, b = seg[1], seg[2]
        local x0, y0 = ringPoint(r, a)
        local x1, y1 = ringPoint(r, b)
        local delta = SWEEP * (b - a)
        local large = delta > 180 and 1 or 0
        out[#out + 1] = string.format(
            '<path d="M %s %s A %s %s 0 %d 1 %s %s" fill="none" stroke="%s" stroke-opacity="%s" stroke-width="%s" stroke-linecap="butt"/>',
            f(x0),
            f(y0),
            f(r),
            f(r),
            large,
            f(x1),
            f(y1),
            color,
            f(opacity),
            f(width)
        )
    end
    return table.concat(out)
end

--- 圆头端帽（环两端 / 进度端点用；缺口边缘保持平头）
local function capDot(r, t, color, opacity, width)
    local x, y = ringPoint(r, t)
    local radius = width / 2
    return string.format(
        '<circle cx="%s" cy="%s" r="%s" fill="%s" fill-opacity="%s"/>',
        f(x),
        f(y),
        f(radius),
        color,
        f(opacity)
    )
end

local function inGap(t, g0, g1, hasGap)
    return hasGap and t > g0 and t < g1
end

--- 画一段环：track 或 progress。fraction 0..1，t0 固定 0。
local function ringStroke(fraction, color, opacity, gap, hasGap)
    if fraction <= 0 then
        return ""
    end
    local out = {}
    out[#out + 1] = arcSegments(RADIUS, color, opacity, RING_WIDTH, 0, fraction, gap[1], gap[2], hasGap)

    -- 起点端帽（t=0，永远不在顶部缺口里）
    out[#out + 1] = capDot(RADIUS, 0, color, opacity, RING_WIDTH)

    -- 终点端帽：t=1（整圈 / track）或进度端点；落进缺口时原版会被擦掉，这里不加
    local endT = fraction
    if endT > 0.0005 and endT < 0.9995 or (fraction >= 0.9995 and not hasGap) then
        if not inGap(endT, gap[1], gap[2], hasGap) then
            out[#out + 1] = capDot(RADIUS, math.min(endT, 1), color, opacity, RING_WIDTH)
        end
    end
    return table.concat(out)
end

-- ── 环顶的电源标记 / 电量数字 ──────────────────────────────────────────────

-- 原版 StatusIcon.drawPower 的闪电顶点（AppKit 坐标，y 向上）
local BOLT = {
    { 10.9, 20 },
    { 7.6, 16.3 },
    { 9.6, 16.3 },
    { 9.1, 13.6 },
    { 12.4, 17.3 },
    { 10.4, 17.3 },
}

local function boltSvg(color)
    local parts = {}
    for _, pt in ipairs(BOLT) do
        local x, y = p(pt[1], pt[2])
        parts[#parts + 1] = string.format("%s %s", x, y)
    end
    return string.format('<path d="M %s Z" fill="%s"/>', table.concat(parts, " L "), color)
end

--- 接通电源但未充电：竖着的插头（两根插脚、机身、一截线），坐标来自原版
local function plugSvg(color)
    -- 插脚 (8.5,18,0.9,2) 与 (10.6,18,0.9,2)：y 向上坐标 → SVG 顶部
    local prongY = SIDE - 18 - 2 -- = 0
    local bodyY = SIDE - 15.4 - 2.9
    local cordY = SIDE - 14.2 - 1.5
    return string.format(
        '<rect x="8.5" y="%s" width="0.9" height="2" fill="%s"/>'
            .. '<rect x="10.6" y="%s" width="0.9" height="2" fill="%s"/>'
            .. '<rect x="7.7" y="%s" width="4.6" height="2.9" rx="1.1" fill="%s"/>'
            .. '<rect x="9.5" y="%s" width="1" height="1.5" fill="%s"/>',
        f(prongY),
        color,
        f(prongY),
        color,
        f(bodyY),
        color,
        f(cordY),
        color
    )
end

-- 数字是矢量笔画（不依赖 SVG 文字渲染）：每个数字占 3.3 x 5.0 的格子
local DIGIT_ADVANCE = 3.7
local DIGIT_TOP = 0.8

local DIGIT_PATHS = {
    ["0"] = "M 1.0 0 H 2.3 Q 3.3 0 3.3 1 V 4 Q 3.3 5 2.3 5 H 1.0 Q 0 5 0 4 V 1 Q 0 0 1.0 0 Z",
    ["1"] = "M 0.8 1.2 L 1.8 0.2 V 5",
    ["2"] = "M 0.2 1.1 Q 0.4 0 1.7 0 Q 3.2 0 3.2 1.3 Q 3.2 2.3 1.5 3.3 L 0.1 5 H 3.4",
    ["3"] = "M 0.3 0.9 Q 0.6 0 1.7 0 Q 3.2 0 3.2 1.2 Q 3.2 2.3 1.5 2.4 Q 3.4 2.5 3.4 3.7 Q 3.4 5 1.7 5 Q 0.5 5 0.0 4.1",
    ["4"] = "M 2.5 5 V 0 L 0.1 3.4 H 3.4",
    ["5"] = "M 3.2 0 H 0.5 L 0.3 2.3 Q 1.0 1.9 1.8 1.9 Q 3.3 1.9 3.3 3.45 Q 3.3 5 1.7 5 Q 0.6 5 0.0 4.2",
    ["6"] = "M 3.0 0.6 Q 2.4 0 1.6 0 Q 0.1 0 0.1 2.6 V 3.6 Q 0.1 5 1.7 5 Q 3.3 5 3.3 3.5 Q 3.3 2.1 1.8 2.1 Q 0.6 2.1 0.1 2.9",
    ["7"] = "M 0.1 0 H 3.3 L 1.4 5",
    ["8"] = "M 1.7 2.35 Q 0.25 2.3 0.25 1.15 Q 0.25 0 1.7 0 Q 3.15 0 3.15 1.15 Q 3.15 2.3 1.7 2.35 Q 0.05 2.4 0.05 3.7 Q 0.05 5 1.7 5 Q 3.35 5 3.35 3.7 Q 3.35 2.4 1.7 2.35 Z",
    ["9"] = "M 0.4 4.4 Q 1.0 5 1.8 5 Q 3.3 5 3.3 2.4 V 1.4 Q 3.3 0 1.7 0 Q 0.1 0 0.1 1.5 Q 0.1 2.9 1.6 2.9 Q 2.8 2.9 3.3 2.1",
}

--- 电量百分比文字（居中在环顶，原版用粗体圆角数字）
local function percentSvg(percent, color)
    local text = tostring(percent)
    local scale = percent >= 100 and (6.2 / 7.2) or 1
    local totalW = (#text * DIGIT_ADVANCE - 0.4) * scale
    local startX = CENTER - totalW / 2
    local out = {}
    for i = 1, #text do
        local ch = text:sub(i, i)
        local path = DIGIT_PATHS[ch]
        if path ~= nil then
            local tx = startX + (i - 1) * DIGIT_ADVANCE * scale
            out[#out + 1] = string.format(
                '<path transform="translate(%s %s) scale(%s)" d="%s" fill="none" stroke="%s" stroke-width="1.05" stroke-linecap="round" stroke-linejoin="round"/>',
                f(tx),
                f(DIGIT_TOP),
                f(scale),
                path,
                color
            )
        end
    end
    return table.concat(out), totalW
end

--- 顶部缺口半角（度）：原版把“电源标记宽 5.3 / 文字宽”的两侧各留 1 单位
local function gapHalfAngle(contentWidth)
    local ratio = math.min((contentWidth / 2 + 1) / RADIUS, 1)
    return math.deg(math.asin(ratio))
end

-- ── Wi-Fi ────────────────────────────────────────────────────────────────

local function wifiSvg(wifi, ink, showWifi)
    if not showWifi then
        return ""
    end
    local connected = wifi ~= nil and wifi.connected == true
    local bars = connected and (wifi.bars or 0) or 0

    local function colorOpacity(bar)
        if bars >= bar then
            return f(1)
        end
        return f(DIM)
    end

    local out = {}
    local ax, ay = 10, 13.3 -- 原版 apex (10, 6.7)（AppKit y 向上）→ SVG
    -- 圆点（bar 1）
    out[#out + 1] = string.format(
        '<circle cx="%s" cy="%s" r="1.15" fill="%s" fill-opacity="%s"/>',
        f(ax),
        f(ay),
        ink,
        colorOpacity(1)
    )

    -- 两道弧（bar 2: r=3.3；bar 3: r=6.0），左右各 45°
    for _, spec in ipairs({ { 2, 3.3 }, { 3, 6.0 } }) do
        local bar, r = spec[1], spec[2]
        local dx = r * math.sin(math.rad(45))
        local dy = r * math.cos(math.rad(45))
        local x1, y1 = ax - dx, ay - dy
        local x2, y2 = ax + dx, ay - dy
        out[#out + 1] = string.format(
            '<path d="M %s %s A %s %s 0 0 1 %s %s" fill="none" stroke="%s" stroke-opacity="%s" stroke-width="1.6" stroke-linecap="round"/>',
            f(x1),
            f(y1),
            f(r),
            f(r),
            f(x2),
            f(y2),
            ink,
            colorOpacity(bar)
        )
    end

    if not connected then
        -- 断网斜线：原版 (6.6,12.6) → (13.8,5.8)
        local sx, sy = p(6.6, 12.6)
        local ex, ey = p(13.8, 5.8)
        out[#out + 1] = string.format(
            '<path d="M %s %s L %s %s" fill="none" stroke="%s" stroke-width="1.5" stroke-linecap="round"/>',
            sx,
            sy,
            ex,
            ey,
            ink
        )
    end
    return table.concat(out)
end

-- ── 音量点 ───────────────────────────────────────────────────────────────

local function volumeSvg(volume, muted, color, showDots)
    if not showDots then
        return ""
    end
    local level = muted and 0 or (tonumber(volume) or 0)
    level = math.max(0, math.min(1, level))
    local out = {}
    for i = 0, 3 do
        local angle = math.rad(237 + i * 22)
        local x = CENTER + RADIUS * math.cos(angle)
        local y = CENTER - RADIUS * math.sin(angle)
        local fill = math.max(0, math.min(1, level * 4 - i))
        local alpha = DIM + (1 - DIM) * fill
        out[#out + 1] = string.format(
            '<circle cx="%s" cy="%s" r="1.1" fill="%s" fill-opacity="%s"/>',
            f(x),
            f(y),
            color,
            f(alpha)
        )
    end
    return table.concat(out)
end

-- ── 活动竖条（CPU 左、内存右，都在圆图标右侧） ──────────────────────────────

local function roundedBarTrack(x, color)
    return string.format(
        '<rect x="%s" y="%s" width="%s" height="%s" rx="%s" fill="%s" fill-opacity="%s"/>',
        f(x),
        f(BAR_TOP),
        f(BAR_WIDTH),
        f(BAR_HEIGHT),
        f(BAR_RADIUS),
        color,
        f(DIM)
    )
end

--- 自下而上的填充：底角圆角、顶边平直（与原版 maskToBounds 的观感一致）
local function roundedBarFill(x, level, color)
    level = math.max(0, math.min(1, tonumber(level) or 0))
    local h = math.max(2 * PT, BAR_HEIGHT * level)
    local yTop = BAR_BOTTOM - h
    local w = BAR_WIDTH
    local r = math.min(BAR_RADIUS, h)

    if h >= BAR_HEIGHT - 0.001 then
        return string.format(
            '<rect x="%s" y="%s" width="%s" height="%s" rx="%s" fill="%s"/>',
            f(x),
            f(BAR_TOP),
            f(w),
            f(BAR_HEIGHT),
            f(BAR_RADIUS),
            color
        )
    end

    local xl = x
    local xr = x + w
    local bottom = BAR_BOTTOM
    local d = string.format(
        "M %s %s L %s %s L %s %s Q %s %s %s %s L %s %s Q %s %s %s %s Z",
        f(xl),
        f(yTop),
        f(xr),
        f(yTop),
        f(xr),
        f(bottom - r),
        f(xr),
        f(bottom),
        f(xr - r),
        f(bottom),
        f(xl + r),
        f(bottom),
        f(xl),
        f(bottom),
        f(xl),
        f(bottom - r)
    )
    return string.format('<path d="%s" fill="%s"/>', d, color)
end

-- ── 组装 ───────────────────────────────────────────────────────────────────

--- 生成图标 SVG
--- opts:
---   showGpu, showDisk, showCpu, showMem, showWifi, showVolume  bool
---   gpu, disk, cpu, mem   0..1 负载；对应的 *Color 为十六进制（条的颜色）
---   布局：左侧 GPU / 磁盘（外→内），中间圆图标，右侧 CPU / 内存（内→外）
---   volume          0..1；muted bool
---   dotColor        音量点颜色（十六进制，跟随屏幕亮度；默认跟随文字色）
---   wifi            { connected = bool, bars = 0..3 } 或 nil
---   battery         { percent, charging, plug, lowPower } 或 nil
---   palette         { on_surface, green, red, yellow } 十六进制
--- 返回 svg 文本、宽、高（20 网格单位；宽随活动条数量变化）
function M.build(opts)
    opts = opts or {}
    local pal = opts.palette or {}
    local ink = pal.on_surface or "#e6e6e6"
    local green = pal.green or "#34c759"
    local red = pal.red or "#ff3b30"
    local yellow = pal.yellow or "#ffcc00"

    local battery = type(opts.battery) == "table" and opts.battery or nil
    local percent = battery and math.max(0, math.min(100, math.floor((tonumber(battery.percent) or 0) + 0.5))) or nil

    -- 环的颜色与进度（原版 StatusIcon.ringTint / drawBattery）
    local ringColor = ink
    local ringFraction = 1
    if battery ~= nil then
        ringFraction = math.max(0, math.min(1, (tonumber(battery.percent) or 0) / 100))
        if battery.charging or battery.plug then
            ringColor = green
        elseif battery.lowPower then
            ringColor = yellow
        elseif (tonumber(battery.percent) or 0) <= 20 then
            ringColor = red
        end
    end

    -- 环顶缺口：接通电源时宽 5.3（闪电/插头宽），用电池时按电量文字宽
    local hasGap = false
    local gap = { 0.5, 0.5 }
    local topContent = ""
    if battery ~= nil and percent ~= nil then
        local onPower = battery.charging or battery.plug
        local contentWidth
        if onPower then
            contentWidth = 5.3
        else
            local _, w = percentSvg(percent, ink)
            contentWidth = w
        end
        local half = gapHalfAngle(contentWidth)
        local d = half / SWEEP
        gap = { 0.5 - d, 0.5 + d }
        hasGap = true

        if onPower then
            if battery.charging then
                topContent = boltSvg(ink)
            else
                topContent = plugSvg(ink)
            end
        else
            topContent = percentSvg(percent, ink)
        end
    end

    -- 活动条：左侧 GPU（最外）、磁盘（靠图标）；右侧 CPU（靠图标）、内存（原版顺序）
    local leftBars = {}
    if opts.showGpu ~= false then
        leftBars[#leftBars + 1] = { level = opts.gpu or 0, color = opts.gpuColor or ink }
    end
    if opts.showDisk ~= false then
        leftBars[#leftBars + 1] = { level = opts.disk or 0, color = opts.diskColor or ink }
    end
    local rightBars = {}
    if opts.showCpu ~= false then
        rightBars[#rightBars + 1] = { level = opts.cpu or 0, color = opts.cpuColor or ink }
    end
    if opts.showMem ~= false then
        rightBars[#rightBars + 1] = { level = opts.mem or 0, color = opts.memColor or ink }
    end

    local out = {}

    -- 左侧竖条（从左到右：GPU、磁盘）
    for i, bar in ipairs(leftBars) do
        local x = (i - 1) * (BAR_WIDTH + BAR_GAP)
        out[#out + 1] = roundedBarTrack(x, ink)
        out[#out + 1] = roundedBarFill(x, bar.level, bar.color)
    end
    local leftWidth = 0
    if #leftBars > 0 then
        leftWidth = #leftBars * BAR_WIDTH + (#leftBars - 1) * BAR_GAP + BAR_LEADING
    end

    -- 圆图标（内部仍用 0..20 的网格坐标，整体右移 leftWidth）
    local iconParts = {}
    -- 电池环：先轨道（0.28 透明度），再进度（彩色/文字色）
    iconParts[#iconParts + 1] = ringStroke(1, ink, DIM, gap, hasGap)
    iconParts[#iconParts + 1] = ringStroke(ringFraction, ringColor, 1, gap, hasGap)
    iconParts[#iconParts + 1] = topContent
    -- 环内 Wi-Fi
    iconParts[#iconParts + 1] = wifiSvg(opts.wifi, ink, opts.showWifi ~= false)
    -- 底部音量点
    iconParts[#iconParts + 1] = volumeSvg(opts.volume or 0, opts.muted == true, opts.dotColor or ink, opts.showVolume ~= false)
    if leftWidth > 0 then
        out[#out + 1] = string.format('<g transform="translate(%s 0)">%s</g>', f(leftWidth), table.concat(iconParts))
    else
        out[#out + 1] = table.concat(iconParts)
    end

    -- 右侧竖条（从左到右：CPU、内存）
    local width = leftWidth + SIDE
    if #rightBars > 0 then
        local x = leftWidth + SIDE + BAR_LEADING
        for _, bar in ipairs(rightBars) do
            out[#out + 1] = roundedBarTrack(x, ink)
            out[#out + 1] = roundedBarFill(x, bar.level, bar.color)
            x += BAR_WIDTH + BAR_GAP
        end
        width = x - BAR_GAP
    end

    local svg = string.format(
        '<svg xmlns="http://www.w3.org/2000/svg" width="%s" height="%s" viewBox="0 0 %s %s">%s</svg>',
        f(width),
        f(SIDE),
        f(width),
        f(SIDE),
        table.concat(out)
    )
    return svg, width, SIDE
end

return M
