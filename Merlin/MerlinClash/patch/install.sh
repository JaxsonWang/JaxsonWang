#!/bin/sh
# 软件中心的离线安装器负责解包、检查网页和平台，再启动此脚本
. /koolshare/scripts/base.sh || :
export PATH="/koolshare/bin:/koolshare/scripts:$PATH"
KS=/koolshare
DIR=$(cd "$(dirname "$0")" && pwd) || exit 2
WORK=/tmp/mc-patch.$$
locked=0
prepared=0
registered=
previous=
patch_log() { printf 'MerlinClash 补丁　%s\n' "$*"; }
# 软件中心把返回码 1 视为新装失败并删除已安装标记，升级拒绝或回滚使用 2
fail() { patch_log "$1"; exit 2; }
digest() { md5sum "$1" | awk '{print $1}'; }

finish() {
    local rc=$? rel rollback=0
    trap - EXIT INT TERM HUP
    if [ "$rc" != 0 ]; then
        if [ "$prepared" = 1 ] && [ -s "$WORK/written" ]; then
            while IFS= read -r rel; do
                if [ -f "$WORK/old/$rel" ]; then
                    cp -p "$WORK/old/$rel" "$KS/$rel.mc-new.$$" &&
                        mv -f "$KS/$rel.mc-new.$$" "$KS/$rel" || rollback=1
                else
                    rm -f "$KS/$rel" || rollback=1
                fi
            done < "$WORK/written"
            dbus set "merlinclash_version=$previous.A64" || rollback=1
            [ "$rollback" = 1 ] || patch_log "已恢复更新前的文件和插件版本"
        fi
        # 即使尚未写入文件，外层安装器也已经清除了软件中心版本号
        if [ -n "$previous" ] && [ -z "$registered" -o "$prepared" = 1 ]; then
            dbus set "softcenter_module_merlinclash_version=${registered:-$previous}" || rollback=1
        fi
        rc=2
    fi
    if [ "$prepared" = 1 ]; then
        if [ -f "$WORK/plan" ]; then
            while IFS= read -r rel; do rm -f "$KS/$rel.mc-new.$$"; done < "$WORK/plan"
        fi
        if [ "$rollback" = 0 ]; then rm -rf "$WORK"; else patch_log "恢复未完成，备份保留在 $WORK"; fi
    fi
    if [ "$locked" = 1 ]; then rmdir /tmp/mc-install.lock; fi
    exit "$rc"
}

stage() {
    local rel="$1" src="$2" dst="$KS/$1"
    [ -f "$src" ] && [ ! -L "$src" ] && [ ! -L "$dst" ] || return 1
    if [ -e "$dst" ]; then
        [ -f "$dst" ] && mkdir -p "$WORK/old/${rel%/*}" &&
            cp -p "$dst" "$WORK/old/$rel" && cmp -s "$dst" "$WORK/old/$rel" || return 1
    fi
    printf '%s\n' "$rel" >> "$WORK/plan" || return 1
    cp -p "$src" "$dst.mc-new.$$" && cmp -s "$src" "$dst.mc-new.$$"
}

trap finish EXIT
trap 'exit 2' INT TERM HUP
patch_log "正在核对已安装版本与补丁文件"
registered=$(dbus get softcenter_module_merlinclash_version)
installed=$(dbus get merlinclash_version)
disk=$(cat "$KS/merlinclash/version" 2>/dev/null)
[ "$(dbus get softcenter_module_merlinclash_install)" = 1 ] || fail "未检测到已安装插件，请使用完整包"
if printf '%s\n' "$installed" | grep -Eq '^[0-9]+[.][0-9]+[.][0-9]+[.]A64$'; then
    previous=${installed%.A64}
elif printf '%s\n' "$disk" | grep -Eq '^[0-9]+[.][0-9]+[.][0-9]+$'; then
    previous=$disk
fi
[ "$(uname -m)" = aarch64 ] && [ -n "$previous" ] && [ "$installed" = "$disk.A64" ] &&
    [ "${registered:-$disk}" = "$disk" ] || fail "架构或已安装版本信息不一致，请使用完整包"
mkdir -m 700 /tmp/mc-install.lock || fail "存在其他安装任务"
locked=1
mkdir -m 700 "$WORK" || fail "无法建立补丁备份"
prepared=1
[ ! -d /tmp/merlinclash.apply ] || fail "正在应用配置，请稍后重试"
from=$(cat "$DIR/base") || fail "缺少基础版本"
to=$(cat "$DIR/version") || fail "缺少目标版本"
printf '%s\n' "$from" "$to" | awk -F. '
    !/^[0-9]+[.][0-9]+[.][0-9]+$/ {exit 1}
    NR==1 {a=$1; b=$2; c=$3}
    NR==2 && ($1<a || ($1==a && ($2<b || ($2==b && $3<=c)))) {exit 1}
    END {if(NR!=2) exit 1}
' || fail "补丁版本范围无效"
[ "$disk" = "$from" ] || [ "$disk" = "$to" ] || fail "当前版本 $disk，仅支持 $from → $to"
[ -s "$DIR/files" ] && [ -s "$DIR/scripts.list" ] || fail "补丁清单不完整"
while read -r before after rel; do
    case "$rel" in
        *..*|*[!a-zA-Z0-9._/-]*) fail "文件路径无效" ;;
        merlinclash/bin/mc-helper) src="$DIR/bin64/mc-helper" ;;
        webs/Module_merlinclash.asp|res/merlinclash*.js|res/merlinclash*.css|res/mc-menu.js|scripts/clash_editor.sh|scripts/clash_maintenance.sh|scripts/clash_proc_status.sh|scripts/clash_selfcheck.sh|scripts/clash_traffic.sh) src="$DIR/$rel" ;;
        *) fail "不允许更新 $rel" ;;
    esac
    [ -f "$src" ] && [ ! -L "$src" ] && [ -n "$after" ] && [ "$(digest "$src")" = "$after" ] || fail "补丁内容不完整 $rel"
    if [ "$disk" = "$to" ]; then
        cmp -s "$KS/$rel" "$src" || fail "已安装 $to，但文件不一致，请使用完整包 $rel"
        continue
    fi
    if [ "$before" = absent ]; then
        [ ! -e "$KS/$rel" ] || fail "已有同名文件 $rel"
    else
        [ "$(digest "$KS/$rel")" = "$before" ] || fail "本地文件已变化，请使用完整包 $rel"
    fi
    case "$rel" in
        scripts/*) [ -x "$src" ] && sh -n "$src" || fail "脚本检查失败 $rel" ;;
        merlinclash/bin/mc-helper) "$src" version >/dev/null || fail "辅助程序检查失败" ;;
    esac
    stage "$rel" "$src" || fail "无法备份或暂存 $rel"
done < "$DIR/files"
if [ "$disk" = "$to" ]; then
    dbus set "softcenter_module_merlinclash_version=$disk" &&
        [ "$(dbus get softcenter_module_merlinclash_version)" = "$disk" ] || fail "软件中心版本恢复失败"
    patch_log "已安装 $to，补丁文件校验通过，无需重复安装"
    exit 0
fi
stage merlinclash/conf/scripts.list "$DIR/scripts.list" && stage merlinclash/version "$DIR/version" ||
    fail "无法暂存版本信息"
while IFS= read -r rel; do
    printf '%s\n' "$rel" >> "$WORK/written" && mv -f "$KS/$rel.mc-new.$$" "$KS/$rel" || fail "文件更新失败 $rel"
done < "$WORK/plan"
dbus set "merlinclash_version=$to.A64" && dbus set "softcenter_module_merlinclash_version=$to" &&
    [ "$(dbus get merlinclash_version)" = "$to.A64" ] && [ "$(dbus get softcenter_module_merlinclash_version)" = "$to" ] ||
    fail "软件中心版本登记失败"
patch_log "$from → $to 完成，核心未重启，请刷新管理页面"
exit 0
