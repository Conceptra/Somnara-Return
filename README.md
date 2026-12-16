# Somnara Return · Conceptra

This is the editable **Pass B Field** project, a first-person exploration and writing prototype built in Godot 4.7.2. Start at the Return Desk, walk through the threshold into the seeded Yellow Rooms, and come home to write. A quiet walk is a complete experience. Gameplay has no required collection or objective.

## Run it

Clone this private repository using an account or integration with read access. Open [project.godot](project.godot) in Godot 4.7.2 with Forward+ and let Godot import the assets. Run [Main.tscn](scenes/Main.tscn) with F5 in the editor. The initial seed is 23117. Existing local profiles can start on their last active seed.

With the Godot executable on your path, the same workflow from the repository root is

```sh
godot --headless --editor --path . --import
godot --path .
```

WASD walks. Click for mouse look. F sits or stands at the desk, Space looks between the page and window, and E opens the notebook. In the Field, E taps a wall, C marks it with chalk and G changes a nearby lit fixture. Hold your gaze on a mark and see what happens. Escape opens the settings. F1 shows the controls.

## Start here for AI review

The design separates three histories. The world records physical changes. The observation page reveals only witnessed events. Personal writing stays independent, with explicit pairing to a kept observation. Use a disposable Godot user profile for experiments so that testing leaves the writer’s notebook and saved worlds alone.

| Area | Read first |
| --- | --- |
| Startup, controls and Den | [main.gd](scripts/main.gd), [player_controller.gd](scripts/player_controller.gd), [den_builder.gd](scripts/den_builder.gd), [den_seat.gd](scripts/den_seat.gd) |
| Seeded generation and streaming | [field_rng.gd](scripts/field_rng.gd), [field_streamer.gd](scripts/field_streamer.gd) |
| Relationships, touch and chalk | [Field sets guide](FIELD_SETS.md), [field_rules.gd](scripts/field_rules.gd), [field_contact.gd](scripts/field_contact.gd) |
| Visits, perception and notebook | [Memory guide](FIELD_MEMORY.md), [world_memory.gd](scripts/world_memory.gd), [field_encounters.gd](scripts/field_encounters.gd), [notebook_ui.gd](scripts/notebook_ui.gd), [observation_pages.gd](scripts/observation_pages.gd) |
| Appearance and sound | [Material packs](MATERIAL_PACKS.md), [material_library.gd](scripts/material_library.gd), [room_audio.gd](scripts/room_audio.gd) |
| Testing and creative handoff | [Walk report](FIELD_WALK_REPORT.md), [tests](tests), [Drifter review cards](DRIFTER_TASK_CARDS.md) |

The [After Hours Field set](examples/after_hours.json) uses the v2 Field set loader in **Esc → Field sets & exploration**. The [Den plaster palette](examples/den_plaster.json) uses the separate v1 material pack loader in **Esc → Pack settings**. New Field selections apply to new seeds. Existing worlds keep a snapshot of their rules.

## Verification

After importing, run the acceptance scripts individually with the following command pattern. The examples exercise the pack relationships and world memory.

```sh
godot --headless --path . --script res://tests/test_field_sets.gd
godot --headless --path . --script res://tests/test_world_memory.gd
```

The suite comprises the `tests/test_*.gd` scripts except `test_utils.gd`, which is shared support. The rendered walk is a separate opt-in benchmark. The previous run sustained over 60 FPS in every rolling second, with one 33.736 ms frame. See the walk report for the test conditions.

## Scope of this snapshot

This repository includes the source, scenes, assets, Godot import descriptors, tests, sample packs and design notes. It excludes local saves, the generated Godot cache, Windows builds and raw benchmark captures. The Windows export preset retains its historical Pass A filename. Choose a fresh export destination when building a new version.

Work stopped after the Field pass. Future regions, the White Baths, the Workshop, the Chamber of Intent, Heart attachments, advanced movement, extensive AI integration and a full pack editor remain outside this snapshot.
