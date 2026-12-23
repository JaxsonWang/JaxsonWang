#!/bin/sh
# 只接受客户端地址池的三段前缀或明确的 /24，避免把网关地址当作客户端网段
mc_ipsec_subnets() {
    {
        nvram get ipsec_profile_1
        nvram get ipsec_profile_2
    } | tr '<>' '\n' | awk -F. '
        function octet(v) { return v ~ /^[0-9]+$/ && length(v)<=3 && v+0<=255 }
        (NF==3 || (NF==4 && ($4=="0/24" || $4=="0"))) && octet($1) && octet($2) && octet($3) {
            if ($1==10 || ($1==172 && $2>=16 && $2<=31) || ($1==192 && $2==168))
                printf "%d.%d.%d.0/24\n", $1,$2,$3
        }' | sort -u
}

mc_ipsec_mark() {
    printf '%s\n' "$1" | awk -F. '{printf "0x%02x%02x%02x00/0xffffff00", $1,$2,$3}'
}

# 三条专用链只接收经内核确认已解密的 IPsec 流量
mc_ipsec_remove() {
    local entry table parent chain
    for entry in filter:INPUT:MC_IPSEC_IN nat:PREROUTING:MC_IPSEC_DNS mangle:PREROUTING:MC_IPSEC_PRE; do
        table=${entry%%:*}
        chain=${entry##*:}
        parent=${entry#*:}
        parent=${parent%:*}
        iptables -t "$table" -D "$parent" -m policy --dir in --pol ipsec -j "$chain" 2>/dev/null
        iptables -t "$table" -F "$chain" 2>/dev/null
        iptables -t "$table" -X "$chain" 2>/dev/null
    done
}

mc_ipsec_chain() {
    iptables -t "$1" -N "$3" &&
        iptables -t "$1" -I "$2" 1 -m policy --dir in --pol ipsec -j "$3"
}

mc_ipsec_install() {
    local subnet proto table chain
    [ -n "$ipsec_subnets" ] || return 0
    mc_ipsec_chain filter INPUT MC_IPSEC_IN || return 1
    if [ "$dnshijacksel" = 1 ]; then
        mc_ipsec_chain nat PREROUTING MC_IPSEC_DNS || return 1
        mc_ipsec_chain mangle PREROUTING MC_IPSEC_PRE || return 1
        # 沿用设备访问控制，默认直连时只有明确放行的 IP 才接管 DNS
        if [ -n "$nokpacl_nu" ]; then
            for table in nat mangle; do
                chain=MC_IPSEC_DNS
                [ "$table" = mangle ] && chain=MC_IPSEC_PRE
                if [ "$merlinclash_nokpacl_default_mode" != 1 ]; then
                    if [ "$mnm" = 3 ]; then
                        iptables -t "$table" -A "$chain" -j RETURN || return 1
                    else
                        iptables -t "$table" -A "$chain" -m set ! --match-set ipwhitelist_dns src -j RETURN || return 1
                    fi
                elif [ "$mnm" != 3 ]; then
                    iptables -t "$table" -A "$chain" -m set --match-set ipblacklist_dns src -j RETURN || return 1
                fi
            done
        fi
    fi
    for subnet in $ipsec_subnets; do
        case "$tproxymode" in
            closed|udp)
                iptables -A MC_IPSEC_IN -s "$subnet" -p tcp --dport "$proxy_port" -j ACCEPT || return 1 ;;
        esac
        # TProxy 保留原目标端口，仅接收插件已标记的包
        if [ "$tproxymode" != closed ]; then
            iptables -A MC_IPSEC_IN -s "$subnet" -m mark --mark 0x2333 -j ACCEPT || return 1
        fi
        [ "$dnshijacksel" = 1 ] || continue
        for proto in udp tcp; do
            iptables -t mangle -A MC_IPSEC_PRE -s "$subnet" -p "$proto" --dport 53 -j ACCEPT || return 1
            iptables -t nat -A MC_IPSEC_DNS -s "$subnet" -p "$proto" --dport 53 -j DNAT --to-destination "$lan_ipaddr:53" || return 1
            iptables -A MC_IPSEC_IN -s "$subnet" -d "$lan_ipaddr" -p "$proto" --dport 53 -j ACCEPT || return 1
        done
    done
}
