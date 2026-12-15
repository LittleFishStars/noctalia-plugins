--!nocheck
-- ══════════════════════════════════════════════════════════════════════════
-- lib/luckybar.luau —— LuckyBar 的共享逻辑
--
-- bar.luau / netspeed.luau / panel.luau / service.luau 共用：
--   * 设置读取（noctalia.getConfig 只收一个参数、没有默认值，统一在这里兜底）
--   * 单位换算：bytes() 给面板，rate() 给栏上的网速（1024 进制，K/M 即 KB/s、MB/s）
--   * 图标量化：bars() / signalBars() / volumeDots()
--   * 命令输出解析：parseVolume / parseWifiList / parseMeminfo / parseNetDev / parseProcCpu
--
-- 数据来源（Linux，不依赖 macOS 的 CoreWLAN/CoreAudio/IOKit）：
--   电池与交流电源  /sys/class/power_supply/BAT*/、ACMains/../online
--   音量            wpctl get-volume @DEFAULT_AUDIO_SINK@
--   Wi-Fi           nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list
--   CPU/内存/网速   noctalia.systemStats()，宿主关闭监控时回退 /proc
-- ══════════════════════════════════════════════════════════════════════════

local M = {}

-- 跨入口共享状态键
M.SNAP_KEY = "luckybar.snap" -- service → 栏组件 / 面板
M.POKE_KEY = "luckybar.poke" -- 面板 → service（立刻重新采样）

-- 语义色（与 LuckyBar 一致：外接电源绿、低电量红），面板与 SVG 共用
-- 语义色（对齐 macOS 系统色：外接电源绿、低电量模式黄、低电量红、告急橙）
M.GREEN = "#34c759"
M.YELLOW = "#ffcc00"
M.RED = "#ff3b30"
M.ORANGE = "#ff9500"

-- 音量点随屏幕亮度的颜色阶梯：暗黄 → 亮黄 → 白
M.BRIGHT_DIM = "#7a5a00"
M.BRIGHT_MID = "#ffcc00"
M.BRIGHT_MAX = "#ffffff"

-- ── 设置读取 ───────────────────────────────────────────────────────────────

local function raw(key)
    local ok, value = pcall(noctalia.getConfig, key)
    if not ok then
        return nil
    end
    return value
end

--- 字符串设置；空串按「未设置」处理
function M.text(key, default)
    local value = raw(key)
    if type(value) ~= "string" or value == "" then
        return default
    end
    return value
end

--- 布尔设置；兼容字符串 / 数字形式
function M.flag(key, default)
    local value = raw(key)
    if type(value) == "boolean" then
        return value
    end
    if type(value) == "number" then
        return value ~= 0
    end
    if type(value) == "string" then
        if value == "true" or value == "1" then
            return true
        end
        if value == "false" or value == "0" then
            return false
        end
    end
    return default
end

--- 数字设置；兼容字符串形式的数字
function M.number(key, default)
    local value = raw(key)
    if type(value) == "number" then
        return value
    end
    local parsed = tonumber(value)
    if parsed ~= nil then
        return parsed
    end
    return default
end

-- ── 通用 ───────────────────────────────────────────────────────────────────

function M.trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function M.clamp(v, lo, hi)
    if type(v) ~= "number" then
        return lo
    end
    if v < lo then
        return lo
    end
    if v > hi then
        return hi
    end
    return v
end

function M.round(v)
    if type(v) ~= "number" then
        return 0
    end
    return math.floor(v + 0.5)
end

--- 翻译（缺键时回落到 fallback，不把键名原样显示给用户）
function M.tr(key, fallback)
    local ok, value = pcall(noctalia.tr, key)
    if ok and type(value) == "string" and value ~= "" and value ~= key then
        return value
    end
    return fallback or key
end

-- ── 格式化 ─────────────────────────────────────────────────────────────────

local BYTE_UNITS = { "B", "K", "M", "G", "T" }

--- 字节数 → 人类可读（1024 进制）；小于 10 时保留一位小数（9.8G / 12G）
function M.bytes(value)
    if type(value) ~= "number" or value < 0 then
        return "--"
    end
    local scaled = value
    local index = 1
    while scaled >= 1024 and index < #BYTE_UNITS do
        scaled = scaled / 1024
        index += 1
    end
    if index == 1 then
        return string.format("%d%s", M.round(scaled), BYTE_UNITS[index])
    end
    if scaled < 10 then
        return string.format("%.1f%s", scaled, BYTE_UNITS[index])
    end
    return string.format("%d%s", M.round(scaled), BYTE_UNITS[index])
end

--- 网速：紧凑写法（LuckyBar 里 K / M 就是 KB/s、MB/s），不带 “/s”
function M.rate(value)
    if type(value) ~= "number" or value < 0 then
        return "0B"
    end
    local scaled = value
    local index = 1
    while scaled >= 1024 and index < #BYTE_UNITS do
        scaled = scaled / 1024
        index += 1
    end
    if index == 1 then
        return string.format("%dB", M.round(scaled))
    end
    if scaled < 10 then
        return string.format("%.1f%s", scaled, BYTE_UNITS[index])
    end
    return string.format("%d%s", M.round(scaled), BYTE_UNITS[index])
end

--- 时长（分钟）→ "2h 05m" / "45m"
function M.duration(minutes)
    if type(minutes) ~= "number" or minutes <= 0 then
        return ""
    end
    local total = M.round(minutes)
    local hours = math.floor(total / 60)
    local mins = total % 60
    if hours > 0 then
        return string.format("%dh %02dm", hours, mins)
    end
    return string.format("%dm", mins)
end

-- ── 图标量化（0..n 个亮块） ────────────────────────────────────────────────

--- 0..1 → 0..3 根柱子（CPU / 内存）
function M.bars(fraction)
    if type(fraction) ~= "number" then
        return 0
    end
    fraction = M.clamp(fraction, 0, 1)
    if fraction <= 0 then
        return 0
    end
    return M.clamp(math.ceil(fraction * 3), 0, 3)
end

--- 音量 → 0..4 个点；静音时全部熄灭
function M.volumeDots(level, muted)
    if muted then
        return 0
    end
    if type(level) ~= "number" then
        return 0
    end
    level = M.clamp(level, 0, 1)
    if level <= 0 then
        return 0
    end
    return M.clamp(math.ceil(level * 4), 0, 4)
end

--- Wi-Fi 信号（0..100）→ 0..3 条弧；0 表示没有连接
function M.signalBars(signal)
    if type(signal) ~= "number" or signal <= 0 then
        return 0
    end
    if signal >= 70 then
        return 3
    end
    if signal >= 50 then
        return 2
    end
    return 1
end

-- ── 状态文案 ───────────────────────────────────────────────────────────────

--- 电池状态（与 payload 里的 status 字段对应）
function M.batteryStatusText(battery)
    if type(battery) ~= "table" then
        return M.tr("battery_unknown", "Unknown")
    end
    if battery.charging then
        return M.tr("battery_charging", "Charging")
    end
    if battery.full then
        return M.tr("battery_full", "Fully charged")
    end
    if battery.ac == true and (battery.status == "Discharging" or battery.status == "Not charging") then
        -- 插着电但没在充电（例如已到充电上限）：不显示成「使用电池」
        return M.tr("battery_plugged", "Plugged in")
    end
    if battery.status == "Not charging" then
        return M.tr("battery_not_charging", "Plugged in, not charging")
    end
    if battery.status == "Discharging" then
        return M.tr("battery_discharging", "On battery")
    end
    return M.tr("battery_unknown", "Unknown")
end

--- 电池颜色：外接电源绿，20% 及以下红，其余跟随主题文字色
function M.batteryColor(battery, onSurface, green, red)
    if type(battery) ~= "table" then
        return onSurface
    end
    if battery.plug then
        return green or M.GREEN
    end
    if battery.lowPower then
        return M.YELLOW
    end
    if (battery.percent or 100) <= 20 then
        return red or M.RED
    end
    return onSurface
end

-- ── 命令输出解析（纯函数，tests/ 里直接测）──────────────────────────────────

--- `wpctl get-volume @DEFAULT_AUDIO_SINK@`
--- 输出形如 "Volume: 0.42" 或 "Volume: 0.42 [MUTED]"
function M.parseVolume(stdout)
    if type(stdout) ~= "string" then
        return nil
    end
    local level = tonumber(stdout:match("Volume:%s*([%d%.]+)"))
    if level == nil then
        return nil
    end
    return {
        level = M.clamp(level, 0, 1),
        muted = stdout:find("%[MUTED%]") ~= nil,
    }
end

--- `LC_ALL=C nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list`
--- 每行 `*:SSID:74:WPA2`（在用）或 ` :SSID:74:`（未用），SSID 里的冒号会被转义成 `\:`
function M.parseWifiList(stdout)
    local out = {}
    if type(stdout) ~= "string" then
        return out
    end
    local best = {}
    for line in stdout:gmatch("[^\r\n]+") do
        local flag, rest = line:match("^(%*?):(.*)$")
        if rest == nil then
            local f2, r2 = line:match("^(%s?):(.*)$")
            flag, rest = f2, r2
        end
        if rest ~= nil then
            local ssid, signal, security = rest:match("^(.-):(%d+):(.*)$")
            if ssid == nil then
                ssid, signal = rest:match("^(.-):(%d+)$")
                security = ""
            end
            if ssid ~= nil then
                ssid = M.trim((ssid:gsub("\\(.)", "%1")))
                local sig = tonumber(signal) or 0
                if ssid ~= "" then
                    local active = flag == "*" or flag == "yes"
                    local existing = best[ssid]
                    if existing == nil then
                        best[ssid] = {
                            ssid = ssid,
                            signal = sig,
                            security = M.trim(security or ""),
                            active = active,
                        }
                    else
                        if sig > existing.signal then
                            existing.signal = sig
                        end
                        if (security or "") ~= "" and existing.security == "" then
                            existing.security = M.trim(security or "")
                        end
                        existing.active = existing.active or active
                    end
                end
            end
        end
    end
    for _, entry in pairs(best) do
        out[#out + 1] = entry
    end
    table.sort(out, function(a, b)
        if a.active ~= b.active then
            return a.active
        end
        if a.signal ~= b.signal then
            return a.signal > b.signal
        end
        return a.ssid < b.ssid
    end)
    return out
end

--- /proc/meminfo → { totalMb, usedMb, usagePercent }
function M.parseMeminfo(text)
    if type(text) ~= "string" then
        return nil
    end
    local total = tonumber(text:match("MemTotal:%s*(%d+)"))
    local avail = tonumber(text:match("MemAvailable:%s*(%d+)")) or tonumber(text:match("MemFree:%s*(%d+)"))
    if total == nil or avail == nil then
        return nil
    end
    local used = total - avail
    return {
        totalMb = M.round(total / 1024),
        usedMb = M.round(used / 1024),
        usagePercent = total > 0 and (used / total * 100) or 0,
    }
end

--- /proc/net/dev → 除 lo 外的累计收发字节 { rx, tx }（速率由调用方做差）
function M.parseNetDev(text)
    if type(text) ~= "string" then
        return nil
    end
    local rx, tx = 0, 0
    local found = false
    for line in text:gmatch("[^\r\n]+") do
        local iface, data = line:match("^%s*([^:%s]+):%s*(.*)$")
        if iface ~= nil and iface ~= "lo" then
            local r, t = data:match("^(%d+)%s+%d+%s+%d+%s+%d+%s+%d+%s+%d+%s+%d+%s+%d+%s+(%d+)")
            if r ~= nil then
                rx += tonumber(r) or 0
                tx += tonumber(t) or 0
                found = true
            end
        end
    end
    if not found then
        return nil
    end
    return { rx = rx, tx = tx }
end

--- /proc/stat 第一行 → { total, idle }（累计值，调用方做差算 CPU 使用率）
function M.parseProcCpu(text)
    if type(text) ~= "string" then
        return nil
    end
    local line = text:match("^cpu%s+([^\r\n]+)")
    if line == nil then
        return nil
    end
    local total, idle = 0, 0
    local i = 0
    for n in line:gmatch("%d+") do
        i += 1
        if i <= 8 then
            local v = tonumber(n) or 0
            total += v
            if i == 4 or i == 5 then
                idle += v
            end
        end
    end
    if total <= 0 then
        return nil
    end
    return { total = total, idle = idle }
end

--- /proc/pressure/memory → 内存压力等级 1/2/4（对齐原版 macOS memory pressure 的用法）
--- 取 some avg10：<10 正常（1），10–30 偏高（2），≥30 告急（4）
function M.parseMemPressure(text)
    if type(text) ~= "string" then
        return nil
    end
    local line = text:match("some%s+([^\r\n]+)")
    if line == nil then
        return nil
    end
    local avg = tonumber(line:match("avg10=([%d%.]+)"))
    if avg == nil then
        return nil
    end
    if avg >= 30 then
        return 4
    end
    if avg >= 10 then
        return 2
    end
    return 1
end

-- ── 屏幕亮度 → 音量点颜色 ───────────────────────────────────────────────────

local function hexChannels(hex)
    return tonumber(hex:sub(2, 3), 16) or 0,
        tonumber(hex:sub(4, 5), 16) or 0,
        tonumber(hex:sub(6, 7), 16) or 0
end

local function mixHex(from, to, t)
    t = M.clamp(t, 0, 1)
    local r1, g1, b1 = hexChannels(from)
    local r2, g2, b2 = hexChannels(to)
    return string.format(
        "#%02x%02x%02x",
        math.floor(r1 + (r2 - r1) * t + 0.5),
        math.floor(g1 + (g2 - g1) * t + 0.5),
        math.floor(b1 + (b2 - b1) * t + 0.5)
    )
end

--- 屏幕亮度 0..1 → 音量点颜色：0 暗黄、0.5 亮黄、1 白（线性插值）
function M.brightnessColor(level)
    level = M.clamp(tonumber(level) or 1, 0, 1)
    if level <= 0.5 then
        return mixHex(M.BRIGHT_DIM, M.BRIGHT_MID, level / 0.5)
    end
    return mixHex(M.BRIGHT_MID, M.BRIGHT_MAX, (level - 0.5) / 0.5)
end

return M
