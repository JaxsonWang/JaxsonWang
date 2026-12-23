#!/bin/sh
set -eu
cd "$(dirname "$0")"
version=$(cat merlinclash/version)
output="release/merlinclash-$version-arm64.tar.gz"
mkdir -p release
export COPYFILE_DISABLE=1
stage=$(mktemp -d "${TMPDIR:-/tmp}/merlinclash-build.XXXXXX")
trap 'rm -rf "$stage"; rm -f "$output.tmp"' EXIT
dest="$stage/merlinclash"
mkdir -p "$dest/bin64" "$dest/clash"

# 干净检出时只复用发布包内的第三方运行依赖，脚本和辅助程序始终从源码构建
if [ -d merlinclash/dashboard ] && [ -x merlinclash/bin64/clash ] && [ -f merlinclash/clash/Shanghai ]; then
    cp -R merlinclash/dashboard "$dest/"
    cp -p merlinclash/clash/Shanghai "$dest/clash/"
    cp -p merlinclash/bin64/clash merlinclash/bin64/jq merlinclash/bin64/yq "$dest/bin64/"
else
    base=${MC_RUNTIME_PACKAGE:-$output}
    if [ ! -f "$base" ]; then
        echo "缺少运行依赖，请用 MC_RUNTIME_PACKAGE 指定已有 ARM64 离线安装包" >&2
        exit 1
    fi
    tar -xzf "$base" -C "$stage" merlinclash/dashboard merlinclash/clash/Shanghai \
        merlinclash/bin64/clash merlinclash/bin64/jq merlinclash/bin64/yq
fi

for file in .valid version install.sh uninstall.sh conf res scripts webs yaml_basic yaml_dns; do
    cp -R "merlinclash/$file" "$dest/"
done
(
    cd helper
    CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -buildvcs=false -trimpath -ldflags="-s -w" -o "$dest/bin64/mc-helper" .
)
for script in "$dest"/*.sh "$dest"/scripts/*.sh; do
    bash -n "$script"
done
for file in bin64/clash bin64/jq bin64/yq bin64/mc-helper install.sh scripts/clash_config.sh scripts/clash_profile.sh scripts/clash_ipsec.sh scripts/clash_hot.sh; do
    test -x "$dest/$file"
done
test -s "$dest/dashboard/zashboard/index.html"
test -s "$dest/clash/Shanghai"
tar --exclude='.DS_Store' --exclude='._*' --exclude='__pycache__' --exclude='*.pyc' -czf "$output.tmp" -C "$stage" merlinclash
tar -tzf "$output.tmp" > /dev/null
mv -f "$output.tmp" "$output"
printf '%s\n' "$output"
