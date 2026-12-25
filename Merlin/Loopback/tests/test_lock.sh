#!/bin/sh
# 在独立的 Linux BusyBox 环境执行，不接触主机服务和防火墙
set -eu
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export TEST_ROOT="$root"
service="$root/service"
source_file="$(dirname "$0")/../loopback/scripts/loopback_service.sh"
sed '/^action=/,$d; s/sleep 8 /sleep 1 /' "$source_file" > "$service"
cat >> "$service" <<'MOCK'
PATH=$TEST_ROOT:$PATH
LOCK=$TEST_ROOT/service.lock
STATE=$TEST_ROOT/state
dbus() { if [ "$1" = get ]; then echo 1; fi; }
start_runtime() {
    if [ -n "${BLOCK_RUN:-}" ]; then
        echo ready > "$TEST_ROOT/ready"
        read -r unused < "$TEST_ROOT/hold"
    fi
    firmware_call nvram get lan_ifname || return 1
    echo repaired >> "$TEST_ROOT/repairs"
}
stop_runtime() { echo stopped >> "$TEST_ROOT/stops"; }
MOCK
sed -n '/^action=/,$p' "$source_file" >> "$service"
cat > "$root/nvram" <<'MOCK'
#!/bin/sh
if [ "${BLOCK_READ:-}" = "$2" ]; then
    echo "$$" > "$TEST_ROOT/blocked"
    read -r unused < "$TEST_ROOT/hold"
fi
echo br0
MOCK
cat > "$root/cru" <<'MOCK'
#!/bin/sh
echo "$1 $2" >> "$TEST_ROOT/cron"
user=$(nvram get http_username)
echo "$user" >> "$TEST_ROOT/writes"
MOCK
chmod +x "$service" "$root/cru" "$root/nvram"
mkfifo "$root/hold"
"$service" boot
"$service" reconcile
"$service" reconcile
[ "$(cat "$root/cron")" = "a Loopback" ]
[ "$(wc -l < "$root/repairs")" -eq 3 ]

# 在真正持有 flock 的时候拒绝并发，持有者被强杀后立即可重新进入
BLOCK_RUN=1 "$service" reconcile &
owner=$!
for _ in 1 2 3 4 5; do
    [ ! -f "$root/ready" ] || break
    kill -0 "$owner"
    sleep 1
done
[ -f "$root/ready" ]
if "$service" restart 2>"$root/error"; then exit 1; fi
grep -q '另一个操作' "$root/error"
[ ! -e "$root/stops" ]
kill -KILL "$owner"
wait "$owner" 2>/dev/null || :
"$service" reconcile

# 复现固件 cru 等待 nvram 的现场，超时后不能写入空用户名
for field in http_username lan_ifname; do
    if BLOCK_READ="$field" "$service" boot 2>"$root/error"; then exit 1; fi
    grep -q '超时' "$root/error"
    blocked=$(cat "$root/blocked")
    [ ! -r "/proc/$blocked/stat" ] || [ "$(awk '{print $3}' "/proc/$blocked/stat")" = Z ]
    "$service" reconcile
done
[ "$(cat "$root/writes")" = "br0
br0" ]
"$service" stop
[ "$(tail -1 "$root/cron")" = "d Loopback" ]
echo "操作锁、异常退出、固件超时和定时恢复测试通过"
