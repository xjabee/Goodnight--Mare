# GoodNight, Mare (Godot)

Godot 4.5 port of the Unity project in this repository. The Unity files are unchanged.

Open Godot, choose **Import**, and pick `godot/project.godot`. Press F5 to play.

## Controls

| Action | Keyboard / mouse | Gamepad |
| --- | --- | --- |
| Move | A/D or arrows | Left stick / D-pad |
| Jump, wall jump | Space | A |
| Dash | Shift | B |
| Attack | Left mouse | X |
| Heal (costs 1 courage) | E | Y |
| Pause | Esc | Start |
| Skip level (debug) | F1 | |
| Level editor | F2 | |

## Level editor

Press F2 in a level or on the main menu. F2 again plays the level as it is, saved or
not, and F2 once more goes back to editing. Shift+F2 starts playing at the mouse.
Reaching the portal in a test also returns to the editor.

| Action | Input |
| --- | --- |
| Look around | WASD, arrows or middle-drag; wheel zooms; Home shows the whole level |
| Select, Walls, Tiles, Death zone | 1, 2, 3, 4 |
| Paint / erase | Left-drag / right-drag; Shift+drag fills a box |
| Wall brush size | [ and ] |
| Copy a tile / mirror tiles | Alt+click / M |
| Move / remove an object | Drag (Ctrl snaps) / Delete or right-click |
| Mirror a portal | F |
| Grid / in-game lighting | G / L |
| Save, undo, redo | Ctrl+S, Ctrl+Z, Ctrl+Y |

Remove takes a level out of the game. Pick "Put back" in the level menu to return it.

The Walls tool picks edge and corner tiles itself. Use Tiles for grass, vines and
other decoration. Saving writes to the scene files in `scenes/levels/`, and the play
order is in `scenes/levels/level_list.tres`, so commit both.

In the standalone .exe the editor saves to `%APPDATA%\Godot\app_userdata\GoodNight, Mare\levels`
instead, and the game plays those copies from then on, even after a new build. Restore
goes back to the built-in version of a level. To move a level to another computer or into
the project, share it.

### Sharing levels

**Share...** saves the open level to a `.marelevel` file, with any unsaved changes. The
other person opens it with **Import...** or drops it on the editor window, in the .exe or
the project. They can add it as a new level or replace the one with the same name. A
replaced level is only overwritten when they save.

These files hold data only, never code, so they are safe to open. Don't pass `.tscn`
files around instead: those can contain scripts.

## Where things went

| Unity | Godot |
| --- | --- |
| PlayerMovement, PlayerCombat, PlayerSceneHandler, CourageSystem | `scripts/player.gd` |
| EnemyAI, EnemyCombat, SlimeBehavior, A* Pathfinding | `scripts/slime.gd`, path grid in `scripts/level.gd` |
| BossSlimeMechanics | `scripts/boss_slime.gd` |
| SceneHandler, LevelLoader | `scripts/game.gd` (autoload `Game`) |
| UIManager, HealPrompt, PauseManager, ending | `scripts/hud.gd` |
| Cinemachine | `scripts/follow_camera.gd` |
| Platforms, DeathZone, CourageEntity | `scripts/falling_platform.gd`, `death_zone.gd`, `courage_orb.gd` |
| LDtk levels | TileMapLayers in `scenes/levels/`, edited with `scripts/editor/` |

Speeds and distances in scripts and the Inspector are in Unity units. One unit is
one level tile, or 32 pixels (`scripts/units.gd`).

Tiles painted on a level's `Walls` layer are solid. The `Decoration` layers are not.

Levels are now edited in the game or in Godot. Don't edit the same level in both at once. Changes to the `.ldtk` files do not carry over.

## Building the Windows .exe

    <godot> --headless --path godot --export-release "Windows"

Close the game first. This writes `Build/Windows/GoodNight, Mare.exe` (ignored by git). It needs the Windows
template from Godot's 4.5.1 export templates. `export_presets.cfg` holds the path to it,
so change `custom_template/release` on another computer.
