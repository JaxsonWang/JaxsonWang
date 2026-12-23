#!/bin/sh
# 从两份本地可信的完整包生成软件中心离线增量包，不打包用户配置或运行依赖
set -eu
cd "$(dirname "$0")"
export COPYFILE_DISABLE=1 LC_ALL=C
base=${1:?请指定旧版完整安装包}
target=${2:-release/merlinclash-$(cat merlinclash/version)-arm64.tar.gz}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/mc-patch.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
dest="$tmp/out/merlinclash"
mkdir -p "$tmp/base" "$tmp/new" "$dest/webs" "$dest/scripts"
tar -xzf "$base" -C "$tmp/base"
tar -xzf "$target" -C "$tmp/new"
old="$tmp/base/merlinclash"
new="$tmp/new/merlinclash"
from=$(cat "$old/version")
to=$(cat "$new/version")
printf '%s\n' "$from" "$to" | awk -F. '
    !/^[0-9]+[.][0-9]+[.][0-9]+$/ {exit 1}
    NR==1 {a=$1; b=$2; c=$3}
    NR==2 && ($1<a || ($1==a && ($2<b || ($2==b && $3<=c)))) {exit 1}
    END {if(NR!=2) exit 1}
' || { echo "需要两个递增的正式版本" >&2; exit 1; }
cp patch/install.sh "$new/.valid" "$new/version" "$dest/"
cp "$old/version" "$dest/base"
# 离线安装器在运行 install.sh 前检查标准入口，纯资源补丁也要包含它们
cp -p "$new/webs/Module_merlinclash.asp" "$dest/webs/"
cp -p "$new/scripts/clash_editor.sh" "$dest/scripts/"
digest() { md5sum "$1" | awk '{print $1}'; }
(cd "$old" && find . -type f) > "$tmp/files"
(cd "$new" && find . -type f) >> "$tmp/files"
sort -u "$tmp/files" > "$tmp/sorted"
while IFS= read -r entry; do
    file=${entry#./}
    if cmp -s "$old/$file" "$new/$file"; then continue; fi
    [ -f "$new/$file" ] || { echo "删除文件需要完整升级 $file" >&2; exit 1; }
    case "$file" in
        version) continue ;;
        bin64/mc-helper) rel=merlinclash/bin/mc-helper ;;
        res/merlinclash*.js|res/merlinclash*.css|res/mc-menu.js|webs/Module_merlinclash.asp|scripts/clash_editor.sh|scripts/clash_maintenance.sh|scripts/clash_proc_status.sh|scripts/clash_selfcheck.sh|scripts/clash_traffic.sh) rel="$file" ;;
        *) echo "包含启动逻辑或其他非补丁文件，请使用完整升级 $file" >&2; exit 1 ;;
    esac
    before=absent
    if [ -f "$old/$file" ]; then before=$(digest "$old/$file"); fi
    mkdir -p "$dest/${file%/*}"
    cp -p "$new/$file" "$dest/$file"
    printf '%s %s %s\n' "$before" "$(digest "$new/$file")" "$rel" >> "$dest/files"
done < "$tmp/sorted"
test -s "$dest/files"
(cd "$new/scripts" && printf '%s\n' clash_*.sh) > "$dest/scripts.list"
output="release/merlinclash-patch-$from-to-$to-arm64.tar.gz"
tar -czf "$tmp/patch.tar.gz" -C "$tmp/out" merlinclash
# 检查打包后的真实路径，防止源目录正确而归档多嵌套一层
tar -tzf "$tmp/patch.tar.gz" > "$tmp/entries"
for entry in install.sh .valid webs/Module_merlinclash.asp scripts/clash_editor.sh; do
    grep -Fxq "merlinclash/$entry" "$tmp/entries" || exit 1
done
mv "$tmp/patch.tar.gz" "$output"
echo "$output"
