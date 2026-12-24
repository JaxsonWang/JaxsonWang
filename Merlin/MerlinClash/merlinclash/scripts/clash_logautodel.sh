#!/bin/sh
# 只整理插件日志，避免清空整份启动记录或在应用配置期间替换日志
log=/tmp/upload/merlinclash_log.txt
[ -s "$log" ] || exit 0
[ "$1" = start ] || [ ! -d /tmp/merlinclash.apply ] || exit 0
[ "$(wc -l < "$log")" -gt 500 ] || exit 0
tmp="$log.$$"
trap 'rm -f "$tmp"' EXIT
tail -n 500 "$log" > "$tmp" && mv -f "$tmp" "$log"
