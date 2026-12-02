#!/usr/bin/env python3
"""Cut All the Trees - eigene Musikstuecke synthetisieren (M6 Teil 5, dynamische Musik).

Vier Stuecke, rein prozedural, deterministisch (fester Zufallssamen) und eigene Werke (CC0):
  drive_a   treibend (Bau-Modus, Fahren, Fliegen), 128 bpm, a-Moll
  drive_b   treibend, Variante, 112 bpm, d-Moll
  finale    Kettenzug-Finale: Bordun, wachsender Puls, Uhr-Ticken, Anstieg
  credits   Abspann: Spieldosen-Arpeggio ueber warmem Klangteppich, 66 bpm

Die Stuecke sind keine Schleifen: das Spiel ueberblendet sie und startet das naechste ohne
Pause (src/core/music_plan.gd). Ausgabe: OGG Vorbis stereo, 44,1 kHz.
Aufruf:  python3 tools/gen_music.py [--out assets/audio/music/gen]
Benoetigt: Python 3.10+, numpy, soundfile (libsndfile mit Vorbis).
"""

from __future__ import annotations

import argparse
import pathlib

import numpy as np
import soundfile as sf

RATE = 44100
MINOR_TRIAD = (0, 3, 7)
MAJOR_TRIAD = (0, 4, 7)
# Akkordfolge i - VI - III - VII (Halbtonabstand zur Tonika, Dur/Moll).
PROG_MINOR = ((0, MINOR_TRIAD), (8, MAJOR_TRIAD), (3, MAJOR_TRIAD), (10, MAJOR_TRIAD))
PROG_MAJOR = ((0, MAJOR_TRIAD), (9, MINOR_TRIAD), (5, MAJOR_TRIAD), (7, MAJOR_TRIAD))
PENTA_MINOR = (0, 3, 5, 7, 10)


def hz(midi: float) -> float:
    return 440.0 * 2.0 ** ((midi - 69.0) / 12.0)


def _t(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * RATE)) / RATE


def _env(t: np.ndarray, attack: float, decay: float) -> np.ndarray:
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return a * np.exp(-np.maximum(t - attack, 0.0) / decay)


def _gate(t: np.ndarray, dur: float, release: float = 0.04) -> np.ndarray:
    """Haelt den Ton bis [dur], danach kurzes Ausklingen."""
    return np.clip((dur + release - t) / release, 0.0, 1.0)


class Bus:
    """Stereo-Summe: Signale werden mit Zeitpunkt und Panorama eingemischt."""

    def __init__(self, seconds: float) -> None:
        self.n = int(seconds * RATE)
        self.l = np.zeros(self.n)
        self.r = np.zeros(self.n)

    def add(self, sig: np.ndarray, at: float, gain: float = 1.0, pan: float = 0.0) -> None:
        i = int(at * RATE)
        if i >= self.n:
            return
        j = min(self.n, i + sig.size)
        seg = sig[: j - i] * gain
        self.l[i:j] += seg * np.sqrt(0.5 * (1.0 - pan))
        self.r[i:j] += seg * np.sqrt(0.5 * (1.0 + pan))


def _reverb(bus: Bus, seconds: float, wet: float, rng: np.random.Generator) -> None:
    """Hall: abklingendes Rauschen (links/rechts verschieden), per FFT gefaltet."""
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    size = 1
    while size < bus.n + n:
        size *= 2
    out = []
    for ch in (bus.l, bus.r):
        ir = rng.standard_normal(n) * np.exp(-t / (seconds / 4.5))
        ir = np.convolve(ir, np.ones(6) / 6.0, mode="same")  # dumpfer
        ir /= np.sqrt(np.sum(ir**2))
        y = np.fft.irfft(np.fft.rfft(ch, size) * np.fft.rfft(ir, size), size)[: bus.n]
        out.append(y)
    bus.l += out[0] * wet
    bus.r += out[1] * wet


def _lowpass_fft(x: np.ndarray, cutoff: float) -> np.ndarray:
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(x.size, 1.0 / RATE)
    spec *= 1.0 / (1.0 + (f / cutoff) ** 4)
    return np.fft.irfft(spec, x.size)


# --- Instrumente ----------------------------------------------------------------------------


def kick() -> np.ndarray:
    t = _t(0.30)
    phase = 2 * np.pi * np.cumsum(46.0 + 120.0 * np.exp(-t * 32.0)) / RATE
    body = np.sin(phase) * np.exp(-t / 0.11)
    click = np.sin(2 * np.pi * 1800 * t) * np.exp(-t / 0.004) * 0.25
    return body + click


def hat(rng: np.random.Generator, open_: bool = False) -> np.ndarray:
    t = _t(0.25 if open_ else 0.06)
    n = rng.standard_normal(t.size)
    hp = np.diff(n, prepend=0.0)  # einfacher Hochpass
    return hp * np.exp(-t / (0.07 if open_ else 0.012)) * 0.35


def clap(rng: np.random.Generator) -> np.ndarray:
    t = _t(0.22)
    n = np.diff(rng.standard_normal(t.size), prepend=0.0)
    env = np.exp(-t / 0.07)
    for k in (0.0, 0.012, 0.024):  # drei kurze Anschlaege
        env += 0.8 * np.exp(-np.maximum(t - k, 0.0) / 0.006) * (t >= k)
    body = np.sin(2 * np.pi * 190 * t) * np.exp(-t / 0.05) * 0.4
    return (n * env * 0.35) + body


def bass(midi: float, dur: float) -> np.ndarray:
    t = _t(dur + 0.05)
    f = hz(midi)
    sig = np.zeros_like(t)
    for k in range(1, 7):
        sig += np.sin(2 * np.pi * f * k * t) / k * np.exp(-t * (1.5 + 2.5 * k))
    sig += np.sin(2 * np.pi * f * t) * 0.9  # Sub
    return sig * _env(t, 0.006, 5.0) * _gate(t, dur)


def pluck(midi: float, dur: float, bright: float = 1.0) -> np.ndarray:
    t = _t(dur + 0.4)
    f = hz(midi)
    sig = np.zeros_like(t)
    for k in range(1, 9):
        sig += np.sin(2 * np.pi * f * k * t) / k * np.exp(-t * (4.0 + 7.0 * k / bright))
    return sig * _env(t, 0.003, 0.5)


def pad(midis: list[float], dur: float, attack: float, release: float) -> np.ndarray:
    t = _t(dur + release)
    sig = np.zeros_like(t)
    for m in midis:
        for det in (-0.004, 0.0, 0.004):
            f = hz(m) * (1.0 + det)
            for k in range(1, 6):
                sig += np.sin(2 * np.pi * f * k * t + k) / k**1.4
    up = np.clip(t / attack, 0.0, 1.0)
    up = up * up * (3 - 2 * up)
    down = np.clip((dur + release - t) / release, 0.0, 1.0)
    down = down * down * (3 - 2 * down)
    return sig * up * down / (len(midis) * 3)


def bell(midi: float) -> np.ndarray:
    """Spieldose: Teiltoene nach Glockenart."""
    t = _t(2.6)
    f = hz(midi)
    sig = np.zeros_like(t)
    for ratio, amp, dec in ((1.0, 1.0, 1.1), (2.76, 0.35, 0.5), (5.4, 0.15, 0.25), (8.9, 0.06, 0.12)):
        sig += amp * np.sin(2 * np.pi * f * ratio * t) * np.exp(-t / dec)
    return sig * _env(t, 0.002, 10.0)


def riser(seconds: float, rng: np.random.Generator) -> np.ndarray:
    """Rauschen mit steigender Helligkeit (Anspannung)."""
    t = _t(seconds)
    n = rng.standard_normal(t.size)
    out = np.zeros_like(n)
    for lo, hi, amp in ((200, 800, 0.3), (800, 3200, 0.5), (3200, 9000, 0.7)):
        band = _lowpass_fft(n, hi) - _lowpass_fft(n, lo)
        out += band * amp * (t / seconds) ** 2
    return out


def duck(n: int, hits: list[float], depth: float, release: float = 0.22) -> np.ndarray:
    """Seitenketten-Pumpen: Pegel faellt bei jedem Kick und kehrt zurueck."""
    env = np.ones(n)
    t = _t(release + 0.01)
    shape = 1.0 - depth * np.exp(-t / (release / 3.0))
    for at in hits:
        i = int(at * RATE)
        if i >= n:
            continue
        j = min(n, i + shape.size)
        env[i:j] = np.minimum(env[i:j], shape[: j - i])
    return env


# --- Stuecke --------------------------------------------------------------------------------


def _finish(bus: Bus, fade_in: float, fade_out: float, rms_db: float = -19.0) -> np.ndarray:
    out = np.stack([bus.l, bus.r], axis=1)
    out = np.tanh(out * 0.9)  # weiche Begrenzung
    # Gleiche Lautheit wie die mitgelieferten Stuecke (etwa -17 bis -24 dB RMS), Spitze bleibt < 1.
    rms = float(np.sqrt(np.mean(out**2)))
    out = out / rms * 10 ** (rms_db / 20)
    n = out.shape[0]
    fi, fo = int(fade_in * RATE), int(fade_out * RATE)
    out[:fi] *= np.linspace(0.0, 1.0, fi)[:, None]
    out[n - fo :] *= np.linspace(1.0, 0.0, fo)[:, None]
    return out.astype(np.float32)


def drive(bpm: float, key_midi: int, bars: int, seed: int, sixteenth_arp: bool) -> np.ndarray:
    rng = np.random.default_rng(seed)
    beat = 60.0 / bpm
    bar = beat * 4
    step = beat / 4
    total = bars * bar + 3.0
    drums, bass_bus, pad_bus, lead_bus = Bus(total), Bus(total), Bus(total), Bus(total)
    kick_sig, clap_sig = kick(), clap(rng)
    kicks: list[float] = []
    chord_bars = 2
    motif_rng = np.random.default_rng(seed + 1)
    for b in range(bars):
        t0 = b * bar
        degree, triad = PROG_MINOR[(b // chord_bars) % 4]
        root = key_midi + degree
        outro = b >= bars - 3
        full = 16 <= b < bars - 3
        # Schlagzeug: Vierviertel-Kick, Hi-Hat auf den Achteln, Klatschen auf 2 und 4.
        if not outro:
            for k in range(4):
                drums.add(kick_sig, t0 + k * beat, 0.9)
                kicks.append(t0 + k * beat)
                drums.add(hat(rng, open_=True), t0 + k * beat + beat / 2, 0.55, pan=0.25)
                for s in (1, 3):  # leise Sechzehntel dazwischen
                    if b >= 8:
                        drums.add(hat(rng), t0 + k * beat + s * step, 0.22, pan=-0.2)
            if full:
                drums.add(clap_sig, t0 + beat, 0.6)
                drums.add(clap_sig, t0 + 3 * beat, 0.6)
        # Bass: Achtel-Puls auf der Grundnote, Oktavsprung auf der Zaehlzeit 4und.
        if b >= 0 and not (b >= bars - 2):
            for k in range(8):
                note = root - 12 + (12 if k % 8 == 7 else 0)
                bass_bus.add(bass(note, step * 1.6), t0 + k * beat / 2, 0.7)
        # Klangteppich ab Takt 4.
        if b >= 4 and b % chord_bars == 0:
            notes = [root + i for i in triad] + [root + 12 + triad[0]]
            pad_bus.add(pad(notes, bar * chord_bars, 0.5, 1.2), t0, 0.5, pan=0.0)
        # Arpeggio ab Takt 8.
        if b >= 8 and b < bars - 1:
            tones = [root + 12 + i for i in triad] + [root + 24]
            pattern = (0, 1, 2, 3, 2, 1, 2, 1) if sixteenth_arp else (0, 2, 1, 3)
            grid = step if sixteenth_arp else beat / 2
            count = int(bar / grid)
            for k in range(count):
                note = tones[pattern[k % len(pattern)]]
                lead_bus.add(pluck(note, grid), t0 + k * grid, 0.32, pan=0.35 if k % 2 else -0.35)
        # Melodie in der vollen Phase: Moll-Pentatonik, Akkordton-lastig.
        if full and b % chord_bars == 0:
            pos = 0.0
            while pos < bar * chord_bars - beat:
                deg = int(motif_rng.choice(PENTA_MINOR))
                octave = 24 if motif_rng.random() < 0.7 else 36
                length = float(motif_rng.choice([beat, beat * 1.5, beat / 2]))
                if motif_rng.random() < 0.8:
                    lead_bus.add(pluck(key_midi + octave + deg, length, 1.4), t0 + pos, 0.4)
                pos += length
    # Pegel der Teppich-Spur im Takt der Kicks pumpen lassen.
    env = duck(pad_bus.n, kicks, 0.55)
    pad_bus.l *= env
    pad_bus.r *= env
    mix = Bus(total)
    for src, g in ((drums, 0.9), (bass_bus, 0.85), (pad_bus, 0.8), (lead_bus, 0.8)):
        mix.l += src.l * g
        mix.r += src.r * g
    wet = Bus(total)
    for src in (pad_bus, lead_bus):
        wet.l += src.l
        wet.r += src.r
    _reverb(wet, 1.8, 0.35, rng)
    mix.l += wet.l
    mix.r += wet.r
    keep = int(bars * bar * RATE) + int(2.5 * RATE)
    mix.l, mix.r, mix.n = mix.l[:keep], mix.r[:keep], keep
    return _finish(mix, 0.02, 2.2)


def finale() -> np.ndarray:
    rng = np.random.default_rng(777)
    bpm = 90.0
    beat = 60.0 / bpm
    bars = 18
    bar = beat * 4
    total = bars * bar + 3.0
    bus = Bus(total)
    wet = Bus(total)
    root = 38  # d
    # Bordun: d und a mit leicht verstimmter Quinte, ueber das ganze Stueck, schwellend.
    drone = pad([root, root + 7, root + 12, root + 13], bars * bar, 6.0, 3.0)
    bus.add(drone, 0.0, 0.9)
    tick = pluck(96, 0.05, 2.0)
    pulse_sig = bass(root - 12, beat / 2.2)
    for b in range(bars):
        t0 = b * bar
        grow = b / (bars - 1)
        # Uhr-Ticken auf jeder Zaehlzeit, zweiter Takt-Schlag etwas hoeher.
        for k in range(4):
            bus.add(tick, t0 + k * beat, 0.10 + 0.12 * grow, pan=-0.4 if k % 2 else 0.4)
        # Puls ab Takt 4: Achtel, wird lauter, ab Takt 12 in Sechzehnteln.
        if b >= 4:
            div = 4 if b >= 12 else 2
            for k in range(4 * div):
                bus.add(pulse_sig, t0 + k * beat / div, 0.18 + 0.45 * grow)
        # Dissonanter Akkord (kleine Sekunde und Tritonus) alle vier Takte.
        if b % 4 == 2:
            stab = pad([root + 12, root + 13, root + 18], bar * 1.5, 0.3, 1.2)
            wet.add(stab, t0, 0.45 + 0.3 * grow)
        if b % 6 == 5:
            wet.add(pluck(root + 31, bar), t0 + beat, 0.25, pan=0.5)
    # Anstieg: Rauschen mit wachsender Helligkeit ueber die zweite Haelfte.
    n = riser(bars * bar * 0.5, rng)
    bus.add(n, bars * bar * 0.5, 0.35)
    _reverb(wet, 2.4, 0.5, rng)
    bus.l += wet.l
    bus.r += wet.r
    keep = int(bars * bar * RATE) + int(2.0 * RATE)
    bus.l, bus.r, bus.n = bus.l[:keep], bus.r[:keep], keep
    return _finish(bus, 1.5, 2.0, rms_db=-21.0)


def credits() -> np.ndarray:
    rng = np.random.default_rng(2026)
    bpm = 66.0
    beat = 60.0 / bpm
    bar = beat * 4
    bars = 24
    total = bars * bar + 4.0
    pads, bells = Bus(total), Bus(total)
    key = 48  # c
    motif = np.random.default_rng(5)
    for b in range(bars):
        t0 = b * bar
        degree, triad = PROG_MAJOR[b % 4]
        root = key + degree
        if b % 2 == 0:
            pads.add(pad([root, root + triad[1], root + triad[2], root + 12], bar * 2, 1.6, 2.5), t0, 0.5)
        if b >= 2 and b < bars - 2:
            tones = [root + 12 + i for i in triad] + [root + 24]
            for k in range(8):
                if k % 2 == 0 or motif.random() < 0.35:
                    note = tones[int(motif.integers(0, 4))] if k % 4 else tones[0]
                    bells.add(bell(note), t0 + k * beat / 2, 0.30, pan=float(motif.uniform(-0.5, 0.5)))
    wet = Bus(total)
    wet.l += pads.l + bells.l
    wet.r += pads.r + bells.r
    _reverb(wet, 3.0, 0.6, rng)
    mix = Bus(total)
    mix.l = pads.l * 0.9 + bells.l + wet.l
    mix.r = pads.r * 0.9 + bells.r + wet.r
    keep = int(bars * bar * RATE) + int(3.0 * RATE)
    mix.l, mix.r, mix.n = mix.l[:keep], mix.r[:keep], keep
    return _finish(mix, 2.0, 3.0, rms_db=-22.0)


STUECKE = {
    "drive_a": lambda: drive(128.0, 45, 32, 11, True),
    "drive_b": lambda: drive(112.0, 50, 28, 23, False),
    "finale": finale,
    "credits": credits,
}


def main() -> None:
    root = pathlib.Path(__file__).resolve().parent.parent
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", default=str(root / "assets/audio/music/gen"))
    args = ap.parse_args()
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in STUECKE.items():
        samples = fn()
        path = out / f"{name}.ogg"
        # In Bloecken schreiben: ein grosser Aufruf laeuft unter Windows in einen Stapelueberlauf.
        with sf.SoundFile(str(path), "w", RATE, 2, format="OGG", subtype="VORBIS") as f:
            for i in range(0, samples.shape[0], 4096):
                f.write(samples[i : i + 4096])
        print(f"GEN_MUSIC: {name}.ogg {samples.shape[0] / RATE:.1f} s {path.stat().st_size // 1024} KB")


if __name__ == "__main__":
    main()
