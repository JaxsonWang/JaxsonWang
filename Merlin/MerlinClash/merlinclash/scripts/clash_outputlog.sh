#!/bin/sh
. /koolshare/scripts/clash_base.sh
umask 077
mc_export_file /tmp/clash_run.log clash_run.log || { http_response failed; exit 1; }
