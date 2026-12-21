# Table Hockey

Play in the browser: https://novaai77.github.io/hockey/

**Desktop version** (better graphics: ice and tin reflections, soft shadows, glow): download from

- Windows: https://novaai77.github.io/hockey/download/TinTableHockey-Windows.zip
- Linux: https://novaai77.github.io/hockey/download/TinTableHockey-Linux.tar.gz


- **Windows**: unzip `TinTableHockey-Windows.zip` and run `TinTableHockey.exe`. The first time, Windows may say
  "Windows protected your PC" because the game isn't signed: click **More info → Run anyway**.
- **Linux**: `tar xzf TinTableHockey-Linux.tar.gz && ./TinTableHockey.x86_64`

Desktop extras: F11 or Alt+Enter toggles fullscreen, Esc goes back to the menu (Esc on the menu quits).

Classic rod hockey on a 3D table. You're red, defending the net nearest the camera. First to 5 wins.

Two modes, picked on the menu:

**Retro**: plays like the real toy. Pure physics, no aim help.

| Action | Mouse | Touch |
|---|---|---|
| Slide the player nearest the puck along his slot | move the mouse | drag |
| Spin him (longer hold = harder) | hold & release | hold & release |

**Super**: arcade passing and shooting.

| Action | Keyboard | Mouse | Touch |
|---|---|---|---|
| Move along the slot (goalie: A/D or left/right) | W/S or up/down arrows | — | drag |
| Pass to the best open teammate | Z or J | left click | PASS button |
| Shoot | X or K | right click | SHOOT button |

Touch the puck and it sticks to your stick until an opponent poke-checks you (his spinning stick hits the puck or your stick).
Passes are usually clean but can be picked off now and then; the computer passes too.
Without the puck, Shoot spins your player to poke-check.

Zoom in either mode: mouse wheel, + / −, or pinch.

## Sounds
Drop your own files into `table-project/audio/` (any of `.ogg`, `.mp3`, `.wav`), named:
`horn`, `cheer`, `crowd_loop`, `menu_music`, `hit`, `board`, `ping`, `whistle`, `buzzer`, `spin`, `drop`, `click`.
Anything missing falls back to the placeholder sounds that ship with the game. Re-export the project after adding them.

## What's in here
- **Repo root**: the web build of Table Hockey (served by GitHub Pages).
- **`table-project/`**: the Godot 4.5 project. Figures are the Meshy models in `table-project/models/`.
  `table.gd` builds the table, `figure.gd` sets up the figures (paint finish, team colours, collision footprint),
  `main.gd` is the game (controls, puck physics, AI, scoring, zoom).
- **`shootout/`** and **`shootout-project/`**: the earlier goalie shootout (https://novaai77.github.io/hockey/shootout/).
- **`runner/`**: the first side-scroller (https://novaai77.github.io/hockey/runner/).
