#!/bin/sh

export KSROOT=/koolshare
source $KSROOT/scripts/base.sh
source /koolshare/scripts/clash_base.sh
. /koolshare/scripts/clash_ipsec.sh
. /koolshare/scripts/clash_network.sh
. /koolshare/scripts/clash_profile.sh
. /koolshare/scripts/clash_selfcheck.sh
eval $(dbus export merlinclash_)
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
ipv6_flag="0"
LINUX_VER=$(uname -r|awk -F"." '{print $1$2}')

ipv6_mode(){
	[ -n "$(ip addr | grep -w inet6 | awk '{print $2}')" ] && echo true || echo false
}

mcipv6=$(get merlinclash_ipt_ipv6_sw)
mcv=$(get merlinclash_binary_ver)
mtm=$(get merlinclash_ipt_tproxy_type)

dgc=$(get merlinclash_ipt_proxyrouter_sw)
echo_version() {
	if [ "$mcipv6" == "1" ] && [ $(ipv6_mode) == "true" ]; then
			ipv6_flag="1"
	fi
	echo_date
	SOFVERSION=$(cat /koolshare/merlinclash/version)


	echo ① 程序版本（插件版本：${SOFVERSION}）：
	echo -----------------------------------------------------------
	echo "程序			版本		备注"
	echo "内核		$mcv"
	echo -----------------------------------------------------------
}

check_status() {
	#echo
	pid_clash=$(pidof clash)
    watchdog=$(perpls | grep clash | grep -Eo "uptime.+-s\ " | awk -F" |:|/" '{print $3}')
	echo_version
	echo
	echo ② 检测当前相关进程工作状态：（你正在使用clash）
	echo -----------------------------------------------------------
	echo "程序		状态	PID"
	[ -n "$pid_clash" ] && echo "内核		工作中	pid：$pid_clash" || echo "内核		未运行"
	[ -n "$watchdog" ] && echo "进程守护		工作中	" || echo "进程守护		未运行"
	echo -----------------------------------------------------------
	echo
	echo ③ 检测iptables工作状态：
	echo ------------------------------------------------------ nat表 PREROUTING 链 ---------------------------------------------------------
	iptables -nvL PREROUTING -t nat --line-number
	echo ------------------------------------------------------- nat表 OUTPUT 链 ------------------------------------------------------------
	iptables -nvL OUTPUT -t nat --line-number
	echo
	echo ---------------------------------------------------------- MerlinClash -------------------------------------------------------------
	echo
	[ "$mtm" == "closed" ] || [ "$mtm" == "udp" ] && echo ------------------------------------------------------ nat表 merlinclash 链 ---------------------------------------------------------
	[ "$mtm" == "closed" ] || [ "$mtm" == "udp" ] && iptables -nvL merlinclash -t nat --line-number
	[ "$mtm" == "closed" ] || [ "$mtm" == "udp" ] && echo ----------------------------------------------------- nat表 merlinclash_NOR 链 --------------------------------------------------------
	[ "$mtm" == "closed" ] || [ "$mtm" == "udp" ] && iptables -nvL merlinclash_NOR -t nat --line-number
	[ "$mtm" == "closed" ] || [ "$mtm" == "udp" ] && echo ----------------------------------------------------- nat表 merlinclash_CHN 链 --------------------------------------------------------
	[ "$mtm" == "closed" ] || [ "$mtm" == "udp" ] && iptables -nvL merlinclash_CHN -t nat --line-number
	[ "$mtm" == "closed" ] || [ "$mtm" == "udp" ] && echo ----------------------------------------------------- nat表 merlinclash_EXT 链 --------------------------------------------------------
	[ "$mtm" == "closed" ] || [ "$mtm" == "udp" ] && iptables -nvL merlinclash_EXT -t nat --line-number
	[ "$dgc" == "1" ] && echo ----------------------------------------------------- nat表 merlinclash_OUTPUT 链 --------------------------------------------------------
	[ "$dgc" == "1" ] && iptables -nvL merlinclash_OUTPUT -t nat --line-number
	[ "$mtm" != "closed" ] && echo ------------------------------------------------------ mangle表 PREROUTING 链 ---------------------------------------------------------
	[ "$mtm" != "closed" ] && iptables -nvL PREROUTING -t mangle --line-number
	[ "$mtm" != "closed" ] && echo -------------------------------------------------------- mangle表 OUTPUT 链 -----------------------------------------------------------
	[ "$mtm" != "closed" ] && iptables -nvL OUTPUT -t mangle --line-number
	[ "$mtm" != "closed" ] && echo ------------------------------------------------------ mangle表 merlinclash 链 ---------------------------------------------------------
	[ "$mtm" != "closed" ] && iptables -nvL merlinclash -t mangle --line-number
	[ "$mtm" != "closed" ] && echo ----------------------------------------------------- mangle表 merlinclash_PREROUTING 链 --------------------------------------------------------
	[ "$mtm" != "closed" ] && iptables -nvL merlinclash_PREROUTING -t mangle --line-number
	[ "$mtm" != "closed" ] && echo ----------------------------------------------------- mangle表 merlinclash_divert 链 --------------------------------------------------------
	[ "$mtm" != "closed" ] && iptables -nvL merlinclash_divert -t mangle --line-number
	[ "$mtm" != "closed" ] && [ "$dgc" == "1" ] && echo ----------------------------------------------------- mangle表 merlinclash_OUTPUT 链 --------------------------------------------------------
	[ "$mtm" != "closed" ] && [ "$dgc" == "1" ] && iptables -nvL merlinclash_OUTPUT -t mangle --line-number
	[ "$ipv6_flag" == "1" ] || ([ $(ipv6_mode) == "true" ] && [ "${LINUX_VER}" -ge "41" ]) && echo ---------------------------------------------------------- MerlinClash-ipv6 -------------------------------------------------------------
	[ "$ipv6_flag" == "1" ] || ([ $(ipv6_mode) == "true" ] && [ "${LINUX_VER}" -ge "41" ]) && echo ------------------------------------------------------ ipv6-mangle表 PREROUTING 链 ---------------------------------------------------------
	[ "$ipv6_flag" == "1" ] || ([ $(ipv6_mode) == "true" ] && [ "${LINUX_VER}" -ge "41" ]) && ip6tables -nvL PREROUTING -t mangle --line-number
	[ "$ipv6_flag" == "1" ] || ([ $(ipv6_mode) == "true" ] && [ "${LINUX_VER}" -ge "41" ]) && echo -------------------------------------------------------- ipv6-mangle表 OUTPUT 链 -----------------------------------------------------------
	[ "$ipv6_flag" == "1" ] || ([ $(ipv6_mode) == "true" ] && [ "${LINUX_VER}" -ge "41" ])  && ip6tables -nvL OUTPUT -t mangle --line-number
	[ "$ipv6_flag" == "1" ] && echo ------------------------------------------------------ ipv6-mangle表 merlinclash 链 ---------------------------------------------------------
	[ "$ipv6_flag" == "1" ] && ip6tables -nvL merlinclash -t mangle --line-number
	[ "$ipv6_flag" == "1" ] && echo ----------------------------------------------------- ipv6-mangle表 merlinclash_PREROUTING 链 --------------------------------------------------------
	[ "$ipv6_flag" == "1" ] && ip6tables -nvL merlinclash_PREROUTING -t mangle --line-number
	[ "$ipv6_flag" == "1" ] && [ "$dgc" == "1" ] && echo ----------------------------------------------------- ipv6-mangle表 merlinclash_OUTPUT 链 --------------------------------------------------------
	[ "$ipv6_flag" == "1" ] && [ "$dgc" == "1" ] && ip6tables -nvL merlinclash_OUTPUT -t mangle --line-number
	echo -----------------------------------------------------------------------------------------------------------------------------------
	echo
}

network_snapshot() {
    local pool table name
    echo "网络诊断  $(date '+%Y-%m-%d %H:%M:%S')"
    echo "当前配置  ${mc_active_name:-未记录}    代理模式  $mtm"
    echo "核心 PID  $(pidof clash || echo 未运行)    dnsmasq PID  $(pidof dnsmasq || echo 未运行)"
    echo
    echo "[DNS 与端口监听]"
    netstat -lnptu 2>/dev/null | awk '/clash|dnsmasq/ {print $1, $4, $NF}'
    grep -E '^(no-resolv|server=127\.0\.0\.1#|listen-address=|interface=)' /etc/dnsmasq.conf 2>/dev/null | head -n 20
    echo
    echo "[策略路由]"
    for table in -4 -6; do
        echo "$table"
        ip "$table" rule show 2>/dev/null | head -n 40
        ip "$table" route show table 233 2>/dev/null
    done
    echo
    echo "[访问控制与大陆绕行]"
    for name in lan_ip_whitelist lan_ip_blacklist lan_mac_whitelist lan_mac_blacklist china_ip_route; do
        ipset list "$name" -t 2>/dev/null | awk '/^(Name:|Number of entries:)/'
    done
    echo
    echo "[IPsec]"
    pool=$(mc_ipsec_subnets)
    printf '客户端地址池  %s\n' "${pool:-未识别}"
    ip xfrm policy 2>/dev/null | awk '/^src / || /dir in/ { print }' | head -n 24
    for table in filter:MC_IPSEC_IN nat:MC_IPSEC_DNS mangle:MC_IPSEC_PRE; do
        iptables -t "${table%:*}" -nvL "${table#*:}" 2>/dev/null || echo "${table#*:} 未加载"
    done
    echo
    echo "[计划任务]"
    cru l 2>/dev/null | awk '/clash_subscribe.sh|clash_restart_update.sh/ { print $1,$2,$3,$4,$5,($0 ~ /clash_subscribe/ ? "订阅更新" : "核心重启") }'
    echo
}

report=/tmp/upload/clash_proc_status.txt
{
    mc_selfcheck
    echo
    network_snapshot
    if [ "$merlinclash_enable" = 1 ]; then
        check_status
    else
        echo "插件尚未启用"
    fi
} > "$report.$$" 2>&1
mv -f "$report.$$" "$report" && http_response "$1"
