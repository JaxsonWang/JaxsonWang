#!/bin/sh
printf '%s\n' 'MerlinClash 安装脚本已启动，正在加载软件中心环境'
if [ ! -r /koolshare/scripts/base.sh ]; then
    printf '%s\n' '无法读取软件中心脚本 /koolshare/scripts/base.sh，已停止安装'
    exit 1
fi
# base.sh 最后一条条件判断可能返回非零，加载后按实际需要的命令判断环境
. /koolshare/scripts/base.sh || :
# 优先使用软件中心自己的工具，直接执行只读查询，不依赖精简 shell 的命令探测功能
export PATH="/koolshare/bin:/koolshare/scripts:$PATH"
if ! dbus list softcenter_module_merlinclash_ >/dev/null; then
    printf '%s\n' '软件中心 dbus 读取失败，未修改插件，请检查软件中心与 skipd 服务'
    exit 1
fi

mc_install_log() {
    printf '【%s】: %s\n' "$(date '+%Y年%m月%d日 %T')" "$*"
}

DIR=$(cd "$(dirname "$0")" && pwd) || { mc_install_log "无法定位安装包目录"; exit 1; }
KERNEL_RELEASE=$(uname -r)
LINUX_VER=$(printf '%s\n' "$KERNEL_RELEASE" | awk -F. '{print $1$2}')
builddate=$(uname -v | awk '{print $NF}')

get_model() {
    MODEL=$(nvram get odmpid)
    [ -n "$MODEL" ] || MODEL=$(nvram get productid)
    [ -n "$MODEL" ] || { mc_install_log "nvram 无法读取路由器型号，已停止安装"; return 1; }
}

get_fw_type() {
    case "$(nvram get extendno)" in
        *kool?*) FW_TYPE_NAME=官改固件 ;;
        *) FW_TYPE_NAME=koolshare梅林改版固件 ;;
    esac
}

check_compatibility() {
    local title version
    case "$KERNEL_RELEASE" in
        4.19.294|4.19.294-*) mc_install_log "此内核的部分 102 系列固件可能运行不稳定" ;;
    esac
    [ "$(dbus get softcenter_module_merlinclash_install)" = 1 ] || return 0
    title=$(dbus get softcenter_module_merlinclash_title)
    version=$(dbus get merlinclash_version)
    if [ "$title" != "Magic Catling2" ] ||
       ! printf '%s\n' "$version" | grep -Eq '^[1-9][0-9]*[.][0-9]+[.][0-9]+([.][0-9]+)?([.]A(32|64))?$'; then
        mc_install_log "现有插件标识或版本不兼容，已取消覆盖安装，原插件未变更"
        return 1
    fi
}

platform_test() {
    local arch
    if [ ! -x /koolshare/bin/httpdb ] || [ ! -x /usr/bin/skipd ]; then
        mc_install_log "未检测到受支持的软件中心"
        return 1
    fi
    arch=$(uname -m)
    if [ ! -d "$DIR/bin64" ] || [ "$arch" != aarch64 ]; then
        mc_install_log "此安装包需要完整的 bin64 目录和 aarch64 固件"
        return 1
    fi
    case "$LINUX_VER:$MODEL" in
        41:*|419:*) ;;
        54:TUF_6500|54:TX-AX6000|54:TUF-AX4200Q|54:TUF-AX4200|54:RT-AX57_Go|54:GS7|54:ZenWiFi_BT8P|54:GS7_Air) ;;
        *) mc_install_log "当前 ARM64 安装包不支持 $MODEL 内核 $KERNEL_RELEASE"; return 1 ;;
    esac
    mc_install_log "机型 $MODEL ${FW_TYPE_NAME}，内核 ${KERNEL_RELEASE}，架构 $arch"
}

# 只登记本包实际管理的文件，用户的 yaml_bak、yaml_use 和规则目录不参与覆盖
plan_file() {
    local rel="$1" src="$2" dest="$KS/$1"
    [ -f "$src" ] || [ "$src" = link ] || return 1
    if [ -e "$dest" ] || [ -L "$dest" ]; then
        [ ! -d "$dest" ] || return 1
        if [ "$src" != link ] && [ ! -L "$dest" ] && cmp -s "$src" "$dest" &&
            { [ ! -x "$src" ] || [ -x "$dest" ]; }; then return 0; fi
        printf '%s\n' "$dest" >> "$WORK/old-files" || return 1
    fi
    printf '%s|%s\n' "$rel" "$src" >> "$WORK/plan"
}

plan_remove() {
    printf '%s\n' "$KS/$1" >> "$WORK/old-files" &&
        printf '%s|remove\n' "$1" >> "$WORK/plan"
}

plan_install() {
    local file rel dst name
    : > "$WORK/plan" || return 1
    : > "$WORK/old-files" || return 1
    for name in clash yq; do plan_file "bin/$name" "$DIR/bin64/$name" || return 1; done
    if [ ! -x /usr/bin/jq ]; then plan_file bin/jq "$DIR/bin64/jq" || return 1; fi
    plan_file merlinclash/bin/mc-helper "$DIR/bin64/mc-helper" || return 1
    plan_file scripts/merlinclash_install.sh "$DIR/install.sh" || return 1
    plan_file scripts/uninstall_merlinclash.sh "$DIR/uninstall.sh" || return 1
    for name in S150 N150; do plan_file "init.d/${name}merlinclash.sh" link || return 1; done
    # 仅退役旧包登记过的更新脚本及未改动的内置模板，旧配置引用的 Providers 留在原处
    if [ -f "$KS/scripts/clash_update_ipdb.sh" ] &&
       grep -Fxq clash_update_ipdb.sh "$KS/merlinclash/conf/scripts.list" 2>/dev/null; then
        plan_remove scripts/clash_update_ipdb.sh || return 1
    fi
    local digest actual
    while read -r digest name; do
        rel="merlinclash/rule_configs/$name"
        [ -f "$KS/$rel" ] && [ ! -L "$KS/$rel" ] || continue
        actual=$(md5sum "$KS/$rel" 2>/dev/null) || continue
        [ "${actual%% *}" = "$digest" ] || continue
        plan_remove "$rel" || return 1
    done <<'TEMPLATES'
2614f4dbdf38d861327c5c9313efe277 emoji.yaml
6c2f8af5936987d73e147a98f176c974 rule_mc.yaml
4edcb544d461fc601d21f9e412381a29 rule_mc_noping.yaml
ad29738654263cbe7d66448065a10161 rule_mcmedia.yaml
71d7807400847780900c3f001f0e1b30 rule_mcmedia_area_fallback.yaml
4da61c2b9bbbe5196a42cd61929cd249 rule_mcmedia_area_urltest.yaml
20d8e444cb478879626d6b299f9f577c rule_mcmedia_noping.yaml
TEMPLATES
    plan_file merlinclash/Shanghai "$DIR/clash/Shanghai" || return 1
    plan_file merlinclash/version "$DIR/version" || return 1
    (cd "$DIR/scripts" && printf '%s\n' clash_*.sh) > "$WORK/scripts.list" || return 1
    plan_file merlinclash/conf/scripts.list "$WORK/scripts.list" || return 1
    (cd "$DIR" && find scripts res webs conf dashboard yaml_basic yaml_dns -type f) > "$WORK/list" || return 1
    while IFS= read -r rel; do
        case "$rel" in
            res/*|webs/*|scripts/*) dst=$rel ;;
            yaml_basic/*|yaml_dns/*)
                dst="merlinclash/$rel"
                [ ! -e "$KS/$dst" ] || continue ;;
            *) dst="merlinclash/$rel" ;;
        esac
        plan_file "$dst" "$DIR/$rel" || return 1
    done < "$WORK/list"
}

plan_size() {
    if [ ! -s "$1" ]; then echo 0; return; fi
    tr '\n' '\0' < "$1" | xargs -0 du -k > "$WORK/usage" || return 1
    awk '{total+=$1} END {print total+0}' "$WORK/usage"
}

preflight() {
    local old need free ram size file key
    [ -s "$DIR/version" ] || return 1
    for file in config base profile local network ipsec hot mcp; do
        [ -s "$DIR/scripts/clash_$file.sh" ] || { mc_install_log "安装包缺少 clash_${file}.sh"; return 1; }
    done
    for file in "$DIR"/scripts/clash_*.sh "$DIR"/uninstall.sh; do
        sh -n "$file" || { mc_install_log "脚本语法检查失败 ${file##*/}"; return 1; }
    done
    [ -f "$DIR/webs/Module_merlinclash.asp" ] && [ -x "$DIR/scripts/clash_config.sh" ] || return 1
    "$DIR/bin64/clash" -v > "$WORK/version" 2>&1 || return 1
    "$DIR/bin64/yq" --version >/dev/null || return 1
    "$DIR/bin64/mc-helper" version >/dev/null || return 1
    if [ ! -x /usr/bin/jq ]; then "$DIR/bin64/jq" --version >/dev/null || return 1; fi
    # 先检查已有设置，避免升级时无条件重置密码
    new_password=
    if [ -z "$(dbus get merlinclash_set_dashboard_password)" ]; then
        new_password=$("$DIR/bin64/mc-helper" random 16) || return 1
        [ "${#new_password}" = 32 ] || return 1
    fi
    plan_install || return 1
    # 没有需要复制的文件时，直接按零计算，避免空 xargs 让 du 遍历当前目录
    awk -F'|' '$2!="link" && $2!="remove" {print $2}' "$WORK/plan" > "$WORK/new-files" || return 1
    old=$(plan_size "$WORK/old-files") || return 1
    size=$(plan_size "$WORK/new-files") || return 1
    free=$(df -k "$KS" | awk 'END {print $4}')
    ram=$(df -k "$WORK" | awk 'END {print $4}')
    need=$((size-old+2048))
    [ "$need" -ge 2048 ] || need=2048
    mc_install_log "安装需新增约 ${need} KB，可用 ${free} KB，临时备份约 ${old} KB"
    [ "$free" -gt "$need" ] && [ "$ram" -gt "$((old+2048))" ] || return 1
    while IFS= read -r file; do
        rel=${file#"$KS"/}
        mkdir -p "$WORK/old/${rel%/*}" && cp -a "$file" "$WORK/old/$rel" || return 1
    done < "$WORK/old-files"
    : > "$WORK/written" || return 1
    mkdir "$WORK/dbus" || return 1
    if ! dbus list merlinclash_ > "$WORK/keys" ||
       ! dbus list softcenter_module_merlinclash_ >> "$WORK/keys"; then
        mc_install_log "无法备份软件中心配置，取消安装"
        return 1
    fi
    for key in merlinclash_enable merlinclash_binary_startime merlinclash_dns_type merlinclash_dns_coverage_sw; do
        remember "$key" || return 1
    done
}

remember() {
    [ ! -e "$WORK/dbus/$1" ] && [ ! -e "$WORK/dbus/$1.absent" ] || return 0
    if grep -q "^$1=" "$WORK/keys"; then
        dbus get "$1" > "$WORK/dbus/$1" || return 1
    else
        : > "$WORK/dbus/$1.absent" || return 1
    fi
}

register() {
    remember "$1" && dbus set "$1=$2"
}

default_value() {
    [ -n "$(dbus get "$1")" ] || register "$1" "$2"
}

register_plugin() {
    local ver binary bypass=0 queue=0
    ver=$(cat "$DIR/version") || return 1
    binary=$(awk 'NR==1 {if ($2=="Meta") print "Mihomo "$3; else print $2}' "$WORK/version")
    [ "$LINUX_VER" -gt 41 ] && [ "$LINUX_VER" != 44 ] || bypass=1
    [ "$builddate" -ge 2025 ] 2>/dev/null || queue=1
    while read -r key value; do
        default_value "merlinclash_$key" "$value" || return 1
    done <<VALUES
set_mixport_sw 0
ipt_closeproxy_sw 0
sub_useragent bWlob21vLzEuMTkuMjA=
set_logcheck_val 40
dns_sniffer_sw 1
dns_cleardns_sw 0
ipt_tproxy_type closed
ipt_ipv6_sw 0
dns_proxydns_sw 1
dns_dnshijack_sw 1
set_queue_sw $queue
set_chnroute_sw $bypass
VALUES
    if [ -n "$new_password" ]; then
        default_value merlinclash_set_dashboard_password "$new_password" || return 1
    fi
    default_value merlinclash_sub_links " " &&
    register merlinclash_linuxver "$LINUX_VER" &&
    register merlinclash_version "$ver.A64" &&
    register merlinclash_binary_ver "$binary" &&
    register softcenter_module_merlinclash_version "$ver" &&
    register softcenter_module_merlinclash_title "Magic Catling2" &&
    register softcenter_module_merlinclash_description "MerlinClash · Mihomo 本地配置与网络管理" &&
    register softcenter_module_merlinclash_install 1
}

apply_files() {
    local rel src dest
    while IFS='|' read -r rel src; do
        dest="$KS/$rel"
        mkdir -p "${dest%/*}" || return 1
        printf '%s\n' "$rel" >> "$WORK/written" || return 1
        rm -f "$dest" || return 1
        [ "$src" != remove ] || continue
        if [ "$src" = link ]; then
            ln -s "$KS/scripts/clash_config.sh" "$dest" || return 1
        else
            cp -p "$src" "$dest" && cmp -s "$src" "$dest" || return 1
        fi
    done < "$WORK/plan"
    mkdir -p "$KS/merlinclash/yaml_bak" "$KS/merlinclash/yaml_use" "$KS/merlinclash/rule_custom" || return 1
    register_plugin
}

restart_installed() {
    dbus set merlinclash_enable=1 &&
        sh "$KS/scripts/clash_config.sh" restart restart && pidof clash >/dev/null
}

finish_install() {
    local status=$? rel old key file failed=0
    trap - EXIT INT TERM HUP
    if [ "$changed" = 1 ]; then
        mc_install_log "安装中断，恢复更新前的文件和软件中心设置"
        if [ "$starting" = 1 ]; then sh "$KS/scripts/clash_config.sh" stop stop; fi
        while IFS= read -r rel; do
            old="$WORK/old/$rel"
            rm -f "$KS/$rel" || failed=1
            if [ -e "$old" ] || [ -L "$old" ]; then cp -a "$old" "$KS/$rel" || failed=1; fi
        done < "$WORK/written"
        for file in "$WORK/dbus/"*; do
            key=${file##*/}
            case "$key" in
                *.absent) dbus remove "${key%.absent}" >/dev/null 2>&1 ;;
                *) dbus set "$key=$(cat "$file")" || failed=1 ;;
            esac
        done
        if [ "$running" = 1 ] && ! pidof clash >/dev/null; then restart_installed || failed=1; fi
        status=1
    fi
    if [ "$failed" = 0 ]; then rm -rf "$WORK"; else mc_install_log "恢复未完成，备份保留在 $WORK"; fi
    rmdir /tmp/mc-install.lock
    exit "$status"
}

install_now() {
    KS=/koolshare
    export MC_INSTALL_OWNER=1
    WORK=/tmp/mc-install.$$
    running=0
    changed=0
    starting=0
    mkdir -m 700 /tmp/mc-install.lock || { mc_install_log "无法取得安装锁，请检查是否已有安装任务"; exit 1; }
    mkdir -m 700 "$WORK" || { mc_install_log "无法创建安装临时目录"; rmdir /tmp/mc-install.lock; exit 1; }
    trap finish_install EXIT
    trap 'exit 1' INT TERM HUP
    if [ -d /tmp/merlinclash.apply ]; then
        mc_install_log "配置正在应用，未停止插件"
        exit 1
    fi
    if ! preflight; then
        mc_install_log "安装预检或备份失败，未停止插件"
        exit 1
    fi
    if [ -f "$WORK/dbus/merlinclash_enable" ] && [ "$(cat "$WORK/dbus/merlinclash_enable")" = 1 ]; then
        [ -x "$KS/scripts/clash_config.sh" ] || { mc_install_log "原插件启停脚本不可执行，未停止插件"; exit 1; }
        running=1
        changed=1
        sh "$KS/scripts/clash_config.sh" stop stop || { mc_install_log "原插件停止失败"; exit 1; }
        if pidof clash >/dev/null; then mc_install_log "旧核心仍在运行，已取消覆盖"; exit 1; fi
    fi
    changed=1
    apply_files || { mc_install_log "复制文件或注册插件失败"; exit 1; }
    if [ "$running" = 1 ]; then
        starting=1
        restart_installed || { mc_install_log "新版本启动失败"; exit 1; }
    fi
    changed=0
    mc_install_log "MerlinClash 安装成功"
}

get_model || exit 1
get_fw_type
platform_test || exit 1
check_compatibility || exit 2
install_now
