# Drifter Task Cards · Field sets

These two checks cover the new graybox. The earlier cards and their recorded statuses are retained below. No new final art, audio or later-region work is included. Use done, skipped or changed for each response.

## A · The wall remembers

**TASK** Judge the visibility of the first chalk stroke and the interval before a second appears.

**TOOL** Godot, running the Windows Field build.

**ASSET TAG** `drifter_chalk`.

**PURPOSE** Give the Drifter a quiet way to recognize a wall on another walk.

**SPEC** The first stroke is 16 mm wide and 10–24 cm long. The second is 72% as long. The stillness base starts at 3 s. Local rules change both the wait and subsequent delay. One response per mark.

**SETUP** In Field sets & exploration, use Crosscurrents with quiet mode off, reach 2 m and stillness 3 s. Stand at a partition beyond the first room and press C. Use `drifter/presets/drifter_chalk.md`.

**DRIFTER DECIDES** Compare a shorter or longer wait. Decide whether the second stroke is too easy to miss and whether the first is readable from an adjoining passage.

**EXPORT** Return UTF-8 Markdown as `drifter/drop/drifter_chalk.md`. Include your timing, reach, visibility notes and status.

**DONE WHEN** Watch one response and turn away from another after the first stroke brightens. Confirm both walls retain two strokes after leaving and returning. The second line you missed must stay out of the notebook.

**AFTER** Apply approved tuning in a later authorized pass and retest both lines and the visibility rule.

## B · Contact and its reply

**TASK** Review the distance and timing of the spatial tap.

**TOOL** Godot using the existing Field build and headphones or speakers at your normal listening level.

**ASSET TAG** `field_contact`, the procedural audio placeholder.

**PURPOSE** Let a stationary source stay behind when the Drifter moves away.

**SPEC** A 0.2 s mono test pulse at 24 kHz, with one quieter delayed reply. Holding E up to 1.5 s delays and strengthens the reply. The base delay depends on the local profile.

**SETUP** Use `drifter/presets/field_contact.md`. Compare a short tap against a held contact. Walk around a corner after another tap. Repeat with Quiet exploration enabled.

**DRIFTER DECIDES** Judge how much the room should change the timing, how close you should be and whether the response is too prominent.

**EXPORT** Return UTF-8 Markdown as `drifter/drop/field_contact.md` with listening notes and status. The current sound is a procedural test signal.

**DONE WHEN** Hear a local tap and one quieter response from its original position. Confirm the held gesture changes timing and quiet mode starts no new tap.

**AFTER** Review timing and listening notes before any approved sound work. Retest source position, mute and perception after changes.

---

# Drifter Task Cards · Field memory and the Return Notebook

The three planning cards and the seating and window checks are complete, as reported by Drifter. The two checks below are for the new running build. Report each as done, skipped or changed. The decisions can be reported directly or returned as UTF-8 Markdown in `drifter/drop/`.

## 1 · What you saw · open

**TASK** Judge whether the gap between the gesture and the change is perceptible without rushing the walk.

**TOOL** Godot, in the running Windows build or the editable project.

**ASSET TAG** `fluorescent_fixture` beyond the protected first room.

**PURPOSE** Make one physical change recognizable on a later visit. A walk without an interaction should remain quiet.

**SPEC** One response per accepted G press. Start at 1.60 s delay, 6 m range and 20% remaining output. Press G again after it settles to restore the original output. There is no loop.

**SETUP** At the desk press E → Field settings → Reset Field settings. Look up at a nearby lit panel past the first room and wait for the G prompt. Use `drifter/presets/fluorescent_fixture.md` for the review.

**DRIFTER DECIDES** Keep the timing, shorten it or make the response more gradual in a later pass. Judge the amount of light left and the distance at which the prompt feels appropriate.

**EXPORT** Save UTF-8 Markdown with the delay, distance, remaining light and status to `drifter/drop/fluorescent_fixture.md`.

**DONE WHEN** Watch one panel dim, restore it while looking away, and return to the desk. Only the dimming should appear as a new observation. Confirm the panel remains bright when revisited.

**AFTER** Apply approved values on authorization, then repeat the witnessed and missed changes and check both packs.

## 2 · Writing and return · open

**TASK** Check how it feels to write before looking at what the Field recorded.

**TOOL** Godot, in the running Return Notebook.

**ASSET TAG** `open_notebook` at the existing Return Desk.

**PURPOSE** Let a personal recollection sit beside an independently recorded change and lead back to a real place.

**SPEC** One editable left page. On the right, optional reveal, one fact at a time, a kept selection, an annotation and an optional source. The selected passage is a snapshot. Your original text stays editable.

**SETUP** Use the witnessed change above and `drifter/presets/open_notebook.md`. Sit with F, open with E, write a line and choose Reveal observations. Keep the fact, select your line, press Pair selection and add a note. Close the editor before quitting.

**DRIFTER DECIDES** Check the pace of the reveal and whether the source details should stay folded. Decide whether the pairing and return actions are easy to find.

**EXPORT** Save UTF-8 Markdown with status, reveal preference and running check at `drifter/drop/open_notebook.md`. A made-up example is sufficient. Private writing can stay in the game.

**DONE WHEN** After restarting, see writing first, reveal Kept only, find the paired text and note, and use Return to this view. Confirm the same lamp is in view. Press R to come home.

**AFTER** Review the reported choices before changing the presentation. Recheck text preservation and source return after any approved adjustment.

---

# Completed seating and window review · historical brief

The two checks below are done. The three earlier planning decisions also remain complete.

## A · Sit and stand · done

**TASK** Check the pace and height of the seated movement.

**TOOL** Godot running the seating graybox.

**ASSET TAG** `return_chair` at the Den desk.

**PURPOSE** Settle into the chair without losing track of the page or feeling pulled past the desk.

**SPEC** One slide and descent per press. The starting preset pulls back 0.43 m, lowers from 1.58 m to 1.17 m and takes 1.25 s each way. Reduced motion changes poses immediately.

**SETUP** Use the Den defaults above and `drifter/presets/return_chair.md`. Approach from behind, then from the doorway side. Press F to sit and F to stand.

**DRIFTER DECIDES** Keep the default pace, try a slower descent or choose instant motion. Compare the eye height with the desk edge.

**EXPORT** Save UTF-8 Markdown to `drifter/drop/return_chair.md` with the chosen pullback, eye height, duration and reduced motion preference.

**DONE WHEN** In the running game, sit twice from different approaches. Confirm the chair slides once, W cannot move you while seated, E reaches the notebook, and F after closing it restores your approach and lets you walk away. Repeat with reduced motion.

**AFTER** On authorization, use the reported settings as defaults and retest the same two approaches.

## B · Look up from the page · done

**TASK** Check the framing and timing of the live view into Conceptra.

**TOOL** Godot running the seating graybox.

**ASSET TAG** `den_window` across the sill, head and two jambs.

**PURPOSE** Make the place beyond the page recognizable when you walk through the doorway.

**SPEC** The clear opening starts at X 1.78 m on center, 1.48 m wide and 1.14 m high with a 0.93 m sill. A single 0.65 s glance follows a 0.15 s pause. The opening shares geometry with the Field.

**SETUP** Use the Den defaults above and `drifter/presets/den_window.md`. Start at seed 23117 in MatCap Clay. Click to capture the mouse, sit with F and use Space to switch views.

**DRIFTER DECIDES** Compare a direct turn, a brief pause and manual look. Try shifting the opening toward the door or centering it over the book.

**EXPORT** Save UTF-8 Markdown to `drifter/drop/den_window.md`. Include the center, width, height, sill, glance duration, delay and automatic look choice.

**DONE WHEN** Find the same partition from the chair and the open door. Move the mouse during a glance and check that it gives you control immediately. Confirm Space can center the book again and E opens the editor.

**AFTER** On authorization, apply the chosen framing and retest the shared view, solid sill and clear doorway. Final materials and world memory remain outside this pass.

---

# Completed planning cards · historical brief

All three were reported done. The descriptions below refer to the earlier pack build.

Use the decision presets in `drifter/presets/`. Copy the relevant file into `drifter/drop/` with the same name and fill it in, or report the decision directly. Paths are relative to the Godot project. These are plain UTF-8 notes for the handoff. They are separate from the JSON pack library.

## 1 · Taking a seat

**TASK** Choose how pulling back the chair and lowering into it should feel.

**TOOL** Godot for camera movement and interaction. Use the running graybox for the review and a plain text editor for the decision.

**ASSET TAG** `return_chair` at the Return Desk. The same mesh also appears in the Field. This interaction is scoped to the Den.

**PURPOSE** Let the transition feel deliberate and give the Drifter control over whether to look at the page or straight ahead.

**SPEC** The current chair measures 0.47 × 0.438 m on the floor and 0.895 m high. The desktop is 0.77 m high. Standing eye height is 1.58 m. Record the desired pullback in metres, seated eye height in metres, total duration in seconds, and whether to allow a reduced-motion option. One transition per action, no loop.

**SETUP** Use `drifter/presets/return_chair.md`. Start at seed 23117 with MatCap Clay. Show tags at 7 m, approach the chair from behind and compare the desk edge with the seat.

**DRIFTER DECIDES** Pull back first or lower while the chair slides. Choose the point when free look should resume and the initial gaze.

**EXPORT** Save the UTF-8 Markdown decision at `drifter/drop/return_chair.md`. No baked camera clip is needed.

**DONE WHEN** In the running build, identify `return_chair`, `return_desk` and `open_notebook`. Walk to the chair from the doorway, look ahead and down, then back away. Record which approach and transition to use.

**AFTER** After the gate, I will use the approved values for the movement graybox and expose them as settings. Verify that the chair moves back once, eye height changes continuously, free look reaches both targets, the player cannot walk while seated, and standing restores a collision-free position. Test repeated input and reduced motion.

## 2 · Looking up at Conceptra

**TASK** Decide the location of a future Den window and the motion from the page to the view.

**TOOL** Godot for the camera and sightline. Blender is the eventual frame tool if a custom mesh is needed.

**ASSET TAG** `den_window` is reserved. The current reference surface is `den_plaster` behind the desk.

**PURPOSE** Let a seated Drifter look up from writing and recognize the same Field seen through the doorway.

**SPEC** The desk spans world X 0.94 to 2.61 m. Its center is near X 1.775 m. The Den wall faces the Field at Z −3.2 m and the ceiling is 3.3 m high. Record opening width, height, sill above the floor and horizontal center in metres, then the gaze duration in seconds. Keep the existing doorway clear. The proposed movement is a single camera turn.

**SETUP** Use `drifter/presets/den_window.md`. Find the tagged wall above the notebook. Walk to the doorway and compare the visible partitions with the direction from the desk.

**DRIFTER DECIDES** Center the view above the page or offset it toward the doorway. Choose a direct glance, a brief pause before turning, or entirely manual look.

**EXPORT** Save UTF-8 Markdown at `drifter/drop/den_window.md`. A future frame would use `den_window.glb` in metres with its origin at the sill center. Frame production waits for layout approval.

**DONE WHEN** In the current build, point to the intended section of wall, confirm the doorway remains outside the proposed opening and identify one visible Field reference from the threshold. Record the framing and motion choice.

**AFTER** After approval, I will test the opening against the live streamed Field. Check that the same geometry is visible from the window and doorway, parallax follows movement, the player cannot walk through the sill, and look input can interrupt the turn without snapping. Check the notebook remains readable when looking down.

## 3 · What the notebook remembers

**TASK** Choose what belongs in a remembered observation and when the notebook should reveal it.

**TOOL** Godot for future save and retrieval logic. Use the existing notebook for review and a plain text editor for the example.

**ASSET TAG** `open_notebook`.

**PURPOSE** Preserve the writer's own words and let a kept observation lead back to its place.

**SPEC** Supply one example of a remembered sentence and one observed physical fact, each on a separate line. Specify the preferred reveal action and what to show on a quiet visit. Future records should distinguish seed, generation version, place, viewing direction, visit and observed change from private prose.

**SETUP** Use `drifter/presets/open_notebook.md`. Approach the tagged notebook and press E. Leave existing writing untouched. Put the example in the handoff file.

**DRIFTER DECIDES** Choose memory first with optional reveal, a separate observations page, or a different sequence. Decide whether location details should appear immediately or only on request.

**EXPORT** Save UTF-8 Markdown at `drifter/drop/open_notebook.md`. Keep it separate from the live notebook save.

**DONE WHEN** Open and close the current notebook, switch packs, reopen it and confirm the existing text is unchanged. Record the example pair and the desired reveal action.

**AFTER** Once authorized, I will implement the agreed memory behavior separately from the existing notebook text. Verify an observed event survives restart with its origin, an unseen event stays hidden, a source return reaches the correct seed and location, switching packs preserves the record, and a quiet visit creates no forced entry.
