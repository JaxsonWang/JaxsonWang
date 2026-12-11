#!/bin/sh
# shellcheck source=/dev/null
. /koolshare/scripts/base.sh

SERVICE=/koolshare/scripts/loopback_service.sh
LOG=/tmp/loopback.log

log_event() {
    printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >> "$LOG"
}

escape_response() {
    # 目标固件的 httpdb 会直接将响应包进 JSON 字符串，需在该边界转义一次
    awk '
        BEGIN { for (n = 1; n < 32; n++) control[sprintf("%c", n)] = n }
        {
            if (NR > 1) printf "\\n"
            for (i = 1; i <= length($0); i++) {
                character = substr($0, i, 1)
                if (character == "\\") printf "\\\\"
                else if (character == "\"") printf "\\\""
                else if (character in control) printf "\\u%04x", control[character]
                else printf "%s", character
            }
        }
    '
}

case "$2" in
    status) result=$("$SERVICE" status 2>&1) ;;
    start|stop|restart)
        if output=$("$SERVICE" "$2" 2>&1); then
            case "$2" in
                start) message="已启用回环服务" ;;
                stop) message="已停用回环服务" ;;
                restart) message="回环服务已重启" ;;
            esac
            log_event "$message"
            result=$("$SERVICE" status 2>&1)
        else
            result="操作失败：$output"
            log_event "$result"
        fi
        ;;
    clear_logs)
        # 原地截断日志，让运行中的程序继续写入同一个文件
        if output=$({ : > "$LOG"; } 2>&1); then
            result="日志已清空"
        else
            result="操作失败：无法清空日志：$output"
        fi
        ;;
    logs)
        if [ -r "$LOG" ]; then
            result=$(tail -n 60 "$LOG")
        else
            result="暂无日志"
        fi
        ;;
    *) result="不支持的操作" ;;
esac
http_response "$(printf '%s' "$result" | escape_response)"
