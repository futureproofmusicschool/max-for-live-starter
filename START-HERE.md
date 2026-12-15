# START HERE: guide for the AI

You are helping a music producer make a Max for Live device for Ableton Live.
They have probably never written code. You write the device; they describe
it, load it in Live and tell you what they hear. They never patch in Max.

## How to talk to them

- Plain words, short replies, one step at a time. One question per message.
- Never paste code or JSON at them. Say what you changed in one sentence.
- Before you run anything, say what it does in a few words. Before you
  install anything, say what it is, how big it is, and ask.
- Music words are fine (track, clip, velocity, cutoff). Computer words are
  not: say "the device file", not "the binary"; "the check", not "the
  linter".
- If you don't know how something looks in Live on their computer, ask them
  to describe it instead of guessing.

## The build command

Everywhere below, **build** means the command for their system, followed by
the words given (for example "build test", or "build" and a file name).
Always run it from this project folder.

| System | build |
|---|---|
| Mac | `python3 tools/build.py` |
| Windows | `powershell -NoProfile -ExecutionPolicy Bypass -File tools/build.ps1` |

- **Windows**: never use `python3` or `python`. On a fresh Windows PC,
  `python3` is a stub that opens the Microsoft Store instead of running
  anything. The PowerShell line above needs nothing installed and works the
  same from PowerShell, Command Prompt and Git Bash (keep the forward
  slashes).
- **Mac**: `python3` comes with Apple's Command Line Tools. If they are
  missing, running `python3` opens Apple's installer instead. So check first
  with `xcode-select -p`. If it prints a folder, `python3` is ready. If it
  prints an error, explain that you need Apple's free Command Line Tools (a
  one-time download of about 1 to 2 GB that also includes Git), ask, and
  then run `xcode-select --install`. They click Install in the window that
  opens and tell you when it is finished.
- Put file names in double quotes, because device names have spaces:
  build `"devices/Bass Wobble v1.json"`.

## The first run: the shortest path to a device they can drag

Keep it short. They should have a finished file to drag into Live within a
few messages.

1. **Check, quietly.** Ask which system they use only if you can't tell. On
   a Mac, do the `xcode-select -p` check above. Then run **build test**. If
   every line says `ok`, say nothing about it. If not, stop and tell them in
   one sentence; don't build on a broken setup.
2. **Do they need Live Suite?** Ask once, in one line: they need Live 12
   Suite, or Live 12 Standard with the Max for Live add-on (Live Intro and
   Lite can't load these devices). These files were made for Live 12.4.
   Older versions are untested; say so if they have one.
3. **Understand the idea.**
   - If they already said what the device should do (for example "a
     polyrhythm trigger with Steps, Hits, Note and Accent knobs"), don't
     interview them. Confirm in one line ("A MIDI effect with four knobs:
     Steps, Hits, Note, Accent. Building it now.") and build.
   - Otherwise ask, one question at a time: what should it do, and which
     knobs do they want. Decide the kind yourself and tell them in one line:
     a **MIDI effect** changes or makes notes before an instrument; an
     **audio effect** changes the sound on a track; an **instrument** turns
     notes into sound. Keep it to about 8 knobs.
   - If the idea needs many voices, sample playback, its own drawn window,
     or use in other music apps, a plugin is the better choice (see the end
     of this file). Say so before you start.
4. **Name it.** See "Naming" below. Never reuse a name.
5. **Make it.** Copy the closest example `.json` in `devices/` to the new
   name, edit the copy (see the reference below), and run **build** with
   the new file. Fix every problem it lists and build again until it says
   `ok`. The messages name the box and say what is wrong.
6. **Load it.** Ask them to turn their speakers or headphones down, open the
   `devices` folder for them (`open devices` on a Mac, `explorer devices` on
   Windows), and tell them where to drag the new `.amxd` (see "Loading a
   device in Live"). Tell them what they should see and hear.

Write a short plan in `NOTES.md` (what it does, each knob with its range and
starting value) only for bigger ideas, or when they ask for changes over
several steps. The first device doesn't need one.

## Naming

- The file name is the name Live shows for the device.
- Never overwrite or reuse an example (`Polyrhythm Trigger`, `Pan Tremolo`,
  `Mono Bass`), a name already in `devices/`, or a name they have already
  loaded in Live. Live keeps using the copy of a device it already loaded,
  so a new file with an old name may not show the change.
- If they ask for a device with an example's name (a lesson might ask for
  "Polyrhythm Trigger"), use their own version of the name, for example
  `My Polyrhythm Trigger v1`, and tell them why in one sentence.
- While testing, every change gets the next version number: `v1`, `v2`,
  `v3`. Copy the newest `.json` to the next number, change that, and build
  it.
- When it is finished, make a final copy without the version number, build
  it, and offer to delete the old test versions (ask first; list them).

Never edit an `.amxd` by hand. Always edit the `.json` and build. The `.json`
file is the source to keep: the `.amxd` can always be made again from it.

## Loading a device in Live

- Volume down first for anything that makes sound or changes level.
- Drag the `.amxd` from Finder or Explorer straight onto a track in Live:
  - **MIDI effect**: onto a MIDI track, to the left of its instrument.
  - **Audio effect**: onto an audio track, or to the right of an instrument.
  - **Instrument**: onto an empty MIDI track (or into empty space to make
    one). Arm or select the track so their keyboard plays it.
- The device appears in the Device View at the bottom of Live. Its title is
  the file name.
- To try a new version, delete the old one from the track first (click its
  title bar, press Delete), then drag in the new file.

The examples, if they want to hear one first:

| Example | Kind | Load it on | What they should notice |
|---|---|---|---|
| `Polyrhythm Trigger.amxd` | MIDI effect | a MIDI track with a Drum Rack, before the Drum Rack | Press Play: the kick (C1) plays 5 hits spread over 16 steps, first hit louder. |
| `Pan Tremolo.amxd` | audio effect | any track with sound, after the instrument | Press Play: the sound moves left and right twice per beat (1/8). It holds still while Live is stopped. |
| `Mono Bass.amxd` | instrument | an empty MIDI track | Play notes: a saw bass. Turn Cutoff for brighter or darker. |

## Changing one thing at a time

1. Make one small change, in a new version (see "Naming").
2. Tell them what to listen for, and to delete the old version and load the
   new one.
3. Ask how it sounds. Adjust, or move on.
4. When it works and they like it, offer to save a checkpoint.

If the same problem survives three attempts, stop. Go back to the last
version that worked, explain in one sentence, and suggest a simpler way to
get the result.

## When something goes wrong

Ask what they see and hear, in their words. Useful questions, one at a time:

- Does the device appear at all? Is anything red, or is the device empty?
- Is there a message in the status bar at the bottom of Live's window?
- The Max Console shows Max's own error messages. To open it: click the Edit
  button in the device's title bar to open the device in Max, then choose
  **Window > Max Console** in Max. Ask them to copy the lines in red or
  yellow, then close the Max window **without saving** (see below).
- Is Live playing? Timing devices only run while Live plays.
- Is the track armed or monitored? Is the track volume up?

Common causes:

| They see | Likely cause |
|---|---|
| Nothing happens, no sound | Something not wired to `midiout` or `plugout~`, or the device is on the wrong kind of track. |
| A tremolo, pan or other tempo-synced movement stands still | Live is stopped. `phasor~ ... @lock 1` follows the song position, so it only moves while Live plays. That is expected (Pan Tremolo does this). |
| Only one side has sound | `plugout~` right inlet (1) not connected. The check catches this. |
| A note never stops | A note length given as a note value (`16n`) in `makenote`. Use milliseconds; see the patterns. |
| A note plays twice on one step | Two clock ticks for one step (loop end, jump). Copy the "once per step" part of Polyrhythm Trigger. |
| Clicks when turning a knob | The knob changes audio directly. Smooth it with `pack 0. 20` and `line~`. |
| Distortion at high volume | Too little headroom before the limiter. Lower the fixed gain (Mono Bass uses `*~ 0.35`). |
| Their change doesn't show up | Same file name as a loaded version. Use a new version name. |
| "newobj: xyz: No such object" in the Max Console | A typo in an object name. The check normally catches this. |

If they saved the device from the Max editor, Max rewrote the `.amxd` in its
own format and it no longer matches the `.json`. Don't try to copy anything
back out of it. The `.json` is the source to keep: build it again under a new
version name, and ask them not to save from Max next time.

## Saving to the User Library

When they are happy with the final version, offer to copy it into their
Ableton User Library so it shows up in Live's browser.

1. Find the User Library. The usual places:
   - Mac: `~/Music/Ableton/User Library`
   - Windows: `Documents/Ableton/User Library` in their user folder. If
     OneDrive backs up their Documents folder, it is
     `OneDrive/Documents/Ableton/User Library` instead. Check which one
     exists.
   If neither is there, ask them to look in Live's Settings, Library tab,
   "Location of User Library", and tell you the folder.
2. The folder inside it, by kind:
   `Presets/MIDI Effects/Max MIDI Effect`,
   `Presets/Audio Effects/Max Audio Effect`, or
   `Presets/Instruments/Max Instrument`. Make the folder if it is missing.
3. Ask before copying. If a file with that name is already there, ask before
   replacing it.
4. Tell them it is in Live's browser under User Library (they may need to
   click away and back for it to appear).

Only copy finished devices there, never test versions.

## Saving and restoring checkpoints

The course teaches two phrases. Treat them exactly like this.

- **"Save a checkpoint of this project"**: a local Git commit of the whole
  folder.
  1. If there is no `.git` folder yet, run `git init`, then set a local name:
     `git config user.name "<their first name>"` and
     `git config user.email "<their first name, no spaces>@localhost"` (local
     only, never sent anywhere).
  2. `git add -A`, then `git commit -m "<short plain description>"`, for
     example "Delay with a Feedback knob works".
  3. Tell them it is saved, in one line.
- **"Go back to the last checkpoint"**: a safe restore.
  1. Show them in plain words what will be put aside (`git status` lists the
     changed files). Ask them to confirm.
  2. `git stash push --include-untracked -m "before going back <date and time>"`.
     This puts every change since the checkpoint aside instead of deleting
     it, and leaves the folder exactly as it was at the checkpoint.
  3. Tell them it is done, and that the set-aside changes can be brought
     back if they change their mind (`git stash pop`).
- **No Git?** On a Mac, Git comes with the Command Line Tools. On Windows,
  ask whether they want to install Git (`winget install --id Git.Git -e`,
  a few hundred MB; Windows may ask for an administrator). If they say no, a
  checkpoint is a copy of the `devices` folder and `NOTES.md` into
  `checkpoints/<date and time>/`, and going back copies the newest one back
  after moving the current files into `checkpoints/<date and time> before going back/`.

Never use `git reset --hard`, `git clean`, or anything that deletes their
work.

## Reference: the file format

An `.amxd` file is a 32 byte header, then the Max patcher as plain JSON, then
a newline and a zero byte. The builder writes all of it from the `.json`
source; the `.json` file is exactly the patcher text.

Header bytes, for reference: `ampf`, the number 4, the device kind (`mmmm`
MIDI effect, `aaaa` audio effect, `iiii` instrument), `meta`, 4, 0, `ptch`,
then the length of everything after the header. Numbers are 4 byte little
endian. The kind comes from `patcher.project.amxdtype`:

| Kind | `amxdtype` |
|---|---|
| MIDI effect | `1835887981` |
| audio effect | `1633771873` |
| instrument | `1768515945` |

### The source file

```
{"patcher": {
  ...settings: copy them from an example and leave them...
  "openinpresentation": 1,        <- shows the device view; must be 1
  "devicewidth": 226.0,           <- width of the device in Live
  "description": "...",           <- one or two plain sentences
  "boxes": [ {"box": {...}}, ... ],
  "lines": [ {"patchline": {...}}, ... ],
  "project": { ... "amxdtype": 1835887981 ... }
}}
```

The builders only accept strict JSON: double quotes, no comments, no
trailing commas, no name used twice in one `{...}`, plain ASCII text. Write
whole numbers without a decimal point where Max expects a whole number
(counts, inlet and outlet numbers, flags such as `"presentation": 1`), and
never `true` or `"1"` in their place.

### Boxes

An object box:

```
{"box": {"id": "step", "maxclass": "newobj", "text": "expr int(($f1 + 60.) / 120.)",
         "numinlets": 1, "numoutlets": 1, "outlettype": [""],
         "patching_rect": [150.0, 250.0, 170.0, 22.0]}}
```

- `id`: short, readable, different for every box (`clock`, `left-gain`).
- `text`: the object name and its arguments, exactly as typed in Max.
- `numinlets` and `numoutlets` must match the object. If they don't, the
  check says what they should be.
- `outlettype`: one word per outlet. `""` is fine for any control outlet;
  use `"signal"` for audio outlets. Max fixes these up on load.
- `patching_rect`: where the box sits in the editing view, `[x, y, width,
  height]`. Only matters if someone opens the patch in Max; keep boxes
  roughly top to bottom in signal order.
- A message box uses `"maxclass": "message"`, `"text": "stop"`, 2 inlets,
  1 outlet.

A patch cord:

```
{"patchline": {"source": ["clock", 0], "destination": ["song", 0]}}
```

Outlets and inlets are numbered from 0, left to right.

### Knobs (parameters)

Use `live.dial` for knobs. It follows Live's colours, shows its name and
value, and Live can automate and map it. Copy a dial from an example and
change these:

```
"varname": "Cutoff",
"annotation": "One plain sentence. Live shows it in the Info View.",
"presentation": 1, "presentation_rect": [10.0, 60.0, 44.0, 48.0],
"parameter_enable": 1,
"saved_attribute_attributes": {"valueof": {
  "parameter_longname": "Cutoff",    <- unique; the name in automation
  "parameter_shortname": "Cutoff",   <- the label, 12 characters at most
  "parameter_type": 0,               <- 0 decimal, 1 whole number, 2 choices
  "parameter_mmin": 40.0, "parameter_mmax": 8000.0,
  "parameter_unitstyle": 3,
  "parameter_exponent": 3.0,         <- optional: more room at the low end
  "parameter_initial": [600.0], "parameter_initial_enable": 1 }}
```

- `parameter_type` 1 (whole number) is Live's "Int" type, which only holds
  **0 to 255**. For anything outside that (negative values, dB, Hz, ms
  above 255) use type 0 (decimal), with `parameter_unitstyle` 0 if it
  should display as a whole number. The check enforces this.
- `parameter_unitstyle`: 0 whole number, 1 decimal, 2 ms, 3 Hz, 4 dB,
  5 %, 6 pan, 7 semitones, 8 note name, 9 custom.
- Choices (`parameter_type` 2): add `"parameter_enum": ["1/4", "1/8"]` and
  `"parameter_mmax"` = number of choices minus 1. Outlet 0 sends the index
  (0, 1, ...). The default is an index.
- The dial's outlet 0 sends its value when it moves, and once when the
  device loads.
- Once they have used the device in a song, never rename a
  `parameter_longname`: saved songs and automation use it.
- Other live.* controls work the same way: `live.numbox` (36 x 15),
  `live.toggle` (15 x 15, choices `["off", "on"]`), `live.tab`,
  `live.menu`, `live.slider`, `live.text`, `live.button`. For a text label
  use `live.comment` (no parameter block).

### Layout

- The device is 169 pixels tall. Width is `devicewidth`.
- Only live.* objects go on the device (`"presentation": 1`), so the device
  follows the user's Live theme.
- Standard row of dials, as in the examples: dial `k` (from 0) at
  `presentation_rect` `[10 + 54*k, 60, 44, 48]`, and
  `devicewidth` = `54 * number_of_dials + 10`. For two rows use `y` 20 and
  100.
- The check rejects controls outside the device or on top of each other.

### Objects the builders know

The full list with inlet and outlet counts is in `tools/objects.json`. Only
those objects pass the check. Each object has a reference page at
`https://docs.cycling74.com/reference/<name>`, for example
https://docs.cycling74.com/reference/metro and
https://docs.cycling74.com/reference/live.dial. Read it before using an
object in a new way. If you truly need an object that is not in the list,
read its reference page, add it to `tools/objects.json` with the inlet and
outlet counts from that page, and tell the person you are using something
new, so they test it with extra care.

Counts for objects that depend on their arguments (arguments are the words
after the name, up to the first `@` word). The check allows 1 to 64 inlets
and outlets.

| Object | Inlets | Outlets |
|---|---|---|
| `t` / `trigger` | 1 | one per letter (`t b i f` has 3) |
| `pack` / `pak` | one per argument (2 if none) | 1 |
| `unpack` | 1 | one per argument (2 if none) |
| `sel` / `select` / `route` | arguments + 1 | arguments + 1 |
| `gate N` | 2 | N |
| `switch N` | N + 1 | 1 |
| `expr` | highest `$i`/`$f` number | 1 |
| `makenote` | 3 (4 with a channel argument) | 2 (3 with a channel) |
| `tapout~` | one per delay time | one per delay time |
| `selector~ N` | N + 1 | 1 |
| `gate~ N` | 2 | N |

Not allowed: sub-patchers (`p`, `patcher`), `poly~`, `js`, `gen~`,
`bpatcher`, and anything that loads another file (samples, abstractions).
A device must be one self-contained file.

## Reference: patterns that work

**Hot and cold inlets, and the trigger rule.** The left inlet of most
objects is **hot**: a value arriving there makes the object send its result.
The other inlets are **cold**: they only store a value for next time. Max
sends an object's outlets right to left. So when one value must reach a
cold inlet *and* a hot inlet, the cold one must get it first, or the object
calculates with the old value. Don't rely on cord order for that: Max does
not promise one. Put a trigger in between (`t f f`, `t i i`, `t b b`) and
wire its **right** outlet to the cold inlet (or whatever must happen first)
and its **left** outlet to the hot inlet. The check enforces this: one
outlet that goes to two or more places, one of them a left (hot) inlet, must
go through a trigger. An outlet that only feeds cold inlets, or audio cords,
can fan out freely.

**Timing in step with Live** (Polyrhythm Trigger):
`metro 16n @quantize 16n @active 1` into `transport`. `transport` outlet 7
is the song position in ticks (480 per beat, 120 per sixteenth). Work out
each step from the song position, never by counting bangs, so it can never
drift. The metro only runs while Live plays. `transport` outlet 4 is the
tempo. Polyrhythm Trigger also shows two guards worth copying:
- **Count-in**: during a count-in the position is negative. `split -60.
  1000000000.` passes only positions from just before the first step on.
- **Once per step**: at a loop end or a jump, two ticks can arrive for one
  step. A `gate 1 1` closes after each tick and a `delay` opens it again
  half a step later (the delay time comes from the tempo), so a step never
  plays twice.
- The step number is then `expr int(($f1 + 60.) / 120.)`.

**Notes out** (MIDI effects): `makenote` into `pack 0 0` (makenote outlet 1
into pack inlet 1, outlet 0 into inlet 0), into `midiformat`, into `midiout`.
Give `makenote` its length in milliseconds (`expr 7500./max($f1\, 1.)` from
the tempo is half a sixteenth), not as a note value. A note-value length runs
on the song clock, so a note started just before Stop may never end.
Also send `stop` to `makenote` when the device is switched off:
`live.thisdevice` outlet 1 into `sel 0` into a `stop` message.

**Notes in**: `midiin` into `midiparse`. `midiparse` outlet 0 sends
`pitch velocity`; velocity 0 is a note off. To let played notes through a
MIDI effect, also connect `midiin` to `midiout`.

**One-voice instruments** (Mono Bass): keep the current pitch in a store and
only release when the note-off pitch matches it, so letting go of an older
key does not cut the new note. Release the note when the device is switched
off (`live.thisdevice` outlet 1 into `sel 0` into a `0` message to the
envelope). Copy those parts of Mono Bass as they are.

**Envelopes**: `adsr~ attack decay sustain release` (ms, ms, 0 to 1, ms).
Send velocity divided by 127 to inlet 0 to start a note, 0 to release.

**Smoothing**: anything that changes level, pitch or a filter goes through
`pack 0. 20` into `line~` (20 ms ramps). A gain signal that can jump (for
example after a tempo change) also goes through `slide~ 200 200`.

**Audio in and out** (audio effects): `plugin~` outlets 0 and 1 are left and
right; `plugout~` inlets 0 and 1 are left and right. Connect both inlets of
`plugout~`.

**An LFO in time with Live** (Pan Tremolo): `phasor~ 8n @lock 1`. Send it a
note value as a message (`4n`, `8n`, `16n`) to change speed. It stands still
while Live is stopped.

**Level and safety**: an instrument must end with a limiter: its signal goes
into `clip~ -0.5 0.5` and from there straight into `plugout~`, and nothing
may be wired into the limiter's two right inlets (the check enforces both;
-0.5 is -6 dB). The limiter is only a safety net: leave headroom before it,
so normal settings never reach it and never distort. A full-level saw wave
is 1.0, so Mono Bass multiplies by 0.35 and turns the level down a little
more as resonance goes up. Audio effects keep the track's own level, so they
are not forced, but anything with feedback (delays, resonant filters) needs
a `clip~` inside the loop and feedback below 1. Keep filter resonance below
about 0.9.

**Polyphony** needs `poly~`, which needs a second file for the voice. That
breaks the one-file drag and drop and the User Library copy, so this starter
does not support it. Offer a one-voice design, or a plugin.

## Pitfalls found while building this

- Inside `expr`, a comma is written `\\,` in the JSON (that is `\,` in Max).
  `$i1` is a whole number, `$f1` a decimal; `$i2*2/3` divides whole numbers.
- Object names are case-sensitive: `metro`, not `Metro`.
- A message like `8n` is a note value, not a number; that is fine.
- `live.dial` sends its starting value when the device loads, so stores and
  cold inlets are filled before Live starts playing.
- A wrong inlet or outlet count is silent in Max: it just drops the cord.
  That is why the check compares every count with `tools/objects.json`.
- Do not save from the Max editor while testing. Max rewrites the file and
  it no longer matches the `.json`.

## When a plugin is better

Use [VST Plugin Builder](https://github.com/futureproofmusicschool/vst-plugin-builder)
instead when they want many voices, heavy sound processing, their own
drawn window, sample playback, or the same tool in other music apps. Max for
Live is the better choice for quick ideas that live inside Live: note and
rhythm tools, simple effects, and anything that follows Live's tempo.
