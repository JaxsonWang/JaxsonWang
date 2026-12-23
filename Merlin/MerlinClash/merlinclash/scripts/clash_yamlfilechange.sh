#!/bin/sh
. /koolshare/scripts/clash_base.sh
. /koolshare/scripts/clash_profile.sh
eval "$(dbus export merlinclash_)"

read_editor() {
    local count="$merlinclash_yamledit_content_count" i=0 chunk decoder
    case "$count" in ''|0|*[!0-9]*) return 1 ;; esac
    if [ "$count" = 1 ] && [ "$merlinclash_yamledit_content_0" = ' ' ]; then
        : > "$mc_work/edit.yaml"
        return
    fi
    while [ "$i" -lt "$count" ]; do
        chunk=$(dbus get "merlinclash_yamledit_content_$i")
        [ -n "$chunk" ] || return 1
        printf '%s' "$chunk" >> "$MC_LOCK/encoded" || return 1
        i=$((i+1))
    done
    decoder=$(b)
    "$decoder" -d < "$MC_LOCK/encoded" > "$MC_LOCK/escaped" || return 1
    # 浏览器 encodeURIComponent 后分片，按字节还原并保留 YAML 块标量的空行
    sed 's/%\([[:xdigit:]][[:xdigit:]]\)/\\x\1/g' "$MC_LOCK/escaped" > "$MC_LOCK/bytes" || return 1
    printf '%b' "$(cat "$MC_LOCK/bytes")" > "$mc_work/edit.yaml"
}

if mc_begin; then
    tag=$merlinclash_yamledit_tag
    read_editor && mc_edit "$tag" "$mc_work/edit.yaml"
    dbus list merlinclash_yamledit_content_ | cut -d= -f1 | while read -r key; do
        dbus remove "$key"
    done
    if [ "$tag" = acl ] && [ "$mc_committed" = 1 ]; then
        sh /koolshare/scripts/clash_saveacls.sh push push
    fi
fi
mc_finish
http_response "$MC_RESULT"
