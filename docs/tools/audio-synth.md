# Audio Synth (`tool/audio_synth.py`)

ZARVAN includes a zero-dependency Python toolchain for rendering nostalgic multi-instrument music loops and stingers via **FluidSynth** (General MIDI `.sf2` SoundFonts) and **FFmpeg** mastering (`aecho`, EQ tilt, compression, and EBU R128 `loudnorm`).

## Requirements

- `python3` (standard library only)
- `fluidsynth` on `PATH`
- `ffmpeg` on `PATH`
- A permissively licensed General MIDI SoundFont (for example, `GeneralUser-GS.sf2`) kept **outside** your game repo

## Quick Start

```bash
python3 tool/audio_synth.py \
  --spec path/to/audio_spec.json \
  --sf2 /path/to/GeneralUser-GS.sf2 \
  --out assets/audio
```

## Spec Format

```json
{
  "tracks": [
    {
      "name": "bgm_city_example",
      "bpm": 120,
      "steps": 64,
      "style": "arcade",
      "profile": "nostalgic_arcade",
      "sample_rate": 22050,
      "lead": "dulcimer",
      "arp": "electric_piano",
      "harmony": "strings",
      "bass_voice": "synth_bass_1",
      "chords": [["D3", "F#3", "A3"], ["Eb3", "G3", "Bb3"]],
      "melody": ["D4", null, "F#4", "G4"],
      "bass": ["D3", null, "A3", null]
    }
  ]
}
```

## Arrangement Layers

Each 64-step loop uses a classic **A → B → Break → A'** structure:

- **Channel 0 (`lead`)**: Main melodic hook with expressive modulation and octave lift in section B.
- **Channel 1 (`arp`)**: Sparkling 16th-note nostalgic arcade arpeggio driven by `chords`.
- **Channel 2 (`bass_voice`)**: Alternating root-octave driving bassline.
- **Channel 3 (`harmony`)**: Sustained warm pad/strings chord bed.
- **Channel 4**: Harmony double in sections B and A'.
- **Channel 9 (Drums)**: Style-aware kit (`hub`, `arcade`, `hype`, `bandari`) with section crash hits and a snare-roll build exiting the Break.

## Mastering Profiles

| Profile | Purpose |
|---|---|
| `nostalgic_arcade` | Warm early reflections, low-end punch, sparkling top end, `-14 LUFS` |
| `warm_hub` | Softer low-passed hub/garage ambiance, `-17 LUFS` |
| `intense_race` | Tighter compression and bright attack for overdrive/final-lap loops, `-13 LUFS` |
| `clean_stinger` | Short victory/defeat/unlock cues with clean tail fade |

## Tests

```bash
python3 -m unittest tool/test_audio_synth.py
```
