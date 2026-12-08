#!/usr/bin/env bash
# Makes a server a VPN node's home (lib/vpn_node.dart): wg0, its traffic out of a second address of its own, the mail
# ports shut, nothing of this server's own reachable from the tunnel, and the roots the node hangs each device's speed
# on. Run as root, once, before ghost-vpn.service:
#
#   SUBNET=3 EXIT_IP=203.0.113.9 PORT=51820 bash vpn-setup.sh
#
# EXIT_IP is the server's second address (Vultr: an additional IPv4), put on the interface here; never the address
# the relay answers on: abuse reports and blocklists for what devices do then name that address alone.
# Prints the interface's WireGuard public key (GHOST_VPN_SERVER) at the end. Safe to run again.
set -euo pipefail

: "${SUBNET:?SUBNET, 1 to 250}"
: "${EXIT_IP:?EXIT_IP, the second address}"
PORT="${PORT:-51820}"
NET="10.64.${SUBNET}.0/24"
GW="10.64.${SUBNET}.1"

# The second address on the interface the default route leaves by: now, and in netplan for after a restart (its own
# file, so cloud-init's is left as it is; not applied now, which could drop the network for a moment).
OUT_IF="$(ip -4 route show default | awk '{for (i=1;i<NF;i++) if ($i=="dev") print $(i+1)}' | head -1)"
[ -n "$OUT_IF" ] || { echo "no default route" >&2; exit 1; }
if ! ip -4 -o addr show dev "$OUT_IF" | awk '{print $4}' | cut -d/ -f1 | grep -qx "$EXIT_IP"; then
  ip addr add "${EXIT_IP}/32" dev "$OUT_IF"
fi
MAC="$(cat /sys/class/net/${OUT_IF}/address)"
cat > /etc/netplan/60-ghost-vpn-exit.yaml <<YAML
network:
  version: 2
  ethernets:
    ${OUT_IF}:
      match:
        macaddress: "${MAC}"
      set-name: "${OUT_IF}"
      addresses: [${EXIT_IP}/32]
YAML
chmod 600 /etc/netplan/60-ghost-vpn-exit.yaml

export DEBIAN_FRONTEND=noninteractive
apt-get install -y -q wireguard-tools nftables iproute2 >/dev/null

install -d -m 700 /etc/wireguard
if [ ! -f /etc/wireguard/wg0.key ]; then
  umask 077
  wg genkey > /etc/wireguard/wg0.key
fi
cat > /etc/wireguard/wg0.conf <<CONF
[Interface]
Address = ${GW}/24
ListenPort = ${PORT}
PostUp = wg set %i private-key /etc/wireguard/wg0.key
PostUp = tc qdisc replace dev %i root handle 1: htb default ffff
PostUp = tc qdisc replace dev %i handle ffff: ingress
SaveConfig = false
CONF
chmod 600 /etc/wireguard/wg0.conf

sysctl -q -w net.ipv4.ip_forward=1
echo 'net.ipv4.ip_forward = 1' > /etc/sysctl.d/90-ghost-vpn.conf

# UFW, where it is on, drops what it isn't told to pass, forwarded packets among them: WireGuard's port in, and the
# tunnel's packets out of the server (only out: nothing from the internet is forwarded into the tunnel but answers).
if command -v ufw >/dev/null && ufw status | grep -q '^Status: active'; then
  ufw allow "${PORT}/udp" comment 'ghost-vpn wireguard' >/dev/null
  ufw route allow in on wg0 out on "$OUT_IF" comment 'ghost-vpn out' >/dev/null
  sed -i 's/^#\?net\/ipv4\/ip_forward=.*/net\/ipv4\/ip_forward=1/' /etc/ufw/sysctl.conf
fi

# Its own table, so the server's other rules are left as they are.
cat > /etc/nftables.d-ghost-vpn.nft <<NFT
table inet ghost_vpn
delete table inet ghost_vpn
table inet ghost_vpn {
  chain forward {
    type filter hook forward priority 0; policy accept;
    iifname "wg0" tcp dport { 25, 465, 587 } drop
    iifname "wg0" ip daddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16, 100.64.0.0/10, 169.254.0.0/16, 127.0.0.0/8 } drop
    iifname "wg0" oifname "wg0" drop
  }
  chain input {
    type filter hook input priority 0; policy accept;
    # From the tunnel, this server itself answers nothing (its relay, its ssh, its node's HTTP).
    iifname "wg0" drop
  }
  chain postrouting {
    type nat hook postrouting priority 100;
    ip saddr ${NET} oifname "${OUT_IF}" snat ip to ${EXIT_IP}
  }
}
NFT
nft -f /etc/nftables.d-ghost-vpn.nft
grep -q nftables.d-ghost-vpn /etc/nftables.conf 2>/dev/null || echo 'include "/etc/nftables.d-ghost-vpn.nft"' >> /etc/nftables.conf
systemctl enable -q nftables

# No IPv6 through the tunnel yet: devices send it all here and it goes nowhere, rather than around the tunnel.
systemctl enable -q --now wg-quick@wg0
systemctl restart wg-quick@wg0

id ghost-vpn >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin ghost-vpn
install -d -o ghost-vpn -g ghost-vpn -m 700 /var/lib/ghost-vpn
install -d -m 755 /etc/ghost-vpn /opt/ghost-vpn

echo "GHOST_VPN_SERVER=$(wg pubkey < /etc/wireguard/wg0.key)"
