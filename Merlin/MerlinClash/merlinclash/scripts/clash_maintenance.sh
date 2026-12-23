#!/bin/sh
. /koolshare/scripts/clash_base.sh
. /koolshare/scripts/clash_profile.sh
umask 077

fail() {
    http_response "$1"
    exit 1
}

case "$2" in
    release)
        # 只在用户点击时查询官方正式版本，不下载资产，也不向外部发送本地版本
        json=$(curl -q -fsS --connect-timeout 5 --max-time 12 --max-filesize 524288 \
            https://api.github.com/repos/MetaCubeX/mihomo/releases/latest 2>/dev/null) || fail unavailable
        latest=$(printf '%s' "$json" | jq -er 'select(.draft == false and .prerelease == false) | .tag_name' 2>/dev/null) || fail unavailable
        printf '%s\n' "$latest" | grep -Eq '^v?[0-9]+[.][0-9]+[.][0-9]+$' || fail unavailable
        installed=$("$MC_CORE" -v 2>/dev/null | head -n 1 | awk '{v=($2=="Meta" ? $3 : $2); if(v ~ /^v?[0-9]+[.][0-9]+[.][0-9]+$/)print v}')
        [ -n "$installed" ] || fail unknown
        http_response "version|${installed#v}|${latest#v}" ;;
    bundle)
        id=$("$MC_HELPER" random 16) || fail failed
        dest="/tmp/merlinclash-report.$id"
        config=
        if active=$(mc_running_name) && mc_name_ok "$active"; then config="$MC/yaml_use/$active.yaml"; fi
        if ! "$MC_HELPER" diagnostics "$dest" /tmp/upload/clash_proc_status.txt \
            /tmp/upload/merlinclash_log.txt /tmp/clash_run.log "$config" "$(cat "$MC/version")"; then
            rm -f "$dest"
            fail failed
        fi
        size=$(wc -c < "$dest" | tr -d ' ')
        ( sleep 300; rm -f "$dest" ) </dev/null >/dev/null 2>&1 &
        http_response "bundle|$id|$size" ;;
    part|remove)
        case "$3" in ''|*[!0-9a-f]*) fail invalid ;; esac
        [ "${#3}" = 32 ] || fail invalid
        file="/tmp/merlinclash-report.$3"
        if [ "$2" = remove ]; then
            rm -f "$file"
            http_response ok
        else
            data=$("$MC_HELPER" chunk "$file" "$4") || fail failed
            http_response "$data"
        fi ;;
    *) fail invalid ;;
esac
