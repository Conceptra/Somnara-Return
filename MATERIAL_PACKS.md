# Somnara Return · Material packs

Press **Esc** and choose **Material pack**. MatCap Clay is the first-run default. Pass A · Original textures restores the previous surface materials and photographic finish. F3 still toggles the finish. Choosing a pack restores that pack's default finish.

The menu changes materials in place. The seed, player, collision shapes, lighting, audio and notebook remain in the same session. New rooms use the selected pack. The selected ID lives in `user://material_pack.cfg`, separate from `return_notebook.txt`. A missing selection falls back to clay.

## In-game settings

Open **Esc → Pack settings**. **Load JSON…** validates an external palette, saves a separate local copy and activates it immediately. **Packs folder** opens the local library. **Rescan** picks up files added, changed or removed there. A duplicate or invalid import leaves the current palette in place. A missing active pack on rescan returns to clay.

**Show graybox asset tags** controls nearby labels. You can adjust their distance from 2 to 16 metres and their text size from 14 to 30 pixels at the game's design resolution. Labels hide during menus and notebook editing. Turn toward an object or approach it to resolve a crowded view. Matching parts share a tag. The underlying tag stays attached even when labels are hidden.

Choose a **Surface tint** and its color swatch to change a clay surface in the current room and future chunks. **Reset tints** clears only the active palette's edits. Personal settings live in the preferences file and take precedence over the pack until reset. The original textured option keeps its own material values.

## Adding a palette

Launch once to create `%APPDATA%\Godot\app_userdata\Somnara Return\packs`. Save one UTF-8 JSON file per palette there and use **Rescan** or restart. You can also load the supplied `den_plaster.json` test file directly from beside the Windows build. For example, `stone.json` can contain

```json
{
  "version": 1,
  "id": "stone",
  "name": "Stone",
  "colors": {
    "field_yellow_wall": "#d0c9bf",
    "field_carpet": "#aca7a1",
    "trim_field": "#8e8983"
  }
}
```

Each file may be up to 16 KiB. Use a unique ASCII identifier up to 48 characters, a unique display name up to 32 characters, and at least one six-digit hex color. The IDs `clay` and `pass_a` are reserved. The settings panel reports skipped invalid or duplicate packs. Hover over the message to see all issues.

Omitted colors inherit the clay palette. Supported keys are

- `den_plaster`, `den_carpet`, `ceiling_grid_den`, `trim_den`
- `field_yellow_wall`, `field_carpet`, `field_carpet_wear`, `ceiling_grid_field`, `trim_field`
- `desk_wood`, `chair_fabric`, `metal`, `notebook_cover`, `notebook_pages`, `fixture_frame`

Version 1 changes the clay palette only. The shared shader uses one generated 128 × 128 MatCap and a grain tile. The original bundled models and textures remain available for the Pass A option. External scripts, meshes, image files and archives are outside this format.

## Asset tags in the graybox

The visible identifier is the filename stem for a later art handoff. It identifies a reusable object, while a tint key identifies a surface. Each generated instance carries its own `asset_tag` metadata. For example, a `return_chair` includes both `chair_fabric` and `metal` surfaces.

| Objects | Tags |
| --- | --- |
| Den shell | `den_carpet`, `ceiling_grid_den`, `den_plaster`, `trim_den` |
| Furniture and writing | `return_desk`, `return_chair`, `open_notebook` |
| Fittings | `fluorescent_fixture`, `door_lintel`, `threshold_doorframe_baseboard`, `threshold_doorframe_plain` |
| Field shell | `field_carpet`, `field_carpet_wear`, `ceiling_grid_field`, `field_yellow_wall`, `trim_field` |
| Field structure | `field_column`, `field_soffit`, `field_slot` |

The four frame parts above the desk share the `den_window` tag and use `trim_den`. Use Esc → Den settings to adjust the opening, chair and camera. The version 1 loader reads palettes. Mesh replacement, animation and notebook records are outside this file format.
