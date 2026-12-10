# OSI model and networking notes

Short notes for the course topics this project uses. If you can explain
each layer in one sentence, you can use the troubleshooting table in
the README without guessing.

## The OSI model, bottom-up

| Layer | Name | What it does | Example in this project |
|---|---|---|---|
| 7 | Application | What the user / app sees | DNS (`dig`), HTTP, Slack webhook |
| 6 | Presentation | Data format, encryption | TLS on port 443 |
| 5 | Session | Keeps a conversation going | SSH session, TCP connection |
| 4 | Transport | Port numbers, reliable delivery | TCP 22/80/443/3306, UDP 53 (DNS) |
| 3 | Network | IP addresses, routing | Default gateway, ping 8.8.8.8, CIDR |
| 2 | Data Link | MAC addresses, local network | Ethernet / Wi-Fi, ARP |
| 1 | Physical | Cables, radio, signals | Cable plugged in, link light |

**The troubleshooting rule:** always test from the bottom up.
If Layer 3 (ping the gateway) fails, do not waste time on Layer 7 (DNS).
Fix the lowest broken layer first — `network_monitor.sh` does exactly this.

## TCP/IP in one paragraph

TCP/IP is the real-world version of OSI, with 4 layers: Link, Internet
(IP), Transport (TCP/UDP), Application. An IP address identifies a host;
a port number identifies a service on that host. `192.168.1.10:22` means
"host 192.168.1.10, service SSH". TCP is reliable (it retries lost
packets); UDP is fast and does not retry (DNS mostly uses UDP).

## IP, CIDR and subnets

- `192.168.1.0/24` means the first 24 bits are the network, the last 8
  bits are hosts: 254 usable hosts, `192.168.1.1`–`192.168.1.254`.
- `/16` is bigger (65,534 hosts), `/28` is smaller (14 hosts).
- The **default gateway** is the router your machine sends traffic to
  when the destination is not on your local network. Find it with
  `ip route show default`. No gateway = no internet, even if your
  cable is plugged in.

## Ports you will meet

| Port | Service | Protocol |
|---|---|---|
| 22 | SSH | TCP |
| 53 | DNS | UDP (mostly) / TCP |
| 80 | HTTP | TCP |
| 443 | HTTPS | TCP |
| 3306 | MySQL | TCP |

`ss -tulnp` shows which ports YOUR machine is listening on.
`port_scanner.sh` checks which ports a REMOTE host answers on.

## DNS and DHCP

- **DNS** turns names into IP addresses (`google.com` → `142.250.x.x`).
  Test it with `dig google.com`. If ping to `8.8.8.8` works but ping to
  `google.com` fails, the problem is DNS, not the network.
  DNS servers are listed in `/etc/resolv.conf`.
- **DHCP** automatically gives your machine an IP address, gateway and
  DNS servers when it joins a network. If DHCP fails, you may get a
  `169.254.x.x` address (APIPA) — that means "no DHCP server answered".

## Useful commands (all used in this project)

| Command | What it tells you |
|---|---|
| `ip addr` / `ip -brief addr` | Your IP addresses and interfaces |
| `ip route show default` | Your default gateway |
| `ping -c 2 <host>` | Is it reachable? How slow? Any loss? |
| `dig <name>` | Does DNS resolve this name? |
| `ss -tulnp` | Listening ports and the process behind each |
| `df -h` | Disk usage per partition |
| `free -h` | RAM usage |
| `uptime` / `cat /proc/loadavg` | Load average |
| `ps aux --sort=-%cpu` | Hungriest processes |
| `systemctl is-active <service>` | Is a service running? |
| `journalctl -u <service> -n 50` | Recent logs for a service |
