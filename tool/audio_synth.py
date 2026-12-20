#!/usr/bin/env python3
"""ZARVAN Engine reusable MIDI -> FluidSynth -> FFmpeg music & foley synthesizer.

Pure Python standard library (zero pip dependencies). Requires ``fluidsynth``
and ``ffmpeg`` on ``PATH`` plus a General MIDI SoundFont (``.sf2``) at runtime
when rendering audio files.

Usage:
    python3 tool/audio_synth.py --spec path/to/audio_spec.json --sf2 path/to/GeneralUser-GS.sf2 --out assets/audio
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

TPQ = 480

# Standard General MIDI melodic program numbers
GM_PROGRAMS: dict[str, int] = {
    "piano": 0,
    "electric_piano": 4,
    "harpsichord": 6,
    "dulcimer": 15,        # Warm hammered string / Persian santur feel
    "acoustic_guitar": 24,
    "steel_guitar": 25,
    "clean_guitar": 27,
    "overdrive_guitar": 29,
    "finger_bass": 33,
    "pick_bass": 34,
    "synth_bass_1": 38,
    "synth_bass_2": 39,
    "strings": 48,
    "slow_strings": 49,
    "synth_strings": 50,
    "brass": 61,
    "synth_brass": 62,
    "flute": 73,
    "pan_flute": 75,
    "square_lead": 80,
    "saw_lead": 81,
    "calliope_lead": 82,
    "fifth_lead": 86,
    "bass_lead": 87,
    "warm_pad": 89,
    "polysynth_pad": 90,
    "sweep_pad": 95,
    "sitar": 104,
    "banjo": 105,
    "seashore": 122,
    "synth_drum": 118,
    "gunshot": 127,
}

NOTE_NAMES: dict[str, int] = {
    "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5,
    "F#": 6, "Gb": 6, "G": 7, "G#": 8, "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11,
}

# Scale intervals (semitones from tonic)
SCALES: dict[str, tuple[int, ...]] = {
    "d_hijaz": (0, 1, 4, 5, 7, 8, 10),
    "minor": (0, 2, 3, 5, 7, 8, 10),
    "minor_pentatonic": (0, 3, 5, 7, 10),
    "dorian": (0, 2, 3, 5, 7, 9, 10),
    "major": (0, 2, 4, 5, 7, 9, 11),
}

# Nostalgic arcade FFmpeg mastering presets
MASTERING_PROFILES: dict[str, str] = {
    "nostalgic_arcade": (
        "aecho=0.82:0.86:28|54:0.18|0.11,"
        "bass=g=2.5:f=95,treble=g=2.0:f=6200,"
        "acompressor=threshold=-18dB:ratio=2.8:attack=12:release=140,"
        "loudnorm=I=-14:TP=-1.2:LRA=8"
    ),
    "warm_hub": (
        "aecho=0.80:0.88:36|68:0.22|0.14,"
        "bass=g=2.0:f=90,lowpass=f=7600,"
        "acompressor=threshold=-20dB:ratio=2.2:attack=20:release=180,"
        "loudnorm=I=-17:TP=-1.5:LRA=9"
    ),
    "intense_race": (
        "aecho=0.84:0.82:22|44:0.14|0.09,"
        "bass=g=3.2:f=100,treble=g=2.6:f=6800,"
        "acompressor=threshold=-16dB:ratio=3.5:attack=8:release=110,"
        "loudnorm=I=-13:TP=-1.0:LRA=7"
    ),
    "clean_stinger": (
        "aecho=0.82:0.86:30|58:0.20|0.12,"
        "loudnorm=I=-14:TP=-1.2:LRA=8"
    ),
}


def note_to_midi(name: str) -> int:
    """Convert scientific pitch name like ``D4`` or ``Bb3`` to a MIDI note (0..127)."""
    token = name.strip()
    if len(token) < 2:
        raise ValueError(f"Invalid note name: {name!r}")
    if len(token) >= 3 and token[1] in ("#", "b"):
        pitch_class, octave_str = token[:2], token[2:]
    else:
        pitch_class, octave_str = token[:1], token[1:]
    if pitch_class not in NOTE_NAMES:
        raise ValueError(f"Unknown pitch class in note: {name!r}")
    octave = int(octave_str)
    midi = (octave + 1) * 12 + NOTE_NAMES[pitch_class]
    if not (0 <= midi <= 127):
        raise ValueError(f"MIDI note out of range (0..127): {name!r} -> {midi}")
    return midi


def encode_vlq(value: int) -> bytes:
    """Encode a non-negative integer as MIDI variable-length quantity (VLQ)."""
    if value < 0:
        raise ValueError(f"VLQ value must be non-negative: {value}")
    out = [value & 0x7F]
    value >>= 7
    while value:
        out.append((value & 0x7F) | 0x80)
        value >>= 7
    return bytes(reversed(out))


@dataclass
class MidiBuilder:
    """Minimal deterministic single-track Standard MIDI File (SMF Type 0) builder."""

    bpm: int = 120
    tpq: int = TPQ
    events: list[tuple[int, bytes]] = field(default_factory=list)

    def program(
        self,
        channel: int,
        program: int,
        *,
        volume: int = 100,
        pan: int = 64,
        reverb: int = 48,
        chorus: int = 24,
        modulation: int = 0,
    ) -> None:
        ch = channel & 0x0F
        self.events.append((0, bytes([0xC0 | ch, program & 0x7F])))
        self.events.append((0, bytes([0xB0 | ch, 7, max(0, min(127, volume))])))
        self.events.append((0, bytes([0xB0 | ch, 10, max(0, min(127, pan))])))
        self.events.append((0, bytes([0xB0 | ch, 91, max(0, min(127, reverb))])))
        self.events.append((0, bytes([0xB0 | ch, 93, max(0, min(127, chorus))])))
        if modulation > 0:
            self.events.append((0, bytes([0xB0 | ch, 1, max(0, min(127, modulation))])))

    def note(self, channel: int, tick: int, duration: int, midi_note: int, velocity: int = 96) -> None:
        ch = channel & 0x0F
        n = max(0, min(127, midi_note))
        v = max(1, min(127, velocity))
        self.events.append((max(0, tick), bytes([0x90 | ch, n, v])))
        self.events.append((max(0, tick + max(1, duration)), bytes([0x80 | ch, n, 0])))

    def drum(self, tick: int, note: int, velocity: int = 100, duration: int = 100) -> None:
        self.note(9, tick, duration, note, velocity)

    def chord(self, channel: int, tick: int, duration: int, notes: list[int], velocity: int = 64) -> None:
        for n in notes:
            self.note(channel, tick, duration, n, velocity)

    def arpeggio(
        self,
        channel: int,
        start_tick: int,
        step_ticks: int,
        pattern_notes: list[int],
        *,
        steps: int,
        velocity: int = 72,
    ) -> None:
        if not pattern_notes:
            return
        for i in range(steps):
            n = pattern_notes[i % len(pattern_notes)]
            accent = 8 if i % 4 == 0 else -4
            self.note(channel, start_tick + i * step_ticks, int(step_ticks * 0.85), n, velocity + accent)

    def to_bytes(self) -> bytes:
        tempo_us = int(60_000_000 / max(20, self.bpm))
        header = struct.pack(">4sIHHH", b"MThd", 6, 0, 1, self.tpq)
        ordered = [(0, bytes([0xFF, 0x51, 0x03]) + tempo_us.to_bytes(3, "big"))] + sorted(
            self.events, key=lambda e: e[0]
        )
        track = bytearray()
        last_tick = 0
        for tick, data in ordered:
            delta = max(0, tick - last_tick)
            track.extend(encode_vlq(delta))
            track.extend(data)
            last_tick = tick
        track.extend(b"\x00\xFF\x2F\x00")
        return header + struct.pack(">4sI", b"MTrk", len(track)) + bytes(track)

    def write(self, path: Path) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(self.to_bytes())


def render_midi_to_wav(
    midi_bytes: bytes,
    out_wav: Path,
    sf2_path: Path,
    *,
    profile: str = "nostalgic_arcade",
    sample_rate: int = 22050,
    channels: int = 1,
    max_duration_s: float | None = None,
    gain: float = 0.82,
    fade_out_s: float = 0.14,
) -> None:
    """Render MIDI bytes through FluidSynth and master through FFmpeg."""
    if not sf2_path.exists():
        raise FileNotFoundError(f"SoundFont not found: {sf2_path}")
    if shutil.which("fluidsynth") is None:
        raise RuntimeError("fluidsynth is required on PATH")
    if shutil.which("ffmpeg") is None:
        raise RuntimeError("ffmpeg is required on PATH")

    master_filter = MASTERING_PROFILES.get(profile, MASTERING_PROFILES["nostalgic_arcade"])
    filters: list[str] = []
    if max_duration_s is not None:
        fade_start = max(0.05, max_duration_s - fade_out_s)
        filters.append(f"atrim=0:{max_duration_s:.3f}")
        filters.append("afade=t=in:st=0:d=0.025")
        filters.append(f"afade=t=out:st={fade_start:.3f}:d={fade_out_s:.3f}")
    filters.append(master_filter)

    out_wav.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".mid", delete=False) as mf, tempfile.NamedTemporaryFile(
        suffix=".wav", delete=False
    ) as rf:
        mid_path, raw_wav = Path(mf.name), Path(rf.name)
    try:
        mid_path.write_bytes(midi_bytes)
        subprocess.run(
            [
                "fluidsynth", "-ni", "-q", "-g", f"{gain:.2f}",
                "-r", "44100", "-F", str(raw_wav), str(sf2_path), str(mid_path),
            ],
            check=True,
        )
        subprocess.run(
            [
                "ffmpeg", "-y", "-loglevel", "error", "-i", str(raw_wav),
                "-af", ",".join(filters), "-ac", str(channels), "-ar", str(sample_rate), str(out_wav),
            ],
            check=True,
        )
    finally:
        if mid_path.exists():
            mid_path.unlink()
        if raw_wav.exists():
            raw_wav.unlink()


def build_track_from_spec(track: dict[str, Any]) -> tuple[bytes, float]:
    """Compile one loop definition dict into (MIDI bytes, exact duration in seconds)."""
    bpm = int(track["bpm"])
    steps = int(track.get("steps", 64))
    melody: list[str | None] = list(track["melody"])
    bass: list[str | None] = list(track["bass"])
    chords: list[list[str]] = list(track.get("chords", [["D3", "F#3", "A3"], ["Eb3", "G3", "Bb3"]]))
    style = str(track.get("style", "arcade"))
    lead_pgm = GM_PROGRAMS.get(str(track.get("lead", "dulcimer")), 15)
    arp_pgm = GM_PROGRAMS.get(str(track.get("arp", "electric_piano")), 4)
    harmony_pgm = GM_PROGRAMS.get(str(track.get("harmony", "strings")), 48)
    bass_pgm = GM_PROGRAMS.get(str(track.get("bass_voice", "synth_bass_1")), 38)

    is_hub = style == "hub"
    is_hype = style in ("hype", "azeri")
    is_bandari = style == "bandari"

    mb = MidiBuilder(bpm=bpm)
    mb.program(0, lead_pgm, volume=92 if is_hub else 112, pan=64, reverb=62, chorus=34, modulation=20)
    mb.program(1, arp_pgm, volume=58 if is_hub else 76, pan=44, reverb=58, chorus=40)
    mb.program(2, bass_pgm, volume=78 if is_hub else 108, pan=64, reverb=22, chorus=12)
    mb.program(3, harmony_pgm, volume=62 if is_hub else 68, pan=84, reverb=74, chorus=46)
    mb.program(4, GM_PROGRAMS["dulcimer"], volume=70, pan=78, reverb=64, chorus=28)
    mb.events.append((0, bytes([0xB9, 7, 50 if is_hub else 102])))

    step_t = TPQ // 2  # Eighth note
    arp_step = TPQ // 4  # Sixteenth note classic nostalgic arcade arpeggio

    for idx in range(steps):
        sec = idx // 16  # 0=A, 1=B, 2=Break, 3=A'
        t = idx * step_t

        # Warm chords + sparkling 16th-note nostalgic arcade arpeggio on each bar
        if idx % 8 == 0:
            chord_notes = [note_to_midi(n) for n in chords[(idx // 8) % len(chords)]]
            pad_notes = [n + 12 for n in chord_notes]
            mb.chord(3, t, step_t * 7, pad_notes, velocity=48 if is_hub else 58)
            if not is_hub:
                arp_pat = [chord_notes[0] + 12, chord_notes[1] + 12, chord_notes[2] + 12, chord_notes[0] + 24]
                if sec != 2 or idx % 16 == 0:
                    mb.arpeggio(1, t, arp_step, arp_pat, steps=16 if sec != 2 else 8, velocity=64 if sec == 3 else 56)

        # Hero nostalgic melody with octave lift in Section B & harmony double in A'
        mn = melody[idx % len(melody)]
        if mn is not None and (sec != 2 or idx % 2 == 0):
            p = note_to_midi(mn)
            if sec == 1 and idx % 4 == 0:
                p += 12
            mb.note(0, t, int(step_t * (1.8 if is_hub else 1.25)), p, velocity=86 if sec == 2 else 108)
            if sec in (1, 3):
                mb.note(4, t, int(step_t * 1.4), p + (12 if sec == 3 else 0), velocity=68)

        # Driving alternating-octave bassline
        bn = bass[idx % len(bass)]
        if bn is not None and sec != 2:
            bp = note_to_midi(bn)
            mb.note(2, t, int(step_t * 1.2), bp, velocity=82 if is_hub else 110)
            if not is_hub and idx % 2 == 0:
                mb.note(2, t + arp_step, int(arp_step * 0.8), bp + 12, velocity=78 if is_hype else 62)

        # Drums & regional percussion
        if is_hub:
            if idx % 4 == 0:
                mb.drum(t, 64, 54)
            if idx % 8 == 4:
                mb.drum(t, 70, 42)
        elif sec == 2:
            if idx % 2 == 0:
                mb.drum(t, 70, 62)
            if idx % 4 == 2:
                mb.drum(t, 63, 74)
            if idx >= 44 and idx % 2 == 1:
                mb.drum(t, 38, 72 + (idx - 44) * 14)  # Snare roll build into A'!
        elif is_bandari:
            if idx % 8 in (0, 3, 6):
                mb.drum(t, 36, 110)
                mb.drum(t, 64, 92)
            if idx % 4 == 2:
                mb.drum(t, 62, 94)
            mb.drum(t, 42, 72 if idx % 2 else 58)
        else:
            if idx % 2 == 0:
                mb.drum(t, 36, 110 if is_hype else 96)
            if idx % 4 == 2:
                mb.drum(t, 38, 96 if is_hype else 80)
                mb.drum(t, 39, 68 if is_hype else 48)
                mb.drum(t, 62, 68)
            mb.drum(t, 46 if (idx % 4 == 3 and is_hype) else 42, 72 if idx % 2 else 56)
            if idx in (16, 48):
                mb.drum(t, 49, 88)  # Section crash hit

    duration_s = steps * (60.0 / bpm) * 0.5
    return mb.to_bytes(), duration_s


def build_from_spec_file(spec_path: Path, sf2_path: Path, out_dir: Path) -> list[Path]:
    """Render every track defined in a JSON spec file."""
    data = json.loads(spec_path.read_text(encoding="utf-8"))
    out_dir.mkdir(parents=True, exist_ok=True)
    outputs: list[Path] = []
    for track in data.get("tracks", []):
        name = str(track["name"])
        profile = str(track.get("profile", "nostalgic_arcade"))
        sr = int(track.get("sample_rate", 22050))
        midi_bytes, dur = build_track_from_spec(track)
        out_path = out_dir / f"{name}.wav"
        render_midi_to_wav(midi_bytes, out_path, sf2_path, profile=profile, sample_rate=sr, max_duration_s=dur)
        outputs.append(out_path)
        print(f"Rendered {out_path.name} ({out_path.stat().st_size // 1024} KB, {dur:.2f}s [{profile}])")
    return outputs


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="ZARVAN FluidSynth + FFmpeg nostalgic music & foley synthesizer")
    parser.add_argument("--spec", required=True, type=Path, help="Path to audio JSON spec")
    parser.add_argument("--sf2", required=True, type=Path, help="Path to General MIDI .sf2 SoundFont")
    parser.add_argument("--out", required=True, type=Path, help="Output directory for mastered WAVs")
    args = parser.parse_args(argv)
    build_from_spec_file(args.spec, args.sf2, args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
