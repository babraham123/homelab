# Virtual Desktop and Unreal Easy Injector in the gaming VM: research

Research for 01, 04 and 05, 2026-12-01 and 2026-12-02, after the VR modes moved from Air Link to
Virtual Desktop. Virtual Desktop publishes an FAQ and release notes but no reference
documentation, so much of this comes from its developer's forum posts, the VDXR source and
community reports. Community reports are marked (community); what was read out of the Streamer's
installer is marked (installer); claims no source confirms are marked (unverified).
[airlink-research.md](airlink-research.md) still holds for the VM, OVRService, the Windows
firewall profile and Wi-Fi.

## Recommendation

1. **The Streamer installs as an app and a service, in two folders.**
   - The app is `C:\Program Files\Virtual Desktop Streamer\VirtualDesktop.Streamer.exe`; its
     folder is also in the registry, at
     `HKLM\SOFTWARE\Virtual Desktop, Inc.\Virtual Desktop Streamer\Path` (VDXR source).
   - A second folder, `C:\Program Files\Virtual Desktop\`, holds `VirtualDesktop.Service.exe`,
     a Windows service, and `VirtualDesktop.Server.exe` (installer).
   - While streaming, `VirtualDesktop.Streamer.exe` and `VirtualDesktop.Server.exe` both run;
     VDXR refuses to start without the second (VDXR source).
   - The service looks built to start a process in the console user's session (installer; an
     inference from the Windows calls it imports). So `VirtualDesktop.Server.exe` may be started
     by the service and not by the Streamer.
   - For the older desktop app, the developer said the service exists so the app needn't run as
     admin, that it can be set to Manual, and that the app starting it then raises a UAC prompt.
     Whether today's Streamer asks for elevation is (unverified).
   - The only known command line is `VirtualDesktop.Streamer.exe "<game.exe>" <args>`, which
     injects a game (community).

   01 confirms these on the VM, and what is left running after the Streamer is killed.
2. **Start the Streamer from an interactive-principal task,** the same way the Link client was
   going to be started ([automation-research.md](automation-research.md#scheduled-tasks)). Turn
   its start-with-Windows option off, so the flat modes run without it. No report of starting it
   from Task Scheduler was found. A release in October 2026 fixed a crash when the headset
   connects while an RDP session is active, and an older report has the Streamer capturing
   nothing when it was started from an RDP session.
3. **Across the VLANs the headset finds the PC through Virtual Desktop's servers, not on the
   LAN.**
   - Local discovery is a UDP broadcast to `255.255.255.255`, port 38850 (community, from a
     packet capture). A broadcast stops at the router, and the mDNS bridge doesn't carry it.
   - The developer, in 2020: "If you aren't on the same subnet, you will need an internet
     connection to establish the connection as local discovery won't work." The headset then
     looks the PC up through Virtual Desktop's servers by account, and connects as long as the
     two can reach each other.
   - The headset then lists the PC as "not on same local network" and still connects
     (community). The FAQ treats that warning as a fault and suggests one router and no guest
     network.
   - (unverified) whether the headset then connects to the PC's LAN address or to the public
     one, and whether such a session is held to a lower bitrate or other limits. A connection to
     the public address would hairpin through pfSense, or fail.
   - There is no manual-IP entry (community). Remote connections use UPnP or forwarded TCP
     38810, 38820, 38830 and 38840; the ports of a local session are undocumented.
   - Local discovery can be made to cross: relay the port 38850 broadcast from WiFiTrusted to
     the pve2 subnet. The capture's author did it with an nftables rule or a small relay tool.
     On pfSense that would be a UDP broadcast relay; whether one fits is for 04.

   So 01 expects the warning, and records which address the headset connects to. 04 adds the
   relay only if the routed session is worse than a local one or doesn't connect.
4. **Rift-store games run on Virtual Desktop's own copy of the Oculus runtime.**
   - Virtual Desktop implements the Oculus PC runtime (LibOVR) itself and injects it into the
     game; it doesn't go through Revive or SteamVR (VDXR wiki; developer, 2022). VDXR, its OpenXR
     runtime, sits on top of the same code.
   - The Oculus PC software still has to be installed (developer, 2020, as reported). Whether
     OVRService or the Link app must be running is (unverified): a Rift-store game checks with
     the store that the account owns it, and that check may need the service.
   - The installer contains the strings `RestartOVRService` and `DisableOculusVirtualDevices`
     (installer), so the Streamer may restart OVRService itself. What happens with the service on
     Manual, or stopped and started under a running Streamer, is (unverified).
   - An OpenXR game on VDXR needs nothing from Oculus or SteamVR (VDXR wiki and source).

   So `StartVRStream` starts OVRService only if 01 finds Rift games need it.
5. **VDXR is picked in the Streamer and registered in the registry.**
   - The Streamer's "Preferred OpenXR runtime" is Automatic, SteamVR or VDXR; Automatic has
     meant VDXR since v1.34.8 (release notes).
   - It registers as `HKLM\SOFTWARE\Khronos\OpenXR\1\ActiveRuntime` pointing at
     `virtualdesktop-openxr.json` (VDXR source). An `XR_RUNTIME_JSON` environment variable
     overrides the registry (VDXR's author, in a UEVR issue).
   - (unverified) whether the Streamer sets `ActiveRuntime` for every game, or only for a game
     launched from its Games tab. UEVR games are started by Steam, so 05 reads the value
     while the test game runs.
   - UEVR is listed as working on VDXR's compatibility page. VDXR logs to
     `%ProgramData%\Virtual Desktop\OpenXR.log`.
6. **Codec: HEVC or HEVC 10-bit, chosen in the Streamer.** The codec list is H.264, H.264+, HEVC,
   HEVC 10-bit and AV1 10-bit. HEVC 10-bit needs an NVIDIA 1000 series or newer (release notes)
   and improves colour gradients (community). The 3060 Ti has no AV1 encoder. The HEVC ceiling is
   200 Mbps on a Quest 3 and 150 Mbps on a Quest 2 or Pro (community); guides settle on 120 to
   150 Mbps for HEVC 10-bit. v1.34.2 added 2-pass encoding for the 10-bit codecs on NVIDIA. 04
   measures HEVC against HEVC 10-bit.
7. **Fix the bitrate by hand for 04's runs.** The Streamer's "Automatically adjust bitrate" option
   runs a speed test when the headset connects and caps the bitrate from it (community). Untick
   it while measuring.
8. **SSW has three settings: Disabled, Auto, Always,** in the headset app's Streaming tab. It is
   Virtual Desktop's motion smoothing and runs on the headset, on a Quest 2 or newer, with any
   PC GPU (press). Nothing says it is limited to one runtime, and nothing says outright that it
   covers both. Guides disagree on its image quality (community), so 04 compares Auto against
   Disabled before settling on it. Measure with Virtual Desktop's performance overlay, not the
   Oculus Debug Tool: it shows frame rate, bitrate, and game, encode, network and decode latency
   (community).
9. **Unreal Easy Injector is UEVR Easy Injector, formerly UEVR Deluxe** (`oduis/UEVRDeluxe`,
   V3.5.1, 2026-11-24). From its README, installer project and source:
   - it scans installed Steam, Epic, GOG, Xbox and EA games and replaces "launcher, UEVRInjector,
     OpenXR switchers";
   - it installs to `Unreal VR Easy Injector` under Program Files, with the app at
     `win-x64\UEVRDeluxe.exe`;
   - the app runs without admin: its manifest asks for no elevation, and its voice commands
     refuse to run elevated. A helper, `Cmd\UEVRDeluxeCmd.exe`, raises a UAC prompt to update a
     backend, or to install a profile that copies files into the game's folder;
   - backends live in `UEVR\<backend>\` under the install folder, profiles in
     `%APPDATA%\UnrealVRMod\<game exe name>\` (the classic UEVR location), and its own settings
     in `%APPDATA%\UEVRDeluxe\UserSettings.ini`;
   - it installs per-game profiles from an online database, so searching needs internet access;
   - it must not run at the same time as the classic `UEVRInjector.exe`;
   - antivirus may flag it, since the backend injects into other processes.
10. **`UEVRDeluxe.exe /launch:<game id>` launches a game and injects it with no clicks.** The id
    is `S<Steam app id>` for a Steam game, and the game page's "create desktop shortcut" button
    writes a shortcut with this argument. From the source:
    - it opens the game's page and, if the game isn't running, starts it
      (`steam.exe -applaunch <id> -nohmd`), waits `DelayBeforeInjectionSec` (3 s unless
      `UserSettings.ini` says otherwise) after the game's window appears, then injects;
    - if the game is already running, it injects at once;
    - it does nothing when the game has no local profile, and a profile marked late injection is
      launched but not injected;
    - nothing watches for games: one started elsewhere is injected only on Ctrl+Alt+U, which
      injects into the foreground game;
    - `/launch:` is read only when the process starts, and nothing hands it to a running
      instance: a second start is a second process. It stays open after the game exits;
    - its Settings page shows the registry's active OpenXR runtime and changes it only when the
      user picks another. Launching a game doesn't touch it.

    So VRStream doesn't keep Easy Injector open. Playnite starts it for a game and closes it when
    the game stops.

11. **Mono comes from the joeyhodge UEVR fork, which Easy Injector already installs.**
    - `joeyhodge/UEVR` is an actively released fork with fixes for newer Unreal Engine versions
      (its README says 4.8 to 5.9; upstream says 4.8 to 5.4). It has had a Mono rendering method
      since its 2026-09-26 release: `VR_RenderingMethod=5` in a profile's `config.txt`, on D3D11
      and D3D12, OpenXR only. It can also be picked in UEVR's in-game menu.
    - Mono is only in the fork's DIBR build. Each release carries `UEVRBackend.dll`, without Mono,
      and `DIBRUEVRBackend.dll`, with Mono and DIBR, which the release notes say to rename to
      `UEVRBackend.dll`. DIBR is the fork's other extra rendering method; it warps one rendered
      view by its depth to make the second eye (release notes; not checked in the source).
    - Easy Injector's UEVR Backends page has a JoeyHodge entry. Its updater downloads both DLLs
      into `UEVR\JoeyHodge\` and injects `UEVRBackend.dll`, the build without Mono. So
      `DIBRUEVRBackend.dll` has to be copied over `UEVRBackend.dll` there, again after every
      backend update. The folder is under Program Files, so the copy needs admin.
    - The backend is chosen per profile: `uevrBackendName` in the profile's `ProfileMeta.json`,
      set on Easy Injector's Edit Profile page. A profile from the database names its own.
    - Easy Injector's Rendering Method list has no Mono entry. `VR_RenderingMethod=5` goes into
      the profile's `config_fixed.txt`, which Easy Injector merges over `config.txt` at every
      launch. What saving the Edit Profile page then writes for it is (unverified).
    - Upstream's own Mono, pull request #442 by another author, is still open on 2026-12-02, with
      one commit and no builds, and upstream's master hasn't changed since 2026-08-30. Its author
      measured about 70% more FPS than Native Stereo in one UE5 game, on D3D12 with VDXR and a
      Quest 3, which is the stack VRStream uses for UEVR games.
    - A fork of our own would start from joeyhodge's branch, build `UEVRBackend.dll` with CMake
      and MSVC, and drop it into the same folder. Nothing needs it yet.

## Sources

- **Virtual Desktop:**
  - FAQ: <https://www.vrdesktop.net/>
  - Release notes (HEVC 10-bit, H.264+): <https://github.com/guygodin/VirtualDesktop/releases>
  - Developer on the service and UAC:
    <https://steamcommunity.com/app/382110/discussions/0/1742227898991952920> and
    <https://steamcommunity.com/app/382110/discussions/0/1456202492173614426>
  - Developer on subnets and local discovery:
    <https://steamcommunity.com/app/382110/discussions/0/2272575584116004707/>
  - Developer on injecting Oculus SDK games:
    <https://steamcommunity.com/app/382110/discussions/0/5532118063936283955>
  - The Streamer started from an RDP session:
    <https://steamcommunity.com/app/382110/discussions/0/1606022547906288316/>
  - VDXR wiki, on the Oculus runtimes and on compatibility:
    <https://github.com/mbucchia/VirtualDesktop-OpenXR/wiki>
  - `XR_RUNTIME_JSON` overriding the registry: <https://github.com/praydog/UEVR/issues/78>
  - VDXR: <https://www.uploadvr.com/virtual-desktops-vdxr-runtime/>
  - Ports for remote connections: <https://portforward.com/virtual-desktop/>
- **Community:**
  - Packet capture of discovery, and relaying its broadcast:
    <https://tty.xmit.dev/blog/vr-broadcastism/>
  - Connecting while "not on same local network":
    <https://orentame.com/remote-pcvr-with-virtual-desltop/>
  - "Not on same network" with different gateways:
    <https://communityforums.atmeta.com/discussions/PairingConnection/virtual-desktop-says-not-on-same-network/862952>
  - Settings guide (SSW modes, HEVC 10-bit at 150 Mbps):
    <https://vrdiscord.com/guides/quest-wireless/virtualdesktop.html>
  - Settings by PC spec (automatic bitrate, SSW quality):
    <https://vrnavi.jp/en/virtualdesktop-settings/>
- **Unreal Easy Injector:**
  - Site: <https://uevrdeluxe.org/>
  - Source and releases: <https://github.com/oduis/UEVRDeluxe>. Read on 2026-12-02:
    `App.xaml.cs` (`/launch:`), `Pages/GamePage.xaml.cs` (launch and inject),
    `Code/Injector.cs`, `Code/OpenXRManager.cs`, `UEVRDeluxeCmd/Program.cs` (backend updater),
    `UEVRDeluxeCommon/Constants.cs` (backend URLs) and `Scripts/UEVRDeluxInstaller.ifp`.
- **UEVR:**
  - The joeyhodge fork's releases: <https://github.com/joeyhodge/UEVR/releases>. Mono arrived in
    `092726MONOMODEUEVR`.
  - Upstream's Mono pull request: <https://github.com/praydog/UEVR/pull/442>
- **Unverified:**
  - The Streamer service's registered name and startup type, whether the Streamer asks for
    elevation, and whether it runs from a scheduled task.
  - Which address the headset connects to after a lookup through Virtual Desktop's servers, and
    whether that session has lower limits.
  - Whether OVRService or the Link app must run for a Rift game, and what stopping the service
    does to a running Streamer.
  - Whether the Streamer sets the OpenXR runtime for games it didn't launch.
  - The official bitrate ceilings.
  - Whether `/launch:` from a Playnite script injects at the right moment, and what the fork's
    Mono looks like on this GPU.
