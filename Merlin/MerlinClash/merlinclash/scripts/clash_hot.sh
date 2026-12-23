#!/bin/sh
# 运行快照仅记录应用判定需要的开关和设备规则摘要，不存放配置正文
MC_LIVE=/tmp/merlinclash.live

mc_fixed() {
    printf '%s\n' "$yamlname|$tproxymode|${ipv6switch:-0}|${cirswitch:-0}|${dnsgoclash:-0}|${merlinclash_ipt_proxyiot_sw:-0}|${merlinclash_ipt_closeproxy_sw:-0}|${merlinclash_set_watchdog_sw:-0}|${merlinclash_dns_cleardns_sw:-0}"
}

mc_snapshot() {
    local rows
    rows=$(dbus list merlinclash_nokpacl_) || return 1
    {
        mc_fixed
        printf '%s\n' "${dnsinclash:-0}"
        printf '%s\n' "$merlinclash_dns_dnshijack_sw|$dfib"
        printf '%s\n' "$rows" | LC_ALL=C sort | md5sum | awk '{print $1}'
        printf '%s\n' "${mc_acl_legacy:-0}"
    } > "$1"
}

# 仅交换已经填充完整的集合，原集合保留到所有步骤成功为止
mc_stage_set() {
    local name="$1" input="$2" tmp="mch_$1" spec
    read -r _ _ spec < "$input" || return 1
    ipset -! create "$name" $spec || return 1
    ipset create "$tmp" $spec || return 1
    mc_staged="$tmp $mc_staged"
    sed "1d;s/^add $name /add $tmp /" "$input" > "$mc_work/entries" || return 1
    [ ! -s "$mc_work/entries" ] || ipset -! restore < "$mc_work/entries" || return 1
    mc_pending="$name $mc_pending"
}

mc_swap_sets() {
    local name
    for name in $mc_pending; do
        ipset swap "mch_$name" "$name" || return 1
        mc_swapped="$name $mc_swapped"
    done
    mc_pending=
}

mc_hot_end() {
    local item failed=0
    if [ "$mc_committed" != 1 ]; then
        for item in $mc_applied_tables; do
            mc_restore_table "$item" || failed=1
        done
        for item in $mc_swapped; do
            ipset swap "mch_$item" "$item" || failed=1
        done
        if [ -n "$mc_new_link" ]; then rm -f "$mc_new_link" || failed=1; fi
        if [ "$mc_dns_changed" = 1 ]; then
            dnsinclash=$mc_previous_dns
            mc_router_dns on || failed=1
        fi
        if [ "$mc_domains_changed" = 1 ]; then mc_refresh_domains || failed=1; fi
    fi
    if [ "$failed" = 0 ]; then
        for item in $mc_staged; do ipset destroy "$item" || failed=1; done
    fi
    [ "$failed" = 0 ]
}

mc_refresh_domains() {
    local retries=40
    service restart_dnsmasq >/dev/null 2>&1 || return 1
    until pidof dnsmasq >/dev/null; do
        retries=$((retries-1))
        [ "$retries" -gt 0 ] || return 1
        mc_wait_us 250000
    done
}

# 强制转发和绕行分别维护 IPv4、IPv6 两个集合，域名变化才刷新 dnsmasq
mc_force_apply() {
    local type="$1" input="$2" name conf link v4 v6
    case "$type" in
        iptblack) name=ipset_proxyarround ;;
        iptwhite) name=ipset_proxy ;;
        *) return 1 ;;
    esac
    conf="$MC/conf/ipset${name#ipset_}.conf"
    link="/jffs/configs/dnsmasq.d/${conf##*/}"
    v4="$mc_work/v4"
    v6="$mc_work/v6"
    printf 'create %s hash:net family inet\n' "$name" > "$v4" || return 1
    printf 'create %s6 hash:net family inet6\n' "$name" > "$v6" || return 1
    : > "$mc_work/domains" || return 1
    awk -v set="$name" -v v4="$v4" -v v6="$v6" -v domains="$mc_work/domains" '
        {sub(/^[[:space:]]+/,""); sub(/[[:space:]]+$/,"")}
        /^$/ || /^#/ {next}
        /^[0-9.]+(\/[0-9]+)?$/ {print "add",set,$0 >> v4; next}
        /:/ && /^[a-fA-F0-9:.]+(\/[0-9]+)?$/ {print "add",set "6",$0 >> v6; next}
        /^[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)+$/ {print "ipset=/." $0 "/" set "," set "6" >> domains; next}
        {exit 1}
    ' "$input" || { MC_RESULT=invalid_list; return 1; }
    if [ "$merlinclash_enable" != 1 ] || ! pidof clash >/dev/null || [ "$merlinclash_ipt_closeproxy_sw" = 1 ]; then
        MC_RESULT=deferred
        mc_committed=1
        return 0
    fi
    [ -s "$MC_ACTIVE" ] && [ "$(cat "$MC_ACTIVE")" = "$merlinclash_set_yamlsel_start" ] || return 1
    if [ -e "$link" ] || [ -L "$link" ]; then
        [ "$(readlink "$link")" = "$conf" ] || return 1
    fi
    mc_hot=1
    mc_stage_set "$name" "$v4" && mc_stage_set "${name}6" "$v6" || return 1
    if [ -s "$conf" ] || [ -s "$mc_work/domains" ]; then
        if ! cmp -s "$conf" "$mc_work/domains" || [ ! -L "$link" ]; then
            mc_replace "$conf" "$mc_work/domains" || return 1
            if [ ! -L "$link" ]; then
                ln -s "$conf" "$link" || return 1
                mc_new_link=$link
            fi
            mc_domains_changed=1
        fi
    fi
    mc_swap_sets || return 1
    if [ "$mc_domains_changed" = 1 ]; then mc_refresh_domains || return 1; fi
    MC_RESULT=sets_applied
    mc_committed=1
}


# 冷启动与在线更新共用访问控制生成逻辑，热更新只替换带插件标记的规则
mc_record_live() {
    if [ "$mc_acl_error" = 1 ] || ! mc_snapshot "$MC_LOCK/live" || ! mv "$MC_LOCK/live" "$MC_LIVE"; then
        rm -f "$MC_LIVE"
        echo_date "未能记录访问控制状态，下次应用需手动重启" >> "$LOG_FILE"
    fi
}

mc_load_acl_sets() {
    local name list="lan_ip_blacklist lan_ip_whitelist ipblacklist_dns ipwhitelist_dns"
    [ "$mnm" != 3 ] || list=
    if [ "$mnm" != 2 ]; then list="$list lan_mac_blacklist lan_mac_whitelist macblacklist_dns macwhitelist_dns"; fi
    for name in $list; do
        if [ "$mc_capture" = 1 ]; then
            mc_stage_set "$name" "$mc_acl_dir/$name.ipset" || return 1
        else
            ipset -! flush "$name" 2>/dev/null
            ipset -! restore < "$mc_acl_dir/$name.ipset" || mc_acl_error=1
        fi
    done
}

mc_acl_rule() {
    local cmd="$1" table="$3" op="$4" chain="$5"
    shift 5
    [ "$cmd" != ip6tables ] || [ "$ipv6_flag" = 1 ] || return 0
    [ "$table" != mangle ] || [ "$tproxymode" != closed ] || return 0
    case "$mnm:$*" in
        2:*lan_mac_*|2:*macblacklist_dns*|2:*macwhitelist_dns*|3:*lan_ip_*|3:*ipblacklist_dns*|3:*ipwhitelist_dns*) return 0 ;;
    esac
    if [ "$mc_capture" = 1 ]; then
        if [ "$chain" != PREROUTING ]; then
            set -- -m comment --comment merlinclash_acl "$@"
        fi
        printf '%s %s %s\n' "$op" "$chain" "$*" >> "$mc_work/$cmd.$table.new" || {
            mc_acl_error=1
            return 1
        }
        return
    fi

    # 共享链必须保留归属标记，不能写入停用时无法识别的规则
    if [ "$chain" = PREROUTING ]; then
        if ! "$cmd" -t "$table" "$op" "$chain" "$@" 2>> "$LOG_FILE"; then
            mc_acl_error=1
            echo_date "共享链规则写入失败：$cmd $table $chain $*" >> "$LOG_FILE"
            return 1
        fi
        return
    fi

    # 仅在插件专用链内允许使用 1.4.3 的无注释写法
    if [ "$mc_acl_legacy" != 1 ]; then
        if "$cmd" -t "$table" "$op" "$chain" -m comment --comment merlinclash_acl "$@" 2>> "$LOG_FILE"; then
            return 0
        fi
        if mc_comment_registered "$cmd"; then
            mc_acl_error=1
            echo_date "访问控制规则写入失败：$cmd $table $chain" >> "$LOG_FILE"
            return 1
        fi
        mc_acl_legacy=1
        echo_date "带标记的规则写入失败，改用原版转发规则，设备访问控制变更需重启插件" >> "$LOG_FILE"
    fi
    if ! "$cmd" -t "$table" "$op" "$chain" "$@" 2>> "$LOG_FILE"; then
        mc_acl_error=1
        echo_date "访问控制写入失败：$cmd $table $chain" >> "$LOG_FILE"
        return 1
    fi
}

mc_acl_ipv6_dns() {
    [ "$dnshijacksel" = 1 ] && [ "$dnsplan" = fi ] && [ -n "$nokpacl_nu" ] && [ "$mnm" != 2 ] || return 0
    [ "$(ipv6_mode)" = true ] || return 0
    if [ "$mc_capture" = 1 ]; then
        echo '-I PREROUTING -p udp --dport 53 -m set --match-set lan_mac_blacklist src -m comment --comment merlinclash_owned -j DROP' >> "$mc_work/ip6tables.mangle.new"
    else
        ip6tables -t mangle -I PREROUTING -p udp --dport 53 -m set --match-set lan_mac_blacklist src -m comment --comment merlinclash_owned -j DROP 2>> "$LOG_FILE" || {
            echo_date "IPv6 设备 DNS 排除规则写入失败" >> "$LOG_FILE"
            return 1
        }
    fi
}

lan_bypass() {
    local mc_acl_dir=/koolshare/res
    mc_build_acl || { mc_acl_error=1; return 1; }
}

mc_valid_ports() {
    case "$1" in all|'') return 0 ;; *[!0-9,:]*) return 1 ;; esac
    printf '%s\n' "$1" | awk -F, '{
        for(i=1;i<=NF;i++){
            n=split($i,p,":")
            if(n<1 || n>2 || p[1]+0<1 || p[1]+0>65535) exit 1
            if(n==2 && (p[2]+0<p[1]+0 || p[2]+0>65535)) exit 1
            total+=n
        }
        if(total>15) exit 1
    }'
}

mc_validate_acl() {
    local row address mac mode ports
    case "$dfib" in *[!0-9.]*|'') return 1 ;; esac
    case "$merlinclash_nokpacl_method" in ''|1|2|3) ;; *) return 1 ;; esac
    case "$merlinclash_nokpacl_default_mode" in ''|0|1) ;; *) return 1 ;; esac
    mc_valid_ports "$merlinclash_nokpacl_default_port" || return 1
    for row in $(get_list merlinclash_nokpacl_ip 1 4); do
        case "$row" in ''|*[!0-9]*) return 1 ;; esac
        eval "address=\$merlinclash_nokpacl_ip_$row mac=\$merlinclash_nokpacl_mac_$row mode=\$merlinclash_nokpacl_mode_$row ports=\$merlinclash_nokpacl_port_$row"
        case "$address" in *[!0-9./]*) return 1 ;; esac
        case "$mac" in ''|' ') mac= ;; *[!a-fA-F0-9:]*) return 1 ;; esac
        case "$mode" in 0|1) ;; *) return 1 ;; esac
        case "$merlinclash_nokpacl_method" in
            2) [ -n "$address" ] || return 1 ;;
            3) [ -n "$mac" ] || return 1 ;;
            *) [ -n "$address$mac" ] || return 1 ;;
        esac
        mc_valid_ports "$ports" || return 1
    done
}

# 一张表一次提交，按原序号保留恢复指令，其他插件及固件链不参与重建
mc_collect_table() {
    local cmd="${1%.*}" table="${1#*.}" prefix="$mc_work/$1"
    "$cmd" -t "$table" -S > "$prefix.list" || return 1
    awk -v undo="$prefix.undo" -v vpn="$mc_vpn" -v family="$cmd" '
        $1=="-A" {
            position[$2]++
            owned=(($2=="merlinclash" || $2=="merlinclash_PREROUTING") && / --comment "?merlinclash_acl"?( |$)/) ||
                  ($2=="PREROUTING" && / --comment "?merlinclash_owned"?( |$)/) ||
                  (vpn==1 && family=="iptables" && ($2~/^MC_IPSEC_(IN|PRE|DNS)$/ || / -j MC_IPSEC_(IN|PRE|DNS)( |$)/))
            if(owned) {
                rule=substr($0,4)
                print "-D " rule
                if(undo!="") print "-I " $2 " " position[$2] substr(rule,length($2)+1) >> undo
            }
        }
    ' "$prefix.list" > "$prefix.del"
}

# 只统计插件负责的访问控制和共享链入口，不能把固件或 QoS 的规则算进来
mc_acl_counts() {
    awk '
        ($1=="-I" || $1=="-A") && ($2=="merlinclash" || $2=="merlinclash_PREROUTING") &&
            / --comment "?merlinclash_acl"?( |$)/ {acl++}
        ($1=="-I" || $1=="-A") && $2=="PREROUTING" &&
            / --comment "?merlinclash_owned"?( |$)/ {shared++}
        END {print acl+0,shared+0}
    '
}

mc_submit_table() {
    local item="$1" cmd="${1%.*}" table="${1#*.}" prefix="$mc_work/$1"
    [ -s "$prefix.del" ] || [ -s "$prefix.new" ] || return 0
    {
        echo "*$table"
        cat "$prefix.del" || return 1
        if [ -f "$prefix.new" ]; then cat "$prefix.new" || return 1; fi
        echo COMMIT
    } > "$prefix.apply" || return 1
    "$cmd-restore" -n < "$prefix.apply" 2>> "$LOG_FILE" || {
        echo_date "$item 热更新失败，撤销本次修改" >> "$LOG_FILE"
        return 1
    }
    mc_applied_tables="$item $mc_applied_tables"
    # 先登记回滚，再核对提交结果，默认直连时同样要防止设备规则丢失
    [ "$table" != filter ] || return 0
    "$cmd" -t "$table" -S > "$prefix.after" || return 1
    if [ "$(mc_acl_counts < "${prefix}.after")" != "$(mc_acl_counts < "${prefix}.new")" ]; then
        echo_date "$item 访问控制或共享链规则数量不符，撤销本次热更新" >> "$LOG_FILE"
        return 1
    fi
}

mc_restore_table() {
    local item="$1" cmd="${1%.*}" table="${1#*.}" prefix="$mc_work/$1"
    mv "$prefix.undo" "$prefix.original" || return 1
    mc_collect_table "$item" || return 1
    {
        echo "*$table"
        cat "$prefix.del" "$prefix.original" || return 1
        echo COMMIT
    } > "$prefix.rollback" || return 1
    "$cmd-restore" -n < "$prefix.rollback" 2>> "$LOG_FILE"
}

# 复用启动时的 IPsec 地址池与策略匹配，生成新规则时不访问内核
mc_stage_vpn() (
    iptables() {
        local table=filter
        if [ "$1" = -t ]; then table=$2; shift 2; fi
        if [ "$1" = -N ] && grep -qx -- "-N $2" "$mc_work/iptables.$table.list"; then return 0; fi
        printf '%s\n' "$*" >> "$mc_work/iptables.$table.new"
    }
    mc_ipsec_install
)

mc_stage_acl() {
    local mc_acl_dir="$mc_work/acl" mc_capture=1 item
    mc_validate_acl || { MC_RESULT=invalid_acl; return 1; }
    if ! mc_prepare_comment || [ "$mc_acl_legacy" = 1 ]; then
        MC_RESULT=restart
        return 1
    fi
    mc_tables=iptables.nat
    [ "$tproxymode" = closed ] || mc_tables="$mc_tables iptables.mangle"
    if [ "$(ipv6_mode)" = true ]; then
        [ "$ipv6switch" != 1 ] || ipv6_flag=1
        mc_tables="$mc_tables ip6tables.mangle"
    fi
    if [ -n "$ipsec_subnets" ] && iptables -t filter -S MC_IPSEC_IN >/dev/null 2>&1; then
        mc_vpn=1
        [ "$tproxymode" != closed ] || mc_tables="$mc_tables iptables.mangle"
        mc_tables="$mc_tables iptables.filter"
    fi
    for item in $mc_tables; do
        type "${item%.*}-restore" >/dev/null 2>&1 || { MC_RESULT=restart; return 1; }
        : > "$mc_work/$item.new" || return 1
        : > "$mc_work/$item.undo" || return 1
        mc_collect_table "$item" || return 1
    done
    mkdir "$mc_acl_dir" && mc_build_acl && mc_acl_ipv6_dns || return 1
    if [ "$mc_vpn" = 1 ]; then mc_stage_vpn || return 1; fi
}

mc_smart_apply() {
    local previous next="$MC_LOCK/live" item changed=0 dns_pending=0
    # 核心停止时仍可离线校验，不启动服务或改动转发规则
    if ! pidof clash >/dev/null; then
        mc_publish "$yamlname"
        return $?
    fi
    if [ "$merlinclash_enable" != 1 ] ||
       [ "$yamlname" != "$(cat "$MC_ACTIVE" 2>/dev/null)" ] || [ ! -s "$MC_LIVE" ]; then
        MC_RESULT=restart
        return 1
    fi
    mc_acl_legacy=$(sed -n '5p' "$MC_LIVE")
    mc_snapshot "$next" || return 1
    # 网络设置未变时沿用手动重载流程，即使文件字节相同也重新应用已保存的配置
    if cmp -s "$MC_LIVE" "$next"; then
        mc_publish "$yamlname"
        return $?
    fi
    if [ "$(head -n 1 "$MC_LIVE")" != "$(head -n 1 "$next")" ]; then
        MC_RESULT=restart
        return 1
    fi
    mc_previous_dns=$(sed -n '2p' "$MC_LIVE")
    previous=$(sed -n '3,$p' "$MC_LIVE")
    get_ports || { MC_RESULT=restart; return 1; }
    mc_core_ready || { MC_RESULT=restart; return 1; }
    if [ -z "$mc_dns_port" ] && { [ "$mc_previous_dns" != "${dnsinclash:-0}" ] ||
        [ "$(sed -n '3p' "$MC_LIVE")" != "$(sed -n '3p' "$next")" ]; }; then
        dns_pending=1
    fi
    mc_smart=1
    mc_hot=1
    if [ "$previous" != "$(sed -n '3,$p' "$next")" ]; then
        if [ "$merlinclash_ipt_closeproxy_sw" = 1 ]; then
            changed=deferred
        elif [ "$mc_acl_legacy" = 1 ]; then
            MC_RESULT=restart
            return 1
        else
            mc_stage_acl || return 1
            changed=1
        fi
    fi
    mc_publish "$yamlname" || return 1
    case "$MC_RESULT" in
        restart) return 0 ;;
        reloaded|unchanged) ;;
        *) mc_committed=0; MC_RESULT=failed; return 1 ;;
    esac
    local result="$MC_RESULT"
    MC_RESULT=apply_failed
    mc_swap_sets || return 1
    for item in $mc_tables; do mc_submit_table "$item" || return 1; done
    if [ -n "$mc_tables" ]; then
        mc_forwarding_ready || return 1
        mc_verify_dns_rules || {
            echo_date "DNS 规则回读不一致，撤销本次热更新" >> "$LOG_FILE"
            return 1
        }
    fi
    if [ "$mc_previous_dns" != "${dnsinclash:-0}" ] && [ -n "$mc_dns_port" ] && [ "$merlinclash_ipt_closeproxy_sw" != 1 ]; then
        mc_dns_changed=1
        mc_router_dns on || return 1
        changed=1
    fi
    mv "$next" "$MC_LIVE" || return 1
    mc_committed=1
    MC_RESULT=$result
    if [ "$changed" = 1 ]; then
        if [ "$result" = reloaded ]; then MC_RESULT=combined; else MC_RESULT=network_applied; fi
    fi
    if [ "$dns_pending" = 1 ]; then MC_RESULT=dns_inactive; fi
    if [ "$changed" = deferred ]; then MC_RESULT=deferred; fi
}
