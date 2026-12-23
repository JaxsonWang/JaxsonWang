#!/bin/sh

source /koolshare/scripts/base.sh
eval `dbus export merlinclash`
alias echo_date='echo 【$(date +%Y年%m月%d日\ %X)】:'
mkdir -p /tmp/upload
LOG_FILE=/tmp/upload/merlinclash_log.txt
rm -rf $LOG_FILE
echo "" > /tmp/upload/merlinclash_log.txt
http_response "$1"

start_rebuild(){

	echo_date "重建yaml文件列表" >> $LOG_FILE
	find /koolshare/merlinclash/yaml_bak -maxdepth 1 -name "*.yaml" |sed 's#.*/##' |sed '/^$/d' | awk -F'.' '{print $1}' > /koolshare/merlinclash/yaml_bak/yamls.txt
	#创建软链接
	ln -sf /koolshare/merlinclash/yaml_bak/yamls.txt /tmp/upload/yamls.txt
	echo_date "下拉列表重建完成" >> $LOG_FILE
}

start_hot_off(){
	echo_date "MC开始热关闭" >> $LOG_FILE
	sh /koolshare/scripts/clash_config.sh stop stop
	echo_date "MC热关闭结束" >> $LOG_FILE
}

start_cool_off(){
	echo_date "MC开始冷关闭" >> $LOG_FILE
	sh /koolshare/scripts/clash_config.sh stop stop || return 1
	echo_date "已经关闭Magic Catling开机启动，5秒后重启路由器！！！" >> $LOG_FILE
	sleep 5
	reboot
}

case $2 in
rebuild)
	start_rebuild
	echo BBABBBBC >> /tmp/upload/merlinclash_log.txt
	;;
hot_off_mc)
	start_hot_off
	echo BBABBBBC >> /tmp/upload/merlinclash_log.txt
	;;
cool_off_mc)
	start_cool_off
	echo BBABBBBC >> /tmp/upload/merlinclash_log.txt
	;;
esac