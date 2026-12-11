#!/bin/sh
case "${1:-start}" in
    stop|kill) action=shutdown ;;
    *) action=boot ;;
esac
/koolshare/scripts/sidestore_loopback_service.sh "$action" >> /tmp/sidestore_loopback.log 2>&1
