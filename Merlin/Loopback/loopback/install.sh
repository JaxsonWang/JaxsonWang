#!/bin/sh
set -eu
PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin
export PATH

DIR=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
[ -f /koolshare/scripts/base.sh ] || { echo "需要带软件中心的梅林固件"; exit 1; }
[ "$(nvram get productid)" = RT-AX86U ] || { echo "本安装包仅面向 RT-AX86U"; exit 1; }
[ "$(uname -m)" = aarch64 ] || { echo "需要 AArch64 内核"; exit 1; }
[ -f "$DIR/bin/sidestore-vpn" ] || { echo "安装包缺少回环程序"; exit 1; }

enabled=$(dbus get sidestore_loopback_enable || :)
if [ -x /koolshare/scripts/sidestore_loopback_service.sh ]; then
    /koolshare/scripts/sidestore_loopback_service.sh stop
fi

mkdir -p /koolshare/bin /koolshare/scripts /koolshare/webs /koolshare/res /koolshare/init.d
cp "$DIR/bin/sidestore-vpn" /koolshare/bin/sidestore_loopback_bin
cp "$DIR/scripts/"*.sh /koolshare/scripts/
cp "$DIR/webs/Module_loopback.asp" /koolshare/webs/
cp "$DIR/res/icon-loopback.png" /koolshare/res/
cp "$DIR/uninstall.sh" /koolshare/scripts/uninstall_loopback.sh
chmod 755 /koolshare/bin/sidestore_loopback_bin /koolshare/scripts/sidestore_loopback_*.sh /koolshare/scripts/uninstall_loopback.sh
ln -sf /koolshare/scripts/sidestore_loopback_boot.sh /koolshare/init.d/S99sidestore_loopback.sh
ln -sf /koolshare/scripts/sidestore_loopback_boot.sh /koolshare/init.d/V99sidestore_loopback.sh
ln -sf /koolshare/scripts/sidestore_loopback_boot.sh /koolshare/init.d/N99sidestore_loopback.sh
ln -sf /koolshare/scripts/sidestore_loopback_shutdown.sh /koolshare/init.d/T99sidestore_loopback.sh

version=$(cat "$DIR/version")
dbus set softcenter_module_loopback_name=loopback
dbus set 'softcenter_module_loopback_title=回环助手'
dbus set 'softcenter_module_loopback_description=为 SideStore、LiveContainer 提供局域网回环，手机无需另开回环 VPN'
dbus set 'softcenter_module_loopback_author=淮城一只猫'
dbus set 'softcenter_module_loopback_tags=工具 网络'
dbus set "softcenter_module_loopback_version=$version"
dbus set softcenter_module_loopback_install=1
dbus set "sidestore_loopback_version=$version"
# 迁移旧版软件中心登记和入口，沿用已有运行配置及服务入口
for key in $(dbus list softcenter_module_sidestore_ | cut -d = -f 1); do
    dbus remove "$key"
done
rm -f /koolshare/webs/Module_sidestore.asp /koolshare/res/icon-sidestore.png \
    /koolshare/scripts/uninstall_sidestore.sh \
    /koolshare/webs/Module_sidestore_loopback.asp /koolshare/res/icon-sidestore_loopback.png \
    /koolshare/scripts/uninstall_sidestore_loopback.sh
if [ "$enabled" = 1 ]; then
    dbus set sidestore_loopback_enable=1
    /koolshare/scripts/sidestore_loopback_service.sh start
else
    dbus set sidestore_loopback_enable=0
fi
echo "回环助手 $version 安装完成，请从软件中心打开插件"
