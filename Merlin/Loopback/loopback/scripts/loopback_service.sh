#!/bin/sh
# 独立的 IPv4 回环服务，固定接口、路由表和链名均由本插件管理
PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin
export PATH
umask 077

BINARY=/koolshare/bin/loopback
# 软件中心会在安装结束时删除解包目录 /tmp/loopback
STATE=/tmp/loopback.run
LOCK=/tmp/loopback.service.lock
TUN=ssloop0
PEER=10.7.0.1/32
TABLE=10701
PROC=/proc

fail() {
    echo "$*" >&2
    dbus set "loopback_error=$*"
    return 1
}

process_is_ours() {
    process_candidate=$1
    case "$process_candidate" in ''|*[!0-9]*) return 1 ;; esac
    process_exe=$(readlink "$PROC/$process_candidate/exe" 2>/dev/null) || return 1
    # 覆盖安装可能已移除旧程序的目录项，但原进程仍持有旧 inode
    process_exe=${process_exe%" (deleted)"}
    [ "$process_exe" = "$binary_path" ] || return 1
    # 仅确认程序名不够，必须实际持有本插件的专用 TUN
    for info in "$PROC/$process_candidate/fdinfo/"*; do
        [ -r "$info" ] || continue
        if awk -v tun="$TUN" '$1 == "iff:" && $2 == tun { found = 1 } END { exit !found }' "$info"; then
            return 0
        fi
    done
    return 1
}

running() {
    # /koolshare 通常是符号链接，/proc 中记录的是解析后的路径
    binary_path=$(readlink -f "$BINARY" 2>/dev/null)
    if [ -z "$binary_path" ]; then
        binary_dir=$(readlink -f "${BINARY%/*}" 2>/dev/null) || return 1
        binary_path=$binary_dir/${BINARY##*/}
    fi
    pid=$(cat "$STATE/pid" 2>/dev/null)
    if process_is_ours "$pid"; then return 0; fi
    # PID 记录被旧版清理时，从实际的 TUN 持有者恢复，不接管其他进程
    for executable in "$PROC/"[0-9]*/exe; do
        candidate_pid=${executable%/exe}
        candidate_pid=${candidate_pid##*/}
        if process_is_ours "$candidate_pid"; then
            pid=$candidate_pid
            mkdir -p "$STATE" && printf '%s\n' "$pid" > "$STATE/pid" || return 1
            return 0
        fi
    done
    return 1
}

# 本机固件没有 timeout，cru 内部的 nvram 读取可能一直等不到响应
firmware_call() {
    "$@" 9>&- &
    request_pid=$!
    (
        sleep 8 2>/dev/null &
        timer=$!
        trap 'kill "$timer" 2>/dev/null; wait "$timer" 2>/dev/null; exit 0' TERM
        wait "$timer" || exit 1
        # 只处理与监视器同一父进程的本次调用，不能按名称批量结束 nvram
        read -r _ _ _ parent _ < /proc/self/stat || exit 1
        read -r _ _ _ owner _ < "/proc/$request_pid/stat" || exit 0
        [ "$owner" = "$parent" ] || exit 0
        echo "回环服务等待 $1 $2 超时" >&2
        if [ "$1" = cru ]; then
            # 先暂停 cru，避免它在用户名读取失败后继续写入定时任务文件
            kill -STOP "$request_pid" 2>/dev/null || exit 0
            for stat in /proc/[0-9]*/stat; do
                read -r child name _ owner _ 2>/dev/null < "$stat" || continue
                if [ "$owner" = "$request_pid" ] && [ "$name" = "(nvram)" ]; then
                    kill -KILL "$child" 2>/dev/null || :
                fi
            done
        fi
        kill -KILL "$request_pid" 2>/dev/null || :
    ) 9>&- >/dev/null &
    watcher=$!
    wait "$request_pid"
    result=$?
    kill "$watcher" 2>/dev/null || :
    wait "$watcher" 2>/dev/null || :
    return "$result"
}

register_task() {
    firmware_call cru a Loopback '* * * * * /koolshare/scripts/loopback_service.sh reconcile >>/tmp/loopback.log 2>&1' ||
        fail "无法注册回环恢复任务"
}

load_lan() {
    lan_if=$(firmware_call nvram get lan_ifname) || { fail "读取主 LAN 接口失败"; return 1; }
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

# 远程回环只接纳一个 IPv4 客户端，接口由内核路由识别并经 wg 确认
load_remote() {
    remote_if=
    remote_client=
    dbus remove loopback_remote_error || :
    [ "$(dbus get loopback_remote_enable)" = 1 ] || return 0
    candidate=$(dbus get loopback_remote_client)
    [ -n "$candidate" ] || candidate=10.6.0.2
    if ! printf '%s\n' "$candidate" | awk -F . '
        NF != 4 { exit 1 }
        { for (i = 1; i <= 4; i++) if ($i !~ /^[0-9]+$/ || $i > 255 || length($i) > 3 || (length($i) > 1 && substr($i, 1, 1) == "0")) exit 1 }
        $1 == 0 || $1 == 127 || $1 >= 224 { exit 1 }
        END { if (NR != 1) exit 1 }
    '; then
        dbus set 'loopback_remote_error=WireGuard 客户端地址必须是单个有效 IPv4 地址'
        return 0
    fi
    if [ "$candidate" = 10.7.0.0 ] || [ "$candidate" = 10.7.0.1 ]; then
        dbus set 'loopback_remote_error=WireGuard 客户端地址不能占用回环地址'
        return 0
    fi
    route=$(ip -4 route get "$candidate" 2>/dev/null) || route=
    candidate_if=$(printf '%s\n' "$route" | awk '{ for (i = 1; i < NF; i++) if ($i == "dev") { print $(i + 1); exit } }')
    case "$candidate_if" in
        ''|*[!a-zA-Z0-9_.-]*) candidate_if= ;;
    esac
    if [ -z "$candidate_if" ] || ! wg show "$candidate_if" allowed-ips 2>/dev/null | awk -v client="$candidate/32" '
        { for (i = 2; i <= NF; i++) { gsub(/,/, "", $i); if ($i == client) found = 1 } }
        END { exit !found }
    '; then
        dbus set 'loopback_remote_error=未找到分配给此客户端 /32 的 WireGuard 对端，主 LAN 回环仍可使用'
        return 0
    fi
    remote_if=$candidate_if
    remote_client=$candidate/32
}

allocate_preferences() {
    existing_rules=$(ip rule show) || return 1
    needed=2
    [ -z "$remote_if" ] || needed=4
    chosen=$(printf '%s\n' "$existing_rules" | awk -v needed="$needed" '
        { sub(/:$/, "", $1); used[$1] = 1 }
        END {
            for (priority = 1; priority < 32766 && count < needed; priority++) {
                if (!(priority in used)) { print priority; count++ }
            }
            if (count < needed) exit 1
        }
    ') || { fail "没有可用的回环策略路由优先级"; return 1; }
    # 输出是经过筛选的整数，有意按空白拆分
    # shellcheck disable=SC2086
    set -- $chosen
    printf '%s\n' "$1" > "$STATE/in_pref" && printf '%s\n' "$2" > "$STATE/out_pref" || return 1
    if [ "$needed" = 4 ]; then
        printf '%s\n' "$3" > "$STATE/remote_in_pref" && printf '%s\n' "$4" > "$STATE/remote_out_pref" || return 1
    fi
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
    ensure_source_firewall "$lan_if" "$lan_cidr" || return 1
    if [ -n "$remote_if" ]; then
        ensure_source_firewall "$remote_if" "$remote_client" || return 1
    fi
    # 只有主 LAN 和明确指定的 WireGuard 客户端可以借用回环接口
    ensure_rule filter SSLOOP_FORWARD -o "$TUN" -j DROP || return 1
    ensure_rule filter SSLOOP_FORWARD -i "$TUN" -j DROP || return 1
    ensure_first_jump raw PREROUTING SSLOOP_RAW || return 1
    ensure_first_jump mangle PREROUTING SSLOOP_MANGLE || return 1
    ensure_first_jump filter FORWARD SSLOOP_FORWARD
}

ensure_source_firewall() {
    source_if=$1
    source_cidr=$2
    # 原始包和反射包均绕过连接跟踪，避免反向连接被 NAT 或状态防火墙截断
    ensure_rule raw SSLOOP_RAW -i "$source_if" -s "$source_cidr" -d "$PEER" -j NOTRACK || return 1
    ensure_rule raw SSLOOP_RAW -i "$TUN" -s "$PEER" -d "$source_cidr" -j NOTRACK || return 1
    ensure_rule mangle SSLOOP_MANGLE -i "$source_if" -s "$source_cidr" -d "$PEER" -j ACCEPT || return 1
    ensure_rule mangle SSLOOP_MANGLE -i "$TUN" -s "$PEER" -d "$source_cidr" -j ACCEPT || return 1
    ensure_rule filter SSLOOP_FORWARD -i "$source_if" -o "$TUN" -s "$source_cidr" -d "$PEER" -j ACCEPT || return 1
    ensure_rule filter SSLOOP_FORWARD -i "$TUN" -o "$source_if" -s "$PEER" -d "$source_cidr" -j ACCEPT
}

ensure_policy_rule() {
    pref=$1
    rule_if=$2
    destination=$3
    rule_lookup=$4
    # ip rule show 会省略 /32，其他 CIDR 保持原样
    display_destination=${destination%/32}
    expected="from all to $display_destination iif $rule_if lookup $rule_lookup"
    line=$(ip rule show | awk -v key="$pref:" '$1 == key {$1=""; sub(/^ /, ""); print}')
    if [ -z "$line" ]; then
        ip rule add pref "$pref" iif "$rule_if" to "$destination" lookup "$rule_lookup" || return 1
    else
        [ "$line" = "$expected" ] || return 1
    fi
    actual=$(ip rule show | awk -v key="$pref:" '$1 == key {$1=""; sub(/^ /, ""); print}')
    [ "$actual" = "$expected" ]
}

ensure_routes() {
    load_preferences || return 1
    ip route replace "$PEER" dev "$TUN" table "$TABLE" || return 1
    ensure_policy_rule "$IN_PREF" "$lan_if" "$PEER" "$TABLE" || return 1
    ensure_policy_rule "$OUT_PREF" "$TUN" "$lan_cidr" main || return 1
    if [ -n "$remote_if" ]; then
        ensure_policy_rule "$(cat "$STATE/remote_in_pref")" "$remote_if" "$PEER" "$TABLE" || return 1
        ensure_policy_rule "$(cat "$STATE/remote_out_pref")" "$TUN" "$remote_client" main || return 1
    fi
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
    if [ -s "$STATE/remote_if" ] && [ -r "$STATE/remote_in_pref" ] && [ -r "$STATE/remote_out_pref" ]; then
        ip rule del pref "$(cat "$STATE/remote_in_pref")" iif "$(cat "$STATE/remote_if")" to "$PEER" lookup "$TABLE" 2>/dev/null || :
        ip rule del pref "$(cat "$STATE/remote_out_pref")" iif "$TUN" to "$(cat "$STATE/remote_client")" lookup main 2>/dev/null || :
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
    rm -f "$STATE/pid" "$STATE/lan_if" "$STATE/lan_cidr" "$STATE/in_pref" "$STATE/out_pref" \
        "$STATE/remote_if" "$STATE/remote_client" "$STATE/remote_in_pref" "$STATE/remote_out_pref"
}

start_runtime() {
    load_lan || return 1
    load_remote
    if running; then
        if [ "$(cat "$STATE/lan_if" 2>/dev/null)" = "$lan_if" ] && [ "$(cat "$STATE/lan_cidr" 2>/dev/null)" = "$lan_cidr" ] &&
            [ "$(cat "$STATE/remote_if" 2>/dev/null)" = "$remote_if" ] &&
            [ "$(cat "$STATE/remote_client" 2>/dev/null)" = "$remote_client" ]; then
            if ! ensure_firewall || ! ensure_routes; then
                fail "无法恢复回环路由或防火墙规则"
                return 1
            fi
            dbus remove loopback_error || :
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
    echo "$remote_if" > "$STATE/remote_if"
    echo "$remote_client" > "$STATE/remote_client"
    allocate_preferences || { stop_runtime; return 1; }
    # 常驻进程不能继承管理脚本的操作锁
    "$BINARY" --tun-name "$TUN" 9>&- >> /tmp/loopback.log 2>&1 &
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
    dbus remove loopback_error || :
}

status() {
    if running; then
        echo "进程：运行中（PID ${pid}）"
        if [ -d "/sys/class/net/$TUN" ]; then
            echo "接口：$TUN"
            echo "回环地址：10.7.0.1"
            echo "来源接口：$(cat "$STATE/lan_if" 2>/dev/null)"
            echo "送入回环：$(cat "/sys/class/net/$TUN/statistics/tx_packets") 包"
            echo "反射回送：$(cat "/sys/class/net/$TUN/statistics/rx_packets") 包"
        else
            echo "接口：缺失，服务异常"
        fi
    else
        echo "进程：已停止"
    fi
    echo "开机启动：$(dbus get loopback_enable)"
    echo "远程开关：$(dbus get loopback_remote_enable)"
    configured_client=$(dbus get loopback_remote_client)
    echo "远程客户端：${configured_client:-10.6.0.2}"
    if running && [ -n "$(cat "$STATE/remote_if" 2>/dev/null)" ]; then
        echo "远程接口：$(cat "$STATE/remote_if")"
        active_client=$(cat "$STATE/remote_client")
        echo "远程生效客户端：${active_client%/32}"
    fi
    remote_error=$(dbus get loopback_remote_error)
    [ -z "$remote_error" ] || echo "远程提示：$remote_error"
    error=$(dbus get loopback_error)
    [ -z "$error" ] || echo "最近错误：$error"
    return 0
}

action=${1:-status}
case "$action" in
    status) status; exit ;;
    start|stop|restart|boot|reconcile|shutdown) ;;
    *) echo "Usage: $0 {status|start|stop|restart|boot|reconcile|shutdown}" >&2; exit 2 ;;
esac
# 固定同一个 inode，关闭文件描述符时由内核释放锁
exec 9>>"$LOCK"
if ! flock -n 9; then
    echo "回环服务正在执行另一个操作" >&2
    exit 1
fi
case "$action" in
    start|restart)
        if [ "$action" = restart ]; then stop_runtime || exit 1; fi
        if start_runtime; then
            if ! register_task; then
                stop_runtime
                exit 1
            fi
            dbus set loopback_enable=1
        else
            exit 1
        fi
        ;;
    stop|shutdown)
        # 旧版覆盖安装时，沿用旧状态清理已分配的路由优先级
        if [ "$action" = shutdown ] && [ ! -d "$STATE" ] && [ -f /tmp/loopback/lan_if ]; then
            STATE=/tmp/loopback
        fi
        firmware_call cru d Loopback || { fail "无法移除回环恢复任务"; exit 1; }
        if [ "$action" = stop ]; then dbus set loopback_enable=0; fi
        stop_runtime || exit 1
        if [ "$action" = stop ]; then
            dbus remove loopback_error || :
            dbus remove loopback_remote_error || :
        fi
        ;;
    boot|reconcile)
        [ "$(dbus get loopback_enable)" = 1 ] || exit 0
        # 定时检查由已登记的任务触发，不能在持锁期间每分钟重写自身
        if [ "$action" = boot ]; then register_task || exit 1; fi
        start_runtime || exit 1
        ;;
esac
