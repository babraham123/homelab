# 04. Measure and tune the WiFi → pfSense → pve2 stream path

Status: needs-info
Type: task
Repo: homelab
Source: maintainer requests 2026-10-12 and 2026-12-01; research in
  [virtual-desktop-research.md](../virtual-desktop-research.md) and
  [airlink-research.md](../airlink-research.md#wi-fi)
Blocked by: 01

## Problem

Virtual Desktop pushes 100 Mbps or more of latency-sensitive video. Here it crosses the AP, then
the pfSense VM on pve1 (VLAN 10 → igc2), before it reaches pve2. Jitter there is felt in the
headset. Moonlight on the Apple TV takes the same path, but at a lower bitrate and with more
tolerance.

## Steps

[investigation.md](../investigation.md) part 6, after 01's parts.

## Change

- Use 01's ports to confirm the WiFiTrusted rules (copied from LAN) pass them. Add a narrow allow
  rule to the PVE2 interface only if 01 shows a block. Document any rule in
  `docs/guides/router.md.j2`.
- Discovery: local discovery is a UDP broadcast to port 38850, which the mDNS bridge doesn't
  carry, so 01's session was set up through Virtual Desktop's servers. Leave it that way if the
  headset connected to the VM's own address and the overlay reaches the bitrate that was set.
  Otherwise relay the broadcast from WiFiTrusted to the PVE2 interface with a UDP broadcast relay
  on pfSense, check that the "not on same local network" warning goes, and document it in the
  router guide. A relay also lets a session start with the internet down.
- Stream settings, with the codec fixed at H.265 and SSW on by the spec:
  - untick "Automatically adjust bitrate" in the Streamer while measuring, or it lowers a bitrate
    set by hand;
  - set the bitrate and SSW in the headset app's Streaming tab.
- Measure with Virtual Desktop's performance overlay and pfSense CPU on pve1 during a session:
  - HEVC at the default bitrate, then at 100 and 150 Mbps (the ceiling is reported as 150 or
    200 Mbps, by headset);
  - HEVC 10-bit at the best of those;
  - SSW Auto against Disabled, on a game that drops below the refresh rate.
- AP: give the headset's 5 GHz SSID a fixed, non-DFS 80 MHz channel. Record the settings in the
  router guide.
- Record the bitrate, the HEVC variant and the SSW setting that work in `docs/guides/gaming.md`.

## Acceptance

- A 20-minute session at the chosen settings shows a steady frame rate and no latency spikes on
  the overlay.
- pfSense CPU stays under 50% on pve1.

## Comments

2026-12-01: rewritten for Virtual Desktop; the codec comparison (H.264 against H.265 in the Oculus
Debug Tool) went, since the spec fixes H.265.
