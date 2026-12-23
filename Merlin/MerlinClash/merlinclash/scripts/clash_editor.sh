#!/bin/sh
. /koolshare/scripts/clash_base.sh
. /koolshare/scripts/clash_profile.sh

# 通过已登录的软件中心分块读取，不在公开的临时目录留下配置副本
action=$2
name=$3
kind=$4
mc_name_ok "$name" || { http_response failed; exit 1; }
base="$MC/yaml_bak/$name"
case "$kind" in
    source) file="$base.yaml" ;;
    runtime) file="$MC/yaml_use/$name.yaml" ;;
    nodes) file="$base.nodes" ;;
    *) http_response failed; exit 1 ;;
esac
[ -f "$base.yaml" ] || { http_response missing; exit 1; }

revision() {
    {
        cat "$base.yaml"
        for f in "$base.local" "$base.nodes"; do
            printf '\000'
            [ ! -f "$f" ] || cat "$f"
        done
        if [ "$kind" = runtime ]; then cat "$file"; fi
    } | md5sum | awk '{print $1}'
}

save_file() {
    local tmp="$1" rev="$2" overlay="$3" size
    [ "$kind" != runtime ] || return 1
    [ "$(revision)" = "$rev" ] || { MC_RESULT=stale; return 1; }
    [ -f "$tmp" ] && [ ! -L "$tmp" ] || return 1
    size=$(wc -c < "$tmp")
    [ "$size" -le 4194304 ] || return 1
    if [ "$action" = section ]; then
        [ "$kind" = source ] || return 1
        "$MC_HELPER" merge-section "$file" "$tmp" "$4" "$mc_work/edit" 2>/dev/null || {
            MC_RESULT=invalid_section
            return 1
        }
    else
        cp "$tmp" "$mc_work/edit" || return 1
    fi
    if [ "$kind" = source ]; then
        [ "$size" -gt 0 ] || return 1
        if [ -f "$base.local" ] && [ "$(cat "$base.local")" != original ]; then
            case "$overlay" in local|rules) ;; *) return 1 ;; esac
            printf '%s' "$overlay" > "$mc_work/flag" && mc_replace "$base.local" "$mc_work/flag" || return 1
        fi
    fi
    mc_replace "$file" "$mc_work/edit" && mc_publish "$name"
}

case "$action" in
    info)
        [ "$kind" = nodes ] || [ -f "$file" ] || { http_response missing; exit 1; }
        size=0
        [ ! -f "$file" ] || size=$(wc -c < "$file" | tr -d ' ')
        mode=managed
        [ ! -f "$base.local" ] || mode=$(cat "$base.local")
        changes=$(cat "$base.changes" 2>/dev/null)
        http_response "info|$(revision)|$size|$mode|$changes" ;;
    read)
        case "$5" in ''|*[!0-9]*) http_response failed; exit 1 ;; esac
        [ -f "$file" ] || { http_response missing; exit 1; }
        data=$("$MC_HELPER" chunk "$file" "$5") || { http_response failed; exit 1; }
        http_response "data|$data" ;;
    sections)
        [ "$kind" = source ] || { http_response failed; exit 1; }
        result=$("$MC_HELPER" sections "$file" 2>/dev/null) || result=sections
        http_response "$result" ;;
    save|section)
        eval "$(dbus export merlinclash_)"
        case "$5" in ''|*[!0-9a-f]*) http_response failed; exit 1 ;; esac
        tmp="/tmp/upload/mcedit-$5.txt"
        if mc_begin; then save_file "$tmp" "$6" "$7" "$8"; fi
        rm -f "$tmp"
        mc_finish
        http_response "$MC_RESULT" ;;
    *) http_response failed; exit 1 ;;
esac
