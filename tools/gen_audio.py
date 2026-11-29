#!/usr/bin/env python3
"""KAHLSCHLAG – kurze UI-Klänge synthetisieren (M5 Schritt 4).

Echte Aufnahmen (assets/audio, CC0/CC-BY) haben Vorrang. Dieses Skript erzeugt nur, was dort
fehlt: Klick, Tablet-Tipp, Kasse, Erfolgs-Jingle und Gong. Die Ergebnisse sind eigene Werke
(CC0) und liegen als 16-Bit-WAV (mono, 44,1 kHz) unter assets/audio/sfx/gen/.

Deterministisch (fester Zufallssamen), damit ein erneuter Lauf dieselben Dateien ergibt.
Aufruf:  python3 tools/gen_audio.py [--out assets/audio/sfx/gen]
Benötigt: Python 3.10+, numpy.
"""

from __future__ import annotations

import argparse
import pathlib
import wave

import numpy as np

RATE = 44100
RNG = np.random.default_rng(20261128)


def _t(seconds: float) -> np.ndarray:
    return np.arange(int(seconds * RATE)) / RATE


def _env(t: np.ndarray, attack: float, decay: float) -> np.ndarray:
    """Kurzer Anstieg, dann exponentielles Abklingen (Zeitkonstante decay)."""
    a = np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return a * np.exp(-np.maximum(t - attack, 0.0) / decay)


def _tone(freq: float, seconds: float, decay: float, partials=((1.0, 1.0),), attack=0.003):
    """Glocken-/Marimba-Ton aus Teiltönen (Frequenzfaktor, Amplitude); höhere klingen schneller ab."""
    t = _t(seconds)
    out = np.zeros_like(t)
    for ratio, amp in partials:
        out += amp * np.sin(2 * np.pi * freq * ratio * t) * _env(t, attack, decay / (0.6 + 0.4 * ratio))
    return out


def _noise_burst(seconds: float, decay: float, lowpass: float) -> np.ndarray:
    t = _t(seconds)
    n = RNG.standard_normal(t.size)
    # Einfacher Tiefpass erster Ordnung.
    alpha = 1.0 - np.exp(-2 * np.pi * lowpass / RATE)
    y = np.zeros_like(n)
    acc = 0.0
    for i, x in enumerate(n):
        acc += alpha * (x - acc)
        y[i] = acc
    return y * _env(t, 0.001, decay)


def _place(dst: np.ndarray, src: np.ndarray, at: float) -> None:
    i = int(at * RATE)
    j = min(dst.size, i + src.size)
    dst[i:j] += src[: j - i]


def _normalize(x: np.ndarray, peak_db: float = -3.0) -> np.ndarray:
    peak = np.max(np.abs(x))
    if peak <= 0:
        return x
    fade = min(int(0.01 * RATE), x.size)
    x = x.copy()
    x[-fade:] *= np.linspace(1.0, 0.0, fade)
    return x / peak * (10 ** (peak_db / 20))


def ui_click() -> np.ndarray:
    """Weicher „Plopp“: Sinus mit schnell fallender Tonhöhe und einem Hauch Rauschen."""
    t = _t(0.07)
    freq = 1300 * np.exp(-t * 35) + 520
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    body = np.sin(phase) * _env(t, 0.001, 0.018)
    return _normalize(body + 0.15 * _noise_burst(0.07, 0.004, 4000), -4.0)


def ui_tap() -> np.ndarray:
    """Tablet „Freigabe“: zwei helle, freundliche Pieptöne aufwärts."""
    out = np.zeros(int(0.26 * RATE))
    _place(out, _tone(988, 0.12, 0.05, ((1, 1.0), (2, 0.25))), 0.0)
    _place(out, _tone(1480, 0.16, 0.07, ((1, 1.0), (2, 0.2))), 0.075)
    return _normalize(out, -4.0)


def cash() -> np.ndarray:
    """Kasse: metallisches „Ka-“ (Schublade) und ein helles „Tsching“ (Glocke)."""
    out = np.zeros(int(0.9 * RATE))
    _place(out, 0.8 * _noise_burst(0.06, 0.012, 2500), 0.0)
    _place(out, 0.6 * _tone(420, 0.08, 0.02, ((1, 1.0), (2.4, 0.5))), 0.0)
    bell = ((1.0, 1.0), (2.0, 0.45), (2.76, 0.35), (5.4, 0.18))
    _place(out, _tone(2093, 0.8, 0.35, bell), 0.07)
    _place(out, 0.7 * _tone(2637, 0.7, 0.3, bell), 0.1)
    return _normalize(out, -3.0)


def success() -> np.ndarray:
    """Erfolg: Marimba-Arpeggio C–E–G–C, der letzte Ton klingt länger."""
    notes = [523.25, 659.25, 783.99, 1046.5]
    marimba = ((1.0, 1.0), (4.0, 0.25), (9.8, 0.06))
    out = np.zeros(int(1.2 * RATE))
    for k, f in enumerate(notes):
        last = k == len(notes) - 1
        _place(out, _tone(f, 0.9 if last else 0.35, 0.32 if last else 0.12, marimba), 0.1 * k)
        if last:
            _place(out, 0.5 * _tone(f * 1.5, 0.8, 0.28, marimba), 0.1 * k + 0.02)
    return _normalize(out, -3.0)


def gong() -> np.ndarray:
    """Gong zum Quartalsbericht: tiefer Grundton, unharmonische Teiltöne, langes Abklingen."""
    t = _t(2.8)
    out = np.zeros_like(t)
    partials = ((1.0, 1.0), (1.48, 0.55), (2.0, 0.45), (2.76, 0.3), (3.42, 0.22), (4.1, 0.12))
    for ratio, amp in partials:
        f = 98.0 * ratio * (1.0 + 0.004 * np.exp(-t * 3))  # leichtes Absinken nach dem Anschlag
        phase = 2 * np.pi * np.cumsum(f) / RATE
        out += amp * np.sin(phase) * _env(t, 0.008, 1.1 / (0.7 + 0.3 * ratio))
    out *= 1.0 + 0.08 * np.sin(2 * np.pi * 4.2 * t)  # sanftes Schweben
    out += 0.25 * _noise_burst(2.8, 0.03, 1800)
    return _normalize(out, -3.0)


SOUNDS = {
    "ui_click": ui_click,
    "ui_tap": ui_tap,
    "cash": cash,
    "success": success,
    "gong": gong,
}


def write_wav(path: pathlib.Path, samples: np.ndarray) -> None:
    data = (np.clip(samples, -1.0, 1.0) * 32767).astype("<i2").tobytes()
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)


def main() -> None:
    root = pathlib.Path(__file__).resolve().parent.parent
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", default=str(root / "assets/audio/sfx/gen"))
    args = ap.parse_args()
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in SOUNDS.items():
        samples = fn()
        write_wav(out / f"{name}.wav", samples)
        print(f"GEN_AUDIO: {name}.wav {samples.size / RATE:.2f} s")


if __name__ == "__main__":
    main()
