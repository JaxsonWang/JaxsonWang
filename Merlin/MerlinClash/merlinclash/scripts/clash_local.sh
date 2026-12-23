#!/bin/sh
MC_HELPER=/koolshare/merlinclash/bin/mc-helper

mc_render() {
    local src="$2" dst="$3" mode="${merlinclash_ipt_tproxy_type:-closed}" is_local="$4"
    local prefix="$MC/yaml_bak/$1" changes="$mc_work/changes" key secret
    [ "$merlinclash_ipt_closeproxy_sw" != 1 ] || mode=off
    secret=$merlinclash_set_dashboard_password
    if [ "$is_local" = 1 ] && { [ -z "$secret" ] || [ "$secret" = clash ]; }; then
        key="$MC/controller.key"
        if [ ! -s "$key" ]; then
            secret=$("$MC_HELPER" random 24) || return 1
            [ "${#secret}" = 48 ] || return 1
            (umask 077; printf '%s' "$secret" > "$mc_work/controller.key") &&
                mv -f "$mc_work/controller.key" "$key" || return 1
        fi
        secret=$(cat "$key") || return 1
        [ "${#secret}" = 48 ] || return 1
    fi
    MC_LAN="$lan_ipaddr" MC_ROUTER="$merlinclash_ipt_proxyrouter_sw" MC_SECRET="$secret" \
        MC_LOCAL="$is_local" MC_MODE="$mode" "$MC_HELPER" render "$src" "$dst" "$prefix.nodes" "$changes" || return 1
    if [ "$is_local" = 1 ]; then
        mc_dns_plan=rh
        if [ "$(yq eval '.dns.enhanced-mode' "$dst")" = fake-ip ]; then mc_dns_plan="fi"; fi
        if [ "$(cat "$prefix.local")" = rules ] && [ -s "$rules" ]; then
            mc_add_rules "$dst" "$rules" || return 1
            printf ' · rules' >> "$changes"
        fi
    fi
    mc_replace "$prefix.changes" "$changes"
}
