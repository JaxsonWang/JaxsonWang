#!/bin/sh
# 仅在空白、断网的 ARM64 BusyBox 容器运行，/work 只读挂载固件安装器、测试包和带 start-stop-daemon 的 BusyBox
set -eu
[ "${1:-}" = isolated ] && [ ! -e /koolshare ] && [ ! -e /jffs ] &&
    [ -f /work/ks_tar_install.sh ] && [ -x /work/armbusy ] || exit 90
/bin/busybox --install -s /bin
export PATH=/koolshare/bin:/bin:/usr/bin:/sbin
mkdir -p /jffs/ks/bin /jffs/ks/scripts /tmp/dbus /tmp/upload /usr/bin /www/css
ln -s /jffs/ks /koolshare
ln -s /bin/true /usr/bin/skipd
ln -s /bin/true /koolshare/bin/httpdb
ln -sf /work/armbusy /bin/start-stop-daemon
printf '#!/bin/sh\necho rogsoft\n' > /koolshare/bin/sc-endpoint
chmod +x /koolshare/bin/sc-endpoint
touch /www/css/difference.css /www/form_style.css
cp /work/ks_tar_install.sh /koolshare/scripts/ks_tar_install.sh
cmp /work/ks_tar_install.sh /koolshare/scripts/ks_tar_install.sh
cat > /koolshare/scripts/base.sh <<'BASE'
dbus() {
    case "$1" in
        get) if [ -f "/tmp/dbus/$2" ]; then cat "/tmp/dbus/$2"; fi ;;
        list) for f in /tmp/dbus/"$2"*; do [ ! -f "$f" ] || echo "${f##*/}=$(cat "$f")"; done ;;
        set)
            if [ "$2" = softcenter_module_merlinclash_version=1.4.17 ] && [ -f /tmp/fail-register ]; then return 1; fi
            printf '%s' "${2#*=}" > "/tmp/dbus/${2%%=*}" ;;
        remove) rm -f "/tmp/dbus/$2" ;;
    esac
}
nvram() { case "${2:-}" in productid) echo RT-AX86U ;; sc_skin) echo ASUSWRT ;; lan_ipaddr) echo 192.168.50.1 ;; esac; }
uname() { case "$1" in -r) echo 4.1.52 ;; -m) echo aarch64 ;; *) /bin/uname "$@" ;; esac; }
df() { if [ "$#" = 0 ]; then echo 'mock 1000000 10000 990000 1% /jffs'; else /bin/df "$@"; fi; }
http_response() { :; }
echo_date() { echo "$*"; }
BASE
. /koolshare/scripts/base.sh
log=/tmp/upload/soft_log.txt
pkg=${3:-merlinclash-patch-1.4.16-to-1.4.17-arm64.tar.gz}
run_installer() {
    local file="${2:-$1}"
    cp "/work/$1" "/tmp/upload/$file"
    dbus set "soft_name=$file"
    sh /koolshare/scripts/ks_tar_install.sh 123
    # 外层 tee 可能吞掉失败状态，必须按日志、文件和软件中心登记判断
    grep -q XU6J03M6 "$log"
    test ! -e /tmp/merlinclash/install.sh
    test ! -e "/tmp/upload/$file"
}
version_is() {
    test "$(cat /koolshare/merlinclash/version)" = "$1"
    test "$(dbus get merlinclash_version)" = "$1.A64"
    test "$(dbus get softcenter_module_merlinclash_version)" = "$1"
    test "$(dbus get softcenter_module_merlinclash_install)" = 1
}
snapshot() {
    (cd /koolshare && find scripts res webs merlinclash/bin merlinclash/conf -type f | sort | xargs md5sum)
}
run_installer "merlinclash-${2:-1.4.16}-arm64.tar.gz"
grep -q '离线安装插件成功' "$log"
version_is "${2:-1.4.16}"
echo "rules: ['MATCH,DIRECT']" > /koolshare/merlinclash/yaml_bak/demo.yaml
cp /koolshare/merlinclash/yaml_bak/demo.yaml /koolshare/merlinclash/yaml_use/demo.yaml
/koolshare/bin/clash -d /tmp -f /koolshare/merlinclash/yaml_use/demo.yaml >/tmp/core.log 2>&1 &
pid=$!
sleep 1
kill -0 "$pid"
dbus set merlinclash_enable=1
snapshot > /tmp/before
if [ "${2:-1.4.16}" = 1.4.16 ]; then
    if [ -f /work/merlinclash-previous-broken.tar.gz ]; then
        run_installer merlinclash-previous-broken.tar.gz "$pkg"
        grep -q '没有找到插件的web页面' "$log"
        version_is 1.4.16
        echo 'PASS reproduced previous web rejection'
    fi
    mkdir /tmp/merlinclash.apply
    run_installer "$pkg"
    grep -q '正在应用配置' "$log"
    rmdir /tmp/merlinclash.apply
    version_is 1.4.16
    echo 'PASS busy refusal preserves software center registration'
    cp -p /koolshare/res/merlinclash-editor.js /tmp/edited-backup
    echo '// local change' >> /koolshare/res/merlinclash-editor.js
    run_installer "$pkg"
    grep -q '本地文件已变化' "$log"
    grep -q 'local change' /koolshare/res/merlinclash-editor.js
    version_is 1.4.16
    mv /tmp/edited-backup /koolshare/res/merlinclash-editor.js
    echo 'PASS local edit preserved, no partial upgrade'
    touch /tmp/fail-register
    run_installer "$pkg"
    grep -q '已恢复更新前' "$log"
    rm /tmp/fail-register
    version_is 1.4.16
    snapshot > /tmp/after
    cmp /tmp/before /tmp/after
    echo 'PASS injected registration failure, files and both versions restored'
    run_installer "$pkg"
    grep -q '1.4.16 → 1.4.17 完成' "$log"
    grep -q '离线安装插件成功' "$log"
    version_is 1.4.17
    mkdir /reference
    tar -xzf /work/merlinclash-1.4.17-arm64.tar.gz -C /reference
    for dir in scripts res webs; do
        for entry in /reference/merlinclash/"$dir"/*; do
            cmp "$entry" "/koolshare/$dir/${entry##*/}"
        done
    done
    cmp /reference/merlinclash/bin64/mc-helper /koolshare/merlinclash/bin/mc-helper
    echo 'PASS software center upgrade matches full release'
    snapshot > /tmp/before
fi
run_installer "$pkg"
if [ "${2:-1.4.16}" = 1.4.15 ]; then
    grep -q '当前版本 1.4.15' "$log"
    version_is 1.4.15
    echo 'PASS incompatible base rejected'
else
    grep -q '无需重复安装' "$log"
    grep -q '离线安装插件成功' "$log"
    version_is 1.4.17
    echo 'PASS installed target verified'
    cp -p /koolshare/scripts/clash_editor.sh /tmp/edited-backup
    echo '# local change' >> /koolshare/scripts/clash_editor.sh
    run_installer "$pkg"
    grep -q '文件不一致' "$log"
    grep -q 'local change' /koolshare/scripts/clash_editor.sh
    version_is 1.4.17
    mv /tmp/edited-backup /koolshare/scripts/clash_editor.sh
    echo 'PASS modified target refused without overwriting files'
fi
snapshot > /tmp/after
cmp /tmp/before /tmp/after
kill -0 "$pid"
test "$(dbus get merlinclash_enable)" = 1
cmp /koolshare/merlinclash/yaml_bak/demo.yaml /koolshare/merlinclash/yaml_use/demo.yaml
echo 'PASS no changes to core PID, enable flag or YAML'
