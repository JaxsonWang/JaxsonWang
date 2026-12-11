#!/bin/sh
# 独立的 IPv4 回环服务，固定接口、路由表和链名均由本插件管理
PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
umask 077

BINARY=/koolshare/bin/sidestore_loopback_bin
STATE=/tmp/sidestore_loopback
LOCK=/tmp/sidestore_loopback.lock
TUN=ssloop0
PEER=10.7.0.1/32
TABLE=10701

fail() {
    echo "$*" >&2
    dbus set "sidestore_loopback_error=$*"
    return 1
}

running() {
    [ -r "$STATE/pid" ] || return 1
    pid=$(cat "$STATE/pid")
    case "$pid" in ''|*[!0-9]*) return 1 ;; esac
    # /koolshare 通常是符号链接，/proc 中记录的是解析后的路径
    binary_path=$(readlink -f "$BINARY" 2>/dev/null)
    [ -n "$binary_path" ] && [ "$(readlink "/proc/$pid/exe" 2>/dev/null)" = "$binary_path" ]
}

lock() {
    if ! mkdir "$LOCK" 2>/dev/null; then
        owner=$(cat "$LOCK/pid" 2>/dev/null)
        case "$owner" in ''|*[!0-9]*) return 1 ;; esac
        kill -0 "$owner" 2>/dev/null && return 1
        rm -f "$LOCK/pid"
        rmdir "$LOCK" 2>/dev/null || return 1
        mkdir "$LOCK" 2>/dev/null || return 1
    fi
    echo "$$" > "$LOCK/pid"
    trap 'rm -f "$LOCK/pid"; rmdir "$LOCK" 2>/dev/null' EXIT
    trap 'exit 1' HUP INT TERM
}

load_lan() {
    lan_if=$(nvram get lan_ifname)
    [ -n "$lan_if" ] || { fail "无法读取主 LAN 接口"; return 1; }
    lan_cidr=$(ip -4 addr show dev "$lan_if" | awk '$1 == "inet" {print $2; exit}')
    [ -n "$lan_cidr" ] || { fail "主 LAN 接口没有 IPv4 地址"; return 1; }
    lan_cidr=$(printf '%s\n' "$lan_cidr" | awk -F '[./]' '
        {
            remaining = $5
            for (octet = 1; octet <= 4; octet++) {
                bits = remaining > 8 ? 8 : remaining
                if (bits < 0) bits = 0
                block = 2 ^ (8 - bits)
                network[octet] = int($octet / block) * block
                remaining -= 8
            }
            printf "%d.%d.%d.%d/%d", network[1], network[2], network[3], network[4], $5
        }
    ')
}

allocate_preferences() {
    existing_rules=$(ip rule show) || return 1
    chosen=$(printf '%s\n' "$existing_rules" | awk '
        { sub(/:$/, "", $1); used[$1] = 1 }
        END {
            for (priority = 1; priority < 32766 && count < 2; priority++) {
                if (!(priority in used)) { print priority; count++ }
            }
            if (count < 2) exit 1
        }
    ') || { fail "没有可用的回环策略路由优先级"; return 1; }
    # 输出是两个经过筛选的整数，有意按空白拆分
    # shellcheck disable=SC2086
    set -- $chosen
    printf '%s\n' "$1" > "$STATE/in_pref" && printf '%s\n' "$2" > "$STATE/out_pref"
}

load_preferences() {
    [ -r "$STATE/in_pref" ] && [ -r "$STATE/out_pref" ] || return 1
    IN_PREF=$(cat "$STATE/in_pref")
    OUT_PREF=$(cat "$STATE/out_pref")
}

ensure_rule() {
    rule_table=$1
    rule_chain=$2
    shift 2
    iptables -t "$rule_table" -C "$rule_chain" "$@" 2>/dev/null ||
        iptables -t "$rule_table" -A "$rule_chain" "$@"
}

ensure_first_jump() {
    jump_table=$1
    jump_parent=$2
    jump_chain=$3
    first=$(iptables -t "$jump_table" -S "$jump_parent" | awk '$1 == "-A" {print; exit}')
    [ "$first" = "-A $jump_parent -j $jump_chain" ] && return 0
    while iptables -t "$jump_table" -D "$jump_parent" -j "$jump_chain" 2>/dev/null; do :; done
    iptables -t "$jump_table" -I "$jump_parent" 1 -j "$jump_chain"
}

ensure_firewall() {
    for pair in 'raw SSLOOP_RAW' 'mangle SSLOOP_MANGLE' 'filter SSLOOP_FORWARD'; do
        # 固定的表名和链名，需要有意拆分两个字段
        # shellcheck disable=SC2086
        set -- $pair
        iptables -t "$1" -S "$2" >/dev/null 2>&1 || iptables -t "$1" -N "$2" || return 1
    done
    # 在连接跟踪前排除原始包和反射包，避免被当成普通 NAT 会话处理
    ensure_rule raw SSLOOP_RAW -i "$lan_if" -s "$lan_cidr" -d "$PEER" -j NOTRACK || return 1
    ensure_rule raw SSLOOP_RAW -i "$TUN" -s "$PEER" -d "$lan_cidr" -j NOTRACK || return 1
    # ACCEPT 只结束本表的处理，跳过后续代理标记，不放开其他流量
    ensure_rule mangle SSLOOP_MANGLE -i "$lan_if" -s "$lan_cidr" -d "$PEER" -j ACCEPT || return 1
    ensure_rule mangle SSLOOP_MANGLE -i "$TUN" -s "$PEER" -d "$lan_cidr" -j ACCEPT || return 1
    ensure_rule filter SSLOOP_FORWARD -i "$lan_if" -o "$TUN" -s "$lan_cidr" -d "$PEER" -j ACCEPT || return 1
    ensure_rule filter SSLOOP_FORWARD -i "$TUN" -o "$lan_if" -s "$PEER" -d "$lan_cidr" -j ACCEPT || return 1
    # 非主 LAN 来源不应借用这个接口访问设备服务
    ensure_rule filter SSLOOP_FORWARD -o "$TUN" -j DROP || return 1
    ensure_rule filter SSLOOP_FORWARD -i "$TUN" -j DROP || return 1
    ensure_first_jump raw PREROUTING SSLOOP_RAW || return 1
    ensure_first_jump mangle PREROUTING SSLOOP_MANGLE || return 1
    ensure_first_jump filter FORWARD SSLOOP_FORWARD
}

ensure_routes() {
    load_preferences || return 1
    ip route replace "$PEER" dev "$TUN" table "$TABLE" || return 1
    for pref in "$IN_PREF" "$OUT_PREF"; do
        line=$(ip rule show | awk -v key="$pref:" '$1 == key {$1=""; sub(/^ /, ""); print}')
        if [ "$pref" = "$IN_PREF" ]; then
            expected="from all to 10.7.0.1 iif $lan_if lookup $TABLE"
            if [ -z "$line" ]; then
                ip rule add pref "$pref" iif "$lan_if" to "$PEER" lookup "$TABLE" || return 1
            else
                [ "$line" = "$expected" ] || return 1
            fi
        else
            expected="from all to $lan_cidr iif $TUN lookup main"
            if [ -z "$line" ]; then
                ip rule add pref "$pref" iif "$TUN" to "$lan_cidr" lookup main || return 1
            else
                [ "$line" = "$expected" ] || return 1
            fi
        fi
        # Linux 允许同一优先级出现多条规则，不能将并发插入误认成自己的规则
        actual=$(ip rule show | awk -v key="$pref:" '$1 == key {$1=""; sub(/^ /, ""); print}')
        [ "$actual" = "$expected" ] || return 1
    done
}

remove_firewall() {
    cleanup_error=0
    for pair in 'raw PREROUTING SSLOOP_RAW' 'mangle PREROUTING SSLOOP_MANGLE' 'filter FORWARD SSLOOP_FORWARD'; do
        # shellcheck disable=SC2086
        set -- $pair
        while iptables -t "$1" -D "$2" -j "$3" 2>/dev/null; do :; done
        if iptables -t "$1" -S "$3" >/dev/null 2>&1; then
            iptables -t "$1" -F "$3" || cleanup_error=1
            iptables -t "$1" -X "$3" || cleanup_error=1
        fi
    done
    return "$cleanup_error"
}

remove_routes() {
    [ -r "$STATE/lan_if" ] || return 0
    old_if=$(cat "$STATE/lan_if")
    old_cidr=$(cat "$STATE/lan_cidr")
    # 按完整选择条件删除自己的规则，不清空任何路由表或优先级
    if load_preferences; then
        ip rule del pref "$IN_PREF" iif "$old_if" to "$PEER" lookup "$TABLE" 2>/dev/null || :
        ip rule del pref "$OUT_PREF" iif "$TUN" to "$old_cidr" lookup main 2>/dev/null || :
    fi
    ip route del "$PEER" dev "$TUN" table "$TABLE" 2>/dev/null || :
}

stop_runtime() {
    remove_routes
    if running; then
        kill "$pid" || return 1
        tries=0
        while running && [ "$tries" -lt 5 ]; do
            sleep 1
            tries=$((tries + 1))
        done
        if running; then
            kill -KILL "$pid" || return 1
            sleep 1
            running && return 1
        fi
    fi
    remove_firewall || return 1
    rm -f "$STATE/pid" "$STATE/lan_if" "$STATE/lan_cidr" "$STATE/in_pref" "$STATE/out_pref"
}

start_runtime() {
    load_lan || return 1
    if running; then
        if [ "$(cat "$STATE/lan_if")" = "$lan_if" ] && [ "$(cat "$STATE/lan_cidr")" = "$lan_cidr" ]; then
            if ! ensure_firewall || ! ensure_routes; then
                fail "无法恢复回环路由或防火墙规则"
                return 1
            fi
            dbus remove sidestore_loopback_error || :
            return 0
        fi
        stop_runtime || return 1
    fi
    # 清理上一次异常退出遗留的本插件状态
    stop_runtime || return 1
    [ "$(cat /proc/sys/net/ipv4/ip_forward)" = 1 ] || { fail "路由器未开启 IPv4 转发"; return 1; }
    [ ! -d "/sys/class/net/$TUN" ] || { fail "接口 $TUN 已被其他进程使用"; return 1; }
    if ip -4 addr show | awk '$1 == "inet" {split($2, address, "/"); if (address[1] == "10.7.0.0" || address[1] == "10.7.0.1") found=1} END {exit !found}'; then
        fail "回环地址已被路由器的其他接口使用"
        return 1
    fi
    [ -z "$(ip route show to exact "$PEER")" ] || { fail "主路由表已有 10.7.0.1 主机路由"; return 1; }
    [ -z "$(ip route show table "$TABLE" 2>/dev/null)" ] || { fail "路由表 $TABLE 已被占用"; return 1; }
    if [ ! -d /sys/module/tun ]; then
        insmod "/lib/modules/$(uname -r)/kernel/drivers/net/tun.ko" || { fail "无法加载固件的 TUN 驱动"; return 1; }
    fi
    if [ ! -e /dev/net/tun ]; then
        mkdir -p /dev/net && mknod /dev/net/tun c 10 200 || return 1
    fi
    [ -c /dev/net/tun ] || { fail "/dev/net/tun 不是字符设备"; return 1; }
    mkdir -p "$STATE" || return 1
    echo "$lan_if" > "$STATE/lan_if"
    echo "$lan_cidr" > "$STATE/lan_cidr"
    allocate_preferences || { stop_runtime; return 1; }
    "$BINARY" --tun-name "$TUN" >> /tmp/sidestore_loopback.log 2>&1 &
    child_pid=$!
    echo "$child_pid" > "$STATE/pid"
    tries=0
    # 子进程可能尚未完成 exec，等待期间先检查刚启动的子进程是否存活
    while [ ! -d "/sys/class/net/$TUN" ] && kill -0 "$child_pid" 2>/dev/null && [ "$tries" -lt 5 ]; do
        sleep 1
        tries=$((tries + 1))
    done
    if ! running || [ ! -d "/sys/class/net/$TUN" ]; then
        fail "回环进程未能创建接口，请查看日志"
        stop_runtime
        return 1
    fi
    # 原始包只查本插件的单条主机路由，回送包查主路由表
    if ! ensure_firewall || ! ensure_routes; then
        fail "创建回环路由或防火墙规则失败"
        stop_runtime
        return 1
    fi
    dbus remove sidestore_loopback_error || :
}

status() {
    if running; then
        echo "进程：运行中（PID $pid）"
        if [ -d "/sys/class/net/$TUN" ]; then
            echo "接口：$TUN"
            echo "回环地址：10.7.0.1"
            echo "来源接口：$(cat "$STATE/lan_if")"
            echo "送入回环：$(cat "/sys/class/net/$TUN/statistics/tx_packets") 包"
            echo "反射回送：$(cat "/sys/class/net/$TUN/statistics/rx_packets") 包"
        else
            echo "接口：缺失，服务异常"
        fi
    else
        echo "进程：已停止"
    fi
    echo "开机启动：$(dbus get sidestore_loopback_enable)"
    error=$(dbus get sidestore_loopback_error)
    [ -z "$error" ] || echo "最近错误：$error"
    return 0
}

action=${1:-status}
case "$action" in
    status) status; exit ;;
    start|stop|restart|boot|reconcile|shutdown) ;;
    *) echo "Usage: $0 {status|start|stop|restart|boot|reconcile|shutdown}" >&2; exit 2 ;;
esac
lock || { echo "回环服务正在执行另一个操作" >&2; exit 1; }
case "$action" in
    start|restart)
        if [ "$action" = restart ]; then stop_runtime || exit 1; fi
        if start_runtime; then
            if ! cru a SideStoreLoopback '* * * * * /koolshare/scripts/sidestore_loopback_service.sh reconcile >>/tmp/sidestore_loopback.log 2>&1'; then
                fail "无法注册回环恢复任务"
                stop_runtime
                exit 1
            fi
            dbus set sidestore_loopback_enable=1
        else
            exit 1
        fi
        ;;
    stop)
        dbus set sidestore_loopback_enable=0
        cru d SideStoreLoopback
        stop_runtime || exit 1
        dbus remove sidestore_loopback_error || :
        ;;
    shutdown)
        cru d SideStoreLoopback
        stop_runtime
        ;;
    boot|reconcile)
        [ "$(dbus get sidestore_loopback_enable)" = 1 ] || exit 0
        cru a SideStoreLoopback '* * * * * /koolshare/scripts/sidestore_loopback_service.sh reconcile >>/tmp/sidestore_loopback.log 2>&1' || exit 1
        start_runtime || exit 1
        ;;
esac
