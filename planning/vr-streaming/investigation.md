# VR modes: hands-on investigation

One session at the VM and headset that settles what the research couldn't: 01 (parts 1–5), 04
(part 6) and 05 (part 7). Each part ends with **Record**: write it under `## Answer` in that
ticket, then set the ticket to `Status: resolved`. Background and sources are in
[virtual-desktop-research.md](virtual-desktop-research.md),
[automation-research.md](automation-research.md) and [airlink-research.md](airlink-research.md).

The test tasks are throwaway: they are named `Test_*` and part 8 removes them. 02 and 06
build the real automation from the answers. The VM still has today's `StartSunshine` /
`StopSunshine` triggers during the session; 02 renames them.

## Before you start

- The Mac with Moonlight, the headset (charged, on the WiFiTrusted 5 GHz SSID), and its IP (pfSense
  Status > DHCP Leases).
- Virtual Desktop bought and installed on the headset, from the Meta Horizon store.
- pfSense and pve1's Proxmox UI, and the Omada controller for the AP.
- One Rift-store game installed in the Link app. For part 7, all installed from Steam and in
  Playnite: one single-player Unreal Engine game with no anti-cheat (UE4/UE5), Titanfall 2,
  Subnautica, and any flat game. The EA app installed and signed in, for Titanfall 2.
- Start the VM with OliveTin's "Start Gaming Server". PowerShell commands run in `ssh admin@gaming`
  (an elevated shell) unless a step says Moonlight or headset.
- Never RDP into the VM during the session: it takes the console session off the GPU.

## 1. Install the Streamer, and facts on the VM

Over Moonlight (the gaming VM > Desktop):

1. Download the Virtual Desktop Streamer from <https://www.vrdesktop.net/> and install it.
2. In the Streamer window: enter the Meta account's username. Untick its start-with-Windows
   option. Set the codec to HEVC and the OpenXR runtime to VDXR. Note every option's name and
   default.
3. Close the Link app if it is open, and keep it closed for the session.

Then in `ssh admin@gaming`:

```powershell
$svc = Get-CimInstance Win32_Service -Filter "Name='OVRService'"
$svc | Select-Object State, StartMode, PathName
# The Oculus install root is everything before \Support\
$root = $svc.PathName -replace '^"?(.*?)\\Support\\.*$', '$1'
$root
# The Streamer: its service, and what it runs
Get-CimInstance Win32_Service | Where-Object PathName -like '*Virtual*Desktop*' |
    Select-Object Name, DisplayName, State, StartMode, PathName
Get-Process -IncludeUserName | Where-Object Path -like '*Virtual*Desktop*' |
    Select-Object Name, Id, SessionId, UserName, Path
Get-ItemProperty HKLM:\SOFTWARE\Khronos\OpenXR\1 -Name ActiveRuntime -ErrorAction SilentlyContinue
Get-NetConnectionProfile | Select-Object InterfaceAlias, NetworkCategory
Get-NetFirewallApplicationFilter | Where-Object Program -like '*Virtual*Desktop*' |
    Get-NetFirewallRule | Select-Object DisplayName, Enabled, Direction, Action, Profile
query session
# The mode design assumes this; the reboot in part 4 checks it sticks
Set-Service OVRService -StartupType Manual
```

Keep the Streamer's exe path as `$streamer` and its service name as `$vdsvc` for the later parts;
a new `ssh` session needs them set again. The research expects
`C:\Program Files\Virtual Desktop Streamer\VirtualDesktop.Streamer.exe`, and a second folder,
`C:\Program Files\Virtual Desktop\`, with the service and `VirtualDesktop.Server.exe`.

**Record (01):** the Oculus install root; the Streamer's exe path, service name and startup type,
and its processes with their sessions; the option names from step 2; the network profile; any
Streamer firewall rule; that `query session` shows `admin` on `console`.

## 2. First connection over Moonlight, with a discovery capture

1. pfSense > Diagnostics > Packet Capture: interface **WiFiTrusted**, protocol any, host = the
   headset's IP, count 0. Start it. Start a second capture on the **PVE2** interface the same way,
   in another tab, to see what reaches the VM's subnet.
2. Keep Moonlight on the VM's desktop, with the Streamer window open.
3. Headset: open Virtual Desktop. If it lists the PC, connect, look at the desktop, then
   disconnect. A "not on same local network" warning is expected across the VLANs and isn't a
   failure by itself.
4. If the headset doesn't list the PC, or lists it and can't connect:
   - set the profile to Private:
     `Set-NetConnectionProfile -InterfaceAlias <alias> -NetworkCategory Private`;
   - if part 1 found no Streamer rule:
     `New-NetFirewallRule -DisplayName 'Virtual Desktop Streamer' -Direction Inbound -Action Allow
     -Program $streamer -Profile Private`;
   - retry, and note which change fixed it;
   - if it still fails, move the headset onto the pve2 subnet for one try, to tell a routing
     problem from an install problem.
5. Stop both captures, download them, open them in Wireshark. Look for the broadcast to
   `255.255.255.255` on UDP port 38850 (expected on WiFiTrusted only), for traffic to Virtual
   Desktop's servers before the first packet to the VM, and for the address the headset then
   connects to: the VM's own, or the public one. Note the ports of the session.
6. Optional: block the headset's internet access in pfSense for a minute and try to connect
   again, to see whether a session can start without Virtual Desktop's servers.

**Record (01):** how the headset found the PC, and the address and ports it connected to; whether
the PVE2 capture shows the broadcast; what (if anything) had to change in the firewall or profile;
whether it works across the VLANs at all, and with the internet blocked.

## 3. A scripted start, no desktop

Leave Moonlight, then from the Mac: `ssh autoadmin@gaming StopSunshine`. In `ssh admin@gaming`:

1. Stop what part 1 left running, so the start is from nothing:

   ```powershell
   Get-Process | Where-Object Path -eq $streamer | Stop-Process -Force
   Get-Service $vdsvc | Select-Object Status, StartType
   ```

2. Start the Oculus runtime from the service and see where it runs:

   ```powershell
   Start-Service OVRService
   Start-Sleep 5
   Get-Process OVRServer_x64 -IncludeUserName | Select-Object Id, SessionId, UserName
   ```

3. Register the Streamer task the way `InstallAutomation.ps1` will: from a SYSTEM task, with no
   password. Then SYSTEM starts it, as `WatchFolder.ps1` will.

   ```powershell
   @"
   Register-ScheduledTask -TaskName Test_VDStreamer -Force -Action (New-ScheduledTaskAction -Execute '$streamer') -Principal (New-ScheduledTaskPrincipal -UserId admin -LogonType Interactive) -Settings (New-ScheduledTaskSettingsSet -ExecutionTimeLimit ([TimeSpan]::Zero))
   Start-ScheduledTask -TaskName Test_VDStreamer
   "@ | Set-Content C:\Homelab\test_register.ps1
   Register-ScheduledTask -TaskName Test_AsSystem -Force `
       -Action (New-ScheduledTaskAction -Execute powershell.exe `
           -Argument '-NoProfile -ExecutionPolicy Bypass -File C:\Homelab\test_register.ps1') `
       -Principal (New-ScheduledTaskPrincipal -UserId SYSTEM -LogonType ServiceAccount -RunLevel Highest)
   Start-ScheduledTask Test_AsSystem
   Start-Sleep 10
   (Get-ScheduledTaskInfo Test_AsSystem).LastTaskResult
   Get-Process | Where-Object Path -eq $streamer | Select-Object Name, Id, SessionId
   ```

   The Streamer should be in admin's console session (the `SessionId` from part 1's
   `query session`).
4. Headset: Virtual Desktop > connect > Games tab. Start the Rift game and play a few minutes.
   Turn on the performance overlay in the Streaming tab. While it runs, note the game's exe
   path (`Get-Process | Where-Object Path -like "$root\Software\*" | Select-Object Path`).
   Then quit it and start it through the Streamer's command line:

   ```powershell
   $user = New-ScheduledTaskPrincipal -UserId admin -LogonType Interactive
   Register-ScheduledTask -TaskName Test_RiftLaunch -Force -Principal $user -Action `
       (New-ScheduledTaskAction -Execute $streamer -Argument '"<game exe path>"')
   Start-ScheduledTask Test_RiftLaunch
   ```

   Note whether the game comes up in VR the same way.
5. During play, pfSense > Diagnostics > States, filtered on the headset's IP.
6. Without the Oculus runtime: quit the game, `Stop-Service OVRService`, and try to launch the Rift
   game from the Games tab again. Note what happens, then `Start-Service OVRService` and launch it
   once more.
7. With the Streamer's service on Manual: quit the game, disconnect, then

   ```powershell
   Get-Process | Where-Object Path -eq $streamer | Stop-Process -Force
   Stop-Service $vdsvc
   Set-Service $vdsvc -StartupType Manual
   Start-ScheduledTask Test_VDStreamer
   Start-Sleep 10
   Get-Service $vdsvc | Select-Object Status, StartType
   ```

   Reconnect from the headset. If the Streamer sits on a UAC prompt (check over Moonlight after
   this part), put the service back to Automatic.
8. Optional: shut the VM down, remove the dummy plug (or unplug the TV), start it, and repeat 2–4.

**Record (01):** where `OVRServer_x64` runs (session, user); `Test_AsSystem`'s result and whether
the Streamer came up in the console session; whether the Rift game played with the Link app
closed, with the overlay numbers and feel; whether it also started through the Streamer's command
line, and its exe path; the protocols and ports in States; what step 6 showed;
whether the Streamer starts its own service from Manual without a prompt; the optional no-display
result.

## 4. Logged off, then a reboot

1. Log the console session off, then try the Streamer task:

   ```powershell
   logoff <admin's console session ID from query session>
   Start-ScheduledTask Test_VDStreamer
   Start-Sleep 5
   Get-ScheduledTaskInfo Test_VDStreamer | Select-Object LastRunTime, LastTaskResult
   ```

2. `Restart-Computer`. Once it pings again, `ssh admin@gaming` and check how long autologon takes
   and what is running:

   ```powershell
   query session
   Get-Service OVRService | Select-Object Status, StartType
   Get-Process | Where-Object Path -like '*Virtual*Desktop*' | Select-Object Name, SessionId
   ```

3. `Start-Service OVRService; Start-ScheduledTask Test_VDStreamer`, then connect from the headset
   without touching the Streamer's account.

**Record (01):** the Last Run Result with admin logged off; the boot-to-autologon time; that
OVRService came up stopped and Manual; that the Streamer didn't start by itself; whether the
account link survived the reboot.

## 5. Stop and switch back

```powershell
Get-Process | Where-Object Path -like '*Virtual*Desktop*' | Select-Object Name, Id, Path
Get-Process | Where-Object Path -eq $streamer | Stop-Process -Force
Stop-Service OVRService
Get-Process OVRServer_x64, OVRRedir, OVRServiceLauncher -ErrorAction SilentlyContinue
Get-Process | Where-Object Path -like '*Virtual*Desktop*' | Select-Object Name, Id, Path
```

Then `ssh autoadmin@gaming StartSunshine` from the Mac and connect with Moonlight. On the desktop,
check for an error left by the hard kill, and that Sunshine encodes normally with whatever
Virtual Desktop process is still running.

**Record (01):** what survived the kill and `Stop-Service`; whether Moonlight connects and streams
normally; any error after the kill.

## 6. Network path and quality (04)

1. pfSense > Services > mDNS Bridge: check that both **PVE2** and **WiFiTrusted** are selected, if
   part 2 found mDNS.
2. Omada controller: note the 5 GHz radio's current channel and width, then set a fixed non-DFS
   channel (36–48 or 149–161) at 80 MHz.
3. Start VR: `ssh autoadmin@gaming StopSunshine`, then
   `Start-Service OVRService; Start-ScheduledTask Test_VDStreamer`, and connect. Over the headset's
   desktop view, untick "Automatically adjust bitrate" in the Streamer.
4. Play the same scene for about 5 minutes per run. Set the bitrate and SSW in the headset app's
   Streaming tab, and the codec in the Streamer. Watch pve1's Proxmox UI > the pfSense VM > Summary
   for CPU.

   | Run | Codec | Bitrate | SSW | Frame rate | Network latency | Total latency | pfSense CPU | Feel |
   | --- | --- | --- | --- | --- | --- | --- | --- | --- |
   | 1 | HEVC | default | Auto | | | | | |
   | 2 | HEVC | 100 Mbps | Auto | | | | | |
   | 3 | HEVC | 150 Mbps | Auto | | | | | |
   | 4 | HEVC 10-bit | best so far | Auto | | | | | |
   | 5 | best so far | best so far | Disabled | | | | | |

   Note the highest bitrate the headset offers for each codec, and whether a codec change needs a
   reconnect.
5. Play 20 minutes at the best setting.

**Record (04):** the table, the channel and width before and after, the mDNS bridge interfaces, the
20-minute result, and the chosen bitrate, HEVC variant and SSW setting.

## 7. Games from Playnite (05)

For every game launched in the headset below, note three things: whether the headset moved into
VR by itself or needed "Switch to VR" in Virtual Desktop's menu, whether quitting came back to
the desktop view with Playnite in front, and whether Playnite showed the game running and then
stopped.

1. Set up over Moonlight (`StartSunshine` if needed):
   - **Easy Injector:** download the setup program from
     <https://github.com/oduis/UEVRDeluxe/releases> and install it; exclude its install folder
     from antivirus if Defender flags it (`Add-MpPreference -ExclusionPath <folder>`). Open it and
     let it scan. On its UEVR Backends page, install the JoeyHodge backend and accept the UAC
     prompt. Find the Unreal test game and install its profile from the database if there is one.
     On its Edit Profile page set UEVR Backend to JoeyHodge and save. Note which backend the
     profile named. Close Easy Injector, then in `ssh admin@gaming`:

     ```powershell
     $ei = 'C:\Program Files\Unreal VR Easy Injector\win-x64'
     Get-ChildItem "$ei\UEVR\JoeyHodge" | Select-Object Name, Length
     Copy-Item "$ei\UEVR\JoeyHodge\DIBRUEVRBackend.dll" "$ei\UEVR\JoeyHodge\UEVRBackend.dll"
     Get-ChildItem $env:APPDATA\UnrealVRMod
     Get-Content $env:APPDATA\UEVRDeluxe\GameInstallationCache.json
     ```

     Fix `$ei` if the install landed elsewhere. In the test game's folder under `UnrealVRMod`,
     add the line `VR_RenderingMethod=5` to `config_fixed.txt`, creating the file if needed. In
     the cache file, find the test game's `ID` and `EXEPath`.
   - **Rift game:** in Playnite, Add-ons > Browse > install "Meta Quest/Oculus Library Plugin",
     then update the library. Edit the Rift test game > Actions: add a play action with Path =
     the Streamer's exe, Arguments = `"<game exe path>"` from part 3, Tracking mode Folder,
     Tracking path `{InstallDir}`, and untick "Include library integration play actions".
   - **Titanfall 2 VR:** launch Titanfall 2 flat once. Run the installer from
     <https://github.com/CircuitLord/CircuitLordVRModInstaller/releases> (not as administrator)
     and install Titanfall 2 VR. Compare `TF2VR\tools\launch.json` in the game's folder with the
     arguments below. In Playnite, Add Game > Manually, name it "Titanfall 2 VR", and give it one
     play action of type Script:

     ```powershell
     $g = 'C:\Program Files (x86)\Steam\steamapps\common\Titanfall2'
     $env:TF2VR_OPENXR = '1'
     Start-Process "$g\TF2VR\tools\crash_monitor.exe" -WorkingDirectory $g -Wait -ArgumentList @(
         "`"$g\TF2VR`"", "`"$g\Titanfall2VRLauncher.exe`"",
         '-profile=TF2VR', '-novid', '-nominidumps', '-windowed', '-w', '1280', '-h', '720',
         '+ns_has_agreed_to_send_token', '2', '+ns_masterserver_hostname', 'http://127.0.0.1:9',
         '+ns_report_server_to_masterserver', '0', '+sp_not_focus_pause', '0',
         '+not_focus_sleep', '0', '+sound_without_focus', '1', '+hud_setting_adsDof', '0',
         '+dof_enable', '0', '+mat_letterbox_aspect_threshold', '0', '+dvs_enable', '0',
         '+mat_viewportscale', '1', '+mat_vsync_mode', '0', '+fps_max', '0',
         '+fps_max_use_refresh', '0')
     ```

   - **SteamVR game:** install SteamVR from Steam. Subnautica > Properties > Launch Options:
     `-vrmode openvr`.
   - **Playnite scripts:** in Playnite's settings, under Scripts, set "Execute after a game is
     started" to

     ```powershell
     if (Get-Process VirtualDesktop.Streamer -ErrorAction SilentlyContinue) {
         $list = Get-Content "$env:APPDATA\UEVRDeluxe\GameInstallationCache.json" -Raw |
             ConvertFrom-Json
         $dir = $Game.InstallDirectory.TrimEnd('\') + '\'
         $hit = $list.AllInstallations |
             Where-Object { $_.EXEPath.StartsWith($dir, 'OrdinalIgnoreCase') } |
             Select-Object -First 1
         if ($hit) {
             $exe = [IO.Path]::GetFileNameWithoutExtension($hit.EXEPath)
             if (Test-Path "$env:APPDATA\UnrealVRMod\$exe") {
                 Start-Process 'C:\Program Files\Unreal VR Easy Injector\win-x64\UEVRDeluxe.exe' `
                     "`"/launch:$($hit.ID)`""
             }
         }
     }
     ```

     and "Execute after a game is stopped" to

     ```powershell
     Get-Process UEVRDeluxe -ErrorAction SilentlyContinue | Stop-Process
     ```

2. Go to VR: `ssh autoadmin@gaming StopSunshine`, then

   ```powershell
   Start-Service OVRService   # leave it stopped if part 3 showed Rift games don't need it
   Start-ScheduledTask Test_VDStreamer
   $user = New-ScheduledTaskPrincipal -UserId admin -LogonType Interactive
   $playnite = 'C:\Users\admin\AppData\Local\Playnite\Playnite.FullscreenApp.exe'
   Register-ScheduledTask -TaskName Test_Playnite -Force -Principal $user -Action `
       (New-ScheduledTaskAction -Execute $playnite -Argument '--hidesplashscreen')
   # the Unreal test game's ID from the cache file: S plus its Steam app id
   Register-ScheduledTask -TaskName Test_InjectorLaunch -Force -Principal $user -Action `
       (New-ScheduledTaskAction -Execute "$ei\UEVRDeluxe.exe" -Argument '/launch:S<app id>')
   Start-ScheduledTask Test_Playnite
   (Get-ItemProperty HKLM:\SOFTWARE\Khronos\OpenXR\1).ActiveRuntime
   ```

   Connect from the headset; the desktop view should show Playnite's fullscreen app. Move
   through it with the Touch controllers as a pointer, then turn on the headset app's option to
   use them as a gamepad (Input tab) and try again. Note the option's name and which works.
3. Rift game: launch it from Playnite.
4. `/launch:` alone: `Start-ScheduledTask Test_InjectorLaunch`. Easy Injector should open, start
   the Unreal game through Steam and inject after its delay. Note whether the game comes up in
   VR with no clicks, any UAC prompt, and whether an update prompt appeared first. Quit the game
   and close Easy Injector.
5. Unreal game from Playnite: launch it in the headset. Note whether it is injected. If nothing
   happens, check the lookup by hand against the cache file. If it crashes or stays flat, add
   `Start-Sleep 5` before `Start-Process`, and raise it until it works. Quit the game and check
   that Easy Injector closed.
6. Controllers: try the Touch controllers in the game, and note whether anything has to be
   closed or clicked in the desktop view first.
7. In the UEVR menu (Insert, or L3+R3), open the Rendering Method list and confirm it shows Mono
   as the active method. If it has no Mono entry, step 1's copy didn't take.
   - Switch to Native Stereo, note the frame rate, switch back to Mono, and note it again at the
     same settings.
   - In Mono, lower the resolution scale and in-game settings until the overlay holds the
     headset's refresh rate with SSW Disabled. Then set SSW to Auto and note how half rate feels.
   - Open the profile's Edit Profile page in Easy Injector, save it, and check whether
     `config_fixed.txt` still says `VR_RenderingMethod=5`.
8. Titanfall 2 VR: launch the entry from Playnite. Note any dialog on the way, the overlay's
   Runtime field, the frame rate, and the game settings that hold it. Quit, and note whether
   Playnite saw the stop.
9. Subnautica: launch it from Playnite. Note whether Steam showed a dialog and whether SteamVR
   started by itself. Quit it, and note where the headset landed. With SteamVR still open,
   launch the Unreal game again and check the overlay's Runtime field says VDXR.
10. Flat game: launch one from Playnite, and play it on the floating screen with the Touch
    controllers as a gamepad.
11. Leftovers: `Get-Process UEVRDeluxe, vrserver, vrmonitor -ErrorAction SilentlyContinue`, the
    `ActiveRuntime` value again, and the Unreal game's profile folder.
12. Flat check: stop the Streamer
    (`Get-Process | Where-Object Path -eq $streamer | Stop-Process -Force`), then
    `ssh autoadmin@gaming StartSunshine`, and launch the Unreal game from Playnite over
    Moonlight. Confirm it plays flat and Easy Injector doesn't start.

**Record (05):** the versions and games; for each kind of game, the three notes from the top of
this part; how Playnite's fullscreen app handles in the headset; the Rift game's result; steps 4
and 5 with the sleep step 5 needed, and whether the lookup worked; controllers; the Mono and
Native Stereo frame rates, the rendering settings and overlay numbers; whether `config_fixed.txt`
survived the save; Titanfall 2 VR's runtime, frame rate and settings, and whether its script
matched `launch.json`; what Subnautica and SteamVR did; the leftovers; the flat check.

## 8. Clean up

```powershell
Unregister-ScheduledTask -TaskName Test_VDStreamer, Test_AsSystem -Confirm:$false
Unregister-ScheduledTask -TaskName Test_RiftLaunch, Test_Playnite, Test_InjectorLaunch `
    -Confirm:$false -ErrorAction SilentlyContinue
Remove-Item C:\Homelab\test_register.ps1
```

- Keep the Streamer, Easy Injector, the profile, the account link, and Playnite's plugin,
  actions and scripts.
- Put the Streamer's "Automatically adjust bitrate" back if part 6 chose it.
- Put the AP back if part 6's channel didn't help.
- Stop with OliveTin's "Stop Gaming Server".
