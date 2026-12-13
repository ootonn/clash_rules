# OpenClash Settings Baseline

## Scope

This repository assumes a split of responsibilities:

- `clash_config.ini` only defines policy groups and remote rule sources.
- OpenClash owns runtime DNS behavior, DNS hijack, fake-IP storage, and geodata refresh.
- The router runs Mihomo Meta core in `fake-ip` + `rule` mode.

If this runtime baseline is not kept, the rule design in this repo will not behave as intended.

## Router baseline

### Core and mode

Apply this baseline in OpenClash:

- Core: `Meta / Mihomo`
- Proxy mode: `rule`
- Operation mode: `fake-ip`
- Enable custom DNS: `1`
- Enable redirect DNS: `1`
- Redirect DNS: `1`
- Enable respect rules: `1`
- Store fake IP: `1`
- Disable UDP QUIC: `1`
- IPv6: `0` unless WAN and LAN IPv6 are already validated end to end

### Geodata

Enable all geodata auto update switches:

- `geosite_auto_update=1`
- `geoip_auto_update=1`
- `geo_auto_update=1`

This repo now uses `GEOSITE/GEOIP` as the main backbone for AI, Google, Steam, communication, social, and CN routing. Disabling geodata refresh will eventually age out rule accuracy.

## DNS design

### Goal

The intended path is:

`client -> dnsmasq -> OpenClash :7874 -> encrypted upstream DNS`

The important part is not only “clients use the router”, but also “OpenClash itself avoids plain UDP upstream DNS whenever possible”.

### Required constraints

- LAN DHCP must hand out the router itself as DNS, not public resolvers.
- `dnsmasq` must use `127.0.0.1#7874`.
- `dnsmasq noresolv` should be enabled.
- WAN `peerdns` should be disabled.
- OpenClash active `nameserver`, `fallback`, and `proxy-server-nameserver` should only contain encrypted upstream resolvers.

### Recommended resolver layout

#### default-nameserver

Use a minimal bootstrap set for resolving encrypted DNS hostnames:

- `119.29.29.29`
- `223.5.5.5`

Keep this set small. It is bootstrap only, not the main working resolver pool.

#### nameserver

Use domestic encrypted DNS for primary direct resolution:

- `https://doh.pub/dns-query`
- `https://dns.alidns.com/dns-query`

Remove active plain UDP entries from the `nameserver` group.

#### proxy-server-nameserver

The current router uses the domestic DoH pair with `#DIRECT` for proxy node lookups and direct connections.

- `https://doh.pub/dns-query#DIRECT`
- `https://dns.alidns.com/dns-query#DIRECT`

The selected US VLESS node has a numeric server address. OpenClash adds the real-IP filter for domestic domains when the China IP bypass is active. No extra domestic DNS policy is required.

#### fallback

Use encrypted overseas resolvers only:

- `https://1.1.1.1/dns-query`
- `https://dns.google/dns-query`

Disable redundant plain `tls://1.1.1.1` or extra mixed entries if they are still present from old configs.

## OpenClash UI mapping

If you want to apply this from the LuCI UI instead of editing UCI directly, use this checklist:

### Overwrite Settings

- Enable custom DNS
- Enable redirect DNS
- Enable respect rules
- Enable fake-IP persistence
- Keep proxy mode at `rule`
- Keep enhanced mode at `fake-ip`

### DNS Settings

- `Default DNS`: `119.29.29.29`, `223.5.5.5`
- `NameServer`: `https://doh.pub/dns-query`, `https://dns.alidns.com/dns-query`
- `Proxy Server NameServer`: same domestic DoH pair as `NameServer`, with `#DIRECT`
- `Fallback`: `https://1.1.1.1/dns-query`, `https://dns.google/dns-query`

### DHCP / DNSMasq

- Ensure LAN DHCP still gives out `192.168.6.1`
- Do not set public DNS in DHCP option 6
- Ensure `dnsmasq` forwards to `127.0.0.1#7874`

## Shared subscription

Use [clash_config.ini](https://raw.githubusercontent.com/ootonn/clash_rules/main/clash_config.ini) as the converter's `config` parameter. Encode the URL once. Keep the subscription source private. Clients using a separately hosted INI only receive changes to lists that file imports. Update their template URL and refresh the subscription. Saved selector choices can override the initial US VLESS preference.

The template uses `GEOSITE,geolocation-!cn` in place of expanded Global and ProxyGFW lists. Keep the [Loyalsoldier GeoSite database](https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest) current on each client. The converter does not bundle this database. Keep `GEOSITE,cn` and `GEOIP,cn,no-resolve` immediately before MATCH. On OpenClash, keep `china_ip_route=1` so mainland destinations can bypass the core.

## Router-specific exceptions

The router's subscription and overwrite hook retain four approved VLESS nodes. Switch traffic uses the existing Hong Kong VLESS node. Keep HY2 out of the selector and probe groups on this UDP-limited connection. Verify the approved names before changing the subscription filter.

YouTube and ChatGPT each have a US VLESS selector. Video domains must precede the Google category. YouTube prefers US VLESS 1. ChatGPT prefers US VLESS 4 for a consistent IPv4 exit. The two selectors include an explicit REJECT option if no matching VLESS name is supplied. Check saved selections on each client after refreshing.

The converter supports `DST-PORT,3478/5349/19302-19309` but corrupts inline AND rules. The shared port rule covers both TCP and UDP. The explicit Xiaomi STUN domain precedes the LAN list's broad miwifi.com entry. The ports share the ChatGPT selector so voice and web connections use the same exit. This can increase latency for calls and other traffic on these ports.

Install `openclash/rtc-firewall.sh` under `/etc/openclash/custom/` only on compatible OpenClash TUN routers. Call it before the firewall hook exits, passing the download client and console IPv4 addresses as two arguments. Use `--check` as a third argument for validation only. It assumes br-lan, wan/pppoe-wan, fw4, the localnetwork set and mark 0x162 routed to utun via table 354. Keep the UDP ports synchronized with the INI.

The TUN rule handles common UDP ports before the China and UPnP exceptions. The forward guard rejects recognizable plain STUN Binding and TURN Allocate requests on direct IPv4 WAN paths. Exempt clients, cellular connections and tunnels are outside this protection. Keep the LAN IPv6 forwarding restriction in place.

## Verification checklist

- Confirm exactly one `OpenClash RTC TUN` rule in `nft list chain inet fw4 openclash_mangle` and one `OpenClash RTC guard` in `nft list chain inet fw4 forward`.
- From an ordinary LAN client, compare ICE server-reflexive candidates from Google, Cloudflare and a domestic STUN server. Check Mihomo's live connection chains as several nodes can share an IP. HTTPS may use the proxy's IPv6 address while STUN uses IPv4.
- Check both real-IP domestic DNS responses and foreign fake IPs. Test TCP/TLS separately from HTTP response codes and repeat requests to catch intermittent failures.

After changing the router, verify these items:

- `uci show openclash.config` still shows `core_type='Meta'`, `proxy_mode='rule'`, `operation_mode='fake-ip'`
- `uci show dhcp.@dnsmasq[0]` shows `noresolv='1'`
- `uci show network.wan` shows `peerdns='0'`
- `/etc/openclash/xxx.yaml` runtime `dns:` block only keeps plain UDP under `default-nameserver` bootstrap if needed, and does not keep active plain UDP entries in `nameserver`, `proxy-server-nameserver`, or `fallback`
- `nslookup github.com 127.0.0.1#7874`
- `nslookup openai.com 127.0.0.1#7874`

## Local patch philosophy

- Keep `direct_own.list` tiny and explicit.
- Keep `ai_patch.list` tiny and only for upstream AI gaps.
- Keep `🌍 国外` broad enough to remain the main non-CN catch-all, instead of pushing ordinary foreign traffic into `🐟 漏网之鱼`.
- Do not reintroduce broad local CN IP tables.
