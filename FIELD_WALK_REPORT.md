# Pass B · Field sets and walking performance

**Sustained 60 FPS passed. The stricter every-frame target failed once.** A 15-minute automated walk in the shipped Windows build recorded 255,056 process-frame intervals. Every complete rolling second contained at least 123 frames. The longest frame was 33.736 ms. The next longest was 15.025 ms.

| Check | Result | Measurement |
| --- | --- | --- |
| Extended walk | PASS | 900.001 seconds, 2,179.9 m, 39 distinct chunks, 1,525 chunk loads |
| Full rolling second above 60 FPS | PASS | Minimum 123 frames, starting at 402.634 s |
| Whole seconds aligned to start | PASS | 125–344 FPS over 900 complete seconds |
| Average frame rate | PASS | 283.40 FPS |
| Every frame under 16.667 ms | FAIL | Frame 14,115 ended at 52.528 s and took 33.736 ms |
| Distribution | Measured | Median 3.383 ms, p99 7.108 ms, p99.9 9.489 ms |
| Hard and fluid regions | PASS | 2 hard and 36 fluid chunk centers plus the protected first room |
| Release log | PASS | No errors or warnings in the completed walk log |
| Delivered executable | PASS | SHA-256 matched the copy used for measurement |

The hitch occurred in an interval with seven chunk loads. This timing alone does not establish the cause. All samples from the completed timed walk are included. The earlier interrupted run stopped at 388 m with a smaller viewport. Its data is excluded.

## Measurement conditions

Godot 4.7.2 Forward+, Vulkan, NVIDIA GeForce RTX 2070. A borderless window rendered offscreen at 1920 × 1080, scale 1.0, VSync disabled, default lighting, clay materials, asset tags on and quiet mode off. The audio driver was Dummy. The run used seed 23117, the built-in set and an isolated profile. An eight-second warm-up and setup preceded the timed portion.

The harness steered the regular character using simulated forward input with collision on a repeating route of 1,139 waypoints. It reasserted forward input 6 times. No teleports were used during measurement. The test measures time between engine process frames. It does not measure monitor presentation, physical input latency, subjective listening, manual movement feel or performance at the optional full lighting setting.

The raw monitor also emitted approximate one-second buckets ending at the next complete frame. For the rolling calculation, the raw frame completions were counted in (t, t + 1 s] at zero and at every frame completion that left a full second in the recording. The minimum was 123. Exact aligned seconds and approximate engine buckets use different boundaries.

**Executable** `Somnara-Return-PassB-Field.exe`

**SHA-256** `055340c1a93313631ab3748d545aea751177b0bf3fa54e2e2c2bf79243472e28`

## Functional acceptance

All 11 suites passed. The benchmark harness subsequently gained viewport checks and recovery of simulated forward input. The final release ran the extended route with those checks active.

| Suite | Result | Evidence |
|---|---|---|
| Field sets | PASS | 25 checks including 120 sampled sites, order independence, missing set recovery, contact, quiet mode and chalk |
| World memory | PASS | 33 checks including return and restart |
| Seating | PASS | 22 checks |
| Palette loader | PASS | 13 checks including malformed input and fallback |
| Determinism | PASS | 400 chunks in different build orders |
| Regression | PASS | Existing generator baseline matched |
| Continuity | PASS | 757 neighboring pairs and 30 macro cells |
| Seams | PASS | 760 neighboring pairs and 461 crossings with zero errors |
| Diversity | PASS | 45.12 distinct layouts on average in the sampled windows |
| Walkability | PASS | Five seeds passed the existing clearance gates |
| Return bay | PASS | View, entry, return and solid flank verified |
| External Field set | PASS | After Hours loaded in the GPU build and became active on a new seed |
| Rendered chalk reaction | PASS | Stroke, stillness and second line recorded with three witnessed changes |

The headless development checks retained the dummy renderer’s null-material diagnostic. A development GPU capture reported seven texture handles at shutdown. Neither appeared in the final standalone walk log.

The evidence ZIP beside the executable includes frame intervals in microseconds, one-second counts, the raw walk summary and engine logs. The two pending Drifter reviews concern chalk readability and the sound of the contact response. No deferred region or tool was started.

### Test Field Sets

- PASS input order has no influence
- PASS integer and JSON float round trip
- PASS hard exclusion, overlapping flows and signed influences
- PASS 120 sites reproduce under reordered definitions
- PASS unknown partner rejected
- PASS invalid axis rejected
- PASS incompatible generation rejected
- PASS new set loads without changing existing seed
- PASS duplicate refused
- PASS new seed uses selection
- PASS missing dependency warns and preserves active world
- PASS original seed restores prior set
- PASS character faces a real Field partition
- PASS quiet exploration makes no new contact
- PASS wall tap and scheduled echo
- PASS delayed spatial sound plays and is witnessed
- PASS chalk persists at aimed wall
- PASS stillness away from a mark does nothing
- PASS watchful stillness arms a single change
- PASS looking away hides the physical consequence
- PASS both chalk lines are tagged
- PASS marks and once-only effects survive restart
- PASS canonical identity reload
- PASS saved copy recovers missing pack on a later visit
- PASS kept chalk record returns to viewpoint

### Test World Memory

- PASS writing before reveal
- PASS quiet walk, protected first room
- PASS private prose and original line endings unchanged
- PASS solid partition prevents contact and sight
- PASS aim identifies existing light
- PASS one delayed response
- PASS unseen change persists outside notebook
- PASS looking back does not reveal missed event
- PASS witnessed restoration
- PASS new witnessed dim
- PASS physical light output matches the selected level
- PASS pack switching preserves light without compounding
- PASS only witnessed records, source initially folded
- PASS older witnessed fact available
- PASS reveal provenance
- PASS reopening always begins with writing
- PASS another seed cannot inherit the lamp
- PASS notebook settings survive restart
- PASS restart restores seed and event history
- PASS no private prose imported or rewritten
- PASS kept passage and note survived reload
- PASS incompatible source refused
- PASS blocked return stays at desk in original seed
- PASS return from seated notebook restores seed, position and direction
- PASS source return restores walk and chair
- PASS light level survives restart
- PASS revisiting a place increments its walk count
- PASS room genuinely streamed out
- PASS regenerated room retains geometry and change
- PASS one-step trip home
- PASS overdue response resolved once, unseen
- PASS no repeated delayed response
- PASS corrupted newest slot falls back to intact snapshot

### Test Den Seating

- PASS 538 meshes, 0 missing tags, 4 window parts
- PASS Field cannot activate Den chair
- PASS door clear for walking capsule
- PASS key repeat ignored
- PASS pause freezes slide and blocks input
- PASS one slide, matched collider and continuous descent
- PASS held walk cannot move seated player
- PASS gaze crosses both wall layers
- PASS solid below sill
- PASS door and window show same streamed partition
- PASS interrupt holds intermediate angle
- PASS page centered and within writing range
- PASS 538 meshes, 0 missing tags, 4 window parts
- PASS pack changes preserve seat and seed
- PASS stand returns to clear approach with collision
- PASS pause settings saved
- PASS opening rebuilt inside wall
- PASS 538 meshes, 0 missing tags, 4 window parts
- PASS reduced motion with automatic glance disabled
- PASS instant glance
- PASS instant stand
- PASS E opens editor and typing F cannot stand

### Test Pack Loading

- PASS built-ins
- PASS valid palette
- PASS duplicate rejected
- PASS restore and tint
- PASS tag settings
- PASS reset inherits clay
- PASS reject invalid without switching
- PASS reject invalid without switching
- PASS reject invalid without switching
- PASS reject invalid without switching
- PASS reject invalid without switching
- PASS reject invalid without switching
- PASS missing pack fallback

