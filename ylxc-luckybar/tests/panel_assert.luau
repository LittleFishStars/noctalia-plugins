--!nocheck
-- panel.luau（详情面板）的渲染与操作断言

setState("luckybar.snap", {
    t = os.time(),
    cpu = 12,
    cpuTemp = 48,
    ram = { usagePercent = 25, usedMb = 4096, totalMb = 16384 },
    swap = { usedMb = 128, totalMb = 2048 },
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
    brightness = 0.6,
})

commandCalls = {}
onOpen({})

ok(panels.tree ~= nil, "panel renders a tree")
local text = collectText(panels.tree)
ok(not text:find("LuckyBar", 1, true), "no text title in header")
local headerImage = findNode(panels.tree, function(n)
    return n.type == "image"
end)
ok(headerImage ~= nil, "header uses a large combined icon")
contains(headerImage.props.path, "/data/icons/", "header icon written under plugin data dir")
local headerSvg = fs[headerImage.props.path]
ok(type(headerSvg) == "string" and headerSvg:find("<svg", 1, true) ~= nil, "header icon svg exists")
eq(headerImage.props.height, 40, "header icon is larger than bar icon")
ok(headerImage.props.width >= 80, "header icon keeps aspect ratio")
contains(headerSvg, "A 8.700 8.700", "header icon has battery ring")
contains(headerSvg, "translate(", "header icon includes composed geometry")
-- 标题图标水平居中：左占位 84、中间 flexGrow=1 居中容器、右侧按钮组
local headerRow = findNode(panels.tree, function(n)
    return n.type == "row"
        and #n.children == 3
        and n.children[1].type == "box"
        and n.children[1].props.width == 84
        and n.children[2].type == "row"
        and n.children[2].props.justify == "center"
        and n.children[3].type == "row"
        and #n.children[3].children == 2
end)
ok(headerRow ~= nil, "header row centers the large icon")
eq(headerRow.children[2].children[1].type, "image", "centered cell holds the header icon")
eq(headerRow.children[2].props.flexGrow, 1, "center cell expands")
eq(headerRow.children[3].children[1].props.glyph, "refresh", "refresh button on right")
eq(headerRow.children[3].children[2].props.glyph, "close", "close button on right")
contains(text, "CPU", "panel cpu")
contains(text, "12%", "panel cpu value")
contains(text, "Memory", "panel memory")
contains(text, "Storage", "panel storage")
contains(text, "42%", "panel disk value")
contains(text, "Battery", "panel battery")
contains(text, "67%", "panel battery value")
contains(text, "Brightness", "panel brightness")
contains(text, "60%", "panel brightness value")
contains(text, "Volume", "panel volume")
contains(text, "Output devices", "panel outputs")
contains(text, "Built-in Speaker", "panel sink description")
contains(text, "Wi-Fi", "panel wifi")
contains(text, "YlxcRouter · 74%", "panel wifi current")
contains(text, "CMCC", "panel wifi list")
contains(text, "OpenCafe", "panel wifi list open network")

-- 概览每项一行：图标 · 名称 · 占用条 · 百分比，不再有温度/已用总量/交换/剩余时间等明细行
local function metricRow(name)
    return findNode(panels.tree, function(n)
        return n.type == "row"
            and #n.children == 4
            and n.children[1].type == "glyph"
            and type(n.children[2].children) == "table"
            and n.children[2].children[1] ~= nil
            and n.children[2].children[1].props.text == name
    end)
end
local cpuRow = metricRow("CPU")
ok(cpuRow ~= nil, "overview metric is one horizontal row")
eq(cpuRow.children[1].props.name, "cpu", "row starts with icon")
eq(cpuRow.children[2].type, "row", "name sits in a fixed-width container")
eq(cpuRow.children[2].props.width, 70, "name container has fixed width")
eq(cpuRow.children[2].children[1].props.text, "CPU", "row has name")
eq(cpuRow.children[3].type, "progress", "row has progress bar")
eq(cpuRow.children[3].props.progress, 0.12, "bar uses metric fraction")
eq(cpuRow.children[4].props.text, "12%", "row ends with percent")
eq(cpuRow.children[4].props.textAlign, "end", "percent right aligned")
local ramRow = metricRow("Memory")
ok(ramRow ~= nil, "memory row same format")
eq(ramRow.children[4].props.text, "25%", "memory percent")
local storageRow = metricRow("Storage")
ok(storageRow ~= nil, "storage row same format")
eq(storageRow.children[4].props.text, "42%", "storage percent")
local batteryRow = metricRow("Battery")
ok(batteryRow ~= nil, "battery row same format")
eq(batteryRow.children[4].props.text, "67%", "battery percent")
local brightnessRow = metricRow("Brightness")
ok(brightnessRow ~= nil, "brightness row present")
eq(brightnessRow.children[1].props.name, "sun", "brightness icon")
eq(brightnessRow.children[3].props.progress, 0.6, "brightness bar fraction")
eq(brightnessRow.children[4].props.text, "60%", "brightness percent")
local networkRow = findNode(panels.tree, function(n)
    return n.type == "row"
        and #n.children == 3
        and n.children[1].props.name == "arrows-down-up"
end)
ok(networkRow ~= nil, "network row present")

-- 概览顺序：CPU、内存、存储、电池、亮度、网络（网络在最后）
local overviewOrder = {}
local function metricName(row)
    if row.type ~= "row" or type(row.children) ~= "table" then
        return nil
    end
    if row.children[1] and row.children[1].props and row.children[1].props.name == "arrows-down-up" then
        return "Network"
    end
    if #row.children == 4 and row.children[2] and row.children[2].children and row.children[2].children[1] then
        return row.children[2].children[1].props.text
    end
    return nil
end
walk(panels.tree, function(n)
    if n.type == "column" and type(n.children) == "table" and #n.children >= 6 then
        local first = metricName(n.children[1])
        if first == "CPU" then
            for _, child in ipairs(n.children) do
                local name = metricName(child)
                if name ~= nil then
                    overviewOrder[#overviewOrder + 1] = name
                end
            end
        end
    end
end)
eq(table.concat(overviewOrder, ","), "CPU,Memory,Storage,Battery,Brightness,Network", "overview order with network last")
ok(not text:find("Temperature", 1, true), "no temperature detail line")
ok(not text:find("used ", 1, true), "no used/total detail line")
ok(not text:find("Swap", 1, true), "no swap detail line")
ok(not text:find("On battery", 1, true), "no battery status detail line")

-- 打开面板时发起了刷新命令
local function called(needle)
    for _, cmd in ipairs(commandCalls) do
        if cmd:find(needle, 1, true) then
            return true
        end
    end
    return false
end
ok(called("nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list"), "panel refreshes wifi")
ok(called("pactl -f json list sinks"), "panel refreshes sinks")
ok(called("pactl get-default-sink"), "panel reads default sink")
ok(stateTable["luckybar.poke"] ~= nil, "panel pokes service on open")

-- 输出设备列表可折叠：折叠只藏列表，音量滑块仍在
local toggleOutputs = findNode(panels.tree, function(n)
    return n.props and n.props.key == "toggle-outputs"
end)
ok(toggleOutputs ~= nil and type(toggleOutputs.props.onClick) == "function", "output list toggle exists")
ok(findNode(panels.tree, function(n)
    return n.props and n.props.key == "sink-sink-hdmi"
end) ~= nil, "outputs expanded by default")
toggleOutputs.props.onClick()
ok(findNode(panels.tree, function(n)
    return n.props and n.props.key == "sink-sink-hdmi"
end) == nil, "outputs hidden when collapsed")
local collapsedOutputs = findNode(panels.tree, function(n)
    return n.props and n.props.key == "toggle-outputs"
end)
eq(collapsedOutputs.children[1].props.name, "chevron-right", "collapsed outputs shows chevron-right")
contains(collectText(panels.tree), "Output devices · 2", "outputs header shows count")
ok(findNode(panels.tree, function(n)
    return n.type == "slider"
end) ~= nil, "volume slider stays visible when outputs collapsed")
collapsedOutputs.props.onClick()
ok(findNode(panels.tree, function(n)
    return n.props and n.props.key == "sink-sink-hdmi"
end) ~= nil, "outputs shown again when expanded")

-- Wi-Fi 网络列表可折叠：折叠只藏列表，当前连接与重新扫描按钮仍在
local toggleWifi = findNode(panels.tree, function(n)
    return n.props and n.props.key == "toggle-wifi"
end)
ok(toggleWifi ~= nil and type(toggleWifi.props.onClick) == "function", "wifi list toggle exists")
toggleWifi.props.onClick()
ok(findNode(panels.tree, function(n)
    return n.props and n.props.key == "wifi-OpenCafe"
end) == nil, "wifi list hidden when collapsed")
contains(collectText(panels.tree), "Nearby networks · 4", "wifi header shows count")
ok(findNode(panels.tree, function(n)
    return n.type == "button" and n.props and n.props.tooltip == "Scan again"
end) ~= nil, "wifi current row and rescan stay visible")
local collapsedWifi = findNode(panels.tree, function(n)
    return n.props and n.props.key == "toggle-wifi"
end)
eq(collapsedWifi.children[1].props.name, "chevron-right", "collapsed wifi shows chevron-right")
collapsedWifi.props.onClick()
ok(findNode(panels.tree, function(n)
    return n.props and n.props.key == "wifi-OpenCafe"
end) ~= nil, "wifi list shown again when expanded")

-- 当前输出设备标为 Active，点击另一个设备切换默认输出
local sinkRow = findNode(panels.tree, function(n)
    return n.props and n.props.key == "sink-sink-hdmi"
end)
ok(sinkRow ~= nil and type(sinkRow.props.onClick) == "function", "hdmi sink row is clickable")
commandCalls = {}
sinkRow.props.onClick()
ok(called("pactl set-default-sink sink-hdmi"), "clicking a sink switches default output")

-- 音量滑块：拖动时只更新本地预览，结束时提交
local slider = findNode(panels.tree, function(n)
    return n.type == "slider"
end)
ok(slider ~= nil, "volume slider exists")
eq(slider.props.value, 42, "slider shows current volume")
commandCalls = {}
slider.props.onChange("55")
local afterChangeText = collectText(panels.tree)
contains(afterChangeText, "55%", "slider preview updates label")
ok(not called("set-volume"), "drag does not spawn a process per step")
slider.props.onDragEnd()
ok(called("wpctl set-volume @DEFAULT_AUDIO_SINK@ 55%"), "drag end commits volume")

-- 静音按钮
local muteButton = findNode(panels.tree, function(n)
    return n.type == "button" and n.props and n.props.tooltip == "Mute"
end)
ok(muteButton ~= nil, "mute button exists")
commandCalls = {}
muteButton.props.onClick()
ok(called("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), "mute toggles")
local unmuteButton = findNode(panels.tree, function(n)
    return n.type == "button" and n.props and n.props.tooltip == "Unmute"
end)
ok(unmuteButton ~= nil, "mute button flips tooltip to Unmute")

-- Wi-Fi：点开放网络直接连接
local openRow = findNode(panels.tree, function(n)
    return n.props and n.props.key == "wifi-OpenCafe"
end)
ok(openRow ~= nil and type(openRow.props.onClick) == "function", "open wifi row clickable")
commandCalls = {}
openRow.props.onClick()
ok(called("nmcli device wifi connect OpenCafe"), "open wifi connects without password")

-- Wi-Fi：加密网络首次连接失败（要求密码）后展开密码输入框
local secretRow = findNode(panels.tree, function(n)
    return n.props and n.props.key == "wifi-SecretNet"
end)
ok(secretRow ~= nil and type(secretRow.props.onClick) == "function", "secured wifi row clickable")
secretRow.props.onClick()
local pwInput = findNode(panels.tree, function(n)
    return n.type == "input" and n.props and n.props.key == "wifi-pw-SecretNet"
end)
ok(pwInput ~= nil, "password input appears after secrets-required error")
eq(pwInput.props.password, true, "password input is masked")
pwInput.props.onChange("hunter2")
commandCalls = {}
local connectButton = findNode(panels.tree, function(n)
    return n.type == "button" and n.props and n.props.text == "Connect"
end)
ok(connectButton ~= nil, "connect button exists")
connectButton.props.onClick()
ok(called("nmcli device wifi connect SecretNet password hunter2"), "password passed as argv to nmcli")

-- 关闭面板
onClose()
local treeBefore = panels.tree
setState("luckybar.snap", {
    t = os.time(),
    cpu = 99,
    ram = { usagePercent = 99, usedMb = 1, totalMb = 100 },
    net = { rxBytesPerSec = 0, txBytesPerSec = 0 },
})
eq(panels.tree, treeBefore, "closed panel ignores snapshot updates")
