#!/bin/sh
# 启动、上传、订阅更新和编辑共用同一套 YAML 组装流程
MC=/koolshare/merlinclash
MC_CORE=/koolshare/bin/clash
MC_LOCK=/tmp/merlinclash.apply
MC_RESULT=failed
MC_ACTIVE=/tmp/merlinclash.active
. /koolshare/scripts/clash_local.sh
. /koolshare/scripts/clash_hot.sh

mc_wait_us() {
    usleep "$1" 2>/dev/null || "$MC_HELPER" wait-us "$1" 2>/dev/null || sleep 1
}

mc_name_ok() {
    case "$1" in ''|*[!a-zA-Z0-9_-]*) return 1 ;; esac
}

# 只接受插件运行目录里的配置，不能把尚未应用的表单选择当成运行状态
mc_running_name() {
    local pids pid path name
    pids=$(pidof clash) || return 1
    for pid in $pids; do
        [ -r "/proc/$pid/cmdline" ] || continue
        path=$(tr '\000' '\n' < "/proc/$pid/cmdline" | awk '
            $0=="-f" {getline; print; exit}
            /^-f=/ {print substr($0,4); exit}
        ')
        case "$path" in
            "$MC"/yaml_use/*.yaml)
                name=${path#"$MC"/yaml_use/}
                name=${name%.yaml}
                mc_name_ok "$name" || return 2
                printf '%s\n' "$name"
                return 0 ;;
            '') ;;
            *) return 2 ;;
        esac
    done
    name=$(cat "$MC_ACTIVE" 2>/dev/null)
    mc_name_ok "$name" || return 2
    printf '%s\n' "$name"
}

mc_unlock() {
    [ "$mc_locked" = 1 ] || return 0
    rm -rf "$MC_LOCK"
    mc_locked=0
}

mc_lock() {
    if [ -d /tmp/mc-install.lock ] && [ "$MC_INSTALL_OWNER" != 1 ]; then
        MC_RESULT=busy
        return 1
    fi
    if ! mkdir -m 700 "$MC_LOCK" 2>/dev/null; then
        MC_RESULT=busy
        return 1
    fi
    mc_locked=1
    trap 'mc_finish' EXIT
    trap 'exit 1' INT TERM HUP
    printf '%s\n' "$$" > "$MC_LOCK/pid"
}

# 先保留同一文件系统内的原件，失败或中断时按相反顺序恢复
mc_replace() {
    local target="$1" input="$2" slot
    slot="$mc_work/old.$mc_count"
    [ ! -d "$target" ] || return 1
    if [ -f "$target" ]; then
        ln "$target" "$slot" 2>/dev/null || cp -p "$target" "$slot" || return 1
    fi
    printf '%s\n' "$target" > "$mc_work/path.$mc_count" || return 1
    mc_count=$((mc_count+1))
    mv -f "$input" "$target"
}

mc_finish() {
    local slot target failed=0
    trap - EXIT INT TERM HUP
    if [ -n "$mc_work" ] && [ "$mc_committed" != 1 ]; then
        while [ "$mc_count" -gt 0 ]; do
            mc_count=$((mc_count-1))
            slot="$mc_work/old.$mc_count"
            target=$(cat "$mc_work/path.$mc_count")
            if [ -f "$slot" ]; then
                mv -f "$slot" "$target" || failed=1
            else
                rm -f "$target" || failed=1
            fi
        done
        if [ "$mc_attempted" = 1 ]; then
            mc_put "$mc_runtime" || failed=1
        fi
    fi
    if [ "$mc_hot" = 1 ]; then mc_hot_end || failed=1; fi
    if [ "$failed" = 1 ]; then
        MC_RESULT=uncertain
        echo_date "恢复未完成，请检查核心及备份目录 $mc_work" >> "$LOG_FILE"
    elif [ -n "$mc_work" ]; then
        rm -rf "$mc_work"
    fi
    mc_work=
    mc_unlock
}

mc_begin() {
    mc_lock || return 1
    mc_work="$MC/.apply.$$"
    mc_count=0
    mc_committed=0
    mc_attempted=0
    mc_hot=0
    if ! mkdir -m 700 "$mc_work"; then
        mc_work=
        return 1
    fi
    mkdir -p "$MC/rule_custom" "$MC/yaml_use" "$MC/yaml_bak"
}

mc_add_rules() {
    local yamlpath="$1" rules="$2"
    jq -Rs 'split("\n") | map(rtrimstr("\r") | select(length>0 and .!="none") |
            if startswith("IP-CIDR,") and (endswith(",no-resolve")|not)
            then .+",no-resolve" else . end)' "$rules" > "$MC_LOCK/rules.json" || return 1
    RULES="$MC_LOCK/rules.json" yq eval -i '.rules = load(strenv(RULES)) + (.rules // [])' "$yamlpath" || return 1
}

mc_build() {
    local name="$1" yamlpath="$MC_LOCK/build.yaml" source_file rules header hosts dns_file mode
    local dns_coverage_sw="${merlinclash_dns_coverage_sw:-0}"
    local tproxymode="${merlinclash_ipt_tproxy_type:-closed}"
    local ipv6switch="$merlinclash_ipt_ipv6_sw" mcrm=256
    local lan_ipaddr
    mc_name_ok "$name" || return 1
    lan_ipaddr=$(nvram get lan_ipaddr)
    source_file="$MC/yaml_bak/$name.yaml"
    rules="$MC/rule_custom/${name}_custom_rule.yaml"
    header="$MC/yaml_basic/head.yaml"
    hosts="$MC/yaml_basic/hosts.yaml"
    [ -s "$source_file" ] || return 1
    if [ -f "$MC/yaml_bak/$name.local" ]; then
        mc_render "$name" "$source_file" "$2" 1
        return
    fi
    [ -s "$header" ] || return 1
    # 保持原来的拼接优先级，显式补齐文件分隔换行
    {
        cat "$source_file" && printf '\n' && cat "$header" && printf '\n'
    } > "$yamlpath" || return 1
    if [ -s "$hosts" ]; then
        HOSTS="$hosts" yq eval -i '.hosts = ((load(strenv(HOSTS)) | explode(.) | .hosts // {}) + (.hosts // {}))' "$yamlpath" || return 1
    fi
    if [ "$merlinclash_dns_sniffer_sw" = 1 ] && [ -s "$MC/yaml_basic/sniffer.yaml" ]; then
        printf '\n' >> "$yamlpath" && cat "$MC/yaml_basic/sniffer.yaml" >> "$yamlpath" || return 1
    fi
    if [ -s "$rules" ]; then
        mc_add_rules "$yamlpath" "$rules" || return 1
    fi
    mode=$(yq eval '.dns.enhanced-mode // ""' "$yamlpath") || return 1
    [ -n "$mode" ] || dns_coverage_sw=1
    if [ "$dns_coverage_sw" = 1 ]; then
        case "$merlinclash_dns_type" in
            fi) dns_file=fakeip ;;
            *) dns_file=redirhost ;;
        esac
        MC_RESULT=dns_invalid
        # 旧模板会在 dns 外定义上游锚点，先在原文档中展开，避免产生悬空别名
        DNS_FILE="$MC/yaml_dns/$dns_file.yaml" yq eval -i \
            '.dns = (load(strenv(DNS_FILE)) | explode(.) | .dns)' "$yamlpath" || return 1
    fi
    mc_dns_coverage=$dns_coverage_sw
    mode=$(yq eval '.dns.enhanced-mode' "$yamlpath") || return 1
    case "$mode" in
        redir-host|fake-ip) ;;
        *) return 1 ;;
    esac
    MC_RESULT=failed
    if [ "$merlinclash_set_interval_sw" = 1 ]; then
        INTERVAL="$merlinclash_set_interval_val" yq eval -i '(.proxy-groups[] | select(.type == "url-test" or .type == "fallback" or .type == "load-balance")).interval = env(INTERVAL)' "$yamlpath" || return 1
    fi
    if [ "$merlinclash_set_tolerance_sw" = 1 ]; then
        TOLERANCE="$merlinclash_set_tolerance_val" yq eval -i '(.proxy-groups[] | select(.type == "url-test" or .type == "fallback" or .type == "load-balance")).tolerance = env(TOLERANCE)' "$yamlpath" || return 1
    fi
    mc_customize || return 1
    if [ -s "$MC/yaml_bak/$name.nodes" ]; then
        mc_render "$name" "$yamlpath" "$2" 0
    else
        cp "$yamlpath" "$2"
    fi
}

# 只拼接固定表达式，用户输入通过环境变量传递，避免逐字段重写大文件
mc_customize() {
    local expr port
    expr='.profile.store-selected = true | .profile.store-fake-ip = true |
          .allow-lan = true | .log-level = "error" | .external-ui = "dashboard" |
          .external-controller = strenv(MC_CONTROLLER) | .secret = strenv(MC_SECRET)'
    case "$tproxymode" in
        closed|udp) expr="$expr | .redir-port = (.redir-port // 23457)" ;;
    esac
    if [ "$tproxymode" != closed ]; then
        expr="$expr | .tproxy-port = (.tproxy-port // 23458)"
    fi
    if [ "$merlinclash_set_mixport_sw" = 0 ]; then
        expr="$expr | del(.port, .socks-port, .mixed-port)"
    fi
    if [ "$merlinclash_set_tcpcon_sw" = 1 ]; then
        expr="$expr | .tcp-concurrent = true"
    fi
    if [ "$merlinclash_ipt_proxyrouter_sw" = 1 ]; then
        expr="$expr | .routing-mark = $mcrm"
    fi
    if [ "$ipv6switch" = 1 ]; then
        expr="$expr | .ipv6 = true | .dns.ipv6 = true"
    fi
    if [ "$dns_coverage_sw" = 0 ]; then
        expr="$expr | .dns.enable = true | .dns.listen = \":23453\""
    fi
    port=$(yq eval '.external-controller // "" | split(":") | .[-1]' "$yamlpath") || return 1
    case "$port" in ''|null) port=9990 ;; *[!0-9]*) return 1 ;; esac
    [ "$port" -gt 0 ] && [ "$port" -le 65535 ] || return 1
    MC_CONTROLLER="$lan_ipaddr:$port" MC_SECRET="$merlinclash_set_dashboard_password" \
        yq eval -i "$expr" "$yamlpath"
}

# 只比较影响现有监听、路由和 DNS 接管的值，避免 YAML 格式影响判断
mc_network() {
    yq eval '[.external-controller, .secret, .redir-port, .tproxy-port, .port, .socks-port,
        .mixed-port, .routing-mark, .ipv6, .dns.enable, .dns.listen, .dns.enhanced-mode,
        .dns.fake-ip-range, .dns.fake-ip-range6, .tun, .listeners] | ... style=""' "$1"
}

mc_test() {
    "$MC_CORE" -t -d "$MC" -f "$1" > "$MC_LOCK/check.log" 2>&1 || {
        echo_date "Mihomo 配置校验失败，请检查规则、策略组和 DNS" >> "$LOG_FILE"
        return 1
    }
}

mc_put() {
    local payload
    payload=$(jq -cn --arg path "$1" '{path:$path}') || return 1
    mc_http=$(curl -q --noproxy '*' -sS --connect-timeout 3 --max-time 25 \
        -o "$MC_LOCK/response" -w '%{http_code}' -X PUT \
        -H "Authorization: Bearer $mc_secret" -H 'Content-Type: application/json' \
        --data "$payload" "http://$mc_ctrl/configs?force=true") || return 1
    [ "$mc_http" = 204 ]
}

mc_reload() {
    local new="$1" host port
    mc_ctrl=$(yq eval '.external-controller' "$mc_runtime") || return 1
    host=${mc_ctrl%:*}
    port=${mc_ctrl##*:}
    case "$port" in ''|*[!0-9]*) return 1 ;; esac
    [ "$host" = "$(nvram get lan_ipaddr)" ] || [ "$host" = 127.0.0.1 ] || return 1
    mc_secret=$(yq eval '.secret // ""' "$mc_runtime") || return 1
    mc_attempted=1
    if ! mc_put "$new"; then
        # 4xx 表示控制器在应用前拒绝配置，超时等情况需要显式重新加载旧文件
        case "$mc_http" in 4??) mc_attempted=0 ;; esac
        echo_date "核心拒绝重载或连接失败（HTTP ${mc_http:-000}）" >> "$LOG_FILE"
        return 1
    fi
}

mc_publish() {
    local name="$1" new="$mc_work/runtime.yaml" live old_net new_net
    mc_build "$name" "$new" 2>"$MC_LOCK/build.log" || return 1
    mc_runtime="$MC/yaml_use/$name.yaml"
    live=$(cat "$MC_ACTIVE" 2>/dev/null)
    if pidof clash >/dev/null 2>&1 && [ "$name" = "${live:-$merlinclash_set_yamlsel_start}" ]; then
        [ "$merlinclash_enable" = 1 ] && [ -s "$mc_runtime" ] || return 1
        if [ "$mc_smart" = 1 ] && cmp -s "$mc_runtime" "$new"; then
            MC_RESULT=unchanged
            return 0
        fi
        old_net=$(mc_network "$mc_runtime") || return 1
        new_net=$(mc_network "$new") || return 1
        if [ "$old_net" != "$new_net" ]; then
            mc_test "$new" || return 1
            MC_RESULT=restart
            mc_committed=1
            return 0
        fi
        # 控制器在应用前解析候选文件，避免在小内存路由器上并行启动第二个核心
        mc_reload "$new" || return 1
        MC_RESULT=reloaded
    else
        mc_test "$new" || return 1
        MC_RESULT=saved
    fi
    mc_replace "$mc_runtime" "$new" || { MC_RESULT=failed; return 1; }
    [ "$mc_smart" = 1 ] || mc_committed=1
    return 0
}

mc_edit() {
    local tag="$1" input="$2" name="$merlinclash_set_yamlsel_start" target key source_mode
    case "$tag" in
        head|hosts|sniffer) target="$MC/yaml_basic/$tag.yaml"; key="$tag" ;;
        redirhost|fakeip) target="$MC/yaml_dns/$tag.yaml"; key=dns ;;
        acl)
            mc_name_ok "$name" || return 1
            target="$MC/rule_custom/${name}_custom_rule.yaml" ;;
        iptblack|iptwhite)
            case "$tag" in
                iptblack) target="$MC/yaml_basic/ipsetproxyarround.yaml" ;;
                iptwhite) target="$MC/yaml_basic/ipsetproxy.yaml" ;;
            esac
            mc_replace "$target" "$input" || return 1
            mc_force_apply "$tag" "$target"
            return $? ;;
        *) return 1 ;;
    esac
    if [ "$tag" != acl ]; then
        yq eval -e 'kind == "map"' "$input" >/dev/null 2>&1 || return 1
        if [ "$key" != head ]; then
            yq eval -e ".$key | kind == \"map\"" "$input" >/dev/null 2>&1 || return 1
        fi
    fi
    mc_replace "$target" "$input" || return 1
    if [ -f "$MC/yaml_bak/$name.local" ]; then
        if [ "$tag" != acl ] || [ "$(cat "$MC/yaml_bak/$name.local")" != rules ]; then
            MC_RESULT=local_only
            mc_committed=1
            return 0
        fi
    fi
    # 未启用的模板只做结构检查，不重载无关的运行配置
    case "$tag" in
        sniffer) [ "$merlinclash_dns_sniffer_sw" = 1 ] || name= ;;
        redirhost|fakeip)
            case "$tag:${merlinclash_dns_type:-rh}" in
                redirhost:rh|fakeip:fi) ;;
                *) name= ;;
            esac
            if [ -n "$name" ] && [ "$merlinclash_dns_coverage_sw" != 1 ]; then
                source_mode=$(yq eval '.dns.enhanced-mode // ""' "$MC/yaml_bak/$name.yaml") || return 1
                [ -z "$source_mode" ] || name=
            fi ;;
    esac
    if [ -z "$name" ]; then
        MC_RESULT=template
        mc_committed=1
        return 0
    fi
    mc_publish "$name"
}

mc_message() {
    case "$MC_RESULT" in
        reloaded) echo '已校验并热重载当前配置' ;;
        saved) echo '校验通过，已保存，启动该配置后生效' ;;
        restart) echo '已保存，网络参数变更需重启并保存后生效' ;;
        busy) echo '正在处理其他配置，请稍后重试' ;;
        invalid_link) echo '请为每个配置填写一个 HTTP 或 HTTPS 订阅地址' ;;
        download_failed) echo '订阅下载失败，未替换原配置' ;;
        invalid_feed) echo '订阅需要包含节点或节点提供者及原始规则的 Clash YAML，未替换原配置' ;;
        comment_missing) echo '请检查固件 xt_comment 模块和 DNS 劫持设置' ;;
        dns_invalid) echo 'DNS 模板合并失败，请检查模板的上游、锚点和 enhanced-mode' ;;
        uncertain) echo '恢复未确认，请检查详细状态和运行日志' ;;
        *) echo '配置应用失败，未提交本次更改' ;;
    esac
}
