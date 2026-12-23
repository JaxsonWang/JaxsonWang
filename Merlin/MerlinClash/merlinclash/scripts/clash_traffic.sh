#!/bin/sh
. /koolshare/scripts/clash_base.sh
. /koolshare/scripts/clash_profile.sh

case "$2" in
    route|restore) mc_lock || { http_response busy; exit 1; } ;;
    part|release)
        case "$3" in ''|*[!0-9a-f]*) http_response invalid; exit 1 ;; esac
        [ "${#3}" = 32 ] || { http_response invalid; exit 1; }
        file="$MC_ACTIVE.traffic.$3"
        if [ "$2" = release ]; then
            rm -f "$file"
            http_response ok
            exit 0
        fi
        case "$4" in ''|*[!0-9]*) http_response invalid; exit 1 ;; esac
        part=$("$MC_HELPER" chunk "$file" "$4") || { http_response failed; exit 1; }
        http_response "$part"
        exit 0 ;;
    list|groups|close|probe_plan|probe|snapshot|close_selected) ;;
    *) http_response invalid; exit 1 ;;
esac
case "$3" in ''|*[!a-zA-Z0-9_-]*) http_response invalid; exit 1 ;; esac
active=$(mc_running_name) || {
    case "$?" in
        1) http_response stopped ;;
        *) http_response unknown ;;
    esac
    exit 1
}

# 仅通过软件中心会话返回，分片缓存在非 Web 目录的 /tmp，读取完成即清理
if result=$("$MC_HELPER" traffic "$MC/yaml_use/$active.yaml" "$(nvram get lan_ipaddr)" "$MC_ACTIVE.traffic" "$2" "$3" 2>/dev/null); then
    case "$result" in
        snapshot\|*)
            key=${result#*|}
            key=${key%%|*}
            # 页面关闭或网络中断时也要回收快照
            (
                file="$MC_ACTIVE.traffic.$key"
                i=0
                while [ -f "$file" ] && [ "$i" -lt 20 ]; do
                    sleep 3
                    i=$((i + 1))
                done
                rm -f "$file"
            ) </dev/null >/dev/null 2>&1 &
            ;;
    esac
    http_response "$result"
else
    http_response failed
fi
