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
})

commandCalls = {}
onOpen({})

ok(panels.tree ~= nil, "panel renders a tree")
local text = collectText(panels.tree)
contains(text, "LuckyBar", "panel title")
contains(text, "CPU", "panel cpu")
contains(text, "12%", "panel cpu value")
contains(text, "Memory", "panel memory")
contains(text, "Storage", "panel storage")
contains(text, "42%", "panel disk value")
contains(text, "Battery", "panel battery")
contains(text, "67%", "panel battery value")
contains(text, "Volume", "panel volume")
contains(text, "Output devices", "panel outputs")
contains(text, "Built-in Speaker", "panel sink description")
contains(text, "Wi-Fi", "panel wifi")
contains(text, "YlxcRouter · 74%", "panel wifi current")
contains(text, "CMCC", "panel wifi list")
contains(text, "OpenCafe", "panel wifi list open network")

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
