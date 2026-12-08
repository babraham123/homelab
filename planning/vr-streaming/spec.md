# VR streaming on the gaming VM

The gaming VM gets three named modes, each started from OliveTin. One is new: **VRStream** streams
to a Meta Quest headset with [Virtual Desktop](https://www.vrdesktop.net/), a paid headset app
with a free Streamer app on the PC. The headset shows Playnite, and each game starts in the VR
engine that suits it:

- Oculus (Rift store) PC games;
- flat Unreal Engine games, with [UEVR](https://github.com/praydog/UEVR) injected by
  [Unreal Easy Injector](https://uevrdeluxe.org/);
- games with a VR mod of their own, first Titanfall 2 with
  [CircuitLord's Titanfall 2 VR](https://github.com/CircuitLord/CircuitLordVRModInstaller);
- SteamVR games;
- everything else flat, on Virtual Desktop's floating screen.

The other two modes play flat games: **FlatStream**, today's Sunshine mode, and **FlatDirect** (07,
2026-10-13), on the TV over the GPU's HDMI with no streaming.

Oculus games already work, but only by hand: `docs/guides/gaming.md` says to RDP in, run
`OVRServer_x64.exe` as admin and start the app, then connect over Air Link.

Maintainer requests 2026-10-12. On 2026-12-01 the modes were renamed and VR moved from Air Link to
Virtual Desktop. On 2026-12-07 the two VR modes, MetaVR and ModVR, became one, with Playnite as
its launcher. Research:
[virtual-desktop-research.md](virtual-desktop-research.md) (01, 04, 05),
[vr-launcher-research.md](vr-launcher-research.md) (05, 06),
[automation-research.md](automation-research.md) (02, 03) and
[playnite-research.md](playnite-research.md) (08). [airlink-research.md](airlink-research.md) and
[uevr-research.md](uevr-research.md) predate the move; each opens with what still applies. What
only the VM and headset can answer is collected in one hands-on session,
[investigation.md](investigation.md), which resolves 01, 04 and 05.

## Modes

The VM runs one mode at a time, because they all use the same GPU and its NVENC video encoder:

| Mode | Start trigger | Runs | Client |
| --- | --- | --- | --- |
| FlatStream | `StartFlatStream` | Sunshine, which opens Playnite's fullscreen app; games come from Steam | Moonlight (Apple TV, Mac) |
| VRStream | `StartVRStream` | The Virtual Desktop Streamer + Playnite's fullscreen app, which starts each game its own way; OVRService (the Oculus runtime service) if 01 finds Rift games need it | Quest, Virtual Desktop |
| FlatDirect | `StartFlatDirect` | Playnite's fullscreen app on the console session, no streaming | TV over HDMI, Bluetooth controllers |

Starting one mode stops whichever was running. One stop trigger, `StopModes`, stops them all and
leaves the VM idle; its OliveTin button is "Stop Gaming Modes". `stop_gaming_vm` on pve2 still
shuts the VM down.

VRStream streams H.265 (HEVC) with SSW on. SSW is Virtual Desktop's Synchronous Spacewarp: when
the game can't hold the headset's refresh rate, it renders at half rate and Virtual Desktop
synthesizes the frames in between.

## Decisions

- **Virtual Desktop, not Air Link or ALVR** (maintainer, 2026-12-01). One streamer serves every
  kind of VR game: it runs Rift-store games on the Oculus runtime and OpenXR games on its own
  runtime, VDXR, and it has SSW. Air Link needs the Meta Horizon Link app running and only knows
  the Oculus runtime. ALVR only serves SteamVR.
- **H.265 with SSW, set once.** The codec is chosen in the Streamer's options; the bitrate and SSW
  in the headset app's Streaming tab. The 3060 Ti has no AV1 encoder. 04 picks the bitrate, and
  HEVC or HEVC 10-bit.
- **One VR mode, not one per engine** (maintainer, 2026-12-07). The runtimes share one Streamer
  and don't get in each other's way: Rift games use Virtual Desktop's Oculus runtime, OpenXR
  games use VDXR, and OpenVR games use SteamVR. So the choice of engine belongs to the game, not
  the mode, and nothing has to switch between two games.
- **Playnite is the launcher in the headset.** It is already the front end of the flat modes, it
  runs scripts around a launch, and no other launcher covers the whole mix. It can't choose a
  launch method by rule, so each kind of game is set up once:
  - a Rift-store game is imported by Jeshibu's Oculus library plugin (maintainer, 2026-12-07) and
    gets a play action that starts it through the Streamer. Virtual Desktop injects its Oculus
    runtime only into a game it starts itself, and the plugin's own action runs the exe directly;
  - a flat Unreal game gets a profile in Easy Injector, and a global Playnite script injects it
    (below);
  - a game with its own VR mod gets its own library entry, whose play action runs the mod's
    launcher command;
  - a SteamVR game uses Steam's own play action. One that also has a flat mode is set to VR in
    Steam's launch options;
  - a flat game needs nothing.

  Virtual Desktop's own Games tab still lists Rift-store and SteamVR games, as a fallback. 05
  proves each kind in the headset.
- **Rift-store games don't need the Link app.** Virtual Desktop brings its own copy of the Oculus
  runtime. The Link app stays installed, for the Meta login and the game library, and stays
  closed. 01 finds whether OVRService must run for a game's ownership check; if so,
  `StartVRStream` starts it.
- **OpenXR games run on VDXR.** UEVR and Titanfall 2 VR render through OpenXR, and VDXR needs
  nothing from Oculus or SteamVR. SteamVR is installed for OpenVR games only; Steam starts it on
  demand and stopping the mode closes it.
- **Unreal Easy Injector, not the classic `UEVRInjector.exe`.** It bundles and updates the UEVR
  backend, finds installed games, and installs per-game profiles from its online database. The
  two injectors must not run at the same time. Its `/launch:<game id>` argument injects a running
  game with no clicks, so a global Playnite script runs it once a game that has a profile has
  started, and closes Easy Injector when the game stops. The fallback is to launch from Easy
  Injector's own game list in Virtual Desktop's desktop view.
- **UEVR games render in Mono** (maintainer, 2026-12-01). Mono is a UEVR rendering method that
  draws one view from between the eyes and shows it to both, every frame. The world loses stereo
  depth and looks like a very large screen wrapped around the player, with head tracking intact;
  in return the game renders once per frame, not twice, and one-eye-only effect bugs go away. It
  isn't in the official UEVR builds. The joeyhodge fork's build has it (maintainer, 2026-12-02),
  and Easy Injector installs that fork as its JoeyHodge backend; the fork also carries fixes for
  newer Unreal Engine versions. A fork of our own is the fallback if a game needs a fix it lacks.
  Native Stereo is the fallback rendering method. Mono is UEVR's alone: the other kinds of game
  render in stereo.
- **The scripts tell the mode by the Streamer.** One Playnite library serves all three modes. The
  injection script acts only while the Streamer is running, which is only in VRStream, so the
  same Unreal game plays flat in the flat modes. Rift-store games and Titanfall 2 VR can't run
  there; a Playnite filter hides them.
- **No RDP in the loop.** An RDP session takes the console session off the GPU, and the Streamer
  then has nothing to capture. One-time desktop steps (the Streamer's account and options, Easy
  Injector's setup, Playnite's) are done over Moonlight, which shows the console session. The
  Streamer and Playnite are started in the autologon user's console session by scheduled tasks
  with an interactive principal, since SYSTEM can't start them there.
- **One `Modes.ps1`, not chained task actions.** Every trigger's task runs `Modes.ps1 <Trigger>`;
  the stop steps are one function in it, which every start calls first. Task Scheduler doesn't
  document how chained actions wait or fail.
- **A start trigger per mode, one stop for all.** A mode's start trigger is `Start<Mode>`, so
  `StartSunshine` becomes `StartFlatStream` in 02, changed in place. `StopModes` replaces
  `StopSunshine` and stops every mode. Only one mode runs at a time and every start already stops
  the rest, so nothing needs a per-mode stop, and a stop that covers everything can't be aimed at
  a mode that isn't running.
- **Paths come from the install, not the docs.** 01 records where the Streamer and its service
  live on this VM, and 05 does the same for Easy Injector; stopping matches processes by install
  folder.
- **Nothing VR runs in the flat modes.** OVRService goes to Manual, re-applied by
  `InstallAutomation`, because a Link repair or update can set it back to Automatic. The
  Streamer's start-with-Windows option is off. Stopping VRStream also closes SteamVR and Easy
  Injector.
- **LAN only.** No Headscale ACL change: VR streaming over the mesh would add too much latency.
  Guests keep Moonlight only. The video stays on the LAN, but starting a session needs the
  internet while the headset and the VM are on different subnets (next decision).
- **Headset on WiFiTrusted.** The trusted VLAN already reaches the pve2 subnet and is in the mDNS
  bridge. The stream is routed by the pfSense VM on pve1 (WiFi → igc1 → pfSense → igc2 → pve2); 04
  checks that this holds up. Virtual Desktop finds a PC on its own subnet with a UDP broadcast,
  which doesn't cross VLANs. Across subnets it looks the PC up through its own servers, shows
  "not on same local network", and connects anyway (developer and community reports). 01 confirms
  that here and records which address the headset connects to. If the routed session is worse
  than a local one, 04 relays the broadcast on pfSense; moving the headset onto the pve2 subnet
  is the last resort.
- **Single-player games only.** Injecting into a game with anti-cheat (EAC, BattlEye) risks a ban.
  Titanfall 2 VR's stable build is the campaign, played offline.

## Out of scope

- Unity games through the UUVR mod and Rai Pal, left out for now (maintainer, 2026-12-07).
  [vr-launcher-research.md](vr-launcher-research.md) has how they would fit.
- Choosing flat or VR at launch for a game that has both. It is set to VR in Steam's launch
  options, and playing it flat means changing that by hand.
- Where the Oculus library lives. It moves with the Steam libraries when the games SSD lands
  (backup-and-dr/14).

## Issues

| # | Title | Status | Type | Blocked by |
| --- | --- | --- | --- | --- |
| [01](issues/01-virtual-desktop-in-the-vm.md) | Prove Virtual Desktop works in the VM with no RDP session | `ready-for-human` | prototype | |
| [02](issues/02-mode-triggers.md) | Mode triggers on the gaming VM: FlatStream and VRStream | `needs-info` | task | 01 |
| [03](issues/03-olivetin-mode-buttons.md) | OliveTin buttons: a start per mode, one stop | `needs-info` | task | 02 |
| [04](issues/04-network-path.md) | Measure and tune the WiFi → pfSense → pve2 stream path | `needs-info` | task | 01 |
| [05](issues/05-vr-games-from-playnite.md) | Prove each kind of VR game starts from Playnite over Virtual Desktop | `needs-info` | prototype | 01 |
| [06](issues/06-vr-library.md) | VR library: Playnite starts each game in its engine | `needs-info` | task | 02, 05 |
| [07](issues/07-flatdirect-mode.md) | FlatDirect: Playnite fullscreen on the TV over HDMI | `ready-for-human` | task | 02, 03 |
| [08](issues/08-playnite-library.md) | Playnite library: EA app games and Dolphin/Eden, controller only | `ready-for-human` | task | |
