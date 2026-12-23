#!/bin/sh
# 只处理插件使用的跳转、标记和专用链，保留固件及其他插件规则
mc_clean_table() {
    local cmd="$1" table="$2" chain index op
    "$cmd" -t "$table" -S 2>/dev/null | awk '
        $1=="-A" && ($2=="PREROUTING" || $2=="OUTPUT" || $2=="QOSO0") {
            n[$2]++
            for(i=3;i<NF;i++) {
                if (($i=="-j" && $(i+1) ~ /^merlinclash(_(OUTPUT|EXT|PREROUTING|divert|parent))?$/) ||
                    ($i=="--comment" && $(i+1) ~ /^"?merlinclash_owned"?$/)) {
                    delete_at[++k]=$2 " " n[$2]
                    break
                }
            }
        }
        END {for(i=k;i>0;i--) print delete_at[i]}
    ' | while read -r chain index; do
        "$cmd" -t "$table" -D "$chain" "$index"
    done
    for op in -F -X; do
        for chain in merlinclash merlinclash_EXT merlinclash_OUTPUT merlinclash_PREROUTING merlinclash_divert merlinclash_CHN merlinclash_NOR merlinclash_parent; do
            "$cmd" -t "$table" "$op" "$chain" 2>/dev/null
        done
    done
}

mc_unmark() {
    while ip "$1" rule del fwmark "$2" table 233 2>/dev/null; do :; done
}

mc_route() {
    ip "$1" route replace local default dev lo table 233 || return 1
    mc_unmark "$1" "$2"
    ip "$1" rule add fwmark "$2" table 233
}

mc_clean_routes() {
    local family
    for family in -4 -6; do
        mc_unmark "$family" 0x2333
        mc_unmark "$family" 0x1111
        ip "$family" route del local default dev lo table 233 2>/dev/null
    done
}

# 端口必须由目标核心持有，避免把别的服务或只有出站连接的进程当成就绪
mc_listens() {
    local pid port proto file
    case "$1" in ''|*[!0-9]*|0) return 1 ;; esac
    port=$(printf '%04X' "$1") || return 1
    proto=$2
    for pid in $(pidof clash); do
        [ -d "/proc/$pid/fd" ] || continue
        file="/proc/$pid/net"
        set -- "$file/$proto"
        if [ -r "$file/${proto}6" ]; then set -- "$@" "$file/${proto}6"; fi
        ls -l "/proc/$pid/fd" 2>/dev/null | awk -v port="$port" -v proto="$proto" '
            FILENAME=="-" && $NF ~ /^socket:\[/ {
                gsub(/[^0-9]/, "", $NF)
                sockets[$NF]=1
                next
            }
            FILENAME!="-" && $2 ~ (":" port "$") && ($10 in sockets) &&
                ((proto=="tcp" && $4=="0A") || (proto=="udp" && $4=="07")) {ok=1}
            END {exit !ok}
        ' - "$@" 2>/dev/null && return 0
    done
    return 1
}

mc_core_ready() {
    mc_listens "$ecport" tcp || return 1
    [ "$merlinclash_ipt_closeproxy_sw" = 1 ] && return 0
    case "$tproxymode" in
        closed|udp) mc_listens "$proxy_port" tcp || return 1 ;;
        tcp|tcpudp) mc_listens "$tproxy_port" tcp || return 1 ;;
    esac
    case "$tproxymode" in
        udp|tcpudp) mc_listens "$tproxy_port" udp || return 1 ;;
    esac
    [ -z "$mc_dns_port" ] || mc_listens "$mc_dns_port" udp
}

mc_dns_hooks() {
    local hook target=/koolshare/merlinclash/conf/dnsmasq.postconf saved
    for hook in /jffs/scripts/dnsmasq.postconf /jffs/scripts/dnsmasq-sdn.postconf; do
        saved="$hook.before-merlinclash"
        if [ "$1" = on ]; then
            [ "$(readlink "$hook")" = "$target" ] && continue
            if [ -e "$hook" ] || [ -L "$hook" ]; then
                [ ! -e "$saved" ] && [ ! -L "$saved" ] && mv "$hook" "$saved" || return 1
            fi
            if ! ln -s "$target" "$hook"; then
                [ ! -e "$saved" ] || mv "$saved" "$hook"
                return 1
            fi
        elif [ "$(readlink "$hook")" = "$target" ]; then
            rm -f "$hook" || return 1
            if [ -e "$saved" ] || [ -L "$saved" ]; then mv "$saved" "$hook" || return 1; fi
        fi
    done
}

mc_dns_endpoint() {
    local listen
    mc_dns_port=
    mc_dns_host=
    [ "$(yq eval '.dns.enable' "$1" 2>/dev/null)" = true ] || return 0
    listen=$(yq eval '.dns.listen // ""' "$1") || return 1
    case "$listen" in
        :*|0.0.0.0:*|127.0.0.1:*|'[::]:'*) mc_dns_host=127.0.0.1 ;;
        "$lan_ipaddr":*) mc_dns_host=$lan_ipaddr ;;
        *) return 1 ;;
    esac
    mc_dns_port=${listen##*:}
    case "$mc_dns_port" in ''|*[!0-9]*|53|0) mc_dns_port=; return 1 ;; esac
    [ "$mc_dns_port" -le 65535 ]
}

# 固件可能在 WAN 重拨时重写 resolv.conf，此时以固件的新内容为准
mc_router_dns() {
    local saved=/tmp/merlinclash.resolv.before file=/etc/resolv.conf
    if [ -f "$saved" ]; then
        if [ "$(cat "$file")" = "nameserver 127.0.0.1" ]; then
            cat "$saved" > "$file" || return 1
        fi
        rm -f "$saved"
    fi
    if [ "$1" = on ] && [ "$dnsinclash" = 1 ] && [ "$dnsplan" = rh ]; then
        [ -s "$file" ] || return 1
        cp "$file" "$saved" && printf 'nameserver 127.0.0.1\n' > "$file"
    fi
}

# 只匹配普通设备的默认跳转，强制转发集合、单台设备和 DNS 例外不能代替默认路径
mc_default_jump() {
    local cmd="$1" table="$2" chain="$3" proto="$4" target="$5"
    "$cmd" -t "$table" -S "$chain" 2>/dev/null | awk -v chain="$chain" -v proto="$proto" -v target="$target" '
        $1=="-A" && $2==chain {
            protocol=""; jump=""; restricted=0
            for(i=3;i<NF;i++) {
                if($i=="-p") protocol=$(i+1)
                if($i=="-j" || $i=="-g") jump=$(i+1)
                if($i=="--match-set" || $i=="--mac-source" || $i=="-s" || $i=="-d" || $i=="-i") restricted=1
            }
            if(!restricted && protocol==proto && jump ~ target) found=1
        }
        END {exit !found}
    '
}

mc_forwarding_ready() {
    local mode="$merlinclash_ipt_tproxy_type" cmd
    # 明确选择默认直连时没有全局跳转，不能为修复接管而放宽用户策略
    [ "$merlinclash_nokpacl_default_mode" != 0 ] || return 0
    if [ -z "$merlinclash_nokpacl_default_mode" ] && dbus list merlinclash_nokpacl_ip | grep -q '^merlinclash_nokpacl_ip_[0-9]'; then
        return 0
    fi
    case "$mode" in
        closed|udp) mc_default_jump iptables nat merlinclash tcp '^merlinclash_(CHN|NOR)$' || return 1 ;;
    esac
    for cmd in iptables ip6tables; do
        if [ "$cmd" = ip6tables ]; then
            [ "$ipv6_flag" = 1 ] || continue
            case "$mode" in tcp|tcpudp) ;; *) continue ;; esac
        fi
        case "$mode" in
            tcp|tcpudp) mc_default_jump "$cmd" mangle merlinclash_PREROUTING tcp '^merlinclash$' || return 1 ;;
        esac
        case "$mode" in
            udp|tcpudp) mc_default_jump "$cmd" mangle merlinclash_PREROUTING udp '^merlinclash$' || return 1 ;;
        esac
    done
    return 0
}

# 部分固件将功能编入内核，缺少独立模块时以实际写入规则的结果为准
mc_try_module() {
    local name="$1" base="/lib/modules/$(uname -r)" file
    [ ! -d "/sys/module/$name" ] || return 0
    file="$base/kernel/net/netfilter/${2:-}$name.ko"
    if [ -f "$file" ]; then
        if type modprobe >/dev/null 2>&1 && modprobe "$name" >> "$LOG_FILE" 2>&1; then return 0; fi
        if type insmod >/dev/null 2>&1 && insmod "$file" >> "$LOG_FILE" 2>&1; then return 0; fi
    elif [ -r "$base/modules.dep" ] && grep -Eq "/$name[.]ko([.][^:]*)?:" "$base/modules.dep"; then
        if type modprobe >/dev/null 2>&1 && modprobe "$name" >> "$LOG_FILE" 2>&1; then return 0; fi
    else
        return 0
    fi
    echo_date "未能显式加载 ${name}，将检查实际转发规则" >> "$LOG_FILE"
}

load_tproxy() {
    if grep -qx TPROXY /proc/net/ip_tables_targets 2>/dev/null; then return 0; fi
    mc_try_module nf_tproxy_core
    mc_try_module xt_TPROXY
}

mc_add_tproxy() {
    local cmd="$1" proto="$2" host=127.0.0.1
    if [ "$cmd" = ip6tables ]; then host=::1; fi
    "$cmd" -t mangle -A merlinclash -p "$proto" -m mark --mark 0x2333 \
        -j TPROXY --on-ip "$host" --on-port "$tproxy_port" 2>> "$LOG_FILE" && return 0
    echo_date "$cmd 无法写入 $proto 的 TPROXY 规则，请检查固件支持及监听端口 $tproxy_port" >> "$LOG_FILE"
    return 1
}
