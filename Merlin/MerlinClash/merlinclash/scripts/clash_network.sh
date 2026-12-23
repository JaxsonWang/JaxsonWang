#!/bin/sh
# 只处理插件使用的跳转、标记和专用链，保留固件及其他插件规则
mc_clean_table() {
    local cmd="$1" table="$2" op chain index
    "$cmd" -t "$table" -S 2>/dev/null | awk '
        BEGIN {
            num=split("merlinclash merlinclash_EXT merlinclash_OUTPUT merlinclash_PREROUTING merlinclash_divert merlinclash_CHN merlinclash_NOR merlinclash_parent", names, " ")
        }
        $1=="-N" {exists[$2]=1}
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
        END {
            for(i=k;i>0;i--) print "-D",delete_at[i]
            # 只处理已创建的专用链，无法读到表时仍尝试原有清理流程
            for(j=0;j<=1;j++) for(i=1;i<=num;i++)
                if (!NR || exists[names[i]]) print (j ? "-X" : "-F"),names[i]
        }
    ' | while read -r op chain index; do
        "$cmd" -t "$table" "$op" "$chain" ${index:+"$index"} 2>/dev/null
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
    local pid port proto file required="" tcp="" udp=""
    while [ "$#" -gt 1 ]; do
        case "$1" in ''|*[!0-9]*|0) return 1 ;; esac
        port=$(printf '%04X' "$1") || return 1
        case "$2" in tcp) tcp=1 ;; udp) udp=1 ;; *) return 1 ;; esac
        required="${required:+$required }$2:$port"
        shift 2
    done
    [ -n "$required" ] && [ "$#" = 0 ] || return 1
    for pid in $(pidof clash); do
        [ -d "/proc/$pid/fd" ] || continue
        file="/proc/$pid/net"
        set --
        for proto in tcp udp; do
            if [ "$proto" = tcp ]; then [ -n "$tcp" ] || continue
            else [ -n "$udp" ] || continue
            fi
            set -- "$@" "$file/$proto"
            if [ -r "$file/${proto}6" ]; then set -- "$@" "$file/${proto}6"; fi
        done
        # 同一轮只读一次文件描述符和各协议表，所有监听必须属于同一核心
        ls -l "/proc/$pid/fd" 2>/dev/null | awk -v required="$required" '
            BEGIN { n=split(required, ports, " ") }
            FILENAME=="-" {
                if ($NF ~ /^socket:\[/) {
                    gsub(/[^0-9]/, "", $NF)
                    sockets[$NF]=1
                }
                next
            }
            $10 in sockets {
                proto=(FILENAME ~ /tcp6?$/ ? "tcp" : "udp")
                if ((proto=="tcp" && $4=="0A") || (proto=="udp" && $4=="07")) {
                    sub(/^.*:/, "", $2)
                    ready[proto ":" $2]=1
                }
            }
            END {for (i=1;i<=n;i++) if (!ready[ports[i]]) exit 1}
        ' - "$@" 2>/dev/null && return 0
    done
    return 1
}

mc_core_ready() {
    set -- "$ecport" tcp
    if [ "$merlinclash_ipt_closeproxy_sw" != 1 ]; then
        case "$tproxymode" in
            closed|udp) set -- "$@" "$proxy_port" tcp ;;
            tcp|tcpudp) set -- "$@" "$tproxy_port" tcp ;;
        esac
        case "$tproxymode" in
            udp|tcpudp) set -- "$@" "$tproxy_port" udp ;;
        esac
        if [ -n "$mc_dns_port" ]; then set -- "$@" "$mc_dns_port" udp; fi
    fi
    mc_listens "$@"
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
    mc_dns_listener "$listen"
}

mc_dns_listener() {
    local listen="$1"
    mc_dns_port=
    mc_dns_host=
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
            if(!restricted && jump ~ target) found[protocol]=1
        }
        END {
            if (proto=="tcpudp") exit !(found["tcp"] && found["udp"])
            exit !found[proto]
        }
    '
}

mc_forwarding_ready() {
    local mode="${merlinclash_ipt_tproxy_type:-closed}" cmd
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
            tcp|udp|tcpudp) mc_default_jump "$cmd" mangle merlinclash_PREROUTING "$mode" '^merlinclash$' || return 1 ;;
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
        if type modprobe >/dev/null 2>&1 && modprobe "$name" >> "$LOG_FILE" 2>&1; then
            # 部分 BusyBox 只返回成功，匹配器未注册时仍需按固件路径加载
            if [ "$name" != xt_comment ] || mc_comment_registered iptables; then return 0; fi
        fi
        if type insmod >/dev/null 2>&1 && insmod "$file" >> "$LOG_FILE" 2>&1; then return 0; fi
    elif [ -r "$base/modules.dep" ] && grep -Eq "/$name[.]ko([.][^:]*)?:" "$base/modules.dep"; then
        if type modprobe >/dev/null 2>&1 && modprobe "$name" >> "$LOG_FILE" 2>&1; then return 0; fi
    else
        return 0
    fi
    echo_date "未能显式加载 ${name}，将检查实际转发规则" >> "$LOG_FILE"
}

# 模块文件存在并不代表当前内核已注册该匹配器，诊断只读 /proc
mc_comment_registered() {
    case "$1" in
        iptables) grep -qx comment /proc/net/ip_tables_matches 2>/dev/null ;;
        ip6tables) grep -qx comment /proc/net/ip6_tables_matches 2>/dev/null ;;
    esac
}

mc_prepare_comment() {
    [ "$merlinclash_ipt_closeproxy_sw" != 1 ] || return 0
    if ! mc_comment_registered iptables; then
        mc_try_module xt_comment
        if mc_comment_registered iptables; then
            echo_date "已加载固件 xt_comment，支持访问控制规则标记" >> "$LOG_FILE"
        elif [ -r /proc/net/ip_tables_matches ]; then
            if [ "$dnshijacksel" = 1 ]; then
                echo_date "固件未注册 comment，无法安全写入局域网 DNS 劫持规则，中止切换" >> "$LOG_FILE"
                return 1
            fi
            mc_acl_legacy=1
            echo_date "固件未注册 comment，设备访问控制变更需重启插件" >> "$LOG_FILE"
        fi
    fi
}

# 按插入顺序生成，-I 使访客绕行与 Fake-IP 例外优先于通用重定向
mc_dns_rules() {
    local kind iface
    [ "$dnshijacksel" = 1 ] || return 0
    if [ "$merlinclash_nokpacl_default_mode" = 1 ] ||
       { [ -z "$merlinclash_nokpacl_default_mode" ] && [ -z "$nokpacl_nu" ]; }; then
        echo '-p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53'
        if [ "$dnsplan" = fi ] && [ -n "$nokpacl_nu" ]; then
            case "$dfib" in ''|*[!0-9.]*) return 1 ;; esac
            for kind in mac ip; do
                case "$mnm:$kind" in 2:mac|3:ip) continue ;; esac
                echo "-m set --match-set ${kind}blacklist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j DNAT --to $dfib"
            done
        fi
    else
        # 默认直连时只接管白名单设备，禁止放宽为全局劫持
        for kind in mac ip; do
            case "$mnm:$kind" in 2:mac|3:ip) continue ;; esac
            echo "-m set --match-set ${kind}whitelist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53"
        done
    fi
    if [ "$merlinclash_ipt_proxyiot_sw" != 1 ]; then
        for iface in br1 br2 br5+; do
            echo "-i $iface -m comment --comment merlinclash_owned -j RETURN"
        done
    fi
}

mc_install_dns_rules() {
    local rules rule
    rules=$(mc_dns_rules) || return 1
    while read -r rule; do
        [ -n "$rule" ] || continue
        mc_acl_rule iptables -t nat -I PREROUTING $rule || return 1
    done <<EOF_RULES
$rules
EOF_RULES
}

# 只对比本插件在 IPv4 NAT 入口的规则，OUTPUT、IPsec 和其他插件的重定向不算
mc_verify_dns_rules() {
    local expected actual
    expected=$(mc_dns_rules) || return 1
    actual=$(iptables -t nat -S PREROUTING 2>/dev/null) || return 1
    printf '%s\n' "$expected" '---' "$actual" | awk '
        function canonical(line,   i,n,f,proto,rule) {
            gsub(/"/,"",line)
            gsub(/--to-ports /,"--to-port ",line)
            gsub(/--to-destination /,"--to ",line)
            n=split(line,f," ")
            for (i=1;i<=n;i++) {
                if (f[i]=="-p") {proto=f[++i]; continue}
                if (f[i]=="-m" && f[i+1]=="udp") {i++; continue}
                rule=rule " " f[i]
            }
            return proto rule
        }
        $0=="---" {reading=1; next}
        !reading {if (NF) plan[++n]=$0; next}
        $1=="-A" && $2=="PREROUTING" && / --comment "?merlinclash_owned"?( |$)/ {
            sub(/^-A PREROUTING /,"")
            if (n<1 || canonical($0)!=canonical(plan[n])) failed=1
            n--
        }
        END {exit (failed || n!=0)}
    '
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
