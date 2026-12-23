#!/bin/sh

export KSROOT=/koolshare
. /koolshare/scripts/clash_base.sh
. /koolshare/scripts/clash_profile.sh
eval $(dbus export merlinclash_)
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
#
LOG_FILE=/tmp/upload/merlinclash_log.txt
mkdir -p /koolshare/merlinclash/rule_custom

yamlname=${merlinclash_set_yamlsel_start}

save_yaml(){
    local acl field value type content lianjie
    : > "$mc_work/acl" || return 1
    for acl in $(get_list merlinclash_acl_type 1 4); do
        case "$acl" in ''|*[!0-9]*) continue ;; esac
        for field in type content lianjie; do
            value=$(dbus get "merlinclash_acl_${field}_$acl")
            value=$(decode_url_link "$value") || return 1
            value=$(urldecode "$value") || return 1
            case "$field" in
                type) type=$value ;;
                content) content=$value ;;
                lianjie) lianjie=$value ;;
            esac
        done
        [ -n "$type" ] || continue
        printf '%s,%s,%s\n' "$type" "$content" "$lianjie" >> "$mc_work/acl" || return 1
    done
    mc_edit acl "$mc_work/acl"
}
# 文件是规则顺序的依据，保存失败时也用旧文件还原界面提前提交的 DBus 值
push_dbus() {
    local acl rule_file line rest type content action offset index=0
    mc_name_ok "$yamlname" || return 1
    rule_file="/koolshare/merlinclash/rule_custom/${yamlname}_custom_rule.yaml"
    for acl in $(get_list merlinclash_acl_type 1 4); do
        case "$acl" in ''|*[!0-9]*) continue ;; esac
        dbus remove "merlinclash_acl_type_$acl"
        dbus remove "merlinclash_acl_content_$acl"
        dbus remove "merlinclash_acl_lianjie_$acl"
    done
    [ -s "$rule_file" ] || return 0
    while IFS= read -r line || [ -n "$line" ]; do
        type=${line%%,*}
        rest=${line#*,}
        # AND / OR 规则内含逗号，只取括号外的分隔符
        offset=$(printf '%s\n' "$rest" | LC_ALL=C awk '{
            for (i=1; i<=length($0); i++) {
                c=substr($0,i,1)
                if (c=="(") depth++
                if (c==")") depth--
                if (c=="," && depth==0) {print i; exit}
            }
        }')
        [ -n "$offset" ] && [ "$offset" -gt 1 ] || continue
        content=$(printf '%s' "$rest" | cut -b "1-$((offset-1))")
        action=$(printf '%s' "$rest" | cut -b "$((offset+1))-")
        index=$((index+1))
        dbus set "merlinclash_acl_type_$index=$(encode_url_link "$(urlencode "$type")")"
        dbus set "merlinclash_acl_content_$index=$(encode_url_link "$(urlencode "$content")")"
        dbus set "merlinclash_acl_lianjie_$index=$(encode_url_link "$(urlencode "$action")")"
    done < "$rule_file"
}
case "$2" in
    save|del)
        if mc_begin; then
            save_yaml
            mc_finish
            push_dbus
        fi
        http_response "$MC_RESULT" ;;
    use|push) push_dbus ;;
esac
