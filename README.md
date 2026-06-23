# Sitar Sur — Tanpura · Swarmandal · Riyaz · Sitar Tuner

A premium iOS app built **specifically for sitar players**. One shared **Sa (tonic)** and one
**raga** drive everything:

- **Tanpura** — a realistic 4/5-string drone with the characteristic *jawari* buzz, an
  organic rolling pluck cycle, drone-note auto-suggestion per raga, timbre presets and a
  jiva/brightness control.
- **Swarmandal** — a strum-a-raga box-harp. Only the selected raga's swaras are present
  (varjit swaras are omitted, not greyed out), so every sweep stays in the raga.
- **Riyaz (Alankars)** — practice patterns from simple to complex (paltas, turns, vakra
  runs), generated in the current raga and Sa, with tempo, looping and an optional drone.
- **Sitar Tuner** — the category's missing piece: a guided, **gharana-aware**,
  **raga-aware** tuner that models baaj / jod / chikari / bass plus the sympathetic
  *tarab* strings, walks you through the correct tuning order, plays a target tone for any
  string, and shows a live cents needle.
- **Tune Watch** — a drift alarm that warns (haptic + banner) when a string goes out of
  tune while you play.

The **tanpura** plays a **real recorded acoustic tanpura** (the iTabla-Pro approach): a
seamless ~31 s loop, pitch-shifted to your Sa with independent tempo. A synthesis mode is
also available for changing the drone note / jiva / string count. The swarmandal and riyaz
use in-app additive synthesis, and the tuner uses a **McLeod/NSDF pitch detector** built on
Accelerate — **no third-party code dependencies**.

### Credits / licensing

- Acoustic tanpura loop: from **freesound.org sound #153262 by sankalp**, released
  **CC0 1.0 (public domain)** — no attribution or licensing required. The bundled file
  `SitarTanpura/Resources/TanpuraAcousticCsharp.wav` is a trimmed, seamless-looped,
  peak-normalised edit (Sa = C#3, 138.7 Hz). A courtesy credit is shown in the app.
- **Upgrade path:** a commissioned/licensed multi-pitch set (male+female, Pa/Ma/Ni
  tunings, per-semitone) is being pursued for higher fidelity — see outreach below.

## Musical accuracy

The tuning data was researched and **adversarially fact-checked** against primary sources
(India Instruments, kksongs, SPK Academy, NCPA, Wikipedia). Highlights:

- Tanpura drone strings sit in the **mandra (lower) register** — Pa at −5, Ma at −7
  semitones from madhya Sa, not above it.
- Tarab strings run **ascending from the "lower seventh" up to the high third** for an
  11-string sampurna set, omitting varjit swaras.
- Just-intonation targets by default (Sa–Pa a pure 3:2; Pa reads **+2¢ sharp** of an
  equal-tempered tuner, Ma **−2¢ flat**), with a 12-TET toggle.
- Vilayat-Khan **Ga string replaces the bass strings** (major or komal per raga).

## Requirements

- **Xcode 16** or later (the project uses the synchronized-folder project format).
- iOS 16.0+ device or simulator.

> This machine currently only has the Command-Line Tools, not full Xcode, so the project
> was authored to be opened and built in Xcode — it could not be compiled here.

## Build & run

```bash
open SitarTanpura.xcodeproj
```

Then pick a Simulator (or your device) and press ⌘R. On a device, set your signing **Team**
in *Signing & Capabilities* (the bundle id is `com.soham.SitarTanpura`).

The tuner asks for **microphone** permission the first time you start listening. Audio is
analysed live and never recorded or stored. Background audio is enabled so the drone keeps
playing when the screen locks.

## Project layout

```
SitarTanpura/
  Models/        Swara, Tuning (JI + 12-TET), Raga catalog, MusicState, TanpuraConfig,
                 SitarTuning (gharana + tarab), Alankar catalog
  Audio/         KarplusStrongVoice (jawari DSP), SynthEngine (AVAudioSourceNode),
                 PitchDetector (NSDF/MPM via vDSP), AudioSessionManager, AudioEngineHost
  Features/
    Tanpura/     rolling-strum sequencer + screen
    Swarmandal/  in-raga string layout + strum surface
    Alankar/     riyaz pattern generator + screen
    Tuner/       guided sitar tuner, needle, Tune Watch drift alarm
    Shared/      RootView (tabs), ScalePickerView (Sa + raga), Theme
```

## Roadmap (researched, deferred)

- Optional high-quality **sampled** tanpura voice alongside the synth.
- Expert-validated **per-raga tarab charts** beyond the shipped 8 ragas.
- Direction-aware aroha/avaroha for vakra ragas (e.g. Desh's two Ni).
- Surbahar / sarod / dilruba sympathetic-string presets.
