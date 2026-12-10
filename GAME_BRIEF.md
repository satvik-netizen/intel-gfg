# Game Brief (agent: read this before every task)

## Tech rules
- Engine: Godot 4 (latest stable), GDScript only, Forward+ renderer.
- Godot path: `"C:\Users\satvi\Downloads\Godot_v4.7.2-stable_win64.exe~\Godot_v4.7.2-stable_win64.exe"` (console binary: `Godot_v4.7.2-stable_win64_console.exe` in the same folder).
- Verification: after every task, run Godot headless on this project to check for script/parse errors and fix any before reporting done.
- I am a beginner. Keep code simple and heavily commented, with one script per job.
- Use typed GDScript (e.g. `var speed: float = 6.0`).
- Put every tunable number in an `@export` var so I can tweak it in the Godot Inspector.
- Folders: res://scenes, res://scripts, res://shaders, res://data.
- Input: define actions in project.godot for keyboard+mouse AND gamepad.
- Only do the current task. Never edit files unrelated to it.
- After each task, tell me exactly which scene to open, what to press, and what I should see.

## The game
Fast third-person 3D street brawler. Original characters and setting (no Double Dragon names or art).
- Double Dragon: street gangs, groups of enemies, weapon pickups.
- Dan the Man: snappy combos, launchers, air juggles, fast movement.
- Souls-likes: tight parry window, enemy posture, stagger, riposte.
- Signature effect: anime impact frames. On powered hits there is hit-stop, a pixelated circle around the hit point, and camera shake.

## Current goal
A small PLAYABLE PROTOTYPE. Use capsules and boxes only, with no art or animations yet.

## Roadmap (build in this order, one milestone at a time)
- M1 Movement: third-person camera, run, jump, dodge-roll.
- M2 Basic combat: hitbox/hurtbox, 3-hit light combo, heavy, training dummy, hit-stop.
- M2.5 Movesets: data-driven MoveData/Moveset resources; 3 styles (Brawler, Martial Artist, Weapon).
- M3 Parry: block, parry window, posture, stagger, riposte.
- M4 Impact frames: pixelation screen shader and powered/charged attacks.
- M5 Enemies: thug AI state machine, attack-token director, player health, game over.
- M5.5 Adaptive AI: elite enemies learn player patterns (frequency + n-gram prediction, counter table,
  capped read chance, reaction delay, eye icon, F3 debug overlay). No machine learning.
- M5.7 Gadgets: energy bar filled by parries/combos, 2 slots. The gadgets are Shock Knuckles,
  Grapple Chain, Smoke Bomb, Focus Watch, and Glitch Grenade (which wipes the AI's memory).
- M6 Endless mode: waves, score, pick 1 of 3 gadgets between waves.
- M7+ Real art (Mixamo), story mode (3 stages + bosses), polish, export.
