#!/usr/bin/env bash
# ═══════════════════════════════════════════════════════════════════════════
# tests/run.sh —— 离线测试（不依赖 Noctalia 宿主，也不动本机音量 / Wi-Fi）
#
# 五个用例（拼接执行，原因见 tests/env.luau 顶部注释）：
#   lib      —— lib/luckybar.luau 的纯逻辑：单位换算、图标量化、nmcli / wpctl /
#               /proc 输出解析、电池文案与颜色
#   icon     —— lib/icon.luau 的 SVG 输出：元素数量、宽度收缩、圆环进度、充电闪电
#   bar      —— bar.luau 的渲染链：图标文件写入、tooltip、设置开关、充电 / 静音 / 低电量
#   panel    —— panel.luau 的渲染与操作：概览、音量滑块/静音、输出切换、Wi-Fi 连接与密码
#   service  —— service.luau 的采样：sysfs 电池、wpctl 音量、nmcli Wi-Fi、/proc 回退
#
# 用法：tests/run.sh
# ═══════════════════════════════════════════════════════════════════════════
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(dirname "$here")"
tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/luckybar-tests.XXXXXX")"
trap 'rm -rf "$tmpdir"' EXIT

build_prelude() {
    cat "$here/env.luau"
    printf '\nlb = (function()\n'
    cat "$root/lib/luckybar.luau"
    printf '\nend)()\n\n'
    printf 'icon = (function()\n'
    cat "$root/lib/icon.luau"
    printf '\nend)()\n\n'
    printf 'require = function(path)\n'
    printf '    if path:find("icon", 1, true) then return icon end\n'
    printf '    return lb\n'
    printf 'end\n\n'
}

# run_case <name> <entry 文件，空串表示只测 lib> <断言文件>
run_case() {
    local name="$1"
    local entry="$2"
    local assert_file="$3"
    echo "== $name =="
    {
        build_prelude
        if [ -n "$entry" ]; then
            cat "$root/$entry"
            printf '\n'
        fi
        cat "$here/$assert_file"
    } > "$tmpdir/$name.luau"
    luau "$tmpdir/$name.luau"
}

run_case lib "" lib_assert.luau
run_case icon "" icon_assert.luau
run_case bar bar.luau bar_assert.luau
run_case panel panel.luau panel_assert.luau
run_case service service.luau service_assert.luau

echo "全部通过 ✅"
