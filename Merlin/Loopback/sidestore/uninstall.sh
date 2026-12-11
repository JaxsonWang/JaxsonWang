#!/bin/sh
set -eu
PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin
export PATH

if [ -x /koolshare/scripts/sidestore_loopback_service.sh ]; then
    /koolshare/scripts/sidestore_loopback_service.sh stop
fi
rm -f /koolshare/init.d/S99sidestore_loopback.sh /koolshare/init.d/V99sidestore_loopback.sh \
    /koolshare/init.d/N99sidestore_loopback.sh /koolshare/init.d/T99sidestore_loopback.sh
rm -f /koolshare/bin/sidestore_loopback_bin /koolshare/webs/Module_sidestore.asp \
    /koolshare/res/icon-sidestore.png /koolshare/scripts/sidestore_loopback_api.sh \
    /koolshare/scripts/sidestore_loopback_service.sh /koolshare/scripts/sidestore_loopback_boot.sh \
    /koolshare/scripts/sidestore_loopback_shutdown.sh
for key in $(dbus list sidestore_loopback_ | cut -d = -f 1); do dbus remove "$key"; done
for key in name title description author tags version install; do
    dbus remove "softcenter_module_sidestore_$key" || :
done
rm -f /tmp/sidestore_loopback.log
rmdir /tmp/sidestore_loopback 2>/dev/null || :
rm -f /koolshare/scripts/uninstall_sidestore.sh
echo "回环助手已卸载"
