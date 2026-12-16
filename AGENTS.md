\# Project Rules for DBSimulator (Godot 4.3+)

\- Engine: Godot 4.3+ using GDScript ONLY with strict static typing (`var count: int = 0`, `func foo() -> void:`).

\- NEVER use Godot 3 syntax (no `Spatial`, no `KinematicBody`, no `yield`, no string-based `connect("sig", self, "fn")`). Use `Node3D`, `await`, `signal\_name.connect(callable)`, `Tween`, `SubViewport`.

\- Keep all cross-module communication strictly via `EventBus` and `GameState` autoloads.

\- Do not rely on external `.glb`, `.png`, or `.wav` assets; build clean procedural meshes (`BoxMesh`, `PlaneMesh`, `QuadMesh`, `StandardMaterial3D`) and procedural textures/audio so the project runs immediately out of the box, while keeping asset swap points clean.

\- When creating `.tscn` files, keep them minimal and valid Godot 4 format (`format=3`), or assemble child meshes cleanly inside `\_ready()` to avoid broken SubResource IDs.

\- Never modify files outside the scope explicitly requested in the current task unless adding a required signal to `event\_bus.gd`.

