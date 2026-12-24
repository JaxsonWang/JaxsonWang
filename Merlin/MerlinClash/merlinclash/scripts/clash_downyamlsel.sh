#!/bin/sh
. /koolshare/scripts/clash_base.sh
. /koolshare/scripts/clash_profile.sh
umask 077

[ "$2" = downyaml ] || exit 1
name=$(get merlinclash_set_yamlsel_edit)
mc_name_ok "$name" && mc_export_file "$MC/yaml_use/$name.yaml" "$name.yaml" || {
    http_response failed
    exit 1
}
