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
| LDtk levels | TileMapLayers in `scenes/levels/` |

Speeds and distances in scripts and the Inspector are in Unity units. One unit is
one level tile, or 32 pixels (`scripts/units.gd`).

Tiles painted on a level's `Walls` layer are solid. The `Decoration` layers are not.

Levels are now edited in Godot. Changes to the `.ldtk` files do not carry over.
