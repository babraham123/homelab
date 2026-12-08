# One VR mode with Playnite as the launcher: research

Research for a single VR mode, 2026-12-05: the headset shows Playnite in Virtual Desktop's desktop
view, and each game starts in the VR engine that suits it. Primary sources first. Community
reports are marked (community); claims no source confirms are marked (unverified). Nothing here
has been tried on the VM.

The spec adopted the one mode on 2026-12-07 as VRStream, with Jeshibu's Oculus plugin, and left
Rai Pal and the mode-aware launch out for now.

## Recommendation

1. **It works on paper, with no new software.** Playnite can't pick a launch method by rule, so
   each kind of game is set up once, in one of three ways:
   - a tag plus a global script (UEVR games);
   - a custom play action on the game (Rift-store games, games with a flat and a VR mode);
   - nothing (VR-only Steam games, flat games).
2. **One VR mode can replace MetaVR and ModVR.** It runs the Streamer, Playnite, and OVRService if
   Rift games turn out to need it. The switch between the two VR modes, and the `-KeepStreamer`
   handling that goes with it, would go.
3. **The Playnite scripts tell the mode by the Streamer, not by which Playnite app runs.** The
   Streamer runs only in a VR mode. The VR mode can then use the fullscreen app.
4. **Three things only the VM and headset can show:** whether Virtual Desktop moves into and out
   of a VR game on its own when Playnite starts it, whether a Rift game started through the
   Streamer passes its ownership check, and whether Titanfall 2 VR runs on VDXR.

## Launch method per kind of game

| Kind | Marked by | How Playnite starts it | Runtime |
| --- | --- | --- | --- |
| Rift-store game | Imported by the Oculus plugin | Custom play action: the Streamer with the game's exe as its argument | Virtual Desktop's Oculus runtime |
| Flat Unreal game with a UEVR profile | Tag `UEVR` | Steam's own action; a global script then runs Easy Injector | VDXR |
| Titanfall 2 VR | Its own library entry | Script play action running the mod's launcher command | OpenXR, so VDXR (unverified) |
| Steam game that is VR only | Steam's `VR` feature | Steam's own action | VDXR, or SteamVR for an OpenVR game |
| Steam game with a flat and a VR mode | Steam's `VR` feature | Second play action, URL `steam://launch/<app id>/VR` | as above |
| Everything else | nothing | Its usual action | none: it shows on Virtual Desktop's screen |

## Playnite

- **No rules or templates for play actions.** A game's play action is chosen before any script
  runs, so a "before starting" script can cancel a launch but can't change it
  ([GamesEditor.cs](https://github.com/JosefNemec/Playnite/blob/master/source/Playnite/GamesEditor.cs),
  [scripting manual](https://api.playnite.link/docs/manual/features/scriptingSupport/scriptingSupportOverview.html)).
  The only rule-driven routes are a plugin of our own (Playnite asks every plugin for play
  actions for every game) and bulk-editing one emulator-style action onto many games.
- **No VR extensions.** The addon database has Jeshibu's Oculus and Viveport libraries and
  nothing for UEVR, SteamVR or Virtual Desktop
  ([addons](https://github.com/JosefNemec/PlayniteAddonDatabase/tree/master/addons)).
  [LaunchMate](https://github.com/ASchoe311/LaunchMate) runs a program when a game with a given
  tag starts, which the global script already does.
- **Oculus plugin:** "Meta Quest/Oculus Library Plugin" by Jeshibu
  ([addon entry](https://github.com/JosefNemec/PlayniteAddonDatabase/blob/master/addons/library/Jeshibu_OculusLibrary.yaml)).
  - It reads installed Rift games from the Oculus manifests on disk; no sign-in is needed for
    that.
  - Its play action runs the game's exe directly, with the manifest's launch parameters and
    Folder tracking on the install folder
    ([OculusLibraryPlugin.cs](https://github.com/Jeshibu/Playnite-OculusLibrary/blob/master/OculusLibrary/OculusLibraryPlugin.cs)).
    Started that way a game gets no Virtual Desktop injection (see below), so each Rift game
    needs its own action.
  - The action is built at launch and not stored on the game, so a script can't read the exe
    path from it. The path and parameters come from the game's manifest, by hand.
- **Steam plugin:**
  - it sets the features `VR`, `VR Seated`, `VR Standing`, `VR Room-Scale`, `VR Gamepad`,
    `VR Keyboard / Mouse` and `VR Motion Controllers` from Steam's data, so a filter on
    Features = VR works
    ([MetadataProvider.cs](https://codeberg.org/CrowIsTaken/PlayniteExtensions/src/branch/main10/source/Libraries/SteamLibrary/SteamShared/MetadataProvider.cs));
  - it has no per-game launch option. One global setting, off by default, opens Steam's own
    launch-option picker in fullscreen mode; otherwise it runs `steam://rungameid/<id>`, which
    starts the game's default mode
    ([SteamGameController.cs](https://codeberg.org/CrowIsTaken/PlayniteExtensions/src/branch/main10/source/Libraries/SteamLibrary/SteamGameController.cs)).
- **Variables in actions:** `{InstallDir}`, `{GameId}`, `{Name}`, `{PluginId}` and others expand
  in a play action's path, arguments and tracking path
  ([manual](https://api.playnite.link/docs/manual/advanced/gameVariables.html)). For a Steam game
  `{GameId}` is the app id.
- **Scripts** can read `$Game.Tags`, `.Features`, `.Source`, `.PluginId` and
  `.InstallDirectory`.
- **Filters:** a filter preset marked "Show as quick filter in Fullscreen mode" sits in the
  fullscreen top bar and is switched with LB/RB; the last one chosen is remembered
  ([manual](https://api.playnite.link/docs/manual/features/filtersAndFiltersPresets.html)). No
  command-line argument picks a preset
  ([arguments](https://api.playnite.link/docs/manual/advanced/cmdlineArguments.html)).
- **Playnite 11** is still an alpha with no fullscreen mode and no support for Playnite 10
  plugins ([intro](https://api.playnite.link/docs/wpfdevel11/manual/intro.html)).
- No report of Playnite used inside Virtual Desktop was found.

## Virtual Desktop with an outside launcher

- **Rift-store games must start through Virtual Desktop.** The developer: the Oculus desktop app
  "won't ever detect the headset", and games using the Oculus SDK are injected when launched
  from the Games tab or the Streamer
  ([Steam forum](https://steamcommunity.com/app/382110/discussions/0/3068614788778869267)).
  Community tools wrap each game's exe as `VirtualDesktop.Streamer.exe "<game.exe>"`
  ([VRL](https://github.com/harryeffinpotter/vrl),
  [bat maker guide](https://rentry.co/ARMGDDNVDBatmaker)); the guide says a Quest needs no extra
  game arguments.
- **Steam games start normally.** The developer: "You don't have to add your game to the Games
  tab. Just launch it normally", with Steam's Desktop Game Theater off
  ([Steam forum](https://steamcommunity.com/app/382110/discussions/0/2143091644398603697)).
  Some users had to start SteamVR first; SteamVR has a "Start SteamVR when an application starts"
  setting (community).
- **Moving into VR:** an OpenXR game started from a desktop shortcut usually takes the headset
  into VR; when it stays flat, Virtual Desktop's menu has a "Switch to VR" button (community,
  [War Thunder forum](https://forum.warthunder.com/t/vr-headset-issues/190745/55)).
- **Coming back:** a "Return to desktop" option is reported, which left one user in SteamVR's
  grid after one game (community, from a search snippet only).
- **Gamepad:** "Use Touch controllers as gamepad" is in the headset app's Input tab and needs no
  driver (community,
  [UploadVR](https://uploadvr.com/virtual-desktop-quest-update-touch-controllers/)). The release
  notes mention Bluetooth controllers in desktop mode and gamepad vibration
  ([releases](https://github.com/guygodin/VirtualDesktop/releases)), which suggests a controller
  paired to the Quest reaches the PC. (unverified) whether emulation stops by itself when a VR
  game takes over.
- **Steam's VR launch option:** `steam://launch/<app id>/VR` started games straight into VR in
  2020 and 2024 reports; one says the capitals matter (community,
  [ACC](https://steamcommunity.com/app/805550/discussions/0/1637536330458523879/),
  [Dirt Rally 2.0](https://steamcommunity.com/app/690790/discussions/0/1629663905428587374)).
- **Nothing found** on switching between an Oculus-runtime, a VDXR and a SteamVR game in one
  session. A SteamVR left running after an OpenVR game is the likely snag (unverified).

## Titanfall 2 VR

"Titanfall 2 VR" by CircuitLord, installed by the
[CircuitLord VR Mod Installer](https://github.com/CircuitLord/CircuitLordVRModInstaller). Free;
the installer is open source, the mod is not. Released almost weekly in late 2026.

- **Install:** the installer finds a Steam, EA app or Xbox copy and adds Northstar, a community
  mod loader, in its own profile. The EA app must be installed and signed in even for a Steam
  copy, and the game launched flat once first. Launching from Steam or the EA app still starts
  the flat game.
- **Runtime:** OpenXR, whichever runtime is active. It was shown on a Quest 3 over Virtual
  Desktop, runtime not stated
  (community, [MIXED](https://mixed-news.com/en/linus-tech-tips-titanfall-2-vr-mod-best-experience/)).
- **Launch:** the installer's "Launch in VR" button; the installer has no launch argument. From
  its source, the button sets `TF2VR_OPENXR=1` and runs, from the game folder:

  ```text
  TF2VR\tools\crash_monitor.exe "<game>\TF2VR" "<game>\Titanfall2VRLauncher.exe"
    -profile=TF2VR -novid -nominidumps -windowed -w 1280 -h 720
    +ns_has_agreed_to_send_token 2 +ns_masterserver_hostname http://127.0.0.1:9
    +ns_report_server_to_masterserver 0 +sp_not_focus_pause 0 +not_focus_sleep 0
    +sound_without_focus 1 +hud_setting_adsDof 0 +dof_enable 0
    +mat_letterbox_aspect_threshold 0 +dvs_enable 0 +mat_viewportscale 1
    +mat_vsync_mode 0 +fps_max 0 +fps_max_use_refresh 0
  ```

  The arguments are in the mod's `TF2VR\tools\launch.json` and may change with a mod update. A
  Playnite script action can set the variable and run the same command (unverified).
- **Play:** campaign only in stable builds; motion controllers with tracked aiming and true
  stereo. Whether a gamepad works wasn't found.
- **Performance:** an RTX 3060 averaged about 50 fps at the highest game settings in the same
  video (community), so the 3060 Ti needs lower settings.
- **Pitfalls:** the VR runtime must be up before launch; a `dxgi.dll` or `d3d11.dll` left by
  another mod blocks it; Steam, the EA app and the installer must not run as administrator; VR
  saves are separate from flat ones.

## Other launchers

Looked at 2026-12-07, from search results only; none replaces Playnite for the whole library.

| Launcher | Covers without setup | Gap |
| --- | --- | --- |
| Virtual Desktop's Games tab | Rift-store and Steam VR games, started with the right injection, in a VR menu | No documented way to add an arbitrary exe, so no UEVR, Titanfall 2 VR or flat games (unverified) |
| Steam Big Picture | Steam games; remembers a game's launch option | Everything else is a hand-made non-Steam shortcut; no script hook for UEVR; one report of non-Steam games starting behind Big Picture (community); a second library beside Playnite's |
| LaunchBox / Big Box | Steam games | Big Box is paid; importing Oculus games and handling the VR launch prompt is an open request ([issue](https://bitbucket.org/jasondavidcarr/launchbox/issues/1945/oculus-home-games-import-and-steam-vr)) |
| Easy Injector's game list | UEVR games | Nothing else |

The Games tab is always there in a VR mode, so it can serve Rift-store and SteamVR games with no
Playnite setup at all. Playnite then only needs the UEVR tag, the Titanfall 2 VR entry and the
flat games; the per-game Rift actions matter only if one list for everything is wanted. People
route a game the Games tab doesn't list through Steam as a non-Steam shortcut (community,
[IL-2 forum](https://forum.il2sturmovik.com/topic/88833-running-il-2-non-steam-version-on-quest-2-using-virtual-desktop)).

## Helpers around Playnite

Looked at 2026-12-07, from search results only. Nothing is built for VR with Playnite; these
each cover a piece.

| Tool | What it adds | Worth it here |
| --- | --- | --- |
| Jeshibu's Oculus library plugin | Rift-store games in the library | Chosen (maintainer, 2026-12-07) |
| Playnite's Steam library plugin | SteamVR games, imported with Steam's `VR` features | Already installed |
| [LaunchMate](https://github.com/ASchoe311/LaunchMate) | Runs a program when a game with a given tag starts | No: the global script does the same |
| [VRL](https://github.com/harryeffinpotter/vrl) | Builds a wrapper exe that starts a Rift game through Virtual Desktop | No: last updated 2023, and a play action does the same |
| SteamVR overlays (OVR Toolkit, XSOverlay, Desktop+) | A desktop window, so Playnite, inside a running VR game | No: they need SteamVR and don't work on VDXR ([VDXR wiki](https://github.com/mbucchia/VirtualDesktop-OpenXR/wiki)) |
| OpenComposite | Runs an OpenVR game on OpenXR, so on VDXR with no SteamVR | Maybe, per game, if SteamVR gets in the way (unverified on VDXR) |
| A plugin of our own | Play actions chosen by tag or source, with tracking | Only if per-game actions become a chore |
| [Rai Pal](https://github.com/Raicuparta/rai-pal) | Finds owned games on Steam, GOG, Epic, itch and Xbox, detects each one's engine, and installs and runs UUVR (Unity) and UEVR | Yes for Unity games and for finding what can be modded; not for UEVR, which Easy Injector does |
| [PCVR Mods Installer Hub](https://github.com/Mr-Nlce/PCVR-Mods-Installer-Hub) | A catalogue of several hundred flat-to-VR mods; downloads each from its source, updates it, launches it | Optional, as an installer and updater for one-off mods |

- **Rai Pal's URL scheme is no use at launch.**
  `rai-pal://run-mod?providerId=<id>&gameId=<id>&modId=<id>` only runs a mod that has a program
  of its own, and UUVR has none; it never starts a game. It doesn't scan the EA app. How the two
  tools fit into Playnite is in
  [the next section but one](#rai-pal-and-easy-injector-side-by-side-in-playnite).
- **The Hub documents no command line.** It makes desktop shortcuts with launch options and can
  import a Playnite library (README). Some of its mods are switched on at launch ("the Hub
  activates the selected profile when you launch it"), so those need the Hub or its shortcut to
  start them. Its list includes Titanfall 2 VR, REFramework and Luke Ross's mods, and points to
  Easy Injector and Rai Pal for the engine-wide ones. A release note mentions antivirus false
  positives.
- Two UEVR injectors must not run together, so UEVR stays with Easy Injector whichever of these
  is installed.
- **Rai Pal beside Easy Injector** (from Rai Pal's source and mod database):
  - its UEVR mod is the classic `UEVRInjector.exe` from praydog's official release, kept in Rai
    Pal's own data folder and started with `--attach=<game exe>`. That build has no Mono, and it
    is the injector Easy Injector says not to run beside it. Nothing starts it unless UEVR is
    installed and run from Rai Pal, so the two coexist as long as that isn't done;
  - it only displays the profile folder under `%APPDATA%\UnrealVRMod\`, which both injectors
    share, and writes nothing there;
  - a custom mod source can define a mod that runs any exe, but its variables have the game's
    exe name and path and no Steam app id, so it can't build Easy Injector's `/launch:S<id>`;
  - UUVR is copied into the game's folder as BepInEx files, so it loads on every launch of that
    game, from any launcher and in any mode. Whether such a game still plays flat without a
    headset is (unverified). The modern UUVR build supports OpenXR and OpenVR.

## Mode-aware launch for a game with two modes

Playnite has no start-up flag of its own, and a script can't change which play action runs. A
flag still works, in two parts:

- **The flag.** Either the Streamer is running (the test the UEVR script already uses), or an
  environment variable set by the task that starts Playnite in the VR mode, which scripts and
  child processes inherit.
- **One play action that reads it.** A wrapper script takes the Steam app id and opens
  `steam://launch/<id>/VR` when the flag is set, `steam://rungameid/<id>` otherwise. The action
  is the same text for every game: the wrapper as the path, `{GameId}` as the argument, Folder
  tracking on `{InstallDir}`, library play actions unticked. Playnite's bulk edit puts it on
  every dual-mode game at once, and Folder tracking keeps playtime and the stop script working.

A "before starting" script that cancels the launch and opens the VR URL itself also works, but
Playnite then tracks nothing. Only games with both modes need any of this: a VR-only game starts
in VR by default.

## Rai Pal and Easy Injector side by side in Playnite

From both tools' source, 2026-12-07. The two meet Playnite at different moments, so they don't
collide: Rai Pal works when a mod is installed, Easy Injector when a game starts.

| | Rai Pal + UUVR (Unity) | Easy Injector + UEVR (Unreal) |
| --- | --- | --- |
| Set up per game | Install UUVR from Rai Pal | Install a profile from Easy Injector |
| What marks the game | `doorstop_config.ini` in the game's folder, pointing into Rai Pal's data | A profile folder under `%APPDATA%\UnrealVRMod\` |
| At launch | Nothing runs; the mod loads with the game | Playnite starts `UEVRDeluxe.exe /launch:<id>` |
| Playnite script | "Before starting": switch the mod on or off | "After started": inject; "after stopped": close Easy Injector |
| Runtime | OpenXR by default, so VDXR | OpenXR, so VDXR |

### Rai Pal and UUVR

- **Rai Pal has no part in a launch.** It has no "start game" link and no command line beyond
  its links, and any link opens and focuses its window
  (`crates/frontend/src/commands/os_integration.rs`, `single_instance.rs`).
- **An installed UUVR loads on every launch.** Rai Pal writes `winhttp.dll` and
  `doorstop_config.ini` next to the game's exe; BepInEx (the mod loader) and UUVR themselves sit
  under `%APPDATA%\raicuparta\rai-pal\data\installed-mods\<hash>\`, and the ini's
  `target_assembly` points there (rai-pal-db, `helpers/bepinex-loaders.ts`).
- **Switching it off for flat play:** Rai Pal has no toggle short of uninstalling, and
  uninstalling UUVR leaves BepInEx loading. Two ways that work from Playnite:
  - set `enabled` in `doorstop_config.ini` before the game starts;
  - or pass `--doorstop-enabled false` to the game. Rai Pal's ini sets
    `ignore_disable_switch=true`, which only ignores the `DOORSTOP_DISABLE` variable, not this
    argument ([UnityDoorstop](https://github.com/NeighTools/UnityDoorstop), `config.c`). Getting
    it through Steam is (unverified), so the ini edit is the safer one.
- **With no VR runtime, UUVR throws at start-up** ("Cannot initialize OpenXR Loader"); the game
  probably carries on flat with UUVR's camera code still attached (unverified). So the flat
  modes switch it off instead of relying on that.
- **UUVR settings:** `Preferred VR APi` (sic) is `OpenXr` by default, in
  `...\BepInEx\config\raicuparta.uuvr-modern.cfg`; F3 toggles VR in the game. There is no
  "start flat" setting.
- **Which games:** the modern build covers Unity 2018.4 and later on Mono. The two legacy builds
  are OpenVR only and need SteamVR running first. Unity 2020 or later on IL2CPP has no UUVR.
- **Rai Pal's game list** is a SQLite file,
  `%APPDATA%\raicuparta\rai-pal\data\databases\local-<n>.db`; table `installed_games` has each
  game's exe path, engine and engine version. A script could tag Playnite games by engine from
  it; the file name changes with Rai Pal's schema version.
- **Leave Rai Pal's own UEVR mod uninstalled** (see above).

### Easy Injector and UEVR

- **`/launch:` is its only argument** (`App.xaml.cs`). No hidden start, no close on exit.
- **Ids for every store** (`Code/GameStoreManager.cs`): `S<Steam app id>`,
  `E<Epic namespace>|<catalog item id>`, `G<GOG product id>`, `X<Xbox package>`,
  `EA<content ids joined by |>`, `W<folder path>`.
- **It keeps a game list a script can read:**
  `%APPDATA%\UEVRDeluxe\GameInstallationCache.json`, with each game's `ID`, `Name` and `EXEPath`,
  and the ids of the games it found to be Unreal. Playnite's script can look a game up there by
  install folder, so no store-specific id building and no `UEVR` tag are needed.
- **"Has a profile" is the folder** `%APPDATA%\UnrealVRMod\<exe name>\` existing. Without one,
  `/launch:` opens Easy Injector's window and does nothing, so the script checks first.
- **Already-running game:** it injects at once and brings the game to the front itself.
- **Update prompt:** once a day at most, Easy Injector asks about a new version before it
  handles `/launch:`, and the prompt needs a click (inferred from the order of the code). Its
  `LastUpdateCheckUTC` setting holds the time of the last check.
- **Its window opens in front** when started, then hands focus to the game at injection.

### Global Playnite scripts

One flag for both: the Streamer runs only in a VR mode.

```powershell
# Before starting a game: UUVR on in a VR mode, off otherwise
$vr = [bool](Get-Process VirtualDesktop.Streamer -ErrorAction SilentlyContinue)
Get-ChildItem $Game.InstallDirectory -Filter doorstop_config.ini -Recurse -Depth 2 |
    Where-Object { (Get-Content $_.FullName -Raw) -match 'rai-pal' } |
    ForEach-Object {
        (Get-Content $_.FullName) -replace '^enabled\s*=.*', "enabled = $("$vr".ToLower())" |
            Set-Content $_.FullName
    }
```

```powershell
# After a game is started: inject UEVR when the game has a profile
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

```powershell
# After a game is stopped
Get-Process UEVRDeluxe -ErrorAction SilentlyContinue | Stop-Process
```

Untested. Open points for the VM:

- whether `EXEPath` in the cache is the exe the profile folder is named after;
- whether the ini's `enabled` line has the form the first script expects, and whether Rai Pal
  rewrites the ini;
- whether a game with UUVR switched off plays flat with no trace of the mod;
- whether the daily update prompt blocks an injection, and whether writing `LastUpdateCheckUTC`
  at mode start avoids it;
- the sleep a too-early injection needs (05 sizes it).

## Example: the Subnautica games

From search results, 2026-12-07 (community throughout). Rai Pal isn't needed for any of them.

| Game | Engine | Route to VR |
| --- | --- | --- |
| Subnautica | Unity | Built-in VR, seated with a gamepad: Steam launch option `-vrmode openvr`, and `-vrmode none` for flat (reports differ on whether `none` always works). [SubmersedVR](https://github.com/Okabintaro/SubmersedVR) adds motion controls on top; it is a BepInEx mod and users run it through SteamVR |
| Subnautica: Below Zero | Unity | No official VR; a [SubmersedVR build](https://www.nexusmods.com/subnauticabelowzero/mods/118) for it exists |
| Subnautica 2 | Unreal Engine 5 | UEVR through Easy Injector. It is in early access, so updates can break a profile; guides call it unstable, and a [separate mod](https://roadtovr.com/subnautica-2-vr-mod-vr-controller-support/) adds motion controls |

SubmersedVR is a BepInEx mod in the game's folder, so like UUVR it loads on every launch and
needs the same on/off switch for flat play. The script above only matches Rai Pal's installs; a
hand-installed BepInEx mod needs a Playnite tag to match on.

## What one VR mode would change

- **Triggers:** `StartMetaVR` and `StartModVR` become one start trigger. It stops the other
  modes, puts the Mono build back in Easy Injector's JoeyHodge folder, starts OVRService if Rift
  games need it, then the Streamer and Playnite. `Stop-Modes` loses `-KeepStreamer` and also
  closes SteamVR.
- **OVRService runs beside UEVR games.** VDXR doesn't use it, so it should do no harm
  (unverified).
- **Global Playnite scripts:**
  - "after a game has started": for a game tagged `UEVR`, when a process named
    `VirtualDesktop.Streamer` exists, run `UEVRDeluxe.exe /launch:S$($Game.GameId)`;
  - "after a game has stopped": close Easy Injector.
- **Rift game:** a play action with path `VirtualDesktop.Streamer.exe`, arguments
  `"<game exe>" <manifest launch parameters>`, Folder tracking on `{InstallDir}`, and "Include
  library integration play actions" unticked. The Streamer returns at once, so tracking has to
  watch the game's folder.
- **Titanfall 2 VR:** a library entry added by hand, with a Script play action that sets
  `TF2VR_OPENXR` and waits on the command above. The Steam or EA entry stays the flat game.
- **Game with two modes:** a second play action; Playnite then shows its picker at launch.
- **Flat modes:** FlatStream and FlatDirect share the library, where Rift games and Titanfall 2
  VR can't run. A quick filter that leaves out the Oculus source and a `VR only` tag hides them.

## To check on the VM and headset

- A game started from Playnite takes the headset into VR by itself, for each of: a Rift game
  through the Streamer, a UEVR game, an OpenVR game, Titanfall 2 VR.
- Quitting each one returns to the desktop view with Playnite in front.
- A Rift game started through the Streamer passes its ownership check, with OVRService running
  and stopped.
- Playnite's Folder tracking sees a Rift game's start and stop.
- `steam://launch/<app id>/VR` still skips Steam's dialog.
- An OpenXR game started after an OpenVR game, with SteamVR still open, lands on VDXR.
- The Touch controllers drive Playnite's fullscreen app as a gamepad and go back to tracked
  controllers in a VR game.
- Titanfall 2 VR on VDXR: it starts from the script action, the frame rate on the 3060 Ti, and
  whether `crash_monitor.exe` exits with the game.
