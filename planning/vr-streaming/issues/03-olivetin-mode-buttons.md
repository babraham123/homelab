# 03. OliveTin buttons: a start per mode, one stop

Status: needs-info
Type: task
Repo: homelab
Source: maintainer requests 2026-10-12, 2026-12-01 and 2026-12-07; research in
  [automation-research.md](../automation-research.md#shape-for-03)
Blocked by: 02

## Change

In the Gaming fieldset of `src/services/olive_tin/config.yaml.j2`:

- rename "Start Gaming Server" to "Start Gaming (FlatStream)", ending in `StartFlatStream`;
- add "Start Gaming (VRStream)":
  `ssh autoadmin@router start_pve2 && ssh autoadmin@pve2 start_gaming_vm && ssh autoadmin@gaming
  StartVRStream`, with the same `acls`, `timeout` and `maxConcurrent` as the FlatStream button;
- add "Stop Gaming Modes": `ssh autoadmin@gaming StopModes`, id `main_stop_gaming_modes`, with the
  `acls`, `timeout` and `maxConcurrent` of "Stop Gaming Server". It stops whichever mode is
  running and leaves the VM up. With the VM off it fails on the ssh connection, which is fine.

The buttons differ only in the mode name, and a mode's start trigger is `Start<Mode>`. Render them
from a Jinja loop over `['FlatStream', 'VRStream']` so the start chain exists once, as the
template's "All Commands" loop already does. 07 adds `FlatDirect` to that list. The ids become
`main_start_gaming_flatstream` / `main_start_gaming_vrstream`; nothing else refers to
`main_start_gaming`. "Stop Gaming Server" is unchanged: it shuts the VM down. Check the
whitespace in the rendered output.

Pressing a start button while the VM is already up switches modes: `start_gaming_vm` returns at
once when the VM answers ping. The button finishes when the trigger file is dropped, not when the
Streamer is up, as the Sunshine button does today.

Optional: put the start and stop buttons in one `actionGroups` entry with `maxConcurrent: 1`
(OliveTin 3000.20.0+), so a second press queues instead of overlapping.

## Acceptance

- From a phone on WiFiTrusted, "Start Gaming (VRStream)" with pve2 off ends with the headset able
  to connect with Virtual Desktop and see Playnite.
- "Start Gaming (FlatStream)" from VRStream switches to Sunshine.
- "Stop Gaming Modes" from either mode ends the session and leaves the VM answering ssh, with
  neither Sunshine nor the Streamer running.

## Comments

2026-12-01: rewritten for the renamed modes; it was "OliveTin 'Start VR' button".

2026-12-02: added the "Stop Gaming Modes" button (maintainer); the title was "OliveTin button per
mode".

2026-12-07: one VR button, "Start Gaming (VRStream)", now that MetaVR and ModVR are one mode
(maintainer).
