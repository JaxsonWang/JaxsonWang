#!/bin/sh

export KSROOT=/koolshare
source /koolshare/scripts/clash_base.sh
eval $(dbus export merlinclash_)
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
LOG_FILE=/tmp/upload/merlinclash_log.txt
check_backup(){
	if [ "${merlinclash_bak_set}" != "1" ] && [ "${merlinclash_bak_yaml}" != "1"  ] && [ "${merlinclash_bak_acl}" != "1" ] && [ "${merlinclash_bak_db}" != "1" ] && [ "${merlinclash_bak_rule}" != "1" ] && [ "${merlinclash_bak_dns}" != "1" ] ; then
		echo_date "❌您未开启任何备份/还原选项，请至少开启一个！！！" >> $LOG_FILE
		if [ "$1" = restore ]; then clean; else http_response failed; fi
		echo BBABBBBC >> $LOG_FILE
		exit 1
	fi
}

backup_conf(){
	umask 077
	work=$(mktemp -d /tmp/mc-backup.XXXXXXXX) || { http_response failed; exit 1; }
	trap 'rm -rf "$work"' EXIT
	stage="$work/clash_backup"
	mkdir "$stage" && echo "1.0" > "$stage/version" || { http_response failed; exit 1; }
	# 备份基础设置
	if [ "${merlinclash_bak_set}" == "1" ]; then
		echo_date "备份基础设置" >> $LOG_FILE
		mkdir -p "$stage"/set
		dbus list merlinclash_set_ | grep -Ev '^merlinclash_set_geo(ip|site)_type=' >> "$stage"/set/dbus.txt
		dbus list merlinclash_ipt_ >> "$stage"/set/dbus.txt
		dbus list merlinclash_select_ >> "$stage"/set/dbus.txt
		cp -rf /koolshare/merlinclash/yaml_basic/head.yaml "$stage"/set/
	fi
	# 备份订阅配置
	if [ "${merlinclash_bak_yaml}" == "1" ]; then
		echo_date "备份订阅配置" >> $LOG_FILE
		mkdir -p "$stage"/yaml
		dbus list merlinclash_sub_ >> "$stage"/yaml/dbus.txt
		cp -rf /koolshare/merlinclash/yaml_bak "$stage"/yaml/
		cp -rf /koolshare/merlinclash/yaml_use "$stage"/yaml/
		cp -rf /koolshare/merlinclash/mark "$stage"/yaml/ >/dev/null 2>&1
	fi
	# 备份DNS设置
	if [ "${merlinclash_bak_dns}" == "1" ]; then
		echo_date "备份DNS设置" >> $LOG_FILE
		mkdir -p "$stage"/dns
		dbus list merlinclash_dns_ >> "$stage"/dns/dbus.txt
		cp -rf /koolshare/merlinclash/yaml_dns "$stage"/dns/
		cp -rf /koolshare/merlinclash/yaml_basic/sniffer.yaml "$stage"/dns/
		cp -rf /koolshare/merlinclash/yaml_basic/hosts.yaml "$stage"/dns/
	fi
	# 备份规则
	if [ "${merlinclash_bak_rule}" == "1" ]; then
		echo_date "备份规则" >> $LOG_FILE
		mkdir -p "$stage"/rule
		dbus list merlinclash_acl_ >> "$stage"/rule/dbus.txt
		cp -rf /koolshare/merlinclash/rule_custom "$stage"/rule/
		cp -rf /koolshare/merlinclash/yaml_basic/ipsetproxyarround.yaml "$stage"/rule/ >/dev/null 2>&1
		cp -rf /koolshare/merlinclash/yaml_basic/ipsetproxy.yaml "$stage"/rule/ >/dev/null 2>&1
	fi
	# 备份数据库
	if [ "${merlinclash_bak_db}" == "1" ]; then
		echo_date "备份大陆 IP 白名单与缓存" >> $LOG_FILE
		mkdir -p "$stage"/db
		dbus list merlinclash_db_chnroute_ >> "$stage"/db/dbus.txt
		cp -rf /koolshare/merlinclash/yaml_basic/ChinaIPv6.yaml "$stage"/db/
		cp -rf /koolshare/merlinclash/yaml_basic/ChinaIP.yaml "$stage"/db/
		cp -rf /koolshare/merlinclash/*.db "$stage"/db/ >/dev/null 2>&1
	fi
	# 备份访问控制
	if [ "${merlinclash_bak_acl}" == "1" ]; then
		echo_date "备份访问控制" >> $LOG_FILE
		mkdir -p "$stage"/acl
		dbus list merlinclash_nokpacl_ >> "$stage"/acl/dbus.txt
	fi

	echo_date "备份完成，打包中..." >> "$LOG_FILE"
	if ! tar -czf "$work/mc_backup.tar.gz" -C "$work" clash_backup ||
	   [ ! -s "$work/mc_backup.tar.gz" ] ||
	   ! mc_export_file "$work/mc_backup.tar.gz" mc_backup.tar.gz move; then
		echo_date "备份打包或导出失败" >> "$LOG_FILE"
		http_response failed
		exit 1
	fi
}

clean(){
	rm -rf /tmp/clash_backup >/dev/null 2>&1
	rm -rf /tmp/upload/mc_backup.tar.gz >/dev/null 2>&1
}

exec_dbus_config() {
    local file_path="$1"
    local total=0
    # 逐行处理
    while IFS= read -r line; do
        # 跳过空行
        [ -z "$line" ] && continue
        total=$((total + 1))
        case "$line" in
            merlinclash_set_geoip_type=*|merlinclash_set_geosite_type=*|merlinclash_db_geo_updatetime=*) continue ;;
        esac
        dbus set "$line" 2>/dev/null
    done < "$file_path"
    # 输出统计
    echo_date "完成:共恢复 $total 个参数" >> $LOG_FILE
}

restore_conf(){
	# 还原基础设置
	if [ "${merlinclash_bak_set}" == "1" ] && [ -d "/tmp/clash_backup/set" ]; then
		echo_date "🔸开始还原基础设置..." >> $LOG_FILE
		if [ -f "/tmp/clash_backup/set/dbus.txt" ]; then
			echo_date "开始还原基础设置参数..." >> $LOG_FILE
			exec_dbus_config "/tmp/clash_backup/set/dbus.txt"
		fi
		cp -rf /tmp/clash_backup/set/head.yaml /koolshare/merlinclash/yaml_basic/ >/dev/null 2>&1
	fi
	# 还原订阅配置
	if [ "${merlinclash_bak_yaml}" == "1" ] && [ -d "/tmp/clash_backup/yaml" ]; then
		echo_date "🔸开始还原订阅配置..." >> $LOG_FILE
		if [ -f "/tmp/clash_backup/yaml/dbus.txt" ]; then
			echo_date "开始还原订阅配置参数..." >> $LOG_FILE
			exec_dbus_config "/tmp/clash_backup/yaml/dbus.txt"
		fi
		cp -rf /tmp/clash_backup/yaml/yaml_bak/ /koolshare/merlinclash/ >/dev/null 2>&1
		cp -rf /tmp/clash_backup/yaml/mark/ /koolshare/merlinclash/ >/dev/null 2>&1
		cp -rf /tmp/clash_backup/yaml/yaml_use/ /koolshare/merlinclash/ >/dev/null 2>&1
		#生成配置下拉列表
		rm -rf /koolshare/merlinclash/yaml_bak/yamls.txt >/dev/null 2>&1
		find /koolshare/merlinclash/yaml_bak -maxdepth 1 -name "*.yaml" |sed 's#.*/##' |sed '/^$/d' | awk -F'.' '{print $1}' > /koolshare/merlinclash/yaml_bak/yamls.txt
	fi
	# 还原DNS设置
	if [ "${merlinclash_bak_dns}" == "1" ] && [ -d "/tmp/clash_backup/dns" ]; then
		echo_date "🔸开始还原DNS设置..." >> $LOG_FILE
		if [ -f "/tmp/clash_backup/dns/dbus.txt" ]; then
			echo_date "开始还原DNS设置参数..." >> $LOG_FILE
			exec_dbus_config "/tmp/clash_backup/dns/dbus.txt"
		fi
		cp -rf /tmp/clash_backup/dns/yaml_dns/ /koolshare/merlinclash/ >/dev/null 2>&1
		cp -rf /tmp/clash_backup/dns/sniffer.yaml /koolshare/merlinclash/yaml_basic/ >/dev/null 2>&1
		cp -rf /tmp/clash_backup/dns/hosts.yaml /koolshare/merlinclash/yaml_basic/ >/dev/null 2>&1
	fi
	# 还原规则
	if [ "${merlinclash_bak_rule}" == "1" ] && [ -d "/tmp/clash_backup/rule" ]; then
		echo_date "🔸开始还原规则..." >> $LOG_FILE
		if [ -f "/tmp/clash_backup/rule/dbus.txt" ]; then
			echo_date "先清除已有的相关参数..." >> $LOG_FILE
			acls=`dbus list merlinclash_acl_ | cut -d "=" -f 1`
			for acl in $acls
			do
				echo_date 移除$acl
				dbus remove $acl
			done
			echo_date "开始还原规则参数..." >> $LOG_FILE
			exec_dbus_config "/tmp/clash_backup/rule/dbus.txt"
		fi
		cp -rf /tmp/clash_backup/rule/rule_custom/ /koolshare/merlinclash/ >/dev/null 2>&1
		cp -rf /tmp/clash_backup/rule/ipsetproxyarround.yaml /koolshare/merlinclash/yaml_basic/ >/dev/null 2>&1
		cp -rf /tmp/clash_backup/rule/ipsetproxy.yaml /koolshare/merlinclash/yaml_basic/ >/dev/null 2>&1
	fi
	# 还原数据库
	if [ "${merlinclash_bak_db}" == "1" ] && [ -d "/tmp/clash_backup/db" ]; then
		echo_date "🔸开始还原大陆 IP 白名单与缓存..." >> $LOG_FILE
		if [ -f "/tmp/clash_backup/db/dbus.txt" ]; then
			echo_date "开始还原大陆 IP 白名单参数..." >> $LOG_FILE
			exec_dbus_config "/tmp/clash_backup/db/dbus.txt"
		fi
		cp -rf /tmp/clash_backup/db/ChinaIPv6.yaml /koolshare/merlinclash/yaml_basic/ >/dev/null 2>&1
		cp -rf /tmp/clash_backup/db/ChinaIP.yaml /koolshare/merlinclash/yaml_basic/ >/dev/null 2>&1
		cp -rf /tmp/clash_backup/db/*.db /koolshare/merlinclash/ >/dev/null 2>&1
	fi
	# 还原访问控制
	if [ "${merlinclash_bak_acl}" == "1" ] && [ -d "/tmp/clash_backup/acl" ]; then
		echo_date "🔸开始还原访问控制..." >> $LOG_FILE
		if [ -f "/tmp/clash_backup/acl/dbus.txt" ]; then
			echo_date "先清除已有的相关参数..." >> $LOG_FILE
			nokpacls=`dbus list merlinclash_nokpacl_ | cut -d "=" -f 1`
			for nokpacl in $nokpacls
			do
				echo_date 移除$nokpacl
				dbus remove $nokpacl
			done
			echo_date "开始还原访问控制参数..." >> $LOG_FILE
			exec_dbus_config "/tmp/clash_backup/acl/dbus.txt"
		fi
	fi
}

restore_run(){
	if [ "${merlinclash_enable}" == "1" ]; then
		echo_date "正在关闭Magic Catling插件，保证设置还原成功" >> $LOG_FILE
		sh /koolshare/scripts/clash_config.sh stop stop >/dev/null 2>&1
	fi
	sleep 1s
	chmod +x /tmp/upload/mc_backup.tar.gz
	rm -rf /tmp/clash_backup
	mv /tmp/upload/mc_backup.tar.gz /tmp
	cd /tmp
	echo_date "正在解压..." >> $LOG_FILE
	tar -zxvf /tmp/mc_backup.tar.gz >/dev/null 2>&1
	result=$?
	if [ "$result" = 0 ];then
		echo_date 解压完成！ >> $LOG_FILE
	else
		echo_date 解压错误，错误代码："$result"！ >> $LOG_FILE
		echo_date 估计是错误或者不完整的的压缩包！ >> $LOG_FILE
		echo_date 删除相关文件并退出... >> $LOG_FILE
		clean
		echo BBABBBBC >> $LOG_FILE
		exit 1
	fi
	echo_date 检测jffs分区剩余空间... >> $LOG_FILE
	SPACE_AVAL=$(df|grep jffs|head -n 1 | awk '{print $4}')
	SPACE_NEED=$(du -s /tmp/clash_backup | awk '{print $1}')
	if [ "$SPACE_AVAL" -gt "$SPACE_NEED" ];then
		echo_date 当前jffs分区剩余"$SPACE_AVAL" KB,还原备份需要"$SPACE_NEED" KB，空间满足，继续！ >> $LOG_FILE
		bak_VERSION=$(cat /tmp/clash_backup/version)
		if [ "$bak_VERSION" == "1.0" ]; then
			restore_conf
			rm -f /tmp/mc_backup.tar.gz
			echo_date "✅恭喜！！还原完成！" >> $LOG_FILE
		else
			echo_date "❌您的备份文件版本过旧，不支持还原！退出..." >> $LOG_FILE
			clean
			echo BBABBBBC >> $LOG_FILE
			exit 1
		fi
	else
		echo_date 当前jffs分区剩余"$SPACE_AVAL" KB, 还原备份需要"$SPACE_NEED" KB，空间不足！ >> $LOG_FILE
		echo_date ❌退出还原！ >> $LOG_FILE
		clean
		echo BBABBBBC >> $LOG_FILE
		exit 1
	fi
	clean
}

case $2 in
backup)
	echo_date "============= 开始备份 =============" > $LOG_FILE
	check_backup backup
	backup_conf
	;;
restore)
	echo_date "============= 开始还原 =============" > $LOG_FILE
	http_response "$1"
	check_backup restore
	if [ -f "/tmp/upload/mc_backup.tar.gz" ]; then
		echo_date "检测到还原文件..." >> $LOG_FILE
		restore_run
	else
		echo_date "❌未检测到还原文件..." >> $LOG_FILE
		echo_date "退出..." >> $LOG_FILE
		echo BBABBBBC >> $LOG_FILE
		exit 1
	fi
	echo BBABBBBC >>  $LOG_FILE
	;;
esac
