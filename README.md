# Shootout — arcade hockey

Play: https://novaai77.github.io/hockey/

Skate in, aim, wind up, shoot. Beat the goalie as many times as you can in 60 seconds.
Every goal adds 2 seconds, streaks multiply your points, and the goalie gets sharper as you score.

| Action | Mouse / keyboard | Touch |
|---|---|---|
| Aim | move the mouse | drag |
| Shoot | hold & release left click (longer = harder, less accurate) | hold & release |
| Deke | Space / right-click | DEKE button |

Bonuses: TOP CHEESE (top corners), POST & IN, FIVE HOLE, DANGLE (goal after a deke).

## What's in here
- **Repo root**: the web build exported from Godot (served by GitHub Pages).
- **`godot-project/`**: the full Godot 4.5 project. Open `godot-project/project.godot` in Godot 4.5 to edit.
  Characters are Meshy models in `godot-project/models/`, posed procedurally (`rig.gd`).
  To re-export: Project → Export → Web (single-threaded, Compatibility renderer), output to the repo root.
- **`runner/`**: the earlier Three.js side-scroller (https://novaai77.github.io/hockey/runner/).
