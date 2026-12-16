# Somnara Return · Field memory

## A first walk

1. Leave the Den through the open doorway. Go beyond the first room and look up at a nearby lit fluorescent panel. The Den and protected first room retain their original light.
2. When **G** appears, press it once. Stay in view for about 1.6 seconds. The panel dims and remains dim across room unloads, pack switches and restarts. A second press after the response restores full output.
3. Try looking away before a change. The panel still changes. There is no entry about that missed event, even if you inspect the light later. You can also just walk. A visit on its own never adds a notebook entry.
4. Walk home. **F** sits or stands. **Space** glances between the window and book. **E** opens the notebook. Writing is available immediately and remains optional.
5. **Reveal observations** opens the right page. Newer and Older move between facts. **Show source** reveals the seed, room, fixture, version and viewpoint. **Keep** enables pairing, annotation and return. Select writing on the left and press **Pair selection** to copy just that passage. **Unpair** removes the copy from the current entry. Changes to the original writing do not edit the copy.
6. **Return to this view** restores the recorded world and standing viewpoint. It shows the place as it is now. A later change to that lamp is still there. **R** returns you to the Den on this trip. You can also walk home. The restored seed remains active.
7. **E → Field settings** adjusts the delay, viewing distance and remaining light for future responses. Earlier dimmed panels keep their own output until you restore them.

## What is saved

The application starts in the Den using the last active seed. A walk starts on entering the Field. Each visited 12 m chunk is counted once per walk. The game saves a sparse history of visited places, pending and completed fixture responses, current light levels, witnessed viewpoints, kept records, explicit pairs, annotations and the three settings. It does not serialize the generated scene. Color packs are independent of geometry.

The local profile lives under `%APPDATA%\Godot\app_userdata\Somnara Return\`. Existing writing stays in `return_notebook.txt`. The game leaves the file alone until writing is edited. The separate `field_memory\history0.json` and `history1.json` alternate as checksummed snapshots. Both can contain personal annotations and paired passages. Back up both snapshots and the text file together while the game is closed. They are ordinary local files, stored without encryption.

A pending change can finish while you are away. On startup, overdue changes resolve without adding observations. While playing, the fixture center must be in view, within range and unobstructed by collision geometry when it changes. Menus and unfocused windows do not witness events. This uses the camera, not eye tracking. The source identifies the generator version and dial settings, seed, room and lamp. A generation mismatch or an obstructed standing point prevents return.

This pass uses the existing fixture to exercise memory. It does not introduce new regions, synthetic prose, ambient sound changes or additional environmental laws.


## Verification · Pass B Memory

Godot 4.7.2, Windows. The exported executable ran for 45 frames in an isolated profile and exited with code 0. Its SHA-256 is `3b77653ca9b7cc96d1b72c6801d0cacd4e3b1f121f276d01204ac53ee16abe72`.

Two separate GPU processes confirmed that writing, the paired passage and annotation survived relaunch. From a seated notebook in seed 1001, the kept record reopened seed 23117 at X −24.0 m, Z −14.5 m, heading 0 and pitch 0.52 radians. This was an automated camera and input check.

All ten suites passed. Existing coverage includes determinism, regression, continuity, diversity, seams, walkability, the return bay, pack loading and Den seating. The new suite is `tests/test_world_memory.gd`. The full-scene headless run logged Godot’s existing dummy-renderer null-material diagnostic. The development GPU runs reported seven texture handles at shutdown. Neither appeared in the standalone launch log.

Human review of the interaction, long sessions and save performance with very large histories have not been tested.

### Memory suite

- PASS · writing before reveal
- PASS · quiet walk, protected first room
- PASS · private prose and original line endings unchanged
- PASS · solid partition prevents contact and sight
- PASS · aim identifies existing light
- PASS · one delayed response
- PASS · unseen change persists outside notebook
- PASS · looking back does not reveal missed event
- PASS · witnessed restoration
- PASS · new witnessed dim
- PASS · physical light output matches the selected level
- PASS · pack switching preserves light without compounding
- PASS · only witnessed records, source initially folded
- PASS · older witnessed fact available
- PASS · reveal provenance
- PASS · reopening always begins with writing
- PASS · another seed cannot inherit the lamp
- PASS · notebook settings survive restart
- PASS · restart restores seed and event history
- PASS · no private prose imported or rewritten
- PASS · kept passage and note survived reload
- PASS · incompatible source refused
- PASS · blocked return stays at desk in original seed
- PASS · return from seated notebook restores seed, position and direction
- PASS · source return restores walk and chair
- PASS · light level survives restart
- PASS · revisiting a place increments its walk count
- PASS · room genuinely streamed out
- PASS · regenerated room retains geometry and change
- PASS · one-step trip home
- PASS · overdue response resolved once, unseen
- PASS · no repeated delayed response
- PASS · corrupted newest slot falls back to intact snapshot
