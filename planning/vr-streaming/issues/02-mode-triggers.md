# 02. Mode triggers on the gaming VM: FlatStream and VRStream

Status: needs-info
Type: task
Repo: homelab
Source: maintainer requests 2026-10-12, 2026-12-01 and 2026-12-07; research in
  [automation-research.md](../automation-research.md)
Blocked by: 01

Waiting on 01's answer: the Streamer's path and service, and whether Rift games need OVRService
running. The shape below assumes Virtual Desktop works headless with the Streamer started by a
task.

## Change

- `src/nodes/gaming/inventory.yml`: `triggers` becomes `StartFlatStream`, `StartVRStream`,
  `StopModes` and `InstallAutomation`. `StartSunshine` and `StopSunshine` go. The dispatcher
  allowlist comes from it, so `Dispatcher.ps1.j2` needs no edit.
- Replace the two Sunshine triggers where the live config names them: the OliveTin template's
  start button (03 rewrites it anyway) and the docs. The inventory test's fixture is its own
  made-up node and can keep its names.
- New `src/nodes/gaming/Modes.ps1 <Trigger>`, run as SYSTEM by every mode task. Shape in
  [automation-research.md](../automation-research.md#shape-for-02):
  - `Stop-Modes` function, which stops every mode:
    - stop SunshineService (Sunshine closes its running app, so FlatStream's Playnite goes too);
    - start `Homelab_PlayniteStop` and wait for it, so no mode starts with a Playnite left over.
      Otherwise Sunshine's own Playnite launch hands off to the running instance and exits at
      once;
    - kill whatever runs from the Streamer's install folder, and stop its service too if 01
      found it holds the encoder;
    - `Stop-Service OVRService`, then any leftover `OVRServer_x64` / `OVRRedir`.

    06 and 07 add their steps to it.
  - Every start first waits up to a minute for admin's session (`Wait-AdminSession`; autologon can
    lag the boot), then calls `Stop-Modes`. `Homelab_PlayniteStop` and everything a mode starts
    run in that session. Under the `StopModes` trigger with admin logged off, `Stop-Modes` skips
    the interactive task: Playnite lives in admin's session, so none is running.
  - `StartFlatStream`: `Stop-Modes`, then start SunshineService.
  - `StartVRStream`: `Stop-Modes`, start OVRService if 01 found Rift games need it, then
    `Start-ScheduledTask` for `Homelab_VDStreamer` and `Homelab_PlayniteFullscreen`.
  - `StopModes`: `Stop-Modes`, without waiting for a session.
  - It throws on failure, so the error lands in the task's Last Run Result and the log.
- `src/nodes/gaming/InstallAutomation.ps1`, tasks kept 1:1 with the triggers:
  - one loop registers `Homelab_<Trigger>` for each mode trigger, running `Modes.ps1 <Trigger>`.
    This replaces the inline `Start-Service` / `Stop-Service` Sunshine tasks, and unregisters
    `Homelab_StartSunshine` / `Homelab_StopSunshine`;
  - three tasks with `New-ScheduledTaskPrincipal -UserId admin -LogonType Interactive`. They
    aren't triggers: the dispatcher can't reach them directly.
    - `Homelab_VDStreamer`: action = 01's Streamer path, `-ExecutionTimeLimit ([TimeSpan]::Zero)`
      so Task Scheduler doesn't end the Streamer after the default 72 hours. `-RunLevel Highest`
      only if 01 found it needs admin;
    - `Homelab_PlayniteFullscreen`:
      `C:\Users\admin\AppData\Local\Playnite\Playnite.FullscreenApp.exe --hidesplashscreen`, the
      same command Sunshine runs, with the same time limit. 07 starts it too;
    - `Homelab_PlayniteStop`: `Playnite.DesktopApp.exe --shutdown`, a clean quit. It must run in
      admin's session: Playnite's instance mutex is per session, so from SYSTEM it finds nothing;
  - `Set-Service OVRService -StartupType Manual` on every run, since a Link repair or update can
    put it back to Automatic. The same for the Streamer's service if 01 found Manual works.
- `docs/guides/gaming.md`:
  - name the Sunshine setup FlatStream;
  - replace the manual "Install Oculus App" bullets with a VRStream section: install the Link app
    and sign in, buy Virtual Desktop on the headset, install the Streamer and enter the Meta
    username, all over Moonlight (not RDP); the Streamer's options (start with Windows off, codec
    HEVC, OpenXR runtime VDXR); the network profile and firewall rule if 01 needed them; then the
    triggers. 06 adds the games;
  - replace the Air Link and mDNS bullets with what 01 found about discovery;
  - note that an RDP session breaks a running VR session.
- `CONTEXT.md`: define **FlatStream** and **VRStream** under the gaming node.
- `docs/architecture.md` VM table: gaming is "Windows desktop for PC gaming (Sunshine streaming,
  Virtual Desktop VR)".

## Acceptance

- With the VM in FlatStream, `ssh autoadmin@gaming StartVRStream` stops Sunshine. The headset
  connects with Virtual Desktop, its desktop view shows Playnite's fullscreen app, and a Rift
  game launches from Virtual Desktop's Games tab, all without anyone touching the VM.
- `ssh autoadmin@gaming StartFlatStream` from VRStream ends the Virtual Desktop session and
  closes Playnite. Moonlight connects, and its Playnite app starts.
- `StopModes` from either mode leaves SunshineService, OVRService, the Streamer and Playnite all
  stopped, and succeeds when nothing was running.
- After a reboot, OVRService is stopped and its startup type is Manual, and the Streamer isn't
  running.
- `StartVRStream` right after the VM boots waits for the autologon session instead of failing.
- `StartSunshine` and `StopSunshine` are refused by the dispatcher, and no `Homelab_*Sunshine`
  task is left.

## Comments

2026-12-01: rewritten for the renamed modes and Virtual Desktop; it was "StartVR / StopVR triggers
on the gaming VM".

2026-12-01: the per-mode stop triggers collapsed into one, `StopModes`.

2026-12-07: MetaVR and ModVR became one mode, VRStream (maintainer). `StartVRStream` also starts
Playnite's fullscreen app, the Playnite start and stop tasks moved here from 06 and 07, and
`-KeepStreamer` went with the switch between the two VR modes.
