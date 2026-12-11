#!/bin/sh
set -eu
PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin
export PATH

DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
[ -f /koolshare/scripts/base.sh ] || { echo "需要带软件中心的梅林固件"; exit 1; }
[ "$(nvram get productid)" = RT-AX86U ] || { echo "本安装包仅面向 RT-AX86U"; exit 1; }
[ "$(uname -m)" = aarch64 ] || { echo "需要 AArch64 内核"; exit 1; }
[ -f "$DIR/bin/loopback" ] || { echo "安装包缺少回环程序"; exit 1; }

enabled=$(dbus get loopback_enable || :)
if [ -x /koolshare/scripts/loopback_service.sh ]; then
    # 使用安装包中的新版识别逻辑，先收回旧版遗留的 TUN 进程
    "$DIR/scripts/loopback_service.sh" shutdown
fi
# 早期服务带有 _loopback 后缀，以专用接口、地址和路由表确认归属
for legacy_service in /koolshare/scripts/*_loopback_service.sh; do
    [ -x "$legacy_service" ] || continue
    grep -Fqx 'TUN=ssloop0' "$legacy_service" || continue
    grep -Fqx 'PEER=10.7.0.1/32' "$legacy_service" || continue
    grep -Fqx 'TABLE=10701' "$legacy_service" || continue
    legacy_prefix=${legacy_service##*/}
    legacy_prefix=${legacy_prefix%_service.sh}
    case "$legacy_prefix" in *[!a-z0-9_]*) continue ;; esac
    legacy_module=${legacy_prefix%_loopback}
    if [ -z "$enabled" ]; then
        enabled=$(dbus get "${legacy_prefix}_enable" || :)
    fi
    "$legacy_service" stop
    for old_module in "$legacy_prefix" "$legacy_module"; do
        for key in $(dbus list "softcenter_module_${old_module}_" | cut -d = -f 1); do
            dbus remove "$key"
        done
        rm -f "/koolshare/webs/Module_${old_module}.asp" "/koolshare/res/icon-${old_module}.png" \
            "/koolshare/scripts/uninstall_${old_module}.sh"
    done
    for event in S V N T; do
        rm -f "/koolshare/init.d/${event}99${legacy_prefix}.sh"
    done
    rm -f "/koolshare/bin/${legacy_prefix}_bin" "/koolshare/scripts/${legacy_prefix}_api.sh" \
        "$legacy_service" "/koolshare/scripts/${legacy_prefix}_boot.sh" \
        "/koolshare/scripts/${legacy_prefix}_shutdown.sh"
    if [ -f "/tmp/${legacy_prefix}.log" ]; then
        cat "/tmp/${legacy_prefix}.log" >> /tmp/loopback.log
        rm -f "/tmp/${legacy_prefix}.log"
    fi
    for name in pid lan_if lan_cidr in_pref out_pref; do
        rm -f "/tmp/${legacy_prefix}/$name"
    done
    rmdir "/tmp/${legacy_prefix}" 2>/dev/null || :
    for key in $(dbus list "${legacy_prefix}_" | cut -d = -f 1); do
        dbus remove "$key"
    done
done

mkdir -p /koolshare/bin /koolshare/scripts /koolshare/webs /koolshare/res /koolshare/init.d
cp "$DIR/bin/loopback" /koolshare/bin/loopback
cp "$DIR/scripts/"*.sh /koolshare/scripts/
cp "$DIR/webs/Module_loopback.asp" /koolshare/webs/
cp "$DIR/res/icon-loopback.png" /koolshare/res/
cp "$DIR/uninstall.sh" /koolshare/scripts/uninstall_loopback.sh
chmod 755 /koolshare/bin/loopback /koolshare/scripts/loopback_*.sh /koolshare/scripts/uninstall_loopback.sh
ln -sf /koolshare/scripts/loopback_boot.sh /koolshare/init.d/S99loopback.sh
ln -sf /koolshare/scripts/loopback_boot.sh /koolshare/init.d/V99loopback.sh
ln -sf /koolshare/scripts/loopback_boot.sh /koolshare/init.d/N99loopback.sh
ln -sf /koolshare/scripts/loopback_shutdown.sh /koolshare/init.d/T99loopback.sh

version=$(cat "$DIR/version")
dbus set softcenter_module_loopback_name=loopback
dbus set 'softcenter_module_loopback_title=回环助手'
dbus set 'softcenter_module_loopback_description=为主 LAN 及指定 WireGuard 客户端提供回环，手机无需另开回环 VPN'
dbus set 'softcenter_module_loopback_author=淮城一只猫'
dbus set 'softcenter_module_loopback_tags=工具 网络'
dbus set "softcenter_module_loopback_version=$version"
dbus set softcenter_module_loopback_install=1
dbus set "loopback_version=$version"
if [ "$enabled" = 1 ]; then
    dbus set loopback_enable=1
    /koolshare/scripts/loopback_service.sh start
else
    dbus set loopback_enable=0
fi
echo "回环助手 $version 安装完成，请从软件中心打开插件"
