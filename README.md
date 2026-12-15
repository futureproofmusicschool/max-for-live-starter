# Max for Live Starter

Make your own Max for Live device by describing it to an AI. You say what it
should do and which knobs it should have. The AI writes the device as a
finished `.amxd` file, and you drag that file onto a track in Ableton Live.
You never patch cables in Max and you never type commands.

It makes three kinds of device:

- **MIDI effects** change or create notes before they reach an instrument
  (an arpeggiator, a rhythm generator, a chord maker).
- **Audio effects** change the sound on a track (a tremolo, a simple delay,
  a filter).
- **Instruments** turn notes into sound (a simple synth).

## Never coded before?

You need:

- Ableton Live 12 **Suite**, or Live 12 **Standard** with the Max for Live
  add-on. Live Intro and Live Lite cannot load Max for Live devices. Max comes
  inside Live, so there is nothing else to install for Live.
- A Mac or a Windows PC with the Claude desktop app (use the **Code** tab) or
  the ChatGPT desktop app (use **Codex**).

Then:

1. Make an empty folder for this project, for example `Max Devices` inside a
   folder called `Music Tools` in your home folder. Don't put it in a folder
   that syncs to iCloud, OneDrive, Dropbox or Google Drive.
2. Open that empty folder in the desktop app. Both apps let you pick a folder
   to work in.
3. Paste this and press Enter:

   > Download a fresh copy of
   > https://github.com/futureproofmusicschool/max-for-live-starter into this
   > folder, without its Git history, so its files sit directly in this
   > folder and not in a subfolder (the ZIP is at
   > https://github.com/futureproofmusicschool/max-for-live-starter/archive/refs/heads/main.zip).
   > Then read START-HERE.md and guide me one step at a time. I have never
   > written code, and I want to make my own Max for Live device.

   Or download the ZIP yourself (green **Code** button, **Download ZIP**),
   unzip it into that folder, open it in the app, and ask it to read
   START-HERE.md and guide you.

The AI checks your computer first and asks before it installs anything. On a
Mac it may need Apple's free Command Line Tools, which include Python. On
Windows it needs nothing extra.

Good to know:

- Turn your speakers or headphones down before you load a new device that
  makes sound. Instruments made here can never go above -6 dB, but a new
  effect can still be loud.
- While you test, every version gets a new file name (`My Delay v2.amxd`,
  `My Delay v3.amxd`), because Live keeps using the copy it already loaded.
- To keep a safe copy of your progress, say "Save a checkpoint of this
  project". To undo everything since then, say "Go back to the last
  checkpoint". Going back puts your changes aside first, so nothing is lost
  for good.
- Some ideas work better as a plugin than as a Max for Live device, for
  example a synth with many voices, or an effect you want in other music
  apps too. For those, use
  [VST Plugin Builder](https://github.com/futureproofmusicschool/vst-plugin-builder).

## The example devices

They are in `devices/`. Each one is a finished `.amxd` you can drag into
Live, plus the `.json` source the AI edits.

| Device | Kind | Knobs | What it does |
|---|---|---|---|
| Polyrhythm Trigger | MIDI effect | Steps, Hits, Note, Accent | Plays a Euclidean rhythm in time with Live: Hits notes spread as evenly as possible over Steps sixteenth notes. |
| Pan Tremolo | Audio effect | Rate, Depth, Stereo | Volume movement in time with Live. Stereo 0% is tremolo, 100% is auto pan. |
| Mono Bass | Instrument | Cutoff, Reso, Decay, Glide, Volume | A one-voice saw bass with a filter and glide between notes. It leaves headroom, with a limiter at -6 dB as a safety net. |

## How it works

Each device has one source file, `devices/<Name>.json`. That file is the Max
patcher itself, in the same JSON format Max uses. A small builder checks it
and writes `devices/<Name>.amxd`: a 32 byte header, the source text, and an
ending. Nothing else is added.

There are two builders that do the same job and write the same bytes:

- Mac: `python3 tools/build.py` (Python 3 from Apple's Command Line Tools,
  no packages)
- Windows: `powershell -NoProfile -ExecutionPolicy Bypass -File tools/build.ps1`
  (Windows PowerShell 5.1, which every Windows 10 and 11 PC has; the same
  line works in PowerShell, Command Prompt and Git Bash)

Both take the same words after the name: nothing (build every device), a
`.json` file (build one), `check` (check every device and that each `.amxd`
matches its source), `verify` and an `.amxd` file (check a finished file), or
`test` (run the self tests).

The checks catch patch cords that point at an inlet or outlet that doesn't
exist, boxes that share an id, objects the builder doesn't know, wrong inlet
or outlet counts, knobs without a name, range or default, whole-number knobs
outside Live's 0 to 255, knobs outside the device or on top of each other,
one outlet feeding a hot inlet and anything else without a trigger, a wrong
header or size, and an instrument whose output is not limited. Both builders
read strict JSON with the same rules, so a file that passes on one passes on
the other. `tools/objects.json` lists the objects the builders accept.
`tests/broken/` holds broken examples that both builders must reject, and
`tests/good/` holds examples they must both accept.

The automatic checks on GitHub run both builders, on a Mac with Apple's own
Python and on Windows with PowerShell 5.1. They also build one device by
path from a folder whose name has a space in it, and from outside the
project folder.

## Status

The three example devices were made for Live 12.4 (which includes Max 9.1)
and were tested in Live 12.4:

- Polyrhythm Trigger played Steps 16 / Hits 5 exactly on the grid with the
  right accents, and played no doubled notes when a one-bar loop jumped back
  to its start. An earlier build left no stuck notes after three stops in
  the middle of a pattern.
- Mono Bass played in tune. Its peak was -14 dBFS at its starting settings
  and never above -11 dBFS in the louder settings we tried, so the limiter
  was not reached. Switching it off during a note left nothing sounding.
- Pan Tremolo was at full level on the beat and silent halfway between
  beats, left and right moved in opposite directions, and at Depth 0 the
  sound came out bit for bit unchanged.

Not tried yet: Polyrhythm Trigger during a count-in, and older versions of
Live. The guide is new and has not yet been tried with students. If
something goes wrong, please open an issue.

## Trademarks

Ableton, Live, Max and Max for Live are trademarks of their owners (Ableton
AG and Cycling '74). This project is not affiliated with, endorsed
by or sponsored by Ableton or Cycling '74. The devices and patchers here are
our own work and contain no files from Ableton or Cycling '74.

## License

MIT, see [LICENSE](LICENSE). Copyright Futureproof Music School.
