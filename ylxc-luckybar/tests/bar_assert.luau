--!nocheck
-- bar.luau（合成图标栏组件）的渲染断言

local snapshot = {
    t = os.time(),
    cpu = 15,
    cpuTemp = 48,
    ram = { usagePercent = 25, usedMb = 4096, totalMb = 16384 },
    net = { rxBytesPerSec = 1536, txBytesPerSec = 20480 },
    battery = {
        percent = 67,
        status = "Discharging",
        charging = false,
        plug = false,
        minutes = 60,
    },
    volume = { level = 0.42, muted = false },
    wifi = { ssid = "YlxcRouter", signal = 74 },
}
setState("luckybar.snap", snapshot)

update()

ok(widgets.tree ~= nil, "bar renders a tree")
local image = findNode(widgets.tree, function(n)
    return n.type == "image"
end)
ok(image ~= nil, "bar renders an image")
local path = image.props.path
ok(type(path) == "string" and path:sub(1, 6) == "/data/", "icon path under plugin data dir")
local svg = fs[path]
ok(type(svg) == "string", "icon svg written to disk")
contains(svg, "<svg ", "svg root")
contains(svg, 'viewBox="0 0 32.083 20.000"', "svg viewBox matches original geometry")
contains(svg, 'stroke="#123456"', "ring uses theme on_surface color on battery")
contains(svg, 'stroke-linejoin="round"', "percentage digits drawn on battery")
contains(svg, 'A 8.700 8.700', "ring radius 8.7")
contains(svg, 'A 6.000 6.000', "wifi outer arc radius 6")
eq(image.props.height, 20, "icon height from settings")
eq(image.props.width, 32, "icon width keeps aspect at height 20")

-- 提示文字
ok(type(widgets.tooltip) == "table", "tooltip rows")
local function tooltipValue(key)
    for _, row in ipairs(widgets.tooltip) do
        if row.key == key then
            return row.value
        end
    end
    return nil
end
eq(tooltipValue("tt_cpu"), "15% · 48°C", "tooltip cpu")
eq(tooltipValue("tt_mem"), "4.0G / 16G (25%)", "tooltip memory")
eq(tooltipValue("tt_net"), "↓ 1.5K/s ↑ 20K/s", "tooltip network")
eq(tooltipValue("tt_volume"), "42%", "tooltip volume")
contains(tooltipValue("tt_wifi"), "YlxcRouter", "tooltip wifi")
contains(tooltipValue("tt_battery"), "67%", "tooltip battery")
contains(tooltipValue("tt_battery"), "On battery", "tooltip battery status")

-- 关掉 CPU 柱：宽度缩到 26.667 单位（高度 20 → 27）
cfgTable.show_cpu_bars = false
update()
local image2 = findNode(widgets.tree, function(n)
    return n.type == "image"
end)
eq(image2.props.width, 27, "icon width without CPU bar")
cfgTable.show_cpu_bars = true

-- 充电：环绿色 + 顶部闪电（不是插头）
local charging = {
    t = os.time(),
    battery = { percent = 80, status = "Charging", charging = true, plug = true },
    volume = { level = 1, muted = false },
    wifi = { ssid = "YlxcRouter", signal = 80 },
    cpu = 100,
    ram = { usagePercent = 95, usedMb = 15000, totalMb = 16384 },
    net = { rxBytesPerSec = 0, txBytesPerSec = 0 },
}
setState("luckybar.snap", charging)
local image3 = findNode(widgets.tree, function(n)
    return n.type == "image"
end)
local svg3 = fs[image3.props.path]
contains(svg3, 'stroke="#34c759"', "charging ring green")
contains(svg3, 'fill="#ff3b30"', "memory bar red above 90%")

-- 接通电源但未充电：顶部插头
local plugged = {
    t = os.time(),
    battery = { percent = 80, status = "Not charging", charging = false, plug = true },
    volume = { level = 0.75, muted = false },
    wifi = { ssid = "YlxcRouter", signal = 60 },
}
setState("luckybar.snap", plugged)
local imagePlug = findNode(widgets.tree, function(n)
    return n.type == "image"
end)
local svgPlug = fs[imagePlug.props.path]
contains(svgPlug, '<rect x="7.7" y="1.700" width="4.6" height="2.9" rx="1.1"', "plug body drawn when plugged not charging")
ok(countOf(svgPlug, 'stroke-linejoin="round"') == 0, "no percentage digits when plugged")

-- 低电量：红环
local low = {
    t = os.time(),
    battery = { percent = 15, status = "Discharging", charging = false, plug = false },
    volume = { level = 0.42, muted = true },
    wifi = { ssid = "YlxcRouter", signal = 30 },
}
setState("luckybar.snap", low)
local image4 = findNode(widgets.tree, function(n)
    return n.type == "image"
end)
local svg4 = fs[image4.props.path]
contains(svg4, 'stroke="#ff3b30"', "low battery uses system red")
contains(svg4, 'stroke-linejoin="round"', "15 digits drawn")

-- 右键会写 poke 键触发刷新
stateTable["luckybar.poke"] = nil
onRightClick()
ok(stateTable["luckybar.poke"] ~= nil, "right click pokes service")

-- 图标文件按内容哈希复用（同一快照重复渲染不新增文件）
local before = 0
for key in pairs(fs) do
    if key:find("/data/icons/", 1, true) then
        before += 1
    end
end
setState("luckybar.snap", low)
update()
local after = 0
for key in pairs(fs) do
    if key:find("/data/icons/", 1, true) then
        after += 1
    end
end
eq(after, before, "identical icon reused by content hash")
