#!/bin/sh
# Router-level layer for OpenWrt (tested on 25.12, dnsmasq + fw4/nftables).
# Run ON THE ROUTER. Adapted from the commands that were actually applied; set
# the three variables first. Back-ups of /etc/config/{dhcp,firewall} are made.
#
# What it does:
#   - NXDOMAIN for LG domains for the whole LAN (also covers AAAA)
#   - forces the TV's DNS (port 53) through the router, so it can't bring its own
#   - rejects the TV's DNS-over-TLS (port 853)
#   - pins the TV's IP with a static lease so the rules keep matching
# Caveats: DNS-over-HTTPS (port 443) can't be blocked reliably at DNS level.
# Blocking lge.com also blocks LG firmware updates -- remove it from the list
# below if you want updates.
TV_IP=192.168.1.50
TV_MAC=aa:bb:cc:dd:ee:ff
ROUTER_IP=192.168.1.1
DOMAINS="lge.com lgtvsdp.com lgappstv.com lgsmartad.com lgeapi.com lgtvcommon.com lgads.tv lgthinq.com"

set -e
TS=$(date +%Y%m%d-%H%M%S)
cp /etc/config/dhcp /etc/config/dhcp.bak-$TS
cp /etc/config/firewall /etc/config/firewall.bak-$TS

uci -q delete dhcp.lgtv || true
uci set dhcp.lgtv=host
uci set dhcp.lgtv.name='lgtv'
uci set dhcp.lgtv.mac="$TV_MAC"
uci set dhcp.lgtv.ip="$TV_IP"

for d in $DOMAINS; do
  uci -q del_list dhcp.@dnsmasq[0].address="/$d/" || true
  uci add_list dhcp.@dnsmasq[0].address="/$d/"
done

uci -q delete firewall.lgtv_dns || true
uci set firewall.lgtv_dns=redirect
uci set firewall.lgtv_dns.name='LGTV force DNS to router'
uci set firewall.lgtv_dns.src='lan'
uci set firewall.lgtv_dns.src_ip="$TV_IP"
uci set firewall.lgtv_dns.src_dport='53'
uci set firewall.lgtv_dns.proto='tcp udp'
uci set firewall.lgtv_dns.dest_ip="$ROUTER_IP"
uci set firewall.lgtv_dns.dest_port='53'
uci set firewall.lgtv_dns.target='DNAT'

uci -q delete firewall.lgtv_dot || true
uci set firewall.lgtv_dot=rule
uci set firewall.lgtv_dot.name='LGTV block DNS-over-TLS'
uci set firewall.lgtv_dot.src='lan'
uci set firewall.lgtv_dot.src_ip="$TV_IP"
uci set firewall.lgtv_dot.dest='wan'
uci set firewall.lgtv_dot.dest_port='853'
uci set firewall.lgtv_dot.proto='tcp udp'
uci set firewall.lgtv_dot.target='REJECT'

uci commit dhcp
uci commit firewall
/etc/init.d/dnsmasq restart
/etc/init.d/firewall restart
# Test: nslookup lgtvsdp.com 127.0.0.1   (expect NXDOMAIN)
# Undo: restore the .bak-$TS files and restart dnsmasq + firewall.
