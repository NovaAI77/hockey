# Table Hockey

A 3D take on classic rod hockey: glossy tin figures on sliding rods, a neon arena, and a puck that flies.
Play it in your browser or download it for Windows or Linux.

**▶ Play now:** https://novaai77.github.io/hockey/

![Main menu](docs/screenshots/menu.jpg)

| | |
|---|---|
| ![Gameplay](docs/screenshots/gameplay.jpg) | ![After a game](docs/screenshots/over.jpg) |
| In play: the scoreboard and clock sit in the corner, and hard shots leave a streak. | After a game: change teams and go again. |

![Controls page](docs/screenshots/controls.jpg)

---

## Download

The desktop version has the best graphics: reflections on the ice and figures, soft shadows and glow.

| System | Download | Size | SHA-256 |
|---|---|---|---|
| Windows (64-bit) | [TinTableHockey-Windows.zip](https://novaai77.github.io/hockey/download/TinTableHockey-Windows.zip) | 59 MB | `d0a5c6a1602f5637c3a5cbbc4bfccd94580866ae168b1a345e308b8c1a57b6bb` |
| Linux (x86-64) | [TinTableHockey-Linux.tar.gz](https://novaai77.github.io/hockey/download/TinTableHockey-Linux.tar.gz) | 52 MB | `5e43e164b875318d9016d6ab67a1589f8054b5cf78a7e156b3d169cf602a4547` |

- **Windows:** unzip the file and run `TinTableHockey.exe`. No installer.
- **Linux:** `tar xzf TinTableHockey-Linux.tar.gz && ./TinTableHockey.x86_64`

F11 or Alt+Enter toggles fullscreen. Esc goes back to the menu, and Esc on the menu quits.

---

## How to play

You defend the net nearest the camera. First to 5 goals wins. Pick your team and the opponent on the menu,
then choose a mode:

- **Retro** plays like the real toy: pure physics, no aim help. Spin a figure to hit the puck.
- **Super** is arcade hockey: pass, shoot and poke-check. Touch the puck and it sticks to your stick
  until an opponent pokes it loose.

| Action | Keyboard & mouse | Controller | Touch |
|---|---|---|---|
| Move your player up/down his slot | W/S or ↑/↓ | right stick or d-pad ↑/↓ | drag |
| Move your goalie left/right | A/D or ←/→ | left stick or d-pad ←/→ | auto goalie |
| Shoot, or poke-check without the puck | right click, X or K | A or RT | SHOOT button |
| Pass, or poke-check without the puck | left click, Z or J | X or RB | PASS button |
| Spin (Retro) | hold and release left click | hold and release A | hold and release |
| Zoom | mouse wheel, + / − | — | pinch |
| Menu | Esc | Start | — |

- **Auto goalie:** tick it on the controls page (G on the keyboard, Y on a controller) and the computer
  plays your goalie.
- **Menus** work with a controller: d-pad or left stick to move, A to press, B to go back.

---

## Security and privacy

- **The downloads aren't code-signed.** Signing certificates cost money, so Windows will show
  "Windows protected your PC" the first time you run the game. Click **More info → Run anyway** only if you
  downloaded the file from the links above. Some antivirus programs flag unsigned games by mistake.
- **Check the file before you run it.** Compare its SHA-256 checksum with the table above:
  - Windows (PowerShell): `Get-FileHash .\TinTableHockey-Windows.zip`
  - Linux: `sha256sum TinTableHockey-Linux.tar.gz`

  If the numbers don't match, delete the file and don't run it.
- **Only download from this repository** or https://novaai77.github.io/hockey/. Copies hosted anywhere else
  aren't from this project.
- **No admin rights, no installer, no network.** The desktop game doesn't need administrator access,
  doesn't install anything, and doesn't connect to the internet.
- **No accounts, tracking or data collection.** The only thing the game saves is your settings
  (teams, mode, difficulty, volume), on your own device: in your user folder on desktop, or in your browser's
  storage on the web.
- **The web version runs in your browser's sandbox** and is hosted on GitHub Pages, which has its own
  [privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).
- **Found a security problem?** Please open an issue on this repository.

This game is provided as is, without warranty of any kind. You play and run it at your own risk.

## Disclaimer

Table Hockey is an independent fan project. It isn't affiliated with, endorsed by or connected to the NHL or
any hockey team. The three-letter city codes and colours are used only to tell teams apart; the game uses no
team names, logos or other trademarks.

## Credits

- Built with the [Godot Engine](https://godotengine.org) (MIT licence).
- Fonts: [Bungee](https://fonts.google.com/specimen/Bungee) and
  [Barlow Condensed](https://fonts.google.com/specimen/Barlow+Condensed) (SIL Open Font License).
- 3D figures made with [Meshy](https://www.meshy.ai). Intro video made with
  [ElevenLabs](https://elevenlabs.io).

---

## What's in this repository

- **Repo root:** the web build, served by GitHub Pages.
- **`download/`:** the Windows and Linux builds.
- **`table-project/`:** the Godot 4.5 project. `main.gd` is the game (controls, puck physics, AI, menus),
  `table.gd` builds the table, `arena.gd` the arena, `figure.gd` the figures.
- **`shootout/`, `shootout-project/`, `runner/`:** earlier prototypes
  ([shootout](https://novaai77.github.io/hockey/shootout/), [runner](https://novaai77.github.io/hockey/runner/)).

### Custom sounds

Drop your own files into `table-project/audio/` (`.ogg`, `.mp3` or `.wav`) and re-export the project.
Names: `ambiance` (background loop), `voice_*` (random call-outs during play), `horn`, `cheer`, `crowd_loop`,
`menu_music`, `hit`, `board`, `ping`, `whistle`, `buzzer`, `spin`, `drop`, `click`.
Missing files fall back to the built-in placeholder sounds.
