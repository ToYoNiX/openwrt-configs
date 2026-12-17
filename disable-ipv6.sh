#!/bin/sh
#
# Turn IPv6 off on the router and the LAN. Run as root on the router.
#
# What a fresh 25.12 install turns on, and what this undoes:
#   dhcp.lan.ra / dhcp.lan.dhcpv6 = server    (the router advertises itself as the clients' IPv6 DNS)
#   dhcp.lan.ra_flags, dhcp.lan.ra_slaac      (router advertisement options)
#   network.globals.ula_prefix                (a random private IPv6 /48)
#   network.lan.ip6assign = 60                (hands IPv6 addresses to the LAN)
#   network.wan6                              (asks the ISP for IPv6)
#   odhcpd enabled at boot
#
# The kernel's IPv6 stack stays on: nothing gets an IPv6 address or route
# without the above, and some services expect it to exist.

# LAN: no router advertisements, no DHCPv6
uci set dhcp.lan.ra='disabled'
uci set dhcp.lan.dhcpv6='disabled'
uci -q delete dhcp.lan.ra_flags
uci -q delete dhcp.lan.ra_slaac
uci -q delete dhcp.lan.ra_preference
uci -q delete dhcp.lan.ndp

# LAN: no IPv6 addresses, no private prefix
uci -q delete network.lan.ip6assign
uci set network.lan.delegate='0'
uci -q delete network.globals.ula_prefix

# WAN: stop asking the ISP for IPv6 (disabled rather than deleted, to make undoing it easy)
uci -q get network.wan6 >/dev/null && uci set network.wan6.disabled='1'
case "$(uci -q get network.wan.proto)" in
    ppp|pppoe|pppoa|pptp|l2tp) uci set network.wan.ipv6='0' ;;
esac

# DNS: don't hand out IPv6 (AAAA) records, so clients don't try IPv6 and time out
uci set dhcp.@dnsmasq[0].filter_aaaa='1'

uci commit dhcp
uci commit network

# odhcpd only serves IPv6 here (dnsmasq does IPv4 DHCP), so it can go.
# A stopped odhcpd leaves its lease file behind, and LuCI keeps listing
# those DHCPv6 leases until the next reboot, so remove it as well.
LEASEFILE=$(uci -q get dhcp.odhcpd.leasefile)
# "stop" fails with "Command failed: Not found" when odhcpd is already stopped
/etc/init.d/odhcpd stop 2>/dev/null
/etc/init.d/odhcpd disable
[ -n "$LEASEFILE" ] && rm -f "$LEASEFILE"

/etc/init.d/network restart
/etc/init.d/dnsmasq restart

echo "IPv6 is off. Reconnect each client (toggle Wi-Fi, or replug the cable) so it drops its old IPv6 address and DNS server."

