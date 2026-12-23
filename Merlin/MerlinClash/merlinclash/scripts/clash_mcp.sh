#!/bin/sh
. /koolshare/scripts/base.sh
. /koolshare/scripts/clash_profile.sh
bin="$MC_HELPER"
key="$MC/mcp.key"
pidfile=/tmp/merlinclash-mcp.pid
log=/tmp/merlinclash-mcp.log
lan=$(nvram get lan_ipaddr)
failure=failed

running() {
    pid=$(cat "$pidfile" 2>/dev/null)
    case "$pid" in ''|*[!0-9]*) return 1 ;; esac
    # /koolshare 在部分固件上是链接，proc 返回的是实际路径
    [ "$(readlink "/proc/$pid/exe")" = "$(readlink -f "$bin")" ] && kill -0 "$pid" 2>/dev/null
}

stop_gateway() {
    if running; then
        kill "$pid" || return 1
        for i in 1 2 3 4 5; do
            running || break
            mc_wait_us 100000
        done
        running && return 1
    fi
    rm -f "$pidfile"
}

start_gateway() {
    local write=0 child i result
    [ -s "$2" ] || { failure=token; return 1; }
    [ "$1" != control ] || write=1
    : > "$log" || return 1
    MC_WRITE="$write" "$bin" serve "$lan:9998" "$MC/yaml_use/$active.yaml" "$2" \
        </dev/null >"$log" 2>&1 &
    child=$!
    i=0
    while [ "$i" -lt 50 ]; do
        i=$((i + 1))
        mc_wait_us 100000
        IFS= read -r result < "$log" || result=''
        case "$result" in
            ready)
                if echo "$child" > "$pidfile" && running; then return 0; fi
                break ;;
            port|address|controller|token|config) failure=$result; break ;;
        esac
        kill -0 "$child" 2>/dev/null || break
    done
    kill "$child" 2>/dev/null
    rm -f "$pidfile"
    return 1
}

apply_gateway() {
    local next="$mc_work/mcp.key" previous=0 token reason
    active=$(mc_running_name) || { failure=inactive; return 1; }
    # 新令牌生成失败时，保留原网关和令牌
    failure=token
    token=$("$bin" random 24) || return 1
    [ "${#token}" = 48 ] && printf '%s' "$token" > "$next" || return 1
    failure=failed
    if running; then previous=1; fi
    stop_gateway || return 1
    if start_gateway "$1" "$next"; then
        if mc_replace "$key" "$next" && dbus set "merlinclash_mcp_mode=$1"; then
            mc_committed=1
            http_response "$1|running|$lan|$token"
            return 0
        fi
        stop_gateway || return 1
        failure=save
    fi
    # 在释放配置锁前，使用原令牌恢复原服务
    if [ "$previous" = 1 ]; then
        reason=$failure
        if [ "$mc_count" -gt 0 ]; then next="$mc_work/old.0"; else next="$key"; fi
        if start_gateway "$mode" "$next"; then failure=$reason; else failure=restore; fi
    fi
    return 1
}

umask 077
mode=$(dbus get merlinclash_mcp_mode)
case "$2" in
    status)
        state=stopped
        if running; then state=running; fi
        http_response "${mode:-off}|$state|$lan" ;;
    stop) stop_gateway ;;
    sync)
        stop_gateway || exit 1
        case "$mode" in
            read|control)
                active=$(mc_running_name) || exit 1
                start_gateway "$mode" "$key" ;;
        esac ;;
    off)
        mc_lock || { http_response busy; exit 1; }
        stop_gateway && dbus set merlinclash_mcp_mode=off || { http_response failed; exit 1; }
        rm -f "$key"
        http_response off ;;
    read|control)
        mc_begin || { http_response "$MC_RESULT"; exit 1; }
        apply_gateway "$2" || { http_response "$failure"; exit 1; } ;;
    *) http_response failed; exit 1 ;;
esac
