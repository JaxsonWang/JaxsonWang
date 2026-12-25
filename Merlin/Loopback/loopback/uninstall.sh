#!/bin/sh
set -eu
PATH=/koolshare/bin:/koolshare/scripts:/usr/sbin:/usr/bin:/sbin:/bin
export PATH

if [ -x /koolshare/scripts/loopback_service.sh ]; then
    /koolshare/scripts/loopback_service.sh stop
fi
rm -f /koolshare/init.d/S99loopback.sh /koolshare/init.d/V99loopback.sh \
    /koolshare/init.d/N99loopback.sh /koolshare/init.d/T99loopback.sh
rm -f /koolshare/bin/loopback /koolshare/webs/Module_loopback.asp \
    /koolshare/res/icon-loopback.png /koolshare/scripts/loopback_api.sh \
    /koolshare/scripts/loopback_service.sh /koolshare/scripts/loopback_boot.sh \
    /koolshare/scripts/loopback_shutdown.sh
for key in $(dbus list loopback_ | cut -d = -f 1); do dbus remove "$key"; done
for key in name title description author tags version install; do
    dbus remove "softcenter_module_loopback_$key" || :
done
rm -f /tmp/loopback.log
rmdir /tmp/loopback.run 2>/dev/null || :
rm -f /koolshare/scripts/uninstall_loopback.sh
echo "回环助手已卸载"
