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

## Step 1: Check what they have

1. **Live.** They need Live 12 Suite, or Live 12 Standard with the Max for
   Live add-on. Live Intro and Lite cannot load these devices. Max comes
   inside Live; there is nothing else to install. These files were made for
   Live 12.4 (Max 9.1). Older versions are untested; say so if they have one.
2. **The builder.**
   - Mac: run `python3 --version`. If macOS offers to install the Command
     Line Tools, explain that it is Apple's free developer kit (a download of
     about 1 to 2 GB) that includes Python and Git, and ask them to click
     Install. Nothing else is needed: no Homebrew, no packages.
   - Windows: nothing to install. Use
     `powershell -NoProfile -ExecutionPolicy Bypass -File tools\build.ps1`.
     If Windows says the file is blocked (it came from a ZIP), run
     `Unblock-File tools\build.ps1` once.
3. Run the self tests: `python3 tools/build.py test` on a Mac, or
   `powershell -NoProfile -ExecutionPolicy Bypass -File tools\build.ps1 test`
   on Windows. Every line should say `ok`. If not, stop and tell them in one
   sentence; don't start building on a broken setup.

Below, "build" means `python3 tools/build.py` (Mac) or the PowerShell line
above (Windows), followed by the words given.

## Step 2: Load an example first

This teaches them how loading works before anything of theirs exists.

1. Ask them to turn their speakers or headphones down.
2. Open the `devices` folder for them (`open devices` on a Mac,
   `explorer devices` on Windows).
3. Pick the example closest to what they want (table below) and tell them
   exactly where to drag it (see "Loading a device in Live").
4. Tell them what they should see and hear.

| Example | Kind | Load it on | What they should notice |
|---|---|---|---|
| `Polyrhythm Trigger.amxd` | MIDI effect | a MIDI track with a Drum Rack, before the Drum Rack | Press Play: the kick (C1) plays 5 hits spread over 16 steps, first hit louder. |
| `Pan Tremolo.amxd` | audio effect | any track with sound, after the instrument | Press Play: the sound moves left and right twice per beat (1/8). |
| `Mono Bass.amxd` | instrument | an empty MIDI track | Play notes: a saw bass. Turn Cutoff for brighter or darker. |

## Step 3: Ask what they want, then make a short plan

Ask, one at a time:

1. What should it do? Let them describe it in their own words.
2. Which kind is it? Explain in one line each: a **MIDI effect** changes or
   makes notes before an instrument; an **audio effect** changes the sound on
   a track; an **instrument** turns notes into sound. Pick for them if it is
   obvious and say why.
3. Which knobs do they want? Suggest names, ranges and starting values.
   Keep it to about 8 knobs or fewer.

Write the plan in `NOTES.md` in plain words: what it does, each knob with its
range and starting value, and the order you will build it in (the smallest
thing they can hear first). Show it and ask if it is right.

If the idea needs many voices, sample playback, its own drawn window, or use
in other music apps, a plugin is the better choice; see "When a plugin is
better" at the end. Say so before you start, not after.

## Step 4: Make the device

1. Copy the nearest example's `.json` to `devices/<Their Name> v1.json`.
   Use their name for the device; the file name is the name Live shows.
2. Edit the copy: the `description`, the knobs, the objects and cords, and
   `devicewidth`. Keep the rest of the top part as it is. Follow the
   reference below.
3. Build it: `python3 tools/build.py "devices/<Their Name> v1.json"`. Read
   the output. Fix every problem it lists, then build again. The messages
   name the box and say what is wrong.
4. When it says `ok`, tell them the file is ready and walk them through
   loading it.

Never edit an `.amxd` by hand. Always edit the `.json` and build.

## Loading a device in Live

- Volume down first for anything that makes sound or changes level.
- Drag the `.amxd` from Finder or Explorer straight onto a track in Live:
  - **MIDI effect**: onto a MIDI track, to the left of its instrument.
  - **Audio effect**: onto an audio track, or to the right of an instrument.
  - **Instrument**: onto an empty MIDI track (or into empty space to make
    one). Arm the track or select it so their keyboard plays it.
- The device appears in the Device View at the bottom of Live. Its title is
  the file name.
- To try a new version, delete the old one from the track first (click its
  title bar, press Delete), then drag in the new file.

## Step 5: Change one thing at a time

For each item in the plan:

1. Make one small change.
2. Save it under a **new name**: `v2`, `v3`, and so on. Live keeps using the
   copy of a device it already loaded, so a rebuilt file with the same name
   may not show the change. Copy the newest `.json` to the next version
   number, change that, and build it.
3. Tell them what to listen for, and to delete the old version and load the
   new one.
4. Ask how it sounds. Adjust, or move on.
5. When it works and they like it, offer to save a checkpoint.

When the device is finished, make a final copy without the version number
(`devices/<Their Name>.json`), build it, and offer to delete the old test
versions (ask first; list them).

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
  yellow. Ask them **not** to save anything in Max (see below), then close
  the Max window.
- Is Live playing? Timing devices only run while Live plays.
- Is the track armed or monitored? Is the track volume up?

Common causes:

| They see | Likely cause |
|---|---|
| Nothing happens, no sound | Something not wired to `midiout` or `plugout~`, or the device is on the wrong kind of track. |
| Only one side has sound | `plugout~` right inlet (1) not connected. The check catches this. |
| A note never stops | A note length given as a note value (`16n`) in `makenote`. Use milliseconds; see the patterns. |
| Clicks when turning a knob | The knob changes audio directly. Smooth it with `pack 0. 20` and `line~`. |
| Their change doesn't show up | Same file name as a loaded version. Use a new version name. |
| "newobj: xyz: No such object" in the Max Console | A typo in an object name. The check normally catches this. |

If they did save the device from Max, the `.amxd` now differs from the
`.json`. Ask before doing anything. If they want to keep Max's version, the
patcher is the text between byte 32 and the last two bytes of the `.amxd`;
save that as a new `.json` version, then run the check on it.

## Saving to the User Library

When they are happy with the final version, offer to copy it into their
Ableton User Library so it shows up in Live's browser.

1. Find the User Library. The usual place is `~/Music/Ableton/User Library`
   on a Mac and `Documents\Ableton\User Library` on Windows. If it is not
   there, ask them to look in Live's Settings, Library tab, "Location of
   User Library".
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
  about 350 MB; Windows may ask for an administrator). If they say no, a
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

Use plain ASCII text only (the check rejects other characters).

### Boxes

An object box:

```
{"box": {"id": "step", "maxclass": "newobj", "text": "expr int($f1/120. + 0.5)",
         "numinlets": 1, "numoutlets": 1, "outlettype": [""],
         "patching_rect": [150.0, 170.0, 160.0, 22.0]}}
```

- `id`: short, readable, different for every box (`clock`, `left-gain`).
- `text`: the object name and its arguments, exactly as typed in Max.
- `numinlets` and `numoutlets` must match the object. If they don't, the
  check says what they should be.
- `outlettype`: one entry per outlet. `""` is fine for any control outlet;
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
those objects pass the check. If you truly need another one, read its
reference page first. On a Mac it is inside Live:
`/Applications/Ableton Live 12 Suite.app/Contents/App-Resources/Max/Max.app/Contents/Resources/C74/docs/refpages/`
(the app name may be different). Add it to `tools/objects.json` with the
counts from that page, and tell the person you are using something new, so
they test it with extra care.

Counts for objects that depend on their arguments (arguments are the words
after the name, up to the first `@` word):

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

**Order.** Max sends outputs right to left, and only the left inlet of most
objects makes them send. The other inlets just store a value. When one value
must go to several places in a set order, use a trigger: `t i i`, `t b b`,
`t f f`. The check refuses one outlet going to the left inlet of several
boxes.

**Timing in step with Live** (Polyrhythm Trigger):
`metro 16n @quantize 16n @active 1` into `transport`. `transport` outlet 7
is the song position in ticks (480 per beat, 120 per sixteenth), so the step
number is `expr int($f1/120. + 0.5)`. Work out each step from the song
position, never by counting bangs, so it can never drift. The metro only
runs while Live plays. `transport` outlet 4 is the tempo.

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
key does not cut the new note. Copy that part of Mono Bass as it is.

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

**Safety**: an instrument must end with a limiter: its signal goes into
`clip~ -0.5 0.5` and from there straight into `plugout~` (the check enforces
this; -0.5 is -6 dB). Audio effects keep the track's own level, so they are
not forced, but anything with feedback (delays, resonant filters) needs a
`clip~` inside the loop and feedback below 1. Keep filter resonance below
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
