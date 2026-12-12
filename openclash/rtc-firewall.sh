#!/bin/sh
# Called from openclash_custom_firewall_rules.sh after fw4 installs the TUN chains.
set -eu
download_ip=${1:?missing download client IPv4}
switch_ip=${2:?missing Switch IPv4}
exempt="{ $download_ip, $switch_ip }"

# Keep the UDP ports in sync with the shared clash_config.ini DST-PORT rule.
# See the runtime check below before reusing this on a different OpenClash mode.
ports='{ 3478, 5349, 19302-19309 }'
mark=0x162
ip -4 rule show | grep -q "fwmark $mark lookup 354" || exit 1
ip -4 route show table 354 | grep -q '^default dev utun ' || exit 1

apply_rules() {
  # Replace just our own rules, including after an OpenClash firewall refresh.
  for chain in openclash_mangle forward; do
    nft -a list chain inet fw4 "$chain" |
      awk -v chain="$chain" '/comment "OpenClash RTC (TUN|guard)" .*handle [0-9]+$/ {
        print "delete rule inet fw4", chain, "handle", $NF
      }'
  done
  # China's destination bypass and UPnP both run before the normal TUN mark.
  echo "insert rule inet fw4 openclash_mangle iifname \"br-lan\" ip saddr != $exempt ip daddr != @localnetwork ct direction original udp dport $ports counter meta mark set $mark return comment \"OpenClash RTC TUN\""
  # Only direct WAN forwarding. RFC 8489 Binding Request and TURN Allocate,
  # followed by the STUN magic cookie at UDP payload offset 4.
  echo "insert rule inet fw4 forward iifname \"br-lan\" oifname { \"wan\", \"pppoe-wan\" } ip saddr != $exempt udp length >= 28 @th,64,16 { 0x0001, 0x0003 } @th,96,32 0x2112a442 counter reject with icmpx type port-unreachable comment \"OpenClash RTC guard\""
}

if [ "${3:-}" = "--check" ]; then
  apply_rules | nft -c -f -
else
  apply_rules | nft -f -
fi
