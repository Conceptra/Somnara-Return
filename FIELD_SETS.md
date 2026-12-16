# Conceptra · Field sets

## A relationship has two directions

A Field set describes what can coexist at a place. One layer can follow a surface across a room, another can spread across several rooms, and a hard boundary can exclude both. At any position, each pair has two signed gains. The first says what happens to A in B’s presence. The second says what happens to B in A’s presence.

| Crosscurrents pair | Gain to A | Gain to B | What changes where they overlap |
|---|---:|---:|---|
| Chalk, Undertone | +0.80 | +0.64 | Mutualism. Each reinforces the other. A mark can carry further into places that respond quickly to stillness. |
| Chalk, Drain | −0.91 | +0.88 | Parasitism. Drain grows at Chalk’s expense, so the local blend favors shorter traces and slower replies. |
| Undertone, Drain | +0.45 | 0 | One-sided support. Undertone benefits. Drain receives no direct change from this pair. |
| Concrete | — | — | A hard region takes the entire local weight. The other layers resume beyond its edge. |

Gains act on the unnormalized influences. The displayed percentages also reflect competition for the total. Two negative values express competition. Zero on both sides is neutral.

The first set stays within the Yellow Rooms. The same walkable layout can support a different pattern of lit panels, fixture pitch, floor tone, wear and wall responses. The Den and the protected first room retain their authored conditions.

## Try it in the game

- Open **Esc → Field sets & exploration**. The top reads the active seed’s local weights, relationships and resulting axes. The selector below applies to new seeds. Changing it does not replace the rules of an existing place.
- Beyond the first room, stand close to a partition or pillar. **E** taps the wall. Holding E while stationary delays and strengthens its return, up to 1.5 seconds of pressure. Approach speed also affects reply time. Step away and the sound stays at the contact point. It can be missed.
- **C** makes a persistent chalk stroke. Look at it without moving. After the local stillness interval it brightens. A second line appears later. You may go away before it does. Returning shows what is there now. Missed changes stay out of the notebook.
- **G** still changes a nearby lit fixture. **F** sits or stands in the Den, **Space** looks between book and window and **E** opens the notebook at the desk. Reveal observations only when you want to. Keep a witnessed fact to revisit its viewpoint. **R** brings you home on that trip.
- **Quiet exploration** hides tags and suppresses Field interaction prompts, new wall and light gestures, stillness triggers and new observations. Pending changes can still finish. Ordinary visits and the world continue. Writing, walking and returning home remain available.
- **Full lighting effects** restores the previous higher-cost lighting setup. The default keeps native resolution, temporal antialiasing, ambient occlusion, glow, direct lighting, shadows and depth fog. It disables SDFGI, SSIL, volumetric fog and 2× MSAA. The game spreads newly visible distant chunks over successive frames. The player’s immediate collision neighborhood stays synchronous.

## Eight axes

Values run from 0 to 1. The panel also exposes wall reach from 1 to 3 m and a base stillness interval from 1 to 8 s. The notebook retains the independent fixture-delay controls.

| Axis | Low end | High end |
|---|---|---|
| Contact | Softer tap | Louder tap |
| Stillness | 1.5× the base wait | 0.6× the base wait |
| Residue | 10 cm chalk stroke and shorter floor wear | 24 cm stroke and longer wear |
| Perception | 3 m detection range | Up to 9 m visual and 10 m acoustic range |
| Delay | 0.55 s reply and 0.7 s second stroke | 3.5 s reply and 4.8 s second stroke before pressure and speed adjustments |
| Light | 0.66× fixture power | 1.22× fixture power |
| Hum | Lower pitch | Higher pitch and cooler light |
| Wear | Lighter, less worn carpet | Darker carpet with more frequent wear patches |

Visual changes require an unobstructed view at the time of change. Acoustic observations require an enabled, unmuted listener in range and a clear path. These are engine checks. They do not measure what you personally noticed.

## Loading and compatibility

1. In the Den, choose **Esc → Field sets & exploration → Load JSON…**. Pick `after_hours.json` beside the executable. It shifts the balance toward Drain and longer responses. The original clay and texture choices remain in the material pack menu.
2. Choose **Use selection on a new seed in the Den** or use the existing new-seed controls. The active title and fingerprint identify the rules for the current seed. An older kept observation can bring you back to its original set.
3. **Folder** opens `user://field_memory/field_sets`. **Rescan** checks local files. Each set is one data-only UTF-8 JSON file, up to 32 KiB. Use a new ID to install a variation alongside an existing file. Duplicate IDs and broken links are rejected. The version 1 color palette loader remains separate.
4. The history records a validated copy by SHA-256 fingerprint for each generator configuration and seed. A missing or changed installed file raises a warning and the saved rules continue to apply. Old memory saves with no binding acquire one on first use. An unreadable saved definition falls back to the built-in rules with a warning.

The schema uses `version` 2, `generation` `pass-a-v2-1`, a positive integer `revision`, lowercase ASCII identifier `id`, display `name`, `packs` and `links`. Each of 1–12 packs has an ID, a `hard` or `fluid` boundary, a scale of 6–160 m, a threshold of 0–0.95 and all eight axes. Each link names two different member IDs as `a` and `b` with a pair of gains in [−1, 1]. Use at most one link per unordered pair. No code is executed from a pack.

## Reproducible generation

The seed, layer ID and world-space lattice coordinates select four deterministic samples. Smooth interpolation makes the field continue through chunk seams. Hard layers above threshold compete by strength with stable ID ordering for ties. Where no hard layer wins, a fluid layer starts with its local weight. Each relationship adds the product of the original two weights times the receiving side’s gain. All pairs use the same original sample. The result is clamped, normalized with a neutral base of 0.12 and used to mix the axes. Contact samples the wall point. Lights sample the fixture position. Wear and floor tone sample the room center.

IDs, layer order, link direction and numeric representations are canonicalized for hashing. Identical generation settings, seed and set reproduce the generated conditions. Subsequent history still depends on the walk, the timing of gestures and which changes are witnessed.
