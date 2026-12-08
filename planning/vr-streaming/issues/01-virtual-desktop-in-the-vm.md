# 01. Prove Virtual Desktop works in the VM with no RDP session

Status: ready-for-human
Type: prototype
Repo: homelab
Source: maintainer requests 2026-10-12 and 2026-12-01; research in
  [virtual-desktop-research.md](../virtual-desktop-research.md) and
  [automation-research.md](../automation-research.md)

## Question

Can a Quest connect with Virtual Desktop and play a Rift game when the VM was started headless,
with OVRService and the Virtual Desktop Streamer started by a script and never through RDP? 02
automates the answer.

## Steps

[investigation.md](../investigation.md) parts 1–5: install and facts on the VM, a first connection
over Moonlight with a discovery capture, a scripted start, a reboot, then stop and switch back to
Sunshine.

## Record under ## Answer

- **Paths:** the Oculus install root (from `OVRService`'s `PathName`); the Streamer's exe path, its
  service's name and startup type, and the processes it leaves running. The research expects
  `VirtualDesktop.Streamer.exe` in one folder and `VirtualDesktop.Service.exe` and
  `VirtualDesktop.Server.exe` in another: record what starts `VirtualDesktop.Server.exe`, and
  whether it outlives the Streamer.
- **Account:** the Streamer is linked to the Meta account over Moonlight; whether that survives a
  VM reboot.
- **Discovery:** the research expects a UDP broadcast to port 38850 that stops at pfSense, then a
  lookup through Virtual Desktop's servers and a "not on same local network" warning. Confirm it
  from the capture, and record which address the headset then connects to: the VM's own, or the
  public one. Whether it connects across the VLANs at all, and whether it still does with the
  internet down.
- **Ports and protocol** from pfSense states during a session. 04 needs these.
- **Windows network:** the profile (Public or Private) and whether the firewall lets the Streamer
  in; what had to change.
- **Oculus runtime:** does a Rift game launch from Virtual Desktop's Games tab with only OVRService
  running, or must the Link app be open? Does it launch with OVRService stopped? Virtual Desktop
  brings its own copy of the Oculus runtime, so it might. Does the Streamer start the service by
  itself? The answer decides whether `StartVRStream` starts OVRService.
- **Launch through the Streamer:** does the same game come up in VR when started as
  `VirtualDesktop.Streamer.exe "<game exe>"`? Playnite's Rift play actions (06) depend on it.
- **Streamer service:** whether the Streamer starts with its service on Manual and no UAC prompt.
- **Interactive task:** that SYSTEM can register and start a task for `admin` with no password;
  its Last Run Result when admin isn't logged on.
- **Display:** works with the dummy plug or TV attached (the baseline); optionally, with none.
- Rough feel, plus Virtual Desktop's performance overlay: frame rate, latency, bitrate.
- If Virtual Desktop can't find or reach the PC, the reason, and what would fix it (a firewall
  rule, a relay, or the headset on the pve2 subnet).

## Comments

2026-12-01: rewritten for Virtual Desktop; it was "Prove Air Link works in the VM with no RDP
session".

2026-12-02: the record list now names what the research expects (install layout, discovery through
Virtual Desktop's servers, its own Oculus runtime), so the session confirms or refutes it.

2026-12-07: with one VR mode, the Streamer no longer has to ride out OVRService stopping and
starting, so that check went. Added the launch through the Streamer's command line.
