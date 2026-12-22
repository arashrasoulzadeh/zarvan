---
title: "سنتز صدا (tool/audio_synth.py)"
description: "ابزار پایتون بدون وابستگی برای تولید لوپ‌های موسیقی آرکید نوستالژیک و استینگرها با FluidSynth و مسترینگ FFmpeg."
---

# سنتز صدا (`tool/audio_synth.py`)

زروان شامل یک ابزار پایتون بدون وابستگی خارجی برای رندر کردن لوپ‌های موسیقی چندسازهٔ نوستالژیک و استینگرها از طریق **FluidSynth** (فایل‌های SoundFont با فرمت General MIDI `.sf2`) و مسترینگ با **FFmpeg** (`aecho`، تنظیم EQ، کمپرسور و `loudnorm` مطابق استاندارد EBU R128) است.

## پیش‌نیازها

- `python3` (فقط کتابخانهٔ استاندارد)
- `fluidsynth` در `PATH`
- `ffmpeg` در `PATH`
- یک SoundFont با مجوز آزاد از نوع General MIDI (مثلاً `GeneralUser-GS.sf2`) که **خارج از** مخزن بازی نگهداری شود

## شروع سریع

```bash
python3 tool/audio_synth.py \
  --spec path/to/audio_spec.json \
  --sf2 /path/to/GeneralUser-GS.sf2 \
  --out assets/audio
```

## قالب فایل مشخصات (Spec)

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

## لایه‌های تنظیم

هر لوپ ۶۴-گامی از ساختار کلاسیک **A → B → Break → A'** استفاده می‌کند:

- **کانال 0 (`lead`)**: ملودی اصلی با مدولاسیون گویا و انتقال اکتاو در بخش B.
- **کانال 1 (`arp`)**: آرپژ درخشان نت‌های شانزدهم به سبک آرکید نوستالژیک بر پایهٔ `chords`.
- **کانال 2 (`bass_voice`)**: بیس محرک متناوب روی نت پایه و اکتاو.
- **کانال 3 (`harmony`)**: بستر آکورد گرم و کشیده (pad/strings).
- **کانال 4**: دوبلهٔ هارمونی در بخش‌های B و A'.
- **کانال 9 (درامز)**: کیت متناسب با سبک (`hub`، `arcade`، `hype`، `bandari`) همراه با ضربهٔ کرش بخش‌ها و بیلد اسنیر در خروج از Break.

## پروفایل‌های مسترینگ

| پروفایل | کاربرد |
|---|---|
| `nostalgic_arcade` | بازتاب‌های اولیهٔ گرم، ضربهٔ فرکانس پایین، بالای درخشان، `-14 LUFS` |
| `warm_hub` | فضای نرم‌تر با فیلتر پایین‌گذر برای هاب و گاراژ، `-17 LUFS` |
| `intense_race` | کمپرسور فشرده‌تر و حملهٔ روشن‌تر برای لوپ‌های پرسرعت و دور پایانی، `-13 LUFS` |
| `clean_stinger` | افکت‌های کوتاه پیروزی/شکست/بازگشایی با فید پایانی تمیز |

## آزمون‌ها

```bash
python3 -m unittest tool/test_audio_synth.py
```
