#!/usr/bin/env python3
# VPN status for Waybar: WireGuard, OpenVPN (tun), openfortivpn (ppp) and FortiClient (fctvpn*).
# Prints nothing when none is up, which hides the module. Tailscale is not counted.
import html, json, subprocess

out = subprocess.run(["ip", "-d", "-j", "addr"], capture_output=True, text=True).stdout
lines = []
for link in json.loads(out or "[]"):
    name = link.get("ifname", "")
    if name.startswith("fctvpn"):
        # LOWER_UP: FortiClient is really attached. Leftovers from a previous boot lack it
        if "LOWER_UP" not in link.get("flags", []):
            continue
        kind = "FortiClient"
    elif link.get("linkinfo", {}).get("info_kind") == "wireguard":
        kind = "WireGuard"
    elif link.get("link_type") == "ppp":
        kind = "PPP"
    elif link.get("linkinfo", {}).get("info_data", {}).get("type") == "tun" and not name.startswith("tailscale"):
        kind = "VPN"
    else:
        continue
    ips = [a["local"] for a in link.get("addr_info", []) if a.get("scope") == "global" and "local" in a]
    if "UP" in link.get("flags", []) and ips:
        lines.append(f"{kind} ({name}): {', '.join(ips)}")
if lines:
    print(json.dumps({"text": "VPN", "tooltip": html.escape("\n".join(lines))}))
