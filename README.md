# Breakaway — 3D hockey runner

A 2.5D side-scrolling hockey endless runner built with Three.js. No build step: it's one `index.html`.

## Controls
| Action | Keyboard | Touch |
|---|---|---|
| Jump | Space / ↑ / W | tap left half, or swipe up |
| Duck | ↓ / S (hold) | swipe down |
| Deke (defenders) / Shoot (goalie) | X / → / D / Enter | tap right half |
| Pause | P / Esc | — |

Jump broken sticks, duck flying pucks, deke defenders, grab gold pucks and energy drinks,
and shoot when "SHOOT NOW!" appears near the goalie (closer = SNIPE bonus).

## Host on GitHub Pages
1. Create a repo (e.g. `breakaway`) and add `index.html` (and an `assets/` folder once you have models).
2. Repo → **Settings → Pages** → Source: *Deploy from a branch*, Branch: `main`, folder `/ (root)`.
3. Your game will be at `https://<your-username>.github.io/breakaway/`.

## Meshy models
The `assets/` folder already holds Meshy models (skater, defender, goalie, Zamboni), compressed
with meshopt + WebP textures (~1.7 MB total). To swap in new ones, replace the GLBs or edit the
`MODELS` block near the top of the script in `index.html`. Empty a path to use the built-in stand-in:

```js
const MODELS = {
  skater:   { path: 'assets/skater_running.glb',   height: 1.85 },
  defender: { path: 'assets/defender_running.glb', height: 1.9 },
  goalie:   { path: 'assets/goalie.glb',           height: 1.6 },
  zamboni:  { path: 'assets/zamboni.glb',          length: 4.2 },
};
```

- **skater / defender**: generate a textured humanoid in an A-pose, rig it in Meshy, and download
  the **running** animation GLB. The game plays its run clip automatically and turns the model to face
  the direction of travel.
- **goalie / zamboni**: any static GLB works.
- Models are auto-scaled to the heights above and placed on the ice.
- Compress large GLBs before committing (e.g. `npx @gltf-transform/cli optimize in.glb out.glb`).
  GitHub rejects files over 100 MB; aim for a few MB each.

Suggested Meshy prompts:
- Skater: "hockey player in navy jersey with gold stripes, helmet with visor, holding hockey stick, ice skates, stylized low-poly game character, A-pose"
- Defender: "burly hockey defenseman in red jersey with black stripes, helmet, ice skates, stylized game character, A-pose"
- Goalie: "hockey goalie in crouched stance, white leg pads, black jersey, white mask, blocker and catching glove, stylized"
- Zamboni: "ice resurfacing machine, white and blue, stylized low-poly vehicle"

Note: the game loads Three.js from cdn.jsdelivr.net, so a GLB path only works when served over
http(s) (GitHub Pages or a local server like `npx serve`), not by double-clicking the file.
