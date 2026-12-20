#!/usr/bin/env python3
"""Unit tests for ZARVAN reusable MIDI/FluidSynth/FFmpeg audio synthesizer."""
from __future__ import annotations

import json
import struct
import sys
import tempfile
import unittest
from pathlib import Path

TOOL_DIR = Path(__file__).resolve().parent
if str(TOOL_DIR) not in sys.path:
    sys.path.insert(0, str(TOOL_DIR))

import audio_synth as synth  # noqa: E402


class AudioSynthTests(unittest.TestCase):
    def test_note_to_midi_parses_natural_sharp_and_flat(self) -> None:
        self.assertEqual(synth.note_to_midi("C4"), 60)
        self.assertEqual(synth.note_to_midi("D4"), 62)
        self.assertEqual(synth.note_to_midi("F#3"), 54)
        self.assertEqual(synth.note_to_midi("Bb3"), 58)
        with self.assertRaises(ValueError):
            synth.note_to_midi("H4")
        with self.assertRaises(ValueError):
            synth.note_to_midi("C")

    def test_encode_vlq_handles_single_and_multibyte(self) -> None:
        self.assertEqual(synth.encode_vlq(0), b"\x00")
        self.assertEqual(synth.encode_vlq(0x7F), b"\x7F")
        self.assertEqual(synth.encode_vlq(0x80), b"\x81\x00")
        self.assertEqual(synth.encode_vlq(0x3FFF), b"\xFF\x7F")
        with self.assertRaises(ValueError):
            synth.encode_vlq(-1)

    def test_midi_builder_writes_valid_smf_type0_header(self) -> None:
        mb = synth.MidiBuilder(bpm=120)
        mb.program(0, synth.GM_PROGRAMS["dulcimer"], volume=100, reverb=60)
        mb.note(0, 0, 240, 62, 96)
        mb.chord(1, 0, 480, [50, 54, 57], 60)
        mb.arpeggio(2, 0, 120, [62, 66, 69], steps=4, velocity=70)
        mb.drum(0, 36, 100)
        raw = mb.to_bytes()
        magic, hdr_len, fmt, tracks, tpq = struct.unpack(">4sIHHH", raw[:14])
        self.assertEqual(magic, b"MThd")
        self.assertEqual(hdr_len, 6)
        self.assertEqual(fmt, 0)
        self.assertEqual(tracks, 1)
        self.assertEqual(tpq, synth.TPQ)
        self.assertEqual(raw[14:18], b"MTrk")
        self.assertTrue(raw.endswith(b"\x00\xFF\x2F\x00"))

    def test_build_track_from_spec_computes_exact_duration(self) -> None:
        track = {
            "name": "test_loop",
            "bpm": 120,
            "steps": 64,
            "style": "arcade",
            "lead": "dulcimer",
            "arp": "electric_piano",
            "harmony": "strings",
            "bass_voice": "synth_bass_1",
            "chords": [["D3", "F#3", "A3"], ["Eb3", "G3", "Bb3"]],
            "melody": ["D4", None, "F#4", "G4"],
            "bass": ["D3", None, "A3", None],
        }
        midi_bytes, dur = synth.build_track_from_spec(track)
        self.assertAlmostEqual(dur, 16.0, places=4)
        self.assertTrue(midi_bytes.startswith(b"MThd"))
        self.assertGreater(len(midi_bytes), 200)

    def test_mastering_profiles_and_programs_exist(self) -> None:
        for profile in ("nostalgic_arcade", "warm_hub", "intense_race", "clean_stinger"):
            self.assertIn(profile, synth.MASTERING_PROFILES)
            self.assertIn("loudnorm", synth.MASTERING_PROFILES[profile])
        for name in ("dulcimer", "flute", "sitar", "saw_lead", "warm_pad", "synth_bass_1"):
            self.assertIn(name, synth.GM_PROGRAMS)

    def test_missing_soundfont_fails_loudly(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            spec_path = Path(td) / "spec.json"
            spec_path.write_text(
                json.dumps(
                    {
                        "tracks": [
                            {
                                "name": "demo",
                                "bpm": 120,
                                "steps": 16,
                                "melody": ["D4"],
                                "bass": ["D3"],
                            }
                        ]
                    }
                ),
                encoding="utf-8",
            )
            with self.assertRaises(FileNotFoundError):
                synth.build_from_spec_file(spec_path, Path(td) / "missing.sf2", Path(td) / "out")


if __name__ == "__main__":
    unittest.main()
