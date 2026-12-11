#!/bin/sh
case "${1:-start}" in
    stop|kill) action=shutdown ;;
    *) action=boot ;;
esac
/koolshare/scripts/loopback_service.sh "$action" >> /tmp/loopback.log 2>&1
