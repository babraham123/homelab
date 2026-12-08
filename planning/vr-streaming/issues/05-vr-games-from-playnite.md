# 05. Prove each kind of VR game starts from Playnite over Virtual Desktop

Status: needs-info
Type: prototype
Repo: homelab
Source: maintainer requests 2026-10-12, 2026-12-01 and 2026-12-07; research in
  [vr-launcher-research.md](../vr-launcher-research.md),
  [virtual-desktop-research.md](../virtual-desktop-research.md) and
  [uevr-research.md](../uevr-research.md)
Blocked by: 01

Starts once 01 has the Streamer working by script.

## Question

With the Streamer and Playnite's fullscreen app running, does each kind of game, launched from
Playnite in Virtual Desktop's desktop view, come up in the headset the right way with no clicks
outside it, and come back to Playnite when it quits? 06 automates the answer.

The kinds, and what the research already says about each:

- **Rift-store game:** a play action that runs `VirtualDesktop.Streamer.exe "<game exe>"`
  (developer and community reports).
- **Flat Unreal game:** `UEVRDeluxe.exe /launch:<id>`, run by a Playnite script once the game has
  started, injects it; the joeyhodge fork's DIBR build renders it in Mono (both from source).
- **Titanfall 2 VR:** a script play action that runs the command behind the mod installer's
  "Launch in VR" button (installer source). It renders through OpenXR.
- **SteamVR game:** Steam's own play action, here Subnautica with the Steam launch option
  `-vrmode openvr` (community).
- **Flat game:** stays on Virtual Desktop's screen.

## Steps

[investigation.md](../investigation.md) part 7: set up Easy Injector, the Oculus plugin, Titanfall
2 VR and SteamVR over Moonlight, start the Streamer and Playnite by task, then launch one game of
each kind from Playnite in the headset.

## Record under ## Answer

- The versions: Easy Injector, the joeyhodge release it installed, the Titanfall 2 VR mod, and
  the test games.
- **Into and out of VR**, for each kind: whether the headset moved into the game by itself or
  needed Virtual Desktop's "Switch to VR"; whether quitting came back to the desktop view with
  Playnite in front; whether Playnite saw the game start and stop.
- **Playnite in the headset:** whether the fullscreen app is readable and usable with the Touch
  controllers, as a pointer and as an emulated gamepad; the name of the gamepad option; whether
  the controllers go back to tracking in a VR game without a click.
- **Rift game:**
  - whether it starts through the Streamer from its play action, and passes its ownership check;
  - the same with OVRService stopped, if 01 left that open;
  - whether Folder tracking on the install folder follows it.
- **UEVR game:**
  - whether `/launch:` alone launches and injects with no clicks;
  - whether the script finds the game in Easy Injector's game list from Playnite's install
    folder, and whether the profile folder is named after that exe;
  - whether `/launch:` from the "after a game has started" script injects cleanly, or lands too
    early, and the sleep that fixes it;
  - whether Easy Injector's daily update prompt holds an injection up;
  - whether Playnite still sees the game stop, and whether closing Easy Injector from the "after
    a game has stopped" script leaves anything behind;
  - with the Streamer stopped, whether the game plays flat and Easy Injector doesn't start;
  - the value of `HKLM\SOFTWARE\Khronos\OpenXR\1\ActiveRuntime` before and after, and whether
    the game rendered through VDXR with OVRService running;
  - the profile: whether it installed from the online database, which backend it names, and
    whether switching it to JoeyHodge broke anything;
  - Mono: whether `VR_RenderingMethod=5` in `config_fixed.txt` survives a launch and a save of
    the Edit Profile page, and whether a backend update put the build without Mono back;
  - performance on the 3060 Ti, from Virtual Desktop's overlay: Mono against Native Stereo at
    the same settings; the resolution scale and in-game settings that hold the headset refresh
    rate without SSW; how half rate with SSW feels;
  - how Mono looks and feels: the flat world, the UI's depth, aiming with the controllers;
  - any bug that would need a fix the fork doesn't have, which is what a fork of our own would
    be for.
- **Titanfall 2 VR:**
  - whether it runs on VDXR, and any UAC prompt or dialog on the way;
  - whether the script's arguments match the mod's `TF2VR\tools\launch.json`;
  - whether the script ends when the game does, so Playnite sees the stop;
  - the frame rate, and the game settings that hold it.
- **SteamVR game:**
  - whether SteamVR started by itself, and whether Steam showed a dialog first;
  - where the headset landed when the game quit;
  - whether a UEVR game started next, with SteamVR still open, rendered through VDXR.
- **Flat game:** how it plays on the floating screen, and with which controller.

## Comments

2026-12-01: rewritten for Virtual Desktop and Unreal Easy Injector; it was "Prove a UEVR game over
Air Link, injected without a keyboard", with the classic `UEVRInjector.exe --attach`.

2026-12-02: narrowed after reading Easy Injector's source: the command line and the Mono backend
are known, and the session now proves them. Mono comes from the joeyhodge fork (maintainer).

2026-12-07: widened from the UEVR game alone to every kind of game VRStream launches from
Playnite (maintainer); it was "Prove a UEVR game over Virtual Desktop, injected without a
keyboard".
