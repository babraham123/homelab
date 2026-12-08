# 06. VR library: Playnite starts each game in its engine

Status: needs-info
Type: task
Repo: homelab
Source: maintainer requests 2026-10-12, 2026-12-01 and 2026-12-07; research in
  [vr-launcher-research.md](../vr-launcher-research.md) and
  [virtual-desktop-research.md](../virtual-desktop-research.md)
Blocked by: 02, 05

Waiting on 05's answers: which launch methods work as researched, and the sleep, tracking and
settings each one needs.

## Change

- `src/nodes/gaming/Modes.ps1` (from 02):
  - `StartVRStream` first copies `DIBRUEVRBackend.dll` over `UEVRBackend.dll` in Easy Injector's
    `UEVR\JoeyHodge\` folder when the two differ. The first is the fork's build with Mono, and
    Easy Injector's backend updater puts the build without it back;
  - `Stop-Modes` also kills whatever runs from Easy Injector's install folder and from SteamVR's.
- Playnite, set up by hand over Moonlight and recorded in the guide. Playnite keeps its settings
  in its own database; nothing here is templated.
  - **Rift-store games:** install Jeshibu's "Meta Quest/Oculus Library Plugin" and update the
    library. Give each installed game one play action: path = the Streamer's exe, arguments =
    `"<game exe>"` plus the game's launch parameters, Folder tracking on `{InstallDir}`, and
    "Include library integration play actions" unticked.
  - **UEVR games,** two global scripts:
    - "after a game has started": only while a Streamer process is running, look the game up in
      Easy Injector's game list (`%APPDATA%\UEVRDeluxe\GameInstallationCache.json`) by its
      install folder. If it is there and has a profile folder under `%APPDATA%\UnrealVRMod\`,
      run `UEVRDeluxe.exe /launch:<its id>`. Easy Injector finds the game running and injects;
    - "after a game has stopped": close Easy Injector, so the next game starts a fresh one. It
      reads `/launch:` only at startup;
    - a game injected too early gets a sleep in the first script, sized by 05. If 05 found the
      lookup unreliable, the script goes by a `UEVR` tag and `S<Steam app id>` instead. If 05
      found the daily update prompt blocks an injection, `StartVRStream` also sets
      `LastUpdateCheckUTC` in Easy Injector's `UserSettings.ini`.
  - **Titanfall 2 VR:** a library entry added by hand, with one Script play action that sets
    `TF2VR_OPENXR=1` and waits on the mod's launcher command, as 05 proved it. The Steam or EA
    entry stays the flat game.
  - **SteamVR games:** install SteamVR. Nothing in Playnite; a game that also has a flat mode
    gets its VR launch option in Steam.
  - **Flat modes:** a filter preset shown as a quick filter in fullscreen, leaving out the Oculus
    source and the Titanfall 2 VR entry.
- `docs/guides/gaming.md`, in the VRStream section from 02:
  - install, over Moonlight: Unreal Easy Injector, then its JoeyHodge backend from the UEVR
    Backends page (one UAC prompt), its folder excluded from antivirus, and no classic
    `UEVRInjector.exe` running beside it;
  - adding a UEVR game: install its profile from Easy Injector's database, set the profile's
    UEVR Backend to JoeyHodge, and put `VR_RenderingMethod=5` (Mono) in its `config_fixed.txt`
    under `%APPDATA%\UnrealVRMod\`;
  - updating the backend in Easy Injector, and that the next `StartVRStream` puts the Mono build
    back;
  - the Oculus plugin, and the play action a Rift game needs;
  - the two global scripts, in full;
  - Titanfall 2 VR: the EA app signed in, the game launched flat once, CircuitLord's installer,
    the Playnite entry and its script, and re-checking the script against the mod's
    `launch.json` after a mod update;
  - SteamVR, and setting a game's VR launch option in Steam;
  - Virtual Desktop's Games tab as the fallback for Rift-store and SteamVR games;
  - 05's settings: the resolution scale for UEVR, the game settings for Titanfall 2 VR;
  - the anti-cheat warning.

## Acceptance

All in the headset, with nobody touching the VM:

- A Rift-store game launched from Playnite comes up in VR, and quitting it returns to Playnite.
- The 05 UEVR test game launched from Playnite comes up in VR with its profile, in Mono.
  Quitting it closes Easy Injector, and launching it again injects again.
- After a backend update in Easy Injector, `StartVRStream` leaves `UEVRBackend.dll` identical to
  `DIBRUEVRBackend.dll` in the JoeyHodge folder.
- An Unreal game without a profile launches flat, and Easy Injector doesn't start.
- "Titanfall 2 VR" launched from Playnite comes up in VR, and quitting it returns to Playnite.
- A SteamVR game launched from Playnite comes up in VR; a UEVR game launched after it still
  works.
- In FlatStream, the 05 UEVR test game launched from Playnite over Moonlight plays flat, with no
  injection attempt, and the flat filter hides the Rift games and Titanfall 2 VR.
- `StartFlatStream` and `StopModes` from VRStream leave no Easy Injector, SteamVR, Playnite or
  Streamer running.

## Comments

2026-12-01: rewritten for the renamed modes, Virtual Desktop and Unreal Easy Injector; it was
"UEVR mode: StartUEVR trigger, Playnite injection, OliveTin button", built on OVRService, the Link
desktop view and a `uevr_inject.ps1` wrapper around `UEVRInjector.exe --attach`.

2026-12-02: Easy Injector is started per game by a Playnite script, not at mode start, so
`Homelab_EasyInjector` went; the mode's start keeps the joeyhodge fork's Mono build in place.

2026-12-07: ModVR merged into VRStream (maintainer), so the trigger, the Playnite tasks and the
OliveTin button moved to 02 and 03. This issue is now the library: how Playnite starts Rift-store
games (Jeshibu's Oculus plugin, maintainer), UEVR games, Titanfall 2 VR and SteamVR games. It was
"ModVR: StartModVR trigger, Easy Injector, OliveTin button".
