#!/bin/sh
# 仅检查本机，不访问外部测速站点
mc_check() {
    local label="$1"
    shift
    if "$@" >/dev/null 2>&1; then
        echo "[通过] $label"
    else
        echo "[异常] $label"
    fi
}

mc_selfcheck() {
    local runtime="" endpoint port mode state=0
    echo '[自动自检]'
    mc_resources
    mc_active_name=$(mc_running_name) || state=$?
    if [ "$merlinclash_enable" != 1 ]; then echo "[停用] 跳过运行检查"; return; fi
    if [ "$state" = 1 ]; then
        echo '[异常] 核心未运行，请查看启动日志'
    else
        echo '[通过] 核心进程'
        if [ "$state" = 2 ]; then
            echo '[提示] 无法确认运行配置，已跳过依赖配置的检查'
        elif [ ! -s "$MC/yaml_use/$mc_active_name.yaml" ]; then
            echo "[异常] 运行副本 $mc_active_name.yaml 不存在或为空"
        else
            runtime="$MC/yaml_use/$mc_active_name.yaml"
            if endpoint=$(yq eval '.external-controller // ""' "$runtime" 2>/dev/null); then
                echo "[通过] 运行配置 $mc_active_name.yaml"
            else
                echo "[异常] 无法读取运行副本 $mc_active_name.yaml"
                runtime=
            fi
        fi
    fi
    lan_ipaddr=$(nvram get lan_ipaddr)
    if [ -n "$runtime" ]; then
        port=${endpoint##*:}
        mc_check "控制器监听 $port" mc_listens "$port" tcp
        "$MC_HELPER" traffic "$runtime" "$lan_ipaddr" "$MC_ACTIVE.traffic" health - 2>/dev/null ||
            echo '[异常] 控制器未返回运行状态，请检查监听地址和控制器密码'
    fi
    mc_check "dnsmasq 进程" pidof dnsmasq
    if [ "$merlinclash_ipt_closeproxy_sw" = 1 ]; then echo "[停用] 插件透明代理"; return; fi
    if [ -n "$runtime" ]; then
        if mc_dns_endpoint "$runtime" && [ -n "$mc_dns_port" ]; then
            mc_check "DNS 监听 $mc_dns_port" mc_listens "$mc_dns_port" udp
            mc_check "dnsmasq 指向当前 DNS" grep -Fx "server=$mc_dns_host#$mc_dns_port" /etc/dnsmasq.conf
        else
            echo "[提示] 当前配置未提供可供 dnsmasq 使用的 DNS"
        fi
    fi
    mode=${merlinclash_ipt_tproxy_type:-closed}
    local ipv6_flag=0
    if [ "$merlinclash_ipt_ipv6_sw" = 1 ] && ip addr | grep -qw inet6; then ipv6_flag=1; fi
    mc_forwarding_checks "$mode" "$runtime"
    if [ "$merlinclash_nokpacl_default_mode" = 0 ]; then
        echo "[提示] 默认设备策略为直连"
    else
        mc_check "默认设备转发规则（${mode}）" mc_forwarding_ready
    fi
    mc_firewall_checks "$runtime"
    if [ -n "$(mc_ipsec_subnets)" ]; then
        mc_check "IPsec 入站规则" iptables -t filter -S MC_IPSEC_IN
    fi
}

mc_acl_marked() {
    local table=mangle chain=merlinclash_PREROUTING
    case "$1" in
        closed|udp) table=nat; chain=merlinclash ;;
    esac
    iptables -t "$table" -S "$chain" 2>/dev/null |
        grep -Eq "^-A $chain .* --comment \"?merlinclash_acl\"?( |$)"
}

# 诊断不加载模块、不写规则，分别检查内核匹配器、热更新工具和实际接管路径
mc_firewall_checks() {
    local runtime="$1" need6=0 legacy
    local dnshijacksel="$merlinclash_dns_dnshijack_sw" dfib="$merlinclash_dns_fakeip_server"
    local mnm="${merlinclash_nokpacl_method:-1}" nokpacl_nu dnsplan=rh
    nokpacl_nu=$(get_list merlinclash_nokpacl_ip 1 4 | grep -E '^[0-9]+$')
    if [ "$ipv6_flag" = 1 ] && { [ "$mode" = tcp ] || [ "$mode" = tcpudp ]; }; then need6=1; fi

    if mc_comment_registered iptables; then
        echo '[通过] IPv4 规则标记（comment）'
    elif [ -f "/lib/modules/$(uname -r)/kernel/net/netfilter/xt_comment.ko" ]; then
        echo '[异常] 固件包含 xt_comment，但内核未注册 IPv4 comment'
    else
        echo '[异常] 未检测到 IPv4 comment，请检查固件模块支持'
    fi
    if [ "$need6" = 1 ]; then mc_check 'IPv6 规则标记（comment）' mc_comment_registered ip6tables; fi
    legacy=$(sed -n '5p' "$MC_LIVE" 2>/dev/null)
    if [ "$legacy" = 1 ]; then
        echo '[提示] 当前为无标记兼容模式，访问控制变更需重启插件'
    elif [ "$legacy" != 0 ]; then
        echo '[提示] 缺少运行快照，无法确认设备访问控制热更新状态'
    elif ! type iptables-restore >/dev/null 2>&1; then
        echo '[异常] 缺少 iptables-restore，无法热更新访问控制'
    elif [ "$need6" = 1 ] && ! type ip6tables-restore >/dev/null 2>&1; then
        echo '[异常] 缺少 ip6tables-restore，无法热更新 IPv6 访问控制'
    elif ! mc_acl_marked "$mode"; then
        echo '[异常] 当前设备规则缺少访问控制标记，请重启插件重建规则'
    else
        echo '[通过] 访问控制标记、热更新工具及运行快照'
    fi

    if [ "$dnshijacksel" != 1 ]; then
        if mc_verify_dns_rules; then
            echo '[停用] 局域网 DNS 劫持'
        else
            echo '[异常] DNS 劫持已关闭，但仍有插件规则或 NAT 表不可读'
        fi
    elif [ -z "$runtime" ] || [ -z "$mc_dns_port" ]; then
        echo '[异常] 已开启 DNS 劫持，但运行配置缺少可用的 DNS 监听'
    else
        if [ "$(yq eval '.dns.enhanced-mode' "$runtime" 2>/dev/null)" = fake-ip ]; then dnsplan=fi; fi
        if mc_verify_dns_rules; then
            echo '[通过] 局域网 DNS 劫持及设备例外（IPv4 UDP 53）'
        else
            echo '[异常] IPv4 NAT PREROUTING 的 DNS 劫持或访客排除规则与设置不符'
        fi
    fi
}

mc_route_ready() {
    ip "$1" rule show | grep -Eq 'fwmark 0x2333.*(lookup|table) 233($| )' &&
        ip "$1" route show table 233 | grep -q 'local .*dev lo'
}

mc_resources() {
    local used limit
    awk '/^MemTotal:/ {total=$2} /^MemAvailable:/ {free=$2}
        END {if (total && free) printf "可用内存 %.0f / %.0f MiB\n",free/1024,total/1024}' /proc/meminfo
    awk '{print "系统负载（1 / 5 / 15 分钟）", $1, $2, $3}' /proc/loadavg
    used=$(cat /proc/sys/net/netfilter/nf_conntrack_count 2>/dev/null)
    limit=$(cat /proc/sys/net/netfilter/nf_conntrack_max 2>/dev/null)
    if [ -n "$used" ] && [ "${limit:-0}" -gt 0 ]; then
        echo "连接跟踪表 $used / $limit"
        if [ "$used" -ge "$limit" ]; then echo '[异常] 连接跟踪表已满，可能无法建立新连接'; fi
    fi
    if ! ip -4 route show default | grep -q '^default '; then
        echo '[提示] IPv4 主路由表缺少默认路由，请检查 WAN 或多线路策略'
    fi
}

mc_forwarding_checks() {
    local mode="$1" runtime="$2" redir tproxy family cmd proto
    case "$mode" in
        closed|udp)
            if [ -n "$runtime" ]; then
                redir=$(yq eval '.redir-port // 0' "$runtime")
                if [ "$redir" = 0 ]; then
                    redir=$(yq eval '.listeners[] | select(.name == "merlinclash-redir") | .port' "$runtime")
                fi
                mc_check "Redir TCP 监听 $redir" mc_listens "$redir" tcp
            fi
            mc_check 'IPv4 NAT 转发入口' mc_default_jump iptables nat PREROUTING tcp '^merlinclash$'
            ;;
    esac
    [ "$mode" != closed ] || return 0
    if [ -n "$runtime" ]; then
        tproxy=$(yq eval '.tproxy-port // 0' "$runtime")
        for proto in tcp udp; do
            case "$mode" in "$proto"|tcpudp) ;; *) continue ;; esac
            mc_check "TProxy $proto 监听 $tproxy" mc_listens "$tproxy" "$proto"
        done
    fi
    for family in 4 6; do
        cmd=iptables
        if [ "$family" = 6 ]; then
            [ "$ipv6_flag" = 1 ] && [ "$mode" != udp ] || continue
            cmd=ip6tables
        fi
        mc_check "IPv$family 策略路由表 233" mc_route_ready "-$family"
        for proto in tcp udp; do
            case "$mode" in "$proto"|tcpudp) ;; *) continue ;; esac
            mc_check "IPv$family $proto 转发入口" mc_default_jump "$cmd" mangle PREROUTING "$proto" '^merlinclash_PREROUTING$'
        done
    done
}
