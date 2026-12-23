#!/bin/sh

export KSROOT=/koolshare
source $KSROOT/scripts/clash_base.sh
. /koolshare/scripts/clash_profile.sh
eval $(dbus export merlinclash_)
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
LOG_FILE=/tmp/upload/merlinclash_log.txt
uploadfilename=${merlinclash_sub_upload_filename}
fp=/koolshare/merlinclash/yaml_bak

# 下载和本地上传都保留源文件，标记、链接和 YAML 在同一事务中提交
yaml_prepare() {
    local file="$mc_work/source.yaml" base="$fp/$subscribe_name"
    mkdir -p "$base" || return 1
    if [ -f "$mc_work/links" ]; then
        mc_replace "$base.dlinks" "$mc_work/links" || return 1
    fi
    if [ -f "$mc_work/flag" ]; then
        mc_replace "$base.local" "$mc_work/flag" || return 1
    fi
    mc_replace "$base.yaml" "$file" || return 1
    find "$fp" -maxdepth 1 -name '*.yaml' > "$MC_LOCK/files" || return 1
    sed 's#^.*/##;s/\.yaml$//' "$MC_LOCK/files" > "$mc_work/list" || return 1
    mc_replace "$fp/yamls.txt" "$mc_work/list" || return 1
    ln -sf "$fp/yamls.txt" /tmp/upload/yamls.txt || return 1
    mc_publish "$subscribe_name"
}

prepare_source() {
    local action="$1" file="$mc_work/source.yaml" link ua base
    case "$action" in
        upload)
            case "$uploadfilename" in *.yaml|*.yml) ;; *) return 1 ;; esac
            subscribe_name=${uploadfilename%.*}
            mc_name_ok "$subscribe_name" || return 1
            mv "/tmp/upload/$uploadfilename" "$MC_LOCK/upload" || return 1
            [ ! -s "$fp/$subscribe_name.dlinks" ] || return 1
            if [ ! -f "$fp/$subscribe_name.local" ]; then
                printf '%s' local > "$mc_work/flag" || return 1
            fi
            cp "$MC_LOCK/upload" "$file"
            return ;;
        subscribe)
            [ -n "$merlinclash_sub_rename" ] || return 1
            subscribe_name="AP_$merlinclash_sub_rename"
            link=$(decode_url_link "$merlinclash_sub_links") || return 1 ;;
        update|cron)
            subscribe_name=$merlinclash_set_yamlsel_edit
            [ "$action" != cron ] || subscribe_name=$merlinclash_set_yamlsel_start
            mc_name_ok "$subscribe_name" || return 1
            link=$(cut -d, -f3- "$fp/$subscribe_name.dlinks") || return 1 ;;
        *) return 1 ;;
    esac
    mc_name_ok "$subscribe_name" || return 1
    base="$fp/$subscribe_name"
    # 允许旧 AP 订阅在成功更新时迁移，禁止覆盖同名本地文件
    if [ -f "$base.local" ] && [ "$(cat "$base.local")" != original ]; then return 1; fi
    case "$link" in
        *'|'*|*[[:space:]]*|*'<'*|*'>'*) MC_RESULT=invalid_link; return 1 ;;
        http://?*|https://?*) ;;
        *) MC_RESULT=invalid_link; return 1 ;;
    esac
    ua=$(decode_url_link "$merlinclash_sub_useragent")
    download "$ua" "$link" "$file" || { MC_RESULT=download_failed; return 1; }
    # 仅检查下载内容，不通过 yq 重排、过滤或重写 provider 路径
    yq eval -e '((.proxies != null) or (.proxy-providers != null)) and (.rules != null)' "$file" >/dev/null ||
        { MC_RESULT=invalid_feed; return 1; }
    if [ "$action" = subscribe ]; then
        printf '%s,%s,%s\n' "${merlinclash_sub_updatecycle:-0}" "$subscribe_name" "$link" > "$mc_work/links" || return 1
    fi
    if [ ! -f "$base.local" ]; then
        printf '%s' original > "$mc_work/flag" || return 1
    fi
}

case "$2" in upload|subscribe|update|cron) ;; *) exit 1 ;; esac
if ! mc_begin; then
    mc_finish
    [ "$2" = cron ] || http_response "$MC_RESULT"
    exit 1
fi
if [ "$2" != cron ]; then
    : > "$LOG_FILE"
    http_response "$1"
fi
echo_date "正在准备并校验配置" >> "$LOG_FILE"
rc=0
prepare_source "$2" >> "$LOG_FILE" 2>"$MC_LOCK/prepare.log" && yaml_prepare || rc=1
mc_finish
echo_date "$(mc_message)" >> "$LOG_FILE"
[ "$2" = cron ] || echo BBABBBBC >> "$LOG_FILE"
exit "$rc"
