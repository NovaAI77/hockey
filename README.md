# Table Hockey

Play: https://novaai77.github.io/hockey/

Classic rod hockey on a 3D table. You're red, defending the net nearest the camera. First to 5 wins.

| Action | Mouse | Touch |
|---|---|---|
| Slide the player nearest the puck along his slot | move the mouse | drag |
| Spin and shoot (longer hold = harder) | hold & release | hold & release |
| Zoom | mouse wheel (or + / −) | pinch |

The player you control has a gold ring under him; control switches automatically to whoever is nearest the puck.
Your goalie also tracks the puck on his own when you're controlling someone else.

## What's in here
- **Repo root**: the web build of Table Hockey (served by GitHub Pages).
- **`table-project/`**: the Godot 4.5 project. Figures are the Meshy models in `table-project/models/`.
  `table.gd` builds the table, `figure.gd` sets up the figures (paint finish, team colours, collision footprint),
  `main.gd` is the game (controls, puck physics, AI, scoring, zoom).
- **`shootout/`** and **`shootout-project/`**: the earlier goalie shootout (https://novaai77.github.io/hockey/shootout/).
- **`runner/`**: the first side-scroller (https://novaai77.github.io/hockey/runner/).
