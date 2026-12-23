#!/bin/sh

source /koolshare/scripts/base.sh
source /koolshare/scripts/clash_base.sh
. /koolshare/scripts/clash_profile.sh
. /koolshare/scripts/clash_ipsec.sh
. /koolshare/scripts/clash_network.sh
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
alias echo_date2='echo 【$(date +%Y年%m月%d日\ %X)】'
LOG_FILE=/tmp/upload/merlinclash_log.txt
LINUX_VER=$(uname -r|awk -F"." '{print $1$2}')
eval "$(dbus export merlinclash_)"
mkdir -p /tmp/upload

#内核进程启动成功检测标志
clash_process_started="0"
#ipv6代理标志
ipv6_flag="0"
# 路由标记值
mcrm="256"
### 全局变量赋值
yamlname=${merlinclash_set_yamlsel_start}
mcenable=${merlinclash_enable}
dnshijacksel=${merlinclash_dns_dnshijack_sw}
dfib=${merlinclash_dns_fakeip_server}
cusruleplan=${merlinclash_acl_plan}
retryTimes=${merlinclash_set_logcheck_val}
tproxymode=${merlinclash_ipt_tproxy_type}
cirswitch=${merlinclash_set_chnroute_sw}
ipv6switch=${merlinclash_ipt_ipv6_sw}
dnsplan=${merlinclash_dns_type}
dnsgoclash=${merlinclash_ipt_proxyrouter_sw}
dnsinclash=${merlinclash_dns_proxydns_sw}

#配置文件路径
yamlpath=/koolshare/merlinclash/yaml_use/$yamlname.yaml

#IP获取
ISP_DNS1=$(nvram get wan0_dns | sed 's/ /\n/g' | grep -v 0.0.0.0 | grep -v 127.0.0.1 | sed -n 1p)
ISP_DNS2=$(nvram get wan0_dns | sed 's/ /\n/g' | grep -v 0.0.0.0 | grep -v 127.0.0.1 | sed -n 2p)
DHCP_DNS1=$(nvram get dhcp_dns1_x | sed 's/ /\n/g' | grep -v 0.0.0.0 | grep -v 127.0.0.1 | sed -n 1p)
IFIP_DNS1=$(echo $ISP_DNS1 | grep -E "([0-9]{1,3}[\.]){3}[0-9]{1,3}|:")
IFIP_DNS2=$(echo $ISP_DNS2 | grep -E "([0-9]{1,3}[\.]){3}[0-9]{1,3}|:")
IFIP_DHCPDNS1=$(echo $DHCP_DNS1 | grep -E "([0-9]{1,3}[\.]){3}[0-9]{1,3}|:")
lan_ipaddr=$(nvram get lan_ipaddr)
wan_ipaddr=$(nvram get wan0_ipaddr)
#取公网接口-
ip_prefix_hex=$(nvram get lan_ipaddr | awk -F "." '{printf ("0x%02x", $1)} {printf ("%02x", $2)} {printf ("%02x", $3)} {printf ("00/0xffffff00\n")}')
opvpn_prefix_hex=$(nvram get vpn_server_local | awk -F "." '{printf ("0x%02x", $1)} {printf ("%02x", $2)} {printf ("%02x", $3)} {printf ("00/0xffffff00\n")}')
pptpvpn_prefix_hex=$(nvram get pptpd_clients | awk -F "." '{printf ("0x%02x", $1)} {printf ("%02x", $2)} {printf ("%02x", $3)} {printf ("00/0xffffff00\n")}')
ipsec_subnets=$(mc_ipsec_subnets)

mkdir -p /tmp/upload


ipv6_mode(){
	[ -n "$(ip addr | grep -w inet6 | awk '{print $2}')" ] && echo true || echo false
}

get_wan0_cidr() {
	local netmask=$(nvram get wan0_netmask)
	local x=${netmask##*255.}
	set -- 0^^^128^192^224^240^248^252^254^ $(((${#netmask} - ${#x}) * 2)) ${x%%.*}
	x=${1%%$3*}
	suffix=$(($2 + (${#x} / 4)))
	prefix=$(nvram get wan0_ipaddr)
	if [ -n "$prefix" -a -n "$netmask" ]; then
		echo $prefix/$suffix
	else
		echo ""
	fi
}

restart_dnsmasq() {
    local mode=off
    if [ "$clash_process_started" = 1 ] && [ "$merlinclash_ipt_closeproxy_sw" != 1 ] && [ -n "$mc_dns_port" ]; then
        mode=on
    fi
    if [ "$mode" = off ]; then
        mc_router_dns off || return 1
        if [ "$(readlink /jffs/scripts/dnsmasq.postconf)" != "$MC/conf/dnsmasq.postconf" ] &&
           [ "$(readlink /jffs/scripts/dnsmasq-sdn.postconf)" != "$MC/conf/dnsmasq.postconf" ]; then return 0; fi
    fi
    if ! mc_dns_hooks "$mode"; then
        echo_date "无法切换 DNS 钩子，已保留原文件" >> "$LOG_FILE"
        mc_dns_hooks off
        return 1
    fi
    service restart_dnsmasq >/dev/null 2>&1 || return 1
    local retry=40
    until pidof dnsmasq >/dev/null; do
        retry=$((retry-1))
        [ "$retry" -gt 0 ] || { echo_date "dnsmasq 未就绪" >> "$LOG_FILE"; return 1; }
        mc_wait_us 250000
    done
    if [ "$mode" = on ]; then mc_router_dns on; fi
}

### ipset处理
creat_ipset() {
	#创建直连名单
    mc_try_module xt_set
    mc_try_module ip_set_bitmap_port ipset/
	[ -n "$IFIP_DNS1" ] && ISP_DNS_a="$ISP_DNS1" || ISP_DNS_a=""
	[ -n "$IFIP_DNS2" ] && ISP_DNS_b="$ISP_DNS2" || ISP_DNS_b=""
	[ -n "$IFIP_DHCPDNS1" ] && ISP_DNS_c="$DHCP_DNS1" || ISP_DNS_c=""
	echo_date "创建内网绕行ipset规则集" >> $LOG_FILE
	ipset -! create direct_list nethash && ipset flush direct_list
	ip_lan="0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16 224.0.0.0/4 240.0.0.0/4 255.255.255.255 $ISP_DNS_a $ISP_DNS_b $ISP_DNS_c $(get_wan0_cidr)"
	for ip in $ip_lan; do
		ipset -! add direct_list $ip >/dev/null 2>&1
	done
	if [ $(ipv6_mode) == "true" ]; then
		echo_date "创建内网绕行ipv6-ipset规则集" >> $LOG_FILE
		ipset -! create direct_list6 nethash family inet6 && ipset flush direct_list6
		ip6_lan="::/128 ::1/128 ::ffff:0:0/96 64:ff9b::/96 100::/64 2001::/32 2001:20::/28 2001:db8::/32 2002::/16 fc00::/7 fe80::/10 ff00::/8"
		for ip6 in $ip6_lan; do
			ipset -! add direct_list6 $ip6 >/dev/null 2>&1
		done
		for a in $(ip addr | grep -w inet6 | awk '{print $2}') ; do
			ipset -! add direct_list6 $a >/dev/null 2>&1
		done
		fake_ip_range6=$(yq eval '.dns.fake-ip-range6' "$yamlpath")
		ipset -! add direct_list6 $fake_ip_range6 nomatch >/dev/null 2>&1
	fi
	#
	echo_date "创建clash相关ipset规则集" >> $LOG_FILE
	ipset -! create ipset_proxy nethash
	ipset -! create ipset_proxy6 hash:net family inet6
	ipset -! create ipset_proxyarround nethash
	ipset -! create ipset_proxyarround6 hash:net family inet6

	if [ ! -f "/koolshare/res/china_ip_route.ipset" ]; then
		echo_date "创建大陆IP绕行ipset规则集" >> $LOG_FILE
		cp /koolshare/merlinclash/yaml_basic/ChinaIP.yaml /tmp/china_ip_route.list 2>/dev/null
		sed -i "s/'//g" /tmp/china_ip_route.list 2>/dev/null
		sed -i "s/^ \{0,\}- //g" /tmp/china_ip_route.list 2>/dev/null
		sed -i '/payload:/d' /tmp/china_ip_route.list 2>/dev/null
		sed -i '/^ \{0,\}#/d' /tmp/china_ip_route.list 2>/dev/null
		echo "create china_ip_route hash:net family inet hashsize 1024 maxelem 65536" >/koolshare/res/china_ip_route.ipset
		awk '!/^$/&&!/^#/{printf("add china_ip_route %s'" "'\n",$0)}' /tmp/china_ip_route.list >>/koolshare/res/china_ip_route.ipset
		rm -rf /tmp/china_ip_route.list 2>/dev/null
	fi
	ipset -! flush china_ip_route 2>/dev/null
	ipset -! restore </koolshare/res/china_ip_route.ipset 2>/dev/null

	if [ $(ipv6_mode) == "true" ]; then
		if [ ! -f "/koolshare/res/china_ip_route6.ipset" ]; then
			echo_date "创建大陆IP绕行ipv6-ipset规则集" >> $LOG_FILE
			cp /koolshare/merlinclash/yaml_basic/ChinaIPv6.yaml /tmp/china_ip_route6.list 2>/dev/null
			sed -i "s/'//g" /tmp/china_ip_route6.list 2>/dev/null
			sed -i "s/^ \{0,\}- //g" /tmp/china_ip_route6.list 2>/dev/null
			sed -i '/payload:/d' /tmp/china_ip_route6.list 2>/dev/null
			sed -i '/^ \{0,\}#/d' /tmp/china_ip_route6.list 2>/dev/null
			echo "create china_ip_route6 hash:net family inet6" >/koolshare/res/china_ip_route6.ipset
			awk '!/^$/&&!/^#/{printf("add china_ip_route6 %s'" "'\n",$0)}' /tmp/china_ip_route6.list >>/koolshare/res/china_ip_route6.ipset
			rm -rf /tmp/china_ip_route6.list 2>/dev/null
		else
			ipset -! flush china_ip_route6 2>/dev/null
			ipset -! restore </koolshare/res/china_ip_route6.ipset 2>/dev/null
		fi
		ipset -! flush china_ip_route6 2>/dev/null
		ipset -! restore </koolshare/res/china_ip_route6.ipset 2>/dev/null
	fi
	if [ -f "/koolshare/merlinclash/yaml_basic/ipsetproxy.yaml" ]; then
		echo_date "开始创建强制转发规则到ipset规则集..." >> $LOG_FILE
		sh /koolshare/scripts/clash_ipsetproxy.sh 1 ipsetproxy
	fi
	if [ -f "/koolshare/merlinclash/yaml_basic/ipsetproxyarround.yaml" ]; then
		echo_date "开始创建强制绕行规则到ipset规则集..." >> $LOG_FILE
		sh /koolshare/scripts/clash_ipsetproxy.sh 1 ipsetproxyarround
	fi

}

clean_ipset(){
	rm -rf /koolshare/merlinclash/conf/ipsetproxyarround.conf >/dev/null 2>&1
	rm -rf /jffs/configs/dnsmasq.d/ipsetproxyarround.conf >/dev/null 2>&1
	rm -rf /koolshare/merlinclash/conf/ipsetproxy.conf >/dev/null 2>&1
	rm -rf /jffs/configs/dnsmasq.d/ipsetproxy.conf >/dev/null 2>&1
}

### 启动准备
check_ss(){
	local ss_open=$(dbus get ss_basic_enable)

	if [ "${ss_open}" == "1" ]; then
        echo_date "检测到【科学上网】插件运行中，请先关闭该插件，再运行MerlinClash！" >> $LOG_FILE
		echo_date "...MerlinClash！退出中..." >> $LOG_FILE
		close_in_five
    else
	    echo_date "没有检测到冲突插件，准备开启MerlinClash！" >> $LOG_FILE
	fi
}

check_core(){
    #更新内核版本号
    local ret=$(env -i PATH=${PATH} /koolshare/bin/clash -v 2>/dev/null | head -n 1)
	local clashTmpV1=$(echo "$ret" | cut -d " " -f2)
	local clashTmpV2=$(echo "$ret" | cut -d " " -f3)
	if [ "$clashTmpV1" = "Meta" ]; then
		merlinclash_binary_ver_tmp="Mihomo $clashTmpV2";
	else
		merlinclash_binary_ver_tmp=$clashTmpV1
	fi

	if [ -n "$merlinclash_binary_ver_tmp" ]; then
		mcv="$merlinclash_binary_ver_tmp"
	else
		mcv="null"
	fi
	dbus set merlinclash_binary_ver="$mcv"

}

clear_lan_dns() {
	# 检测是否在lan设置中是否自定义过dns,如果有给干掉
	if [ "${merlinclash_dns_cleardns_sw}" == "1" ]; then
		echo_date "清除路由自定义DNS" >> $LOG_FILE
		if [ -n "$(nvram get dhcp_dns1_x)" ]; then
			nvram unset dhcp_dns1_x
			nvram commit
		fi
		if [ -n "$(nvram get dhcp_dns2_x)" ]; then
			nvram unset dhcp_dns2_x
			nvram commit
		fi
	fi
}

#端口取值
get_ports(){
	httpport=$(yq eval ".port" "$yamlpath" 2>/dev/null)
	socksport=$(yq eval ".socks-port" "$yamlpath" 2>/dev/null)
	mixport=$(yq eval ".mixed-port" "$yamlpath" 2>/dev/null)
	proxy_port=$(yq eval ".redir-port" "$yamlpath" 2>/dev/null)
	tproxy_port=$(yq eval ".tproxy-port" "$yamlpath" 2>/dev/null)
	ecport=$(yq eval '.external-controller | split(":") | .[-1]' "$yamlpath" 2>/dev/null)
    if [ -f "$MC/yaml_bak/$yamlname.local" ]; then
        if [ "$proxy_port" = null ] || [ "$proxy_port" = 0 ]; then
            proxy_port=$(yq eval '.listeners[] | select(.name == "merlinclash-redir") | .port' "$yamlpath")
        fi
        mcrm=$(yq eval '.routing-mark // 256' "$yamlpath")
    fi
    dnsplan=rh
    [ "$(yq eval '.dns.enhanced-mode' "$yamlpath")" != fake-ip ] || dnsplan=fi
    mc_dns_endpoint "$yamlpath" || mc_dns_port=
    [ -n "$mc_dns_port" ] || dnshijacksel=0
}

### 启动
set_sys() {
	# set_ulimit
	ulimit -n 16384
	echo 1 >/proc/sys/vm/overcommit_memory
	if [ -z "$(pidof jitterentropy-rngd)" -a -z "$(pidof haveged)" -a -f "/koolshare/bin/haveged" ];then
		echo_date "启动haveged，为系统提供更多的可用熵！" >> $LOG_FILE
		haveged -w 1024 >/dev/null 2>&1
	fi
}

fixTimeZone() {
	# 修复日志显示时区问题
    [ -f "/etc/TZ" ] && grep -q "GMT-8" /etc/TZ 2>/dev/null &&
    [ ! -e "/etc/localtime" ] && [ -f "/koolshare/merlinclash/Shanghai" ] &&
    ln -sf /koolshare/merlinclash/Shanghai /etc/localtime
}

startClashNormalOrPerp(){
    local clashRunLog="/tmp/clash_run.log"
    local watchdog=${merlinclash_set_watchdog_sw}
    if [ "$watchdog" = "1" ];then
        echo_date "检测到开启进程守护，开启进程实时守护..." >> $LOG_FILE
		mkdir -p /koolshare/perp/clash
		cat >/koolshare/perp/clash/rc.main <<-EOF
			#!/bin/sh
			source /koolshare/scripts/base.sh
			if test \${1} = 'start' ; then
				exec >$clashRunLog 2>&1
				exec /koolshare/bin/clash -d /koolshare/merlinclash/ -f "$yamlpath"
			fi
			exit 0

		EOF
		chmod +x /koolshare/perp/clash/rc.main
		chmod +t /koolshare/perp/clash/
		sync
		perpctl A clash >/dev/null 2>&1
		perpctl u clash >/dev/null 2>&1
    else
        /koolshare/bin/clash -d /koolshare/merlinclash/ -f $yamlpath 1>$clashRunLog  2>&1 &
    fi
}

start_clash(){
	echo_date "使用【$yamlname】 配置文件" >> $LOG_FILE
	rm -rf "/tmp/upload/view.txt"

	echo_date "启动Clash程序" >> $LOG_FILE

	# 启动之前检查下是否需要修复时区
	fixTimeZone
	# 启动clash，看看是不是需要用Perp守护进程
	startClashNormalOrPerp


	if [ ! $retryTimes ] || [ $retryTimes -lt 20 ];then
		retryTimes=40
		dbus set merlinclash_set_logcheck_val=40
	fi

	echo_date "启动Clash程序完毕，Clash启动日志位置：/tmp/clash_run.log" >> $LOG_FILE
	echo_date "正在检查Clash进程启动是否报错，请稍候！" >> $LOG_FILE
	echo_date "尝试重试检查日志次数：$retryTimes 次"  >> $LOG_FILE

	until mc_core_ready; do
		if [ "$retryTimes" -lt 1 ]; then
            echo_date "Clash 进程启动失败！请检查配置文件是否存在问题，即将退出" >> $LOG_FILE
            echo_date "失败原因：" >> $LOG_FILE
            error1=$(cat /tmp/clash_run.log | grep -oE "Parse config error.*")
            error2=$(cat /tmp/clash_run.log | grep -oE "clashconfig.sh.*")
            error3=$(cat /tmp/clash_run.log | grep -oE "illegal instruction.*")
            error4=$(cat /tmp/clash_run.log | grep -n "level=error" | head -1 | grep -oE "msg=.*")
            if [ -n "$error1" ]; then
                echo_date $error1 >> $LOG_FILE
            elif [ -n "$error2" ]; then
                echo_date $error2 >> $LOG_FILE
            elif [ -n "$error3" ]; then
                echo_date $error3 >> $LOG_FILE
                echo_date "clash二进制故障，请重新上传" >> $LOG_FILE
            elif [ -n "$error4" ]; then
                echo_date $error4 >> $LOG_FILE
            fi
            dbus set merlinclash_binary_startime=""
            close_in_five
			return
		fi
		retryTimes=$(($retryTimes - 1))
		mc_wait_us 300000
	done

	mc_wait_us 300000
	echo_date "Clash 进程启动成功！(PID: $(pidof clash))" >> $LOG_FILE
	a_tmp=$(echo_date2)
	dbus set merlinclash_binary_startime=$a_tmp
	clash_process_started="1"
}

### nat加载
load_nat() {
	nat_ready=$(iptables -t nat -L PREROUTING -v -n --line-numbers | grep -v PREROUTING | grep -v destination)
	i=120
	until [ -n "$nat_ready" ]; do
		i=$(($i - 1))
		if [ "$i" -lt 1 ]; then
			echo_date "【错误】加载nat规则失败! 注意：路由AP模式下不能使用透明代理" >> $LOG_FILE
			close_in_five
		fi
		sleep 1s
		nat_ready=$(iptables -t nat -L PREROUTING -v -n --line-numbers | grep -v PREROUTING | grep -v destination)
	done
	echo_date "加载nat规则!" >> $LOG_FILE
	sleep 1s
    if ! apply_nat_rules; then
        echo_date "透明代理规则加载失败，停止接管并恢复路由器 DNS" >> "$LOG_FILE"
        stop_config
        return 1
    fi
    if [ "$mc_acl_error" = 1 ] || ! mc_forwarding_ready; then
        echo_date "设备转发规则不完整，停止接管并恢复路由器 DNS" >> "$LOG_FILE"
        stop_config
        return 1
    fi
}

#设备绕行
get_method_name(){
	case "$1" in
	1)
		echo "IP + MAC匹配"
		;;
	2)
		echo "仅IP匹配"
		;;
	3)
		echo "仅MAC匹配"
		;;
	esac
}

get_mode_name() {
	case "$1" in
	0)
		echo "不通过代理"
		;;
	1)
		echo "通过clash"
		;;
	esac
}

factor() {
	if [ -z "$1" ] || [ -z "$2" ]; then
		echo ""
	else
		echo "$2 $1"
	fi
}

get_jump_mode() {
	case "$1" in
	0)
		echo "j"
		;;
	*)
		echo "g"
		;;
	esac
}

get_action_chain() {
	case "$1" in
	0)
		echo "RETURN"
		;;
	1)
		if [ "$cirswitch" == "1" ]; then
			echo "merlinclash_CHN"
		else
			echo "merlinclash_NOR"
		fi
		;;
	esac
}

mc_build_acl(){
	# deivce_nu 获取已存数据序号
	echo_date --------------------- 📌写入访问控制规则 --------------------- >> $LOG_FILE
    mc_try_module ip_set_hash_mac ipset/
	mnm=${merlinclash_nokpacl_method:-1}
	echo_date "已设置【$(get_method_name $mnm)】过滤" >> $LOG_FILE
	list_flag="0"
	if [ "$tproxymode" == "closed" ] || [ "$tproxymode" == "udp" ]; then
		list_flag="1" #REDIR-TCP / TPROXY-UDP
	elif [ "$tproxymode" == "tcp" ] || [ "$tproxymode" == "tcpudp" ]; then
		list_flag="2" #TPROXY-TCP / TCP&UDP
	fi
	nokpacl_nu=$(get_list merlinclash_nokpacl_ip 1 4 | grep -E "^[0-9]+$")

	echo "create macblacklist_dns hash:mac hashsize 1024 maxelem 65536" >"$mc_acl_dir"/macblacklist_dns.ipset
	echo "create macwhitelist_dns hash:mac hashsize 1024 maxelem 65536" >"$mc_acl_dir"/macwhitelist_dns.ipset
	echo "create ipblacklist_dns hash:net family inet hashsize 1024 maxelem 65536" >"$mc_acl_dir"/ipblacklist_dns.ipset
	echo "create ipwhitelist_dns hash:net family inet hashsize 1024 maxelem 65536" >"$mc_acl_dir"/ipwhitelist_dns.ipset
	if [ "$mnm" != "3" ]; then
		echo "create lan_ip_blacklist hash:net family inet hashsize 1024 maxelem 65536" >"$mc_acl_dir"/lan_ip_blacklist.ipset
		echo "create lan_ip_whitelist hash:net family inet hashsize 1024 maxelem 65536" >"$mc_acl_dir"/lan_ip_whitelist.ipset
	fi
	if [ "$mnm" != "2" ]; then
		echo "create lan_mac_blacklist hash:mac hashsize 1024 maxelem 65536" >"$mc_acl_dir"/lan_mac_blacklist.ipset
		echo "create lan_mac_whitelist hash:mac hashsize 1024 maxelem 65536" >"$mc_acl_dir"/lan_mac_whitelist.ipset
	fi
	if [ "$list_flag" == "1" ]; then
		if [ -n "$nokpacl_nu" ] || [ "$merlinclash_nokpacl_default_mode" = 0 ]; then
			for nokpacl in $nokpacl_nu; do
				echo_date "处理当前第$nokpacl条规则" >> $LOG_FILE
				ipaddr=$(eval echo \$merlinclash_nokpacl_ip_$nokpacl)
				if [ -n "$ipaddr" ] && [ -z "$(echo "$ipaddr" | grep "/")" ]; then
                    ipaddr="${ipaddr}/32"
				fi
				macaddr=$(eval echo \$merlinclash_nokpacl_mac_$nokpacl)
				ports=$(eval echo \$merlinclash_nokpacl_port_$nokpacl)
				proxy_mode=$(eval echo \$merlinclash_nokpacl_mode_$nokpacl) #0不通过clash  1通过clash
				proxy_name=$(eval echo \$merlinclash_nokpacl_name_$nokpacl)
				[ "$mnm" == "1" ] && echo_date "设备IP地址：【$ipaddr】，MAC地址：【$macaddr】，端口：【$ports】，代理模式：【$(get_mode_name $proxy_mode)】" >> $LOG_FILE
				[ "$mnm" == "2" ] && macaddr="" && echo_date "设备IP地址：【$ipaddr】，端口：【$ports】，代理模式：【$(get_mode_name $proxy_mode)】" >> $LOG_FILE
				[ "$mnm" == "3" ] && ipaddr="" && echo_date "设备MAC地址：【$macaddr】，端口：【$ports】，代理模式：【$(get_mode_name $proxy_mode)】" >> $LOG_FILE
				if [ "$mnm" == "3" ] && [ "$macaddr" == "" ]; then
					echo_date "设备$proxy_name MAC地址为空，跳过处理。" >> $LOG_FILE
					continue
				fi
				if [ "$mnm" == "2" ] && [ "$ipaddr" == "" ]; then
					echo_date "设备$proxy_name IP地址为空，跳过处理。" >> $LOG_FILE
					continue
				fi
				if [ "$mnm" == "1" ] && [ "$macaddr" == "" ] && [ "$ipaddr" == "" ]; then
					echo_date "设备$proxy_name MAC地址和IP地址都为空，跳过处理。" >> $LOG_FILE
					continue
				fi
				if [ "$proxy_mode" == "0" ]; then
					# echo_date "$proxy_name 不走代理，添加进黑名单集和绕行DNS集" >> $LOG_FILE
					[ -n "$macaddr" ] && echo "add lan_mac_blacklist ${macaddr}" >> "$mc_acl_dir"/lan_mac_blacklist.ipset
					[ -n "$macaddr" ] && echo "add macblacklist_dns ${macaddr}" >> "$mc_acl_dir"/macblacklist_dns.ipset
					[ -n "$ipaddr" ] && echo "add lan_ip_blacklist ${ipaddr}" >> "$mc_acl_dir"/lan_ip_blacklist.ipset
					[ -n "$ipaddr" ] && echo "add ipblacklist_dns ${ipaddr}" >> "$mc_acl_dir"/ipblacklist_dns.ipset
				fi
				if [ "$proxy_mode" == "1" ] && [ "$ports" == "all" ]; then
					# echo_date "$proxy_name 全端口转发进Clash，添加进白名单集和转发DNS集" >> $LOG_FILE
					[ -n "$macaddr" ] && echo "add lan_mac_whitelist ${macaddr}" >> "$mc_acl_dir"/lan_mac_whitelist.ipset
					[ -n "$macaddr" ] && echo "add macwhitelist_dns ${macaddr}" >> "$mc_acl_dir"/macwhitelist_dns.ipset
					[ -n "$ipaddr" ] && echo "add lan_ip_whitelist ${ipaddr}" >> "$mc_acl_dir"/lan_ip_whitelist.ipset
					[ -n "$ipaddr" ] && echo "add ipwhitelist_dns ${ipaddr}" >> "$mc_acl_dir"/ipwhitelist_dns.ipset
				fi
				if [ "$proxy_mode" == "1" ] && [ "$ports" != "all" ]; then
					# echo_date "$proxy_name 指定端口转发进Clash，添加进转发DNS集" >> $LOG_FILE
					[ -n "$macaddr" ] && echo "add macwhitelist_dns ${macaddr}" >> "$mc_acl_dir"/macwhitelist_dns.ipset
					[ -n "$ipaddr" ] && echo "add ipwhitelist_dns ${ipaddr}" >> "$mc_acl_dir"/ipwhitelist_dns.ipset
				fi
				if [ "$ports" == "all" ]; then
					ports=""
				fi
				#访问自定端口走代理
				if [ "$proxy_mode" == "1" ] && [ "$ports" != "" ]; then
					# echo_date "$proxy_name 访问指定端口【$ports】转发进Clash" >> $LOG_FILE
					mc_acl_rule iptables -t nat -A merlinclash $(factor $ipaddr "-s") $(factor $macaddr "-m mac --mac-source") -p tcp $(factor $ports "-m multiport ! --dport") -j RETURN
					mc_acl_rule iptables -t nat -A merlinclash $(factor $ipaddr "-s") $(factor $macaddr "-m mac --mac-source") -p tcp $(factor $ports "-m multiport --dport") -$(get_jump_mode $proxy_mode) $(get_action_chain $proxy_mode)

					if [ "$tproxymode" == "udp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING $(factor $ipaddr "-s") $(factor $macaddr "-m mac --mac-source") -p udp $(factor $ports "-m multiport --dport") -j merlinclash
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING $(factor $ipaddr "-s") $(factor $macaddr "-m mac --mac-source") -p udp -j RETURN

					fi
				fi
			done
			mc_load_acl_sets || return 1
			#IPTABLES写法
			#1.黑名单内先过滤
			#iptables写法
			mc_acl_rule iptables -t nat -I merlinclash -m set --match-set lan_mac_blacklist src -p tcp -j RETURN >/dev/null 2>&1
			mc_acl_rule iptables -t nat -I merlinclash -m set --match-set lan_ip_blacklist src -p tcp -j RETURN >/dev/null 2>&1
			if [ "$tproxymode" == "udp" ]; then
				mc_acl_rule iptables -t mangle -I merlinclash_PREROUTING -p udp --dport 53 -j RETURN
			fi
			mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_blacklist src -p udp -j RETURN >/dev/null 2>&1
			mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_ip_blacklist src -p udp -j RETURN >/dev/null 2>&1

			#2.白名单内再放行
			if [ "$cirswitch" == "1" ]; then
				echo_date "设置白名单进入merlinclash_CHN链" >> $LOG_FILE
				mc_acl_rule iptables -t nat -A merlinclash -m set --match-set lan_mac_whitelist src -p tcp -j merlinclash_CHN
				mc_acl_rule iptables -t nat -A merlinclash -m set --match-set lan_ip_whitelist src -p tcp -j merlinclash_CHN

				if [ "$tproxymode" == "udp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p udp  -j merlinclash
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_ip_whitelist src -p udp  -j merlinclash
				fi
			else
				echo_date "设置白名单进入merlinclash_NOR链" >> $LOG_FILE
				mc_acl_rule iptables -t nat -A merlinclash -m set --match-set lan_mac_whitelist src -p tcp -j merlinclash_NOR
				mc_acl_rule iptables -t nat -A merlinclash -m set --match-set lan_ip_whitelist src -p tcp -j merlinclash_NOR
				if [ "$tproxymode" == "udp" ]; then
							mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p udp  -j merlinclash
							mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_ip_whitelist src -p udp  -j merlinclash
				fi
			fi
			#3.剩余主机处理
			if [ "$merlinclash_nokpacl_default_port" == "all" ] || [ "$merlinclash_nokpacl_default_port" == "" ] ; then
				merlinclash_nokpacl_default_port=""
				[ -z "$merlinclash_nokpacl_default_mode" ] && merlinclash_nokpacl_default_mode="0"
				echo_date 加载ACl规则：【剩余主机】【全部端口】模式为：$(get_mode_name $merlinclash_nokpacl_default_mode) >> $LOG_FILE
				if [ "$merlinclash_nokpacl_default_mode" == "1" ]; then #剩余主机访问全端口通过clash
					#iptables写法
					#大陆白判断
					if [ "$cirswitch" == "1" ]; then
						mc_acl_rule iptables -t nat -A merlinclash -p tcp -j merlinclash_CHN
					else
						mc_acl_rule iptables -t nat -A merlinclash -p tcp -j merlinclash_NOR
					fi
					if [ "$dnshijacksel" == "1" ]; then
						mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
					fi
					if [ "$dnsplan" == "fi" ]; then
						if [ "$mnm" != "2" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set macblacklist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j DNAT --to ${dfib} >/dev/null 2>&1
						fi
						if [ "$mnm" != "3" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set ipblacklist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j DNAT --to ${dfib} >/dev/null 2>&1
						fi
					fi
					if [ "$tproxymode" == "udp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -j merlinclash
					fi
				else  #剩余主机全端口不通过clash，只给通过clash的设备转发dns端口
					echo_date "剩余主机全端口不通过clash，只给通过Clash的设备转发dns端口" >> $LOG_FILE
					#iptables写法
					if [ "$dnshijacksel" == "1" ]; then
						if [ "$mnm" != "2" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set macwhitelist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
						fi
						if [ "$mnm" != "3" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set ipwhitelist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
						fi
					fi
					if [ "$tproxymode" == "udp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -j RETURN #剩余主机udp流量都不转发
					fi
				fi
			else
				[ -z "$merlinclash_nokpacl_default_mode" ] && merlinclash_nokpacl_default_mode="0"
				echo_date 加载ACl规则：【剩余主机】【$merlinclash_nokpacl_default_port】模式为：$(get_mode_name $merlinclash_nokpacl_default_mode) >> $LOG_FILE
				if [ "$merlinclash_nokpacl_default_mode" == "1" ]; then #剩余主机访问指定端口通过clash
					#iptables写法
					#大陆白判断
					if [ "$cirswitch" == "1" ]; then
						mc_acl_rule iptables -t nat -A merlinclash -p tcp -m multiport ! --dport $merlinclash_nokpacl_default_port -j RETURN
						mc_acl_rule iptables -t nat -A merlinclash -p tcp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash_CHN
					else
						mc_acl_rule iptables -t nat -A merlinclash -p tcp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash_NOR
					fi
					if [ "$dnshijacksel" == "1" ]; then
						mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
					fi
					if [ "$dnsplan" == "fi" ]; then
						if [ "$mnm" != "2" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set macblacklist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j DNAT --to ${dfib} >/dev/null 2>&1
						fi
						if [ "$mnm" != "3" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set ipblacklist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j DNAT --to ${dfib} >/dev/null 2>&1
						fi
					fi
					if [ "$tproxymode" == "udp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash

					fi
				fi
			fi
			if [ "${merlinclash_ipt_proxyiot_sw}" != "1" ]; then
				mc_acl_rule iptables -t nat -I PREROUTING -i br1 -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
				mc_acl_rule iptables -t nat -I PREROUTING -i br2 -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
				mc_acl_rule iptables -t nat -I PREROUTING -i br5+ -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
			fi
		else
			echo_date "未设置设备绕行，使用默认：全设备转发进Clash" >> $LOG_FILE
			merlinclash_nokpacl_default_mode="1"

			if [ "$merlinclash_nokpacl_default_port" == "all" ] || [ "$merlinclash_nokpacl_default_port" == "" ] ; then
				merlinclash_nokpacl_default_port=""
				echo_date 加载ACl规则：【全部主机】【全部端口】模式为：$(get_mode_name $merlinclash_nokpacl_default_mode) >> $LOG_FILE
				#iptables写法
				#大陆白判断
				if [ "$cirswitch" == "1" ]; then
					mc_acl_rule iptables -t nat -A merlinclash -p tcp -j merlinclash_CHN
					if [ "$dnshijacksel" == "1" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
					fi
				else
					mc_acl_rule iptables -t nat -A merlinclash -p tcp -j merlinclash_NOR
					if [ "$dnshijacksel" == "1" ]; then
						mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
					fi
				fi
				if [ "$tproxymode" == "udp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -j merlinclash
						mc_acl_rule iptables -t mangle -I merlinclash_PREROUTING -p udp --dport 53 -j RETURN
				fi
			else
				echo_date 加载ACL规则：【全部主机】【$merlinclash_nokpacl_default_port】模式为：$(get_mode_name $merlinclash_nokpacl_default_mode) >> $LOG_FILE

				#大陆白判断
				if [ "$cirswitch" == "1" ]; then
					mc_acl_rule iptables -t nat -A merlinclash -p tcp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash_CHN
					if [ "$dnshijacksel" == "1" ]; then
						mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1

					fi
					if [ "$tproxymode" == "udp" ]; then
							mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
					fi
				else
					mc_acl_rule iptables -t nat -A merlinclash -p tcp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash_NOR
					if [ "$dnshijacksel" == "1" ]; then
						mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1

					fi
					if [ "$tproxymode" == "udp" ]; then
							mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
					fi
				fi
			fi
			if [ "${merlinclash_ipt_proxyiot_sw}" != "1" ]; then
				mc_acl_rule iptables -t nat -I PREROUTING -i br1 -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
				mc_acl_rule iptables -t nat -I PREROUTING -i br2 -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
				mc_acl_rule iptables -t nat -I PREROUTING -i br5+ -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
			fi
		fi
	fi
	if [ "$list_flag" == "2" ]; then
		if [ -n "$nokpacl_nu" ] || [ "$merlinclash_nokpacl_default_mode" = 0 ]; then
			for nokpacl in $nokpacl_nu; do
				echo_date "处理第$nokpacl条规则" >> $LOG_FILE
				ipaddr=$(eval echo \$merlinclash_nokpacl_ip_$nokpacl)
				if [ -n "$ipaddr" ] && [ -z "$(echo "$ipaddr" | grep "/")" ]; then
                    ipaddr="${ipaddr}/32"
				fi
				macaddr=$(eval echo \$merlinclash_nokpacl_mac_$nokpacl)
				ports=$(eval echo \$merlinclash_nokpacl_port_$nokpacl)
				proxy_mode=$(eval echo \$merlinclash_nokpacl_mode_$nokpacl) #0不通过clash  1通过clash
				proxy_name=$(eval echo \$merlinclash_nokpacl_name_$nokpacl)
				[ "$mnm" == "1" ] && echo_date "设备IP地址：【$ipaddr】，MAC地址：【$macaddr】，端口：【$ports】，代理模式：【$(get_mode_name $proxy_mode)】" >> $LOG_FILE
				[ "$mnm" == "2" ] && macaddr="" && echo_date "设备IP地址：【$ipaddr】，端口：【$ports】，代理模式：【$(get_mode_name $proxy_mode)】" >> $LOG_FILE
				[ "$mnm" == "3" ] && ipaddr="" && echo_date "设备MAC地址：【$macaddr】，端口：【$ports】，代理模式：【$(get_mode_name $proxy_mode)】" >> $LOG_FILE
				if [ "$mnm" == "3" ] && [ "$macaddr" == "" ]; then
					echo_date "设备$proxy_name MAC地址为空，跳过处理。" >> $LOG_FILE
					continue
				fi
				if [ "$mnm" == "2" ] && [ "$ipaddr" == "" ]; then
					echo_date "设备$proxy_name IP地址为空，跳过处理。" >> $LOG_FILE
					continue
				fi
				if [ "$mnm" == "1" ] && [ "$macaddr" == "" ] && [ "$ipaddr" == "" ]; then
					echo_date "设备$proxy_name MAC地址和IP地址都为空，跳过处理。" >> $LOG_FILE
					continue
				fi
				if [ "$proxy_mode" == "0" ] && [ "$ports" == "all" ]; then
					# echo_date "$proxy_name 不走代理，添加进黑名单集和绕行DNS集" >> $LOG_FILE
					[ -n "$macaddr" ] && echo "add lan_mac_blacklist ${macaddr}" >> "$mc_acl_dir"/lan_mac_blacklist.ipset
					[ -n "$macaddr" ] && echo "add macblacklist_dns ${macaddr}" >> "$mc_acl_dir"/macblacklist_dns.ipset
					[ -n "$ipaddr" ] && echo "add lan_ip_blacklist ${ipaddr}" >> "$mc_acl_dir"/lan_ip_blacklist.ipset
					[ -n "$ipaddr" ] && echo "add ipblacklist_dns ${ipaddr}" >> "$mc_acl_dir"/ipblacklist_dns.ipset
				fi
				if [ "$proxy_mode" == "1" ] && [ "$ports" == "all" ]; then
					# echo_date "$proxy_name 全端口转发进Clash，添加进白名单集和转发DNS集" >> $LOG_FILE
					[ -n "$macaddr" ] && echo "add lan_mac_whitelist ${macaddr}" >> "$mc_acl_dir"/lan_mac_whitelist.ipset
					[ -n "$macaddr" ] && echo "add macwhitelist_dns ${macaddr}" >> "$mc_acl_dir"/macwhitelist_dns.ipset
					[ -n "$ipaddr" ] && echo "add lan_ip_whitelist ${ipaddr}" >> "$mc_acl_dir"/lan_ip_whitelist.ipset
					[ -n "$ipaddr" ] && echo "add ipwhitelist_dns ${ipaddr}" >> "$mc_acl_dir"/ipwhitelist_dns.ipset
				fi
				if [ "$proxy_mode" == "1" ] && [ "$ports" != "all" ]; then
					# echo_date "$proxy_name 指定端口转发进Clash，添加进转发DNS集" >> $LOG_FILE
					[ -n "$macaddr" ] && echo "add macwhitelist_dns ${macaddr}" >> "$mc_acl_dir"/macwhitelist_dns.ipset
					[ -n "$ipaddr" ] && echo "add ipwhitelist_dns ${ipaddr}" >> "$mc_acl_dir"/ipwhitelist_dns.ipset
				fi
				if [ "$ports" == "all" ]; then
					ports=""
				fi
				# 1 acl in SHADOWSOCKS for nat
				#访问自定端口走代理
				# echo_date "iptables优先处理访问自定端口走代理设备：$proxy_name" >> $LOG_FILE
				if [ "$proxy_mode" == "1" ] && [ "$ports" != "" ]; then
					echo_date "$proxy_name 访问指定端口【$ports】走代理" >> $LOG_FILE
					mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING $(factor $ipaddr "-s") $(factor $macaddr "-m mac --mac-source") -p tcp $(factor $ports "-m multiport --dport") -j merlinclash
					mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING $(factor $ipaddr "-s") $(factor $macaddr "-m mac --mac-source") -p tcp -j RETURN
					if [ "$ipv6_flag" == "1" ] && [ -n "$macaddr" ]; then
						mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING $(factor $macaddr "-m mac --mac-source") -p tcp $(factor $ports "-m multiport --dport") -j merlinclash
						mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING $(factor $macaddr "-m mac --mac-source") -p tcp -j RETURN
					fi
					if [ "$tproxymode" == "tcpudp" ]; then
						echo_date "同时开启Tproxy-TCP&UDP转发" >> $LOG_FILE
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING $(factor $ipaddr "-s") $(factor $macaddr "-m mac --mac-source") -p udp $(factor $ports "-m multiport --dport") -j merlinclash
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING $(factor $ipaddr "-s") $(factor $macaddr "-m mac --mac-source") -p udp -j RETURN

						if [ "$ipv6_flag" == "1" ] && [ -n "$macaddr" ]; then
							echo_date "同时开启Tproxy-TCP&UDP转发 | 开启IPV6" >> $LOG_FILE
							mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING $(factor $macaddr "-m mac --mac-source") -p udp $(factor $ports "-m multiport --dport") -j merlinclash
							mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING $(factor $macaddr "-m mac --mac-source") -p udp -j RETURN
						fi
					fi
				fi
			done
			mc_load_acl_sets || return 1

			#IPTABLES写法
			#1.黑名单内先过滤
			#iptables写法
			echo_date "iptables处理中" >> $LOG_FILE
			echo_date "黑名单内先过滤" >> $LOG_FILE
			mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_blacklist src -p tcp -j RETURN >/dev/null 2>&1
			mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_ip_blacklist src -p tcp -j RETURN >/dev/null 2>&1

			if [ "$tproxymode" == "udp" ] || [ "$tproxymode" == "tcpudp" ]; then
					mc_acl_rule iptables -t mangle -I merlinclash_PREROUTING -p udp --dport 53 -j RETURN
					mc_acl_rule ip6tables -t mangle -I merlinclash_PREROUTING -p udp --dport 53 -j RETURN
			fi
			if [ "$ipv6_flag" == "1" ]; then
				mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_blacklist src -p tcp -j RETURN >/dev/null 2>&1
			fi
			#20201122
			if [ "$tproxymode" == "tcpudp" ]; then
				mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_blacklist src -p udp -j RETURN >/dev/null 2>&1
				mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_ip_blacklist src -p udp -j RETURN >/dev/null 2>&1
				if [ "$ipv6_flag" == "1" ]; then
					mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_blacklist src -p udp -j RETURN >/dev/null 2>&1
				fi
			fi
			#2.白名单内再放行
			echo_date "白名单内再放行" >> $LOG_FILE
			if [ "$cirswitch" == "1" ]; then
				mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p tcp -j merlinclash
				mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_ip_whitelist src -p tcp -j merlinclash

				if [ "$ipv6_flag" == "1" ]; then
					mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p tcp -j merlinclash
				fi
				if [ "$tproxymode" == "tcpudp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p udp -j merlinclash
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_ip_whitelist src -p udp -j merlinclash
					if [ "$ipv6_flag" == "1" ]; then
						mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p udp -j merlinclash
					fi
				fi
			else
				mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p tcp -j merlinclash
				mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_ip_whitelist src -p tcp -j merlinclash

				if [ "$ipv6_flag" == "1" ]; then
					mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p tcp -j merlinclash
				fi
				if [ "$tproxymode" == "tcpudp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p udp -j merlinclash
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_ip_whitelist src -p udp -j merlinclash
					if [ "$ipv6_flag" == "1" ]; then
						mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -m set --match-set lan_mac_whitelist src -p udp -j merlinclash
					fi
				fi
			fi
			#3.剩余主机处理
			echo_date "剩余主机处理" >> $LOG_FILE
			if [ "$merlinclash_nokpacl_default_port" == "all" ] || [ "$merlinclash_nokpacl_default_port" == "" ] ; then
				merlinclash_nokpacl_default_port=""
				[ -z "$merlinclash_nokpacl_default_mode" ] && merlinclash_nokpacl_default_mode="0"
				echo_date 加载ACl规则：【剩余主机】【全部端口】模式为：$(get_mode_name $merlinclash_nokpacl_default_mode) >> $LOG_FILE
				if [ "$merlinclash_nokpacl_default_mode" == "1" ]; then #剩余主机访问全端口通过clash
					#iptables写法
					#大陆白判断
						if [ "$dnshijacksel" == "1" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1

							if [ "$dnsplan" == "fi" ]; then
								mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set macblacklist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j DNAT --to ${dfib} >/dev/null 2>&1
							fi

						fi
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p tcp -j merlinclash
						if [ "$ipv6_flag" == "1" ]; then
							mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -j merlinclash
						fi
						if [ "$tproxymode" == "tcpudp" ]; then
							mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -j merlinclash
								if [ "$ipv6_flag" == "1" ]; then
									mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p udp -j merlinclash
								fi
						fi
				else  #剩余主机全端口不通过clash，只给通过clash的设备转发dns端口
					echo_date "剩余主机全端口不通过clash，只给通过clash的设备转发dns端口" >> $LOG_FILE
					#iptables写法
					if [ "$dnshijacksel" == "1" ]; then
						if [ "$mnm" != "2" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set macwhitelist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
						fi
						if [ "$mnm" != "3" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set ipwhitelist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
						fi
					fi
				fi
			else
				[ -z "$merlinclash_nokpacl_default_mode" ] && merlinclash_nokpacl_default_mode="0"
				echo_date 加载ACL规则：【剩余主机】【$merlinclash_nokpacl_default_port】模式为：$(get_mode_name $merlinclash_nokpacl_default_mode) >> $LOG_FILE
				if [ "$merlinclash_nokpacl_default_mode" == "1" ]; then #剩余主机访问指定端口通过clash
					#iptables写法
					#大陆白判断
					if [ "$cirswitch" == "1" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p tcp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash
						if [ "$ipv6_flag" == "1" ]; then
							mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash
						fi
						if [ "$dnshijacksel" == "1" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1

							if [ "$dnsplan" == "fi" ]; then
								mc_acl_rule iptables -t nat -I PREROUTING -m set --match-set macblacklist_dns src -p udp --dport 53 -m comment --comment merlinclash_owned -j DNAT --to ${dfib} >/dev/null 2>&1
							fi

						fi
						if [ "$tproxymode" == "tcpudp" ]; then
							mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash
							if [ "$ipv6_flag" == "1" ]; then
								mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash
							fi
						fi
					else
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p tcp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash
						if [ "$ipv6_flag" == "1" ]; then
							mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash
						fi
						if [ "$dnshijacksel" == "1" ]; then
							mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1

						fi
						if [ "$tproxymode" == "tcpudp" ]; then
							mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash
							if [ "$ipv6_flag" == "1" ]; then
								mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port -j merlinclash
							fi
						fi
					fi
				fi
			fi
			if [ "${merlinclash_ipt_proxyiot_sw}" != "1" ]; then
				mc_acl_rule iptables -t nat -I PREROUTING -i br1 -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
				mc_acl_rule iptables -t nat -I PREROUTING -i br2 -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
				mc_acl_rule iptables -t nat -I PREROUTING -i br5+ -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
			fi
		else
			echo_date "未设置设备绕行，采用默认规则：clash全设备通行" >> $LOG_FILE
			merlinclash_nokpacl_default_mode="1"

			if [ "$merlinclash_nokpacl_default_port" == "all" ] || [ "$merlinclash_nokpacl_default_port" == "" ] ; then
				merlinclash_nokpacl_default_port=""
				echo_date 加载ACl规则：【全部主机】【全部端口】模式为：$(get_mode_name $merlinclash_nokpacl_default_mode) >> $LOG_FILE
				#iptables写法
					mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p tcp -j merlinclash
					if [ "$dnshijacksel" == "1" ]; then
						mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
					fi
					if [ "$tproxymode" == "tcpudp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -j merlinclash
						mc_acl_rule iptables -t mangle -I merlinclash_PREROUTING -p udp --dport 53 -j RETURN
					fi
					if [ "$ipv6_flag" == "1" ]; then
						mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -j merlinclash
							if [ "$tproxymode" == "tcpudp" ]; then
								mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p udp -j merlinclash
								mc_acl_rule ip6tables -t mangle -I merlinclash_PREROUTING -p udp --dport 53 -j RETURN
							fi
					fi
			else
				echo_date 加载ACL规则：【全部主机】【$merlinclash_nokpacl_default_port】模式为：$(get_mode_name $merlinclash_nokpacl_default_mode) >> $LOG_FILE
				#大陆白判断
				if [ "$cirswitch" == "1" ]; then
					mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p tcp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
					if [ "$ipv6_flag" == "1" ]; then
						mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
					fi
					if [ "$dnshijacksel" == "1" ]; then
						mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
					fi
					if [ "$tproxymode" == "tcpudp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
						if [ "$ipv6_flag" == "1" ]; then
							mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
						fi
					fi
				else
					mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p tcp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
					if [ "$ipv6_flag" == "1" ]; then
						mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
					fi
					if [ "$dnshijacksel" == "1" ]; then
						mc_acl_rule iptables -t nat -I PREROUTING -p udp --dport 53 -m comment --comment merlinclash_owned -j REDIRECT --to-port 53 >/dev/null 2>&1
					fi
					if [ "$tproxymode" == "tcpudp" ]; then
						mc_acl_rule iptables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
						if [ "$ipv6_flag" == "1" ]; then
							mc_acl_rule ip6tables -t mangle -A merlinclash_PREROUTING -p udp -m multiport --dport $merlinclash_nokpacl_default_port  -j merlinclash
						fi
					fi
				fi

			fi
			if [ "${merlinclash_ipt_proxyiot_sw}" != "1" ]; then
				mc_acl_rule iptables -t nat -I PREROUTING -i br1 -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
				mc_acl_rule iptables -t nat -I PREROUTING -i br2 -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
				mc_acl_rule iptables -t nat -I PREROUTING -i br5+ -m comment --comment merlinclash_owned -j RETURN >/dev/null 2>&1
			fi
		fi
	fi

	[ "$mc_acl_error" != 1 ]
}

apply_nat_rules() {
	echo_date "开始写入iptable规则" >> $LOG_FILE

	if [ "$tproxymode" == "closed" ] || [ "$tproxymode" == "udp" ]; then
		echo_date "当前为【Redir TCP】透明代理模式" >> $LOG_FILE
		# ports redirect for clash except port 22 for ssh connection
		echo_date "DNS方案是$dnsplan" >> $LOG_FILE
		echo_date "Lan_ip是$lan_ipaddr" >> $LOG_FILE
		if [ "$ipv6switch" == "1" ] && [ $(ipv6_mode) == "true" ]; then
			ipv6_flag="1"
			echo_date "IPV6-DNS兼容处理" >> $LOG_FILE
		fi
		iptables -t nat -N merlinclash
		echo_date "创建【nat】表【merlinclash】链" >> $LOG_FILE
		iptables -t nat -N merlinclash_EXT
		echo_date "创建【nat】表【merlinclash_EXT】链" >> $LOG_FILE
		#ip集强制绕过
		iptables -t nat -A merlinclash -p tcp -m set --match-set ipset_proxyarround dst -j RETURN
		#局域网&排除地址绕行
		iptables -t nat -A merlinclash -p tcp -m set --match-set direct_list dst -j RETURN
		iptables -t nat -A merlinclash_EXT -p tcp -m set --match-set direct_list dst -j RETURN
		# 创建redirhost常规模式nat rule

		iptables -t nat -N merlinclash_NOR
		echo_date "创建【nat】表【merlinclash_NOR】链" >> $LOG_FILE
		#ip集强制代理
		iptables -t nat -A merlinclash_NOR -p tcp -m set --match-set ipset_proxy dst -j REDIRECT --to-ports $proxy_port
		iptables -t nat -A merlinclash_NOR -p tcp -j REDIRECT --to-ports $proxy_port
		# 创建redirhost大陆白名单模式nat rule

		iptables -t nat -N merlinclash_CHN
		echo_date "创建【nat】表【merlinclash_CHN】链" >> $LOG_FILE
		#ip集强制代理
		iptables -t nat -A merlinclash_CHN -p tcp -m set --match-set ipset_proxy dst -j REDIRECT --to-ports $proxy_port
		iptables -t nat -A merlinclash_CHN -p tcp -m set ! --match-set china_ip_route dst -j REDIRECT --to-ports $proxy_port

		if [ "$tproxymode" == "udp" ]; then
			echo_date "开启【TProxy UDP】转发，将创建相关iptable规则" >> $LOG_FILE
			# udp
			load_tproxy
			# 设置策略路由
			mc_route -4 0x2333 || close_in_five
			#同步路由家长电脑控制
			iptables -t filter -S PControls | sed 's/PControls/merlinclash_parent/g' | while read -r line; do iptables -t mangle $line; done
			iptables -t filter -S FORWARD|grep PControls|sed 's/-A FORWARD/-I PREROUTING/g;s/PControls/merlinclash_parent/g'|while read -r line; do iptables -t mangle $line; done

			#添加merlinclash_PREROUTING链
			iptables -t mangle -N merlinclash_PREROUTING
			iptables -t mangle -F merlinclash_PREROUTING

			#仅对首包进行判断是否走clash，对转发的链接打上mark
			iptables -t mangle -N merlinclash
			iptables -t mangle -F merlinclash
			iptables -t mangle -A merlinclash -m conntrack --ctstate NEW -j MARK --set-mark 0x2333
            iptables -t mangle -A merlinclash -j CONNMARK --save-mark
            mc_add_tproxy iptables udp || return 1

			#非首包有mark直接转发，无mark直连不再进行黑白名单及acl判断
			iptables -t mangle -N merlinclash_divert
			iptables -t mangle -F merlinclash_divert
			iptables -t mangle -A merlinclash_divert -j CONNMARK --restore-mark
            iptables -t mangle -A merlinclash_divert -p udp -m mark --mark 0x2333 -m conntrack --ctstate RELATED,ESTABLISHED -j TPROXY --on-ip 127.0.0.1 --on-port $tproxy_port
            iptables -t mangle -A merlinclash_divert -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
            iptables -t mangle -A merlinclash_divert -m conntrack --ctstate INVALID -j DROP

			if [ "${merlinclash_ipt_proxyiot_sw}" != "1" ]; then
				iptables -t mangle -A merlinclash_PREROUTING -i br1 -j RETURN
				iptables -t mangle -A merlinclash_PREROUTING -i br2 -j RETURN
				iptables -t mangle -A merlinclash_PREROUTING -i br5+ -j RETURN
			fi
			#ip集强制代理
			iptables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set ipset_proxy dst -j merlinclash
			#ip集强制绕过
			iptables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set ipset_proxyarround dst -j RETURN
			#局域网&排除地址绕行
			iptables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set direct_list dst -j RETURN
			if [ "$cirswitch" == "1" ]; then
				iptables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set china_ip_route dst -j RETURN
			fi
			iptables -t mangle -A PREROUTING -p udp -j merlinclash_divert
			iptables -t mangle -A PREROUTING -p udp -j merlinclash_PREROUTING
		else
			echo_date "【检测到UDP转发关闭，进行下一步】" >> $LOG_FILE
		fi

		lan_bypass

		iptables -t nat -A OUTPUT -p tcp -m mark --mark "$ip_prefix_hex" -j merlinclash_EXT
		iptables -t nat -A OUTPUT -p tcp -m mark --mark "$opvpn_prefix_hex" -j merlinclash_EXT #OPENVPN回城兼容
		iptables -t nat -A OUTPUT -p tcp -m mark --mark "$pptpvpn_prefix_hex" -j merlinclash_EXT #PPTPVPN回城兼容
		for subnet in $ipsec_subnets; do
			iptables -t nat -A OUTPUT -p tcp -m mark --mark "$(mc_ipsec_mark "$subnet")" -j merlinclash_EXT
		done
		iptables -t nat -A merlinclash_EXT -p tcp -j merlinclash


		if [ "$dnsgoclash" == "1" ]; then
			#转发路由器自身tcp流量，clash出站流量打了mark不转发，避免回环
			iptables -t nat -N merlinclash_OUTPUT
            iptables -t nat -A merlinclash_OUTPUT -p tcp -m set --match-set direct_list dst -j RETURN
			iptables -t nat -A merlinclash_OUTPUT -m mark --mark $mcrm -j RETURN
			if [ "$cirswitch" == "1" ]; then
				iptables -t nat -A merlinclash_OUTPUT -p tcp -m set ! --match-set china_ip_route dst -j merlinclash
			else
				iptables -t nat -A merlinclash_OUTPUT -p tcp -j merlinclash
			fi
			iptables -t nat -A merlinclash_OUTPUT -p udp --dport 53 -j REDIRECT --to-port 53
			iptables -t nat -I OUTPUT -j merlinclash_OUTPUT

		fi


		iptables -t nat -A PREROUTING -p tcp -j merlinclash


	elif [ "$tproxymode" == "tcpudp" ]; then
		echo_date "当前为【TProxy TCP&UDP】透明代理模式" >> $LOG_FILE
		echo_date "DNS方案是$dnsplan" >> $LOG_FILE
		echo_date "Lan_ip是$lan_ipaddr" >> $LOG_FILE
		if [ "$ipv6switch" == "1" ] && [ $(ipv6_mode) == "true" ]; then
			ipv6_flag="1"
			echo_date "开启IPv6模式" >> $LOG_FILE
		fi

		# ipv4设置策略路由
		load_tproxy
		mc_route -4 0x2333 || close_in_five

		#同步路由家长电脑控制
		iptables -t filter -S PControls | sed 's/PControls/merlinclash_parent/g' | while read -r line; do iptables -t mangle $line; done
		iptables -t filter -S FORWARD|grep PControls|sed 's/-A FORWARD/-I PREROUTING/g;s/PControls/merlinclash_parent/g'|while read -r line; do iptables -t mangle $line; done

		#添加merlinclash_PREROUTING链
		iptables -t mangle -N merlinclash_PREROUTING
		iptables -t mangle -F merlinclash_PREROUTING

		#仅对首包进行判断是否走clash，对转发的链接打上mark
		iptables -t mangle -N merlinclash
		iptables -t mangle -F merlinclash
		iptables -t mangle -A merlinclash -m conntrack --ctstate NEW -j MARK --set-mark 0x2333
        iptables -t mangle -A merlinclash -j CONNMARK --save-mark
		mc_add_tproxy iptables tcp || return 1
        mc_add_tproxy iptables udp || return 1

		#非首包有mark直接转发，无mark直连不再进行黑白名单及acl判断
		iptables -t mangle -N merlinclash_divert
		iptables -t mangle -F merlinclash_divert
		iptables -t mangle -A merlinclash_divert -j CONNMARK --restore-mark
		iptables -t mangle -A merlinclash_divert -p tcp -m mark --mark 0x2333 -m conntrack --ctstate RELATED,ESTABLISHED -j TPROXY --on-ip 127.0.0.1 --on-port $tproxy_port
        iptables -t mangle -A merlinclash_divert -p udp -m mark --mark 0x2333 -m conntrack --ctstate RELATED,ESTABLISHED -j TPROXY --on-ip 127.0.0.1 --on-port $tproxy_port
        iptables -t mangle -A merlinclash_divert -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
        iptables -t mangle -A merlinclash_divert -m conntrack --ctstate INVALID -j DROP

		#echo_date "创建【mangle】表【merlinclash】链" >> $LOG_FILE
		if [ "${merlinclash_ipt_proxyiot_sw}" != "1" ]; then
			iptables -t mangle -A merlinclash_PREROUTING -i br1 -j RETURN
			iptables -t mangle -A merlinclash_PREROUTING -i br2 -j RETURN
			iptables -t mangle -A merlinclash_PREROUTING -i br5+ -j RETURN
		fi
		#ip集强制代理
		iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set ipset_proxy dst --syn -j merlinclash
		iptables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set ipset_proxy dst -m conntrack --ctstate NEW -j merlinclash
		#iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set router dst -j merlinclash
		#ip集强制绕过
		iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set ipset_proxyarround dst -j RETURN
		iptables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set ipset_proxyarround dst -j RETURN
		#局域网&排除地址绕行
		iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set direct_list dst -j RETURN
		iptables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set direct_list dst -j RETURN
		#
		if [ "$cirswitch" == "1" ]; then
			iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set china_ip_route dst -j RETURN
			iptables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set china_ip_route dst -j RETURN
		fi

		if [ "$ipv6_flag" == "0" ]; then
			lan_bypass
			iptables -t mangle -A PREROUTING -p tcp -j merlinclash_divert
			iptables -t mangle -A PREROUTING -p udp -j merlinclash_divert
			iptables -t mangle -A PREROUTING -p tcp -j merlinclash_PREROUTING
			iptables -t mangle -A PREROUTING -p udp -j merlinclash_PREROUTING

		fi
	    # ipv6设置策略路由
		if [ "$ipv6_flag" == "1" ]; then

			mc_route -6 0x2333 || close_in_five

			#同步路由家长电脑控制
			ip6tables -t filter -S PControls | sed 's/PControls/merlinclash_parent/g' | while read -r line; do ip6tables -t mangle $line; done
			ip6tables -t filter -S FORWARD|grep PControls|sed 's/-A FORWARD/-I PREROUTING/g;s/PControls/merlinclash_parent/g'|while read -r line; do ip6tables -t mangle $line; done

			#添加merlinclash_PREROUTING链
			ip6tables -t mangle -N merlinclash_PREROUTING
			ip6tables -t mangle -F merlinclash_PREROUTING

			#仅对首包进行判断是否走clash，对转发的链接打上mark
			ip6tables -t mangle -N merlinclash
			ip6tables -t mangle -F merlinclash
			ip6tables -t mangle -A merlinclash -m conntrack --ctstate NEW -j MARK --set-mark 0x2333
            ip6tables -t mangle -A merlinclash -j CONNMARK --save-mark
			mc_add_tproxy ip6tables tcp || return 1
            mc_add_tproxy ip6tables udp || return 1

			#非首包有mark直接转发，无mark直连不再进行黑白名单及acl判断
			ip6tables -t mangle -N merlinclash_divert
			ip6tables -t mangle -F merlinclash_divert
			ip6tables -t mangle -A merlinclash_divert -j CONNMARK --restore-mark
			ip6tables -t mangle -A merlinclash_divert -p tcp -m mark --mark 0x2333 -m conntrack --ctstate RELATED,ESTABLISHED -j TPROXY --on-ip ::1 --on-port $tproxy_port
            ip6tables -t mangle -A merlinclash_divert -p udp -m mark --mark 0x2333 -m conntrack --ctstate RELATED,ESTABLISHED -j TPROXY --on-ip ::1 --on-port $tproxy_port
            ip6tables -t mangle -A merlinclash_divert -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
            ip6tables -t mangle -A merlinclash_divert -m conntrack --ctstate INVALID -j DROP

			#echo_date "创建【ipv6-mangle】表【merlinclash】链" >> $LOG_FILE
			if [ "${merlinclash_ipt_proxyiot_sw}" != "1" ]; then
				ip6tables -t mangle -A merlinclash_PREROUTING -i br1 -j RETURN
				ip6tables -t mangle -A merlinclash_PREROUTING -i br2 -j RETURN
				ip6tables -t mangle -A merlinclash_PREROUTING -i br5+ -j RETURN
			fi
			#强制转发clash
			ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set ipset_proxy6 dst -j merlinclash
			ip6tables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set ipset_proxy6 dst -j merlinclash

			#强制绕行clash
			ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set ipset_proxyarround6 dst -j RETURN
			ip6tables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set ipset_proxyarround6 dst -j RETURN
			#局域网&排除地址绕行
			echo_date "局域网&排除地址绕行" >> $LOG_FILE
			ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set direct_list6 dst -j RETURN
			ip6tables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set direct_list6 dst -j RETURN
			#
			if [ "$cirswitch" == "1" ]; then
				ip6tables -t mangle -A merlinclash_PREROUTING -p udp -m set --match-set china_ip_route6 dst -j RETURN
				ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set china_ip_route6 dst -j RETURN
			fi

			lan_bypass
			iptables -t mangle -A PREROUTING -p tcp -j merlinclash_divert
			iptables -t mangle -A PREROUTING -p udp -j merlinclash_divert
			ip6tables -t mangle -A PREROUTING -p tcp -j merlinclash_divert
			ip6tables -t mangle -A PREROUTING -p udp -j merlinclash_divert
			iptables -t mangle -A PREROUTING -p tcp -j merlinclash_PREROUTING
			iptables -t mangle -A PREROUTING -p udp -j merlinclash_PREROUTING
			ip6tables -t mangle -A PREROUTING -p tcp -j merlinclash_PREROUTING
			ip6tables -t mangle -A PREROUTING -p udp -j merlinclash_PREROUTING

		fi

		if [ "$dnsgoclash" == "1" ]; then
			mc_route -4 0x1111 || close_in_five
			iptables -t nat -N merlinclash_OUTPUT
			iptables -t nat -A merlinclash_OUTPUT -p tcp -m set --match-set direct_list dst -j RETURN
            iptables -t nat -A merlinclash_OUTPUT -m mark --mark $mcrm -j RETURN
			iptables -t nat -A merlinclash_OUTPUT -p udp --dport 53 -j REDIRECT --to-port 53
			iptables -t nat -I OUTPUT -j merlinclash_OUTPUT
			iptables -t mangle -N merlinclash_OUTPUT
			iptables -t mangle -A merlinclash_OUTPUT ! -s $wan_ipaddr -j RETURN
			iptables -t mangle -A merlinclash_OUTPUT -p udp --dport 53 -j RETURN
			iptables -t mangle -A merlinclash_OUTPUT -m set --match-set direct_list dst -j RETURN
            iptables -t mangle -A merlinclash_OUTPUT -m mark --mark $mcrm -j RETURN
			if [ "$cirswitch" == "1" ]; then
				iptables -t mangle -A merlinclash_OUTPUT -m set --match-set china_ip_route dst -j RETURN
			fi
			iptables -t mangle -A merlinclash_OUTPUT -j CONNMARK --restore-mark
			iptables -t mangle -A merlinclash_OUTPUT -p tcp -m mark --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j MARK --set-mark 0x1111
			iptables -t mangle -A merlinclash_OUTPUT -p udp -m mark --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j MARK --set-mark 0x1111
            iptables -t mangle -A merlinclash_OUTPUT -m mark ! --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
            iptables -t mangle -A merlinclash_OUTPUT  -m mark ! --mark 0x1111 -m conntrack --ctstate INVALID -j DROP
			iptables -t mangle -A merlinclash_OUTPUT -p tcp -m conntrack --ctstate NEW -j MARK --set-mark 0x1111
			iptables -t mangle -A merlinclash_OUTPUT -p udp -m conntrack --ctstate NEW -j MARK --set-mark 0x1111
			iptables -t mangle -A merlinclash_OUTPUT -j CONNMARK --save-mark

			iptables -t mangle -I OUTPUT -j merlinclash_OUTPUT

			iptables -t mangle -I merlinclash_divert -p udp -s $wan_ipaddr -m mark --mark 0x1111 -m conntrack --ctstate NEW,RELATED,ESTABLISHED -j TPROXY --on-ip 127.0.0.1 --on-port $tproxy_port
			iptables -t mangle -I merlinclash_divert -p tcp -s $wan_ipaddr -m mark --mark 0x1111 -m conntrack --ctstate NEW,RELATED,ESTABLISHED -j TPROXY --on-ip 127.0.0.1 --on-port $tproxy_port
			iptables -t mangle -D merlinclash_divert -j CONNMARK --restore-mark
			iptables -t mangle -I merlinclash_divert -j CONNMARK --restore-mark
			if [ "$ipv6_flag" == "1" ]; then
				mc_route -6 0x1111 || close_in_five
				wan_ip6addr=$(ip -6 addr show dev ppp0 | sed -n '/inet/{s!.*inet6* !!;s!/.*!!p}' | sed 's/peer.*//' | grep -v '^fe80')
				ip6tables -t mangle -N merlinclash_OUTPUT
				ip6tables -t mangle -A merlinclash_OUTPUT ! -s $wan_ip6addr -j RETURN
				ip6tables -t mangle -A merlinclash_OUTPUT -p udp --dport 53 -j RETURN
				ip6tables -t mangle -A merlinclash_OUTPUT -m set --match-set direct_list6 dst -j RETURN
                ip6tables -t mangle -A merlinclash_OUTPUT -m mark --mark $mcrm -j RETURN
				if [ "$cirswitch" == "1" ]; then
				    ip6tables -t mangle -A merlinclash_OUTPUT -m set --match-set china_ip_route6 dst -j RETURN
			    fi
				ip6tables -t mangle -A merlinclash_OUTPUT -j CONNMARK --restore-mark
				ip6tables -t mangle -A merlinclash_OUTPUT -p tcp -m mark --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j MARK --set-mark 0x1111
				ip6tables -t mangle -A merlinclash_OUTPUT -p udp -m mark --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j MARK --set-mark 0x1111
				ip6tables -t mangle -A merlinclash_OUTPUT -m mark ! --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
				ip6tables -t mangle -A merlinclash_OUTPUT -m mark ! --mark 0x1111 -m conntrack --ctstate INVALID -j DROP
				ip6tables -t mangle -A merlinclash_OUTPUT -p tcp -m conntrack --ctstate NEW -j MARK --set-mark 0x1111
				ip6tables -t mangle -A merlinclash_OUTPUT -p udp -m conntrack --ctstate NEW -j MARK --set-mark 0x1111
				ip6tables -t mangle -A merlinclash_OUTPUT -j CONNMARK --save-mark

				ip6tables -t mangle -I OUTPUT -j merlinclash_OUTPUT
				#取到wan口ipv6地址
				ip6tables -t mangle -I merlinclash_divert -p udp -s $wan_ip6addr -m mark --mark 0x1111 -m conntrack --ctstate NEW,RELATED,ESTABLISHED -j TPROXY --on-ip ::1 --on-port $tproxy_port
				ip6tables -t mangle -I merlinclash_divert -p tcp -s $wan_ip6addr -m mark --mark 0x1111 -m conntrack --ctstate NEW,RELATED,ESTABLISHED -j TPROXY --on-ip ::1 --on-port $tproxy_port
				ip6tables -t mangle -D merlinclash_divert -j CONNMARK --restore-mark
				ip6tables -t mangle -I merlinclash_divert -j CONNMARK --restore-mark
			fi
		fi
	elif [ "$tproxymode" == "tcp" ]; then
		echo_date "当前为【TProxy TCP】透明代理模式" >> $LOG_FILE
		echo_date "DNS方案是$dnsplan" >> $LOG_FILE
		echo_date "Lan_ip是$lan_ipaddr" >> $LOG_FILE
		if [ "$ipv6switch" == "1" ] && [ $(ipv6_mode) == "true" ]; then
			ipv6_flag="1"
			echo_date "开启IPv6模式" >> $LOG_FILE
		fi

		# 设置策略路由
		load_tproxy
		mc_route -4 0x2333 || close_in_five

		#同步路由家长电脑控制
		iptables -t filter -S PControls | sed 's/PControls/merlinclash_parent/g' | while read -r line; do iptables -t mangle $line; done
		iptables -t filter -S FORWARD|grep PControls|sed 's/-A FORWARD/-I PREROUTING/g;s/PControls/merlinclash_parent/g'|while read -r line; do iptables -t mangle $line; done

		#添加merlinclash_PREROUTING链
		iptables -t mangle -N merlinclash_PREROUTING
		iptables -t mangle -F merlinclash_PREROUTING

		#仅对首包进行判断是否走clash，对转发的链接打上mark
		iptables -t mangle -N merlinclash
		iptables -t mangle -F merlinclash
		iptables -t mangle -A merlinclash -m conntrack --ctstate NEW -j MARK --set-mark 0x2333
        iptables -t mangle -A merlinclash -j CONNMARK --save-mark
        mc_add_tproxy iptables tcp || return 1

		#非首包有mark直接转发，无mark直连不再进行黑白名单及acl判断
		iptables -t mangle -N merlinclash_divert
		iptables -t mangle -F merlinclash_divert
		iptables -t mangle -A merlinclash_divert -j CONNMARK --restore-mark
        iptables -t mangle -A merlinclash_divert -p tcp -m mark --mark 0x2333 -m conntrack --ctstate RELATED,ESTABLISHED -j TPROXY --on-ip 127.0.0.1 --on-port $tproxy_port
        iptables -t mangle -A merlinclash_divert -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
        iptables -t mangle -A merlinclash_divert -m conntrack --ctstate INVALID -j DROP

		#echo_date "创建【mangle】表【merlinclash】链" >> $LOG_FILE
		if [ "${merlinclash_ipt_proxyiot_sw}" != "1" ]; then
			iptables -t mangle -A merlinclash_PREROUTING -i br1 -j RETURN
			iptables -t mangle -A merlinclash_PREROUTING -i br2 -j RETURN
			iptables -t mangle -A merlinclash_PREROUTING -i br5+ -j RETURN
		fi
		#iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set router dst -j merlinclash
		#ip集强制代理
		iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set ipset_proxy dst --syn -j merlinclash
		#ip集强制绕过
		iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set ipset_proxyarround dst -j RETURN
		#局域网&排除地址绕行
		iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set direct_list dst -j RETURN
		#
		if [ "$cirswitch" == "1" ]; then
			iptables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set china_ip_route dst -j RETURN
		fi

		if [ "$ipv6_flag" == "0" ]; then
			lan_bypass
			iptables -t mangle -A PREROUTING -p tcp -j merlinclash_divert
			iptables -t mangle -A PREROUTING -p tcp -j merlinclash_PREROUTING

		fi
		# ipv6设置策略路由
		if [ "$ipv6_flag" == "1" ]; then

			mc_route -6 0x2333 || close_in_five

			#同步路由家长电脑控制
			ip6tables -t filter -S PControls | sed 's/PControls/merlinclash_parent/g' | while read -r line; do ip6tables -t mangle $line; done
			ip6tables -t filter -S FORWARD|grep PControls|sed 's/-A FORWARD/-I PREROUTING/g;s/PControls/merlinclash_parent/g'|while read -r line; do ip6tables -t mangle $line; done

			#添加merlinclash_PREROUTING链
			ip6tables -t mangle -N merlinclash_PREROUTING
			ip6tables -t mangle -F merlinclash_PREROUTING

			#仅对首包进行判断是否走clash，对转发的链接打上mark
			ip6tables -t mangle -N merlinclash
			ip6tables -t mangle -F merlinclash
			ip6tables -t mangle -A merlinclash -m conntrack --ctstate NEW -j MARK --set-mark 0x2333
            ip6tables -t mangle -A merlinclash -j CONNMARK --save-mark
			mc_add_tproxy ip6tables tcp || return 1

			#非首包有mark直接转发，无mark直连不再进行黑白名单及acl判断
			ip6tables -t mangle -N merlinclash_divert
			ip6tables -t mangle -F merlinclash_divert
			ip6tables -t mangle -A merlinclash_divert -j CONNMARK --restore-mark
			ip6tables -t mangle -A merlinclash_divert -p tcp -m mark --mark 0x2333 -m conntrack --ctstate RELATED,ESTABLISHED -j TPROXY --on-ip ::1 --on-port $tproxy_port
            ip6tables -t mangle -A merlinclash_divert -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
            ip6tables -t mangle -A merlinclash_divert -m conntrack --ctstate INVALID -j DROP

			#echo_date "创建【ipv6-mangle】表【merlinclash】链" >> $LOG_FILE
			if [ "${merlinclash_ipt_proxyiot_sw}" != "1" ]; then
				ip6tables -t mangle -A merlinclash_PREROUTING -i br1 -j RETURN
				ip6tables -t mangle -A merlinclash_PREROUTING -i br2 -j RETURN
				ip6tables -t mangle -A merlinclash_PREROUTING -i br5+ -j RETURN
			fi
			#强制转发clash
			ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set ipset_proxy6 dst -j merlinclash
			#强制绕行clash
			ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set ipset_proxyarround6 dst -j RETURN
			#局域网&排除地址绕行
			ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set direct_list6 dst -j RETURN
			#
			if [ "$cirswitch" == "1" ]; then
				ip6tables -t mangle -A merlinclash_PREROUTING -p tcp -m set --match-set china_ip_route6 dst -j RETURN
			fi

			lan_bypass

			iptables -t mangle -A PREROUTING -p tcp -j merlinclash_divert
			ip6tables -t mangle -A PREROUTING -p tcp -j merlinclash_divert
			iptables -t mangle -A PREROUTING -p tcp -j merlinclash_PREROUTING
			ip6tables -t mangle -A PREROUTING -p tcp -j merlinclash_PREROUTING

		fi


		if [ "$dnsgoclash" == "1" ]; then
			mc_route -4 0x1111 || close_in_five
			iptables -t nat -N merlinclash_OUTPUT
			iptables -t nat -A merlinclash_OUTPUT -p tcp -m set --match-set direct_list dst -j RETURN
            iptables -t nat -A merlinclash_OUTPUT -m mark --mark $mcrm -j RETURN
			iptables -t nat -A merlinclash_OUTPUT -p udp --dport 53 -j REDIRECT --to-port 53
			iptables -t nat -I OUTPUT -j merlinclash_OUTPUT
			iptables -t mangle -N merlinclash_OUTPUT
			iptables -t mangle -A merlinclash_OUTPUT ! -s $wan_ipaddr -j RETURN
			iptables -t mangle -A merlinclash_OUTPUT -p udp --dport 53 -j RETURN
			iptables -t mangle -A merlinclash_OUTPUT -m set --match-set direct_list dst -j RETURN
            iptables -t mangle -A merlinclash_OUTPUT -m mark --mark $mcrm -j RETURN
			if [ "$cirswitch" == "1" ]; then
				iptables -t mangle -A merlinclash_OUTPUT -m set --match-set china_ip_route dst -j RETURN
			fi
			iptables -t mangle -A merlinclash_OUTPUT -j CONNMARK --restore-mark
			iptables -t mangle -A merlinclash_OUTPUT -p tcp -m mark --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j MARK --set-mark 0x1111
            iptables -t mangle -A merlinclash_OUTPUT -m mark ! --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
            iptables -t mangle -A merlinclash_OUTPUT -m mark ! --mark 0x1111 -m conntrack --ctstate INVALID -j DROP
			iptables -t mangle -A merlinclash_OUTPUT -p tcp -m conntrack --ctstate NEW -j MARK --set-mark 0x1111
			iptables -t mangle -A merlinclash_OUTPUT -j CONNMARK --save-mark

			iptables -t mangle -I OUTPUT -j merlinclash_OUTPUT

			iptables -t mangle -I merlinclash_divert -p tcp -s $wan_ipaddr -m mark --mark 0x1111 -m conntrack --ctstate NEW,RELATED,ESTABLISHED -j TPROXY --on-ip 127.0.0.1 --on-port $tproxy_port
			iptables -t mangle -D merlinclash_divert -j CONNMARK --restore-mark
			iptables -t mangle -I merlinclash_divert -j CONNMARK --restore-mark
			if [ "$ipv6_flag" == "1" ]; then
				mc_route -6 0x1111 || close_in_five
				wan_ip6addr=$(ip -6 addr show dev ppp0 | sed -n '/inet/{s!.*inet6* !!;s!/.*!!p}' | sed 's/peer.*//' | grep -v '^fe80')
				ip6tables -t mangle -N merlinclash_OUTPUT
				ip6tables -t mangle -A merlinclash_OUTPUT ! -s $wan_ip6addr -j RETURN
				ip6tables -t mangle -A merlinclash_OUTPUT -p udp --dport 53 -j RETURN
				ip6tables -t mangle -A merlinclash_OUTPUT -m set --match-set direct_list6 dst -j RETURN
                ip6tables -t mangle -A merlinclash_OUTPUT -m mark --mark $mcrm -j RETURN
				if [ "$cirswitch" == "1" ]; then
				    ip6tables -t mangle -A merlinclash_OUTPUT -m set --match-set china_ip_route6 dst -j RETURN
			    fi
				ip6tables -t mangle -A merlinclash_OUTPUT -j CONNMARK --restore-mark
				ip6tables -t mangle -A merlinclash_OUTPUT -p tcp -m mark --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j MARK --set-mark 0x1111
				ip6tables -t mangle -A merlinclash_OUTPUT -m mark ! --mark 0x1111 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
				ip6tables -t mangle -A merlinclash_OUTPUT -m mark ! --mark 0x1111 -m conntrack --ctstate INVALID -j DROP
				ip6tables -t mangle -A merlinclash_OUTPUT -p tcp -m conntrack --ctstate NEW -j MARK --set-mark 0x1111
				ip6tables -t mangle -A merlinclash_OUTPUT -j CONNMARK --save-mark

				ip6tables -t mangle -I OUTPUT -j merlinclash_OUTPUT
				#取到wan口ipv6地址
				ip6tables -t mangle -I merlinclash_divert -p tcp -s $wan_ip6addr -m mark --mark 0x1111 -m conntrack --ctstate NEW,RELATED,ESTABLISHED -j TPROXY --on-ip ::1 --on-port $tproxy_port
				ip6tables -t mangle -D merlinclash_divert -j CONNMARK --restore-mark
				ip6tables -t mangle -I merlinclash_divert -j CONNMARK --restore-mark
			fi
		fi
	fi

	# QOS开启的情况下
	QOSO=$(iptables -t mangle -S | grep -o QOSO | wc -l)
	RRULE=$(iptables -t mangle -S | grep "A QOSO" | head -n1 | grep RETURN)
	if [ "$QOSO" -gt "1" ] && [ -z "$RRULE" ]; then
		iptables -t mangle -I QOSO0 -m mark --mark "$ip_prefix_hex" -m comment --comment merlinclash_owned -j RETURN
	fi
	#路由IPV6开启，但是不开启tproxy代理，仅开启ipv6劫持解析，需要内核4.1以上
	if [ "${LINUX_VER}" -ge "41" ] && [ "$ipv6switch" == "0" ] && [ $(ipv6_mode) == "true" ]; then
		echo_date "检测到路由IPv6开启，但未开启Tproxy代理，仅开启IPv6劫持解析" >> $LOG_FILE
		mc_route -6 0x2333 || close_in_five
	fi
	if [ "${LINUX_VER}" -lt "41" ] && [ $(ipv6_mode) == "true" ]; then
		echo_date "检测到路由IPv6开启，但未开启Tproxy代理，仅开启IPv6劫持解析" >> $LOG_FILE
		mc_route -6 0x2333 || close_in_five
	fi
	mc_acl_ipv6_dns
	if ! mc_ipsec_install; then
        mc_ipsec_remove
        echo_date "IPsec 规则未启用，请检查固件的 policy 模块和详细状态" >> "$LOG_FILE"
    fi
    echo_date "iptable规则创建完成" >> $LOG_FILE
}

write_update_yaml_cron(){
    local flag="$MC/yaml_bak/$yamlname.local"
    if [ -f "$flag" ] && [ "$(cat "$flag")" != original ]; then return 0; fi

    yaml_dlinks_file=/koolshare/merlinclash/yaml_bak/${yamlname}.dlinks

	if [ -n "$yamlname" ] && echo "$yamlname" | grep -q '^AP_' && [ -f "${yaml_dlinks_file}" ];then
		sed -i '/autoupdate/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
		sed -i '/autologdel/d' /var/spool/cron/crontabs/* >/dev/null 2>&1

		if [ "$mcenable" == "1" ] && [ "${clash_process_started}" = "1" ]; then
			update_time=$(awk -F',' '{print $1; exit}' "${yaml_dlinks_file}")
            case "${update_time}" in
				86400)
					echo_date "设置每天凌晨5点，更新订阅配置" >> $LOG_FILE
					cru a autoupdate "0 5 * * * /bin/sh /koolshare/scripts/clash_subscribe.sh cron cron"
					cru a autologdel "0 * * * * /bin/sh /koolshare/scripts/clash_logautodel.sh"
				;;
				259200)
					echo_date "设置每周一周四凌晨5点，更新订阅配置" >> $LOG_FILE
					cru a autoupdate "0 5 * * 1,4 /bin/sh /koolshare/scripts/clash_subscribe.sh cron cron"
					cru a autologdel "0 * * * * /bin/sh /koolshare/scripts/clash_logautodel.sh"
				;;
				604800)
					echo_date "设置每周一凌晨5点，更新订阅配置" >> $LOG_FILE
					cru a autoupdate "0 5 * * 1 /bin/sh /koolshare/scripts/clash_subscribe.sh cron cron"
					cru a autologdel "0 * * * * /bin/sh /koolshare/scripts/clash_logautodel.sh"
				;;
				*)
					echo_date "未开启定时订阅" >> $LOG_FILE
			;;
			esac
		else
			echo_date "未检查到Clash进程，不开启定时订阅更新服务" >> $LOG_FILE
		fi
	fi
}

write_clash_restart_cron_job(){
	mscrm=${merlinclash_select_clash_restart_minute}
	mscrh=${merlinclash_select_clash_restart_hour}
	mscrw=${merlinclash_select_clash_restart_week}
	mscrd=${merlinclash_select_clash_restart_day}
	mscrm_2=${merlinclash_select_clash_restart_minute_2}
	remove_clash_restart_regularly(){
		if [ -n "$(cru l|grep clash_restart)" ]; then
			sed -i '/clash_restart/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
		fi
	}
	start_clash_restart_regularly_day(){
		remove_clash_restart_regularly
		cru a clash_restart ${mscrm} ${mscrh}" * * * /bin/sh /koolshare/scripts/clash_restart_update.sh"
		echo_date "Clash将于每日的${mscrh}时${mscrm}分重启" >> $LOG_FILE
	}
	start_clash_restart_regularly_week(){
		remove_clash_restart_regularly
		cru a clash_restart ${mscrm} ${mscrh}" * * "${mscrw}" /bin/sh /koolshare/scripts/clash_restart_update.sh"
		echo_date "Clash将于每周${mscrw}的${mscrh}时${mscrm}分重启" >> $LOG_FILE
	}
	start_clash_restart_regularly_month(){
		remove_clash_restart_regularly
		cru a clash_restart ${mscrm} ${mscrh} ${mscrd}" * * /bin/sh /koolshare/scripts/clash_restart_update.sh"
		echo_date "Clash将于每月${mscrd}号的${mscrh}时${mscrm}分重启" >> $LOG_FILE
	}

	start_clash_restart_regularly_mhour(){
		remove_clash_restart_regularly
		if [ "$mscrm_2" == "2" ] || [ "$mscrm_2" == "5" ] || [ "$mscrm_2" == "10" ] || [ "$mscrm_2" == "15" ] || [ "$mscrm_2" == "20" ] || [ "$mscrm_2" == "25" ] || [ "$mscrm_2" == "30" ]; then
			cru a clash_restart "*/"${mscrm_2}" * * * * /bin/sh /koolshare/scripts/clash_restart_update.sh"
			echo_date "Clash将每隔${mscrm_2}分钟重启" >> $LOG_FILE
		fi
		if [ "$mscrm_2" == "1" ] || [ "$mscrm_2" == "3" ] || [ "$mscrm_2" == "6" ] || [ "$mscrm_2" == "12" ]; then
			cru a clash_restart "0 */"${mscrm_2} "* * * /bin/sh /koolshare/scripts/clash_restart_update.sh"
			echo_date "Clash将每隔${mscrm_2}小时重启" >> $LOG_FILE
		fi
	}
	mscr=${merlinclash_select_clash_restart}
	case $mscr in
	1)
		echo_date "定时重启处于关闭状态" >> $LOG_FILE
		remove_clash_restart_regularly
		;;
	2)
		start_clash_restart_regularly_day
		;;
	3)
		start_clash_restart_regularly_week
		;;
	4)
		start_clash_restart_regularly_month
		;;
	5)
		start_clash_restart_regularly_mhour
		;;
	*)
		echo_date "定时重启处于关闭状态" >> $LOG_FILE
		remove_clash_restart_regularly
		;;
	esac
}

### 关闭各种服务
kill_process() {
    sh /koolshare/scripts/clash_mcp.sh local stop
    rm -f "$MC_ACTIVE" "$MC_LIVE"
	clash_process=$(pidof clash)
	haveged_process=$(pidof haveged)
	if [ -n "$clash_process" ]; then
		echo_date "关闭Clash进程.."
		if [ -f "/koolshare/perp/clash/rc.main" ]; then
			perpctl d clash >/dev/null 2>&1
		fi
		rm -rf /koolshare/perp/clash
		killall clash >/dev/null 2>&1
		kill -9 "$clash_process" >/dev/null 2>&1
	fi
	if [ -n "$haveged_process" ]; then
		echo_date "关闭haveged进程." >> $LOG_FILE
		killall haveged >/dev/null 2>&1
	fi
}

kill_cron_job() {
	# if [ -n "$(cru l | grep autosermark)" ]; then
	# 	echo_date 关闭代理组状态保存服务... >> $LOG_FILE
	# 	sed -i '/autosermark/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
	# fi
	if [ -n "$(cru l | grep autologdel)" ]; then
		echo_date 关闭日志监测服务... >> $LOG_FILE
		sed -i '/autologdel/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
	fi
	if [ -n "$(cru l|grep autoupdate)" ]; then
		echo_date 关闭定时订阅任务... >> $LOG_FILE
		sed -i '/autoupdate/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
	fi
	if [ -n "$(cru l|grep clash_restart)" ]; then
		echo_date 关闭定时重启任务... >> $LOG_FILE
		sed -i '/clash_restart/d' /var/spool/cron/crontabs/* >/dev/null 2>&1
	fi
}

flush_nat() {
    mc_ipsec_remove
    mc_clean_table iptables nat
    mc_clean_table iptables mangle
    mc_clean_table ip6tables mangle
    mc_clean_routes
	echo_date "清除ipset规则集" >> $LOG_FILE
	ipset -F direct_list >/dev/null 2>&1 && ipset -X direct_list >/dev/null 2>&1
	ipset -F direct_list6 >/dev/null 2>&1 && ipset -X direct_list6 >/dev/null 2>&1
	ipset -F ipset_proxy >/dev/null 2>&1 && ipset -X ipset_proxy >/dev/null 2>&1
	ipset -F ipset_proxyarround >/dev/null 2>&1 && ipset -X ipset_proxyarround >/dev/null 2>&1
	ipset -F ipset_proxy6 >/dev/null 2>&1 && ipset -X ipset_proxy6 >/dev/null 2>&1
	ipset -F ipset_proxyarround6 >/dev/null 2>&1 && ipset -X ipset_proxyarround6 >/dev/null 2>&1

	ipset destroy china_ip_route >/dev/null 2>&1
	ipset destroy china_ip_route6 >/dev/null 2>&1
	ipset destroy lan_ip_blacklist >/dev/null 2>&1
	ipset destroy lan_mac_blacklist >/dev/null 2>&1
	ipset destroy lan_ip_whitelist >/dev/null 2>&1
	ipset destroy lan_mac_whitelist >/dev/null 2>&1
	ipset destroy macblacklist_dns >/dev/null 2>&1
	ipset destroy macwhitelist_dns >/dev/null 2>&1
	ipset destroy ipblacklist_dns >/dev/null 2>&1
	ipset destroy ipwhitelist_dns >/dev/null 2>&1
	echo_date "清除iptables规则完毕..." >> $LOG_FILE
}

close_in_five() {
	echo_date "插件将在5秒后自动关闭！！" >> $LOG_FILE
	local i=5
	while [ $i -ge 0 ]; do
		sleep 1s
		echo_date $i
		let i--
	done

	stop_config >/dev/null 2>&1

	echo_date "🔴Magic Catling已关闭！！" >> $LOG_FILE
	echo_date ======================= Magic Catling ======================= >> $LOG_FILE
	echo BBABBBBC >> /tmp/upload/merlinclash_log.txt
	exit 1
}

stop_config(){
	echo_date 触发脚本stop_config >> $LOG_FILE
	echo_date ======================= Magic Catling ======================= >> $LOG_FILE
	echo_date ---------------------- 🔴关闭相关程序 ---------------------- >> $LOG_FILE
	kill_cron_job
	clean_ipset
	dbus set merlinclash_enable="0"
    clash_process_started=0
	restart_dnsmasq
	kill_process
	echo_date -------------------- 🔴清除iptables规则 -------------------- >> $LOG_FILE
	flush_nat
}

### 主流程
apply_mc() {
	echo_date ======================= Magic Catling ======================= >> $LOG_FILE
	echo_date ------------------------ 🟠启动准备 ------------------------ >> $LOG_FILE
	check_ss #兼容检查
    # 停止现有核心前校验完整配置，配置错误时保留旧进程及转发规则
    if ! mc_build "$yamlname" "$mc_work/runtime.yaml" 2>"$MC_LOCK/build.log" ||
       ! mc_test "$mc_work/runtime.yaml" ||
       ! mc_replace "$yamlpath" "$mc_work/runtime.yaml"; then
        echo_date "启动前检查失败，未停止原核心，$(mc_message)" >> "$LOG_FILE"
        if pidof clash >/dev/null && [ -s "$MC_ACTIVE" ]; then
            dbus set merlinclash_set_yamlsel_start="$(cat "$MC_ACTIVE")"
        else
            dbus set merlinclash_enable=0
        fi
        return 1
    fi
    dnsplan=$mc_dns_plan
    if [ ! -f "$MC/yaml_bak/$yamlname.local" ]; then
        dbus set merlinclash_dns_type="$dnsplan"
        dbus set merlinclash_dns_coverage_sw="$mc_dns_coverage"
    fi
	clean_ipset	#清除ipset
	kill_process #关闭进程
	kill_cron_job #关闭定时任务
	flush_nat #清除iptables规则
	restart_dnsmasq #重启dnsmasq
	echo_date ------------------------ 🟢开始启动 ------------------------ >> $LOG_FILE
	echo_date ---------------------- 📌设置启动参数 ---------------------- >> $LOG_FILE
    check_core
    [ -f "$MC/yaml_bak/$yamlname.local" ] || clear_lan_dns
    sh /koolshare/scripts/clash_saveacls.sh push push
	get_ports	#获取端口号
	echo_date ---------------------- 📌创建ipset规则 --------------------- >> $LOG_FILE
    [ "$merlinclash_ipt_closeproxy_sw" = 1 ] || creat_ipset
	set_sys	#启动增熵
	echo_date ---------------------- 📌启动Mihomo内核 --------------------- >> $LOG_FILE
	start_clash	#启动内核
    printf '%s\n' "$yamlname" > "$MC_ACTIVE"
    sh /koolshare/scripts/clash_mcp.sh local sync || echo_date "MCP 网关启动失败，请检查高级设置" >> "$LOG_FILE"
	[ "${merlinclash_ipt_closeproxy_sw}" != "1" ] && echo_date --------------------- 📌创建iptables规则 -------------------- >> $LOG_FILE
    if [ "$merlinclash_ipt_closeproxy_sw" != 1 ]; then load_nat || return 1; fi
    restart_dnsmasq || close_in_five
    mc_record_live
    mc_committed=1
	echo_date ----------------------- 📌启动后处理 ------------------------ >> $LOG_FILE
	write_update_yaml_cron #定时订阅
	write_clash_restart_cron_job #定时重启
    echo_date "" >> $LOG_FILE
	echo_date "             ++++++++++++++++++++++++++++++++++++++++" >> $LOG_FILE
    echo_date "                      管理面板：$lan_ipaddr:$ecport      " >> $LOG_FILE
    [ -n "${httpport}" ] &&  [ "${httpport}" != "null" ] && echo_date "                     Http代理：$lan_ipaddr:$httpport "  >> $LOG_FILE
    [ -n "${socksport}" ] &&  [ "${socksport}" != "null" ] && echo_date "                    Socks代理：$lan_ipaddr:$socksport " >> $LOG_FILE
	[ -n "${mixport}" ] &&  [ "${mixport}" != "null" ] && echo_date "                      混合代理：$lan_ipaddr:$mixport " >> $LOG_FILE
    echo_date "             ++++++++++++++++++++++++++++++++++++++++" >> $LOG_FILE
	echo_date "" >> $LOG_FILE
    echo_date "                     ✅恭喜！开启MerlinClash成功！" >> $LOG_FILE
	echo_date "" >> $LOG_FILE
	echo_date   "如果不能科学上网，请刷新设备dns缓存，或者等待几分钟再尝试" >> $LOG_FILE
	echo_date "" >> $LOG_FILE
	echo_date ======================= Magic Catling ======================= >> $LOG_FILE
}

apply_nat() {
	echo_date --------------------- 🔴清除iptables规则 -------------------- >> $LOG_FILE
	flush_nat
	echo_date ---------------------- 📌创建ipset规则 ---------------------- >> $LOG_FILE
	clean_ipset
    [ "$merlinclash_ipt_closeproxy_sw" = 1 ] || creat_ipset
	get_ports
	[ "${merlinclash_ipt_closeproxy_sw}" != "1" ] && echo_date --------------------- 📌创建iptables规则 -------------------- >> $LOG_FILE
    if [ "$merlinclash_ipt_closeproxy_sw" != 1 ]; then load_nat || return 1; fi
	restart_dnsmasq && mc_record_live
	echo_date "=============== Magic Catling iptable 重写完成===============" >> $LOG_FILE
}

# 固件的 init.d 入口既可能设置 ACTION，也可能只传第一个参数
ACTION=${ACTION:-$1}
[ -z "$2" ] || ACTION=web
case "${2:-$ACTION}" in
    smart)
        if mc_begin; then
            mc_smart_apply
            mc_finish
        fi
        http_response "$MC_RESULT"
        exit ;;
    reload)
        if mc_begin; then
            mc_publish "$yamlname"
            mc_finish
        fi
        http_response "$MC_RESULT"
        exit ;;
    start|restart|stop|start_nat)
        lock_method=mc_begin
        if [ "$2" = stop ] || [ "$ACTION" = start_nat ] || [ "$merlinclash_enable" != 1 ]; then
            lock_method=mc_lock
        fi
        if ! "$lock_method"; then
            mc_finish
            [ "$2" = start ] && http_response "$MC_RESULT"
            exit 1
        fi ;;
esac

case "$ACTION" in

start)
	#日志自动删除，防止长时间未重启文件过大
	sh /koolshare/scripts/clash_logautodel.sh
	if [ "${merlinclash_enable}" == "1" ];then
		if [ "${merlinclash_set_startdelay_sw}" == "1" ]; then
			sleeptime=${merlinclash_set_startdelay_val}
			logger "[软件中心-开机自启]: Magic Catling 自启推迟:$sleeptime秒！"
			sleep ${sleeptime}s
			logger "[软件中心-开机自启]: Magic Catling 自启推迟:$sleeptime秒 结束！"
		fi
		apply_mc >>"$LOG_FILE"
	else
		logger "[软件中心-开机自启]: Magic Catling 未设置开机启动！"
	fi
	;;

start_nat)
	logger "[软件中心-NAT重启]: IPTABLES发生变化，Magic Catling NAT重启！"
	echo_date "[软件中心-NAT重启]: IPTABLES发生变化，Magic Catling NAT重启！" >> $LOG_FILE
	echo_date "[软件中心-NAT重启]: Magic Catling开关状态为：【${merlinclash_enable}】" >> $LOG_FILE
	get_ports
    if [ "$merlinclash_enable" = 1 ] && mc_core_ready; then
        clash_process_started=1
		logger "[软件中心-NAT重启]: Magic Catling 完全启动，开始重写dns配置和iptables"
		echo_date "[软件中心-NAT重启]: Magic Catling 完全启动，开始重写dns配置和iptables" >> $LOG_FILE
		apply_nat >>"$LOG_FILE"
	else
		logger "[软件中心-NAT重启]: Magic Catling 插件未开启或Clash未完全启动，终止写入dns配置和iptables"
		echo_date "[软件中心-NAT重启]: Magic Catling 插件未开启或Clash未完全启动，终止写入dns配置和iptables" >> $LOG_FILE
	fi
	;;
esac

case $2 in
start)
	echo "" > /tmp/upload/merlinclash_log.txt
	http_response "$1"
	if [ "${merlinclash_enable}" == "1" ];then
        apply_mc
	else
		stop_config
		echo_date >> $LOG_FILE
		echo_date 你已经成功关闭Magic Catling~ >> $LOG_FILE
		echo_date See you again! >> $LOG_FILE
		echo_date >> $LOG_FILE
		echo_date ======================= Magic Catling ======================= >> $LOG_FILE
	fi
	echo BBABBBBC >> /tmp/upload/merlinclash_log.txt
	;;
stop)
	stop_config
	echo_date >> $LOG_FILE
	echo_date 你已经成功关闭Magic Catling~ >> $LOG_FILE
	echo_date See you again! >> $LOG_FILE
	echo_date >> $LOG_FILE
	echo_date ======================= Magic Catling ======================= >> $LOG_FILE
	;;
restart)
	if [ "${merlinclash_enable}" == "1" ];then
        apply_mc
	else
		stop_config
		echo_date >> $LOG_FILE
		echo_date 你已经成功关闭Magic Catling~ >> $LOG_FILE
		echo_date See you again! >> $LOG_FILE
		echo_date >> $LOG_FILE
	fi
	;;
esac
