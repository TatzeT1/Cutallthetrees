#!/usr/bin/env python3
"""KAHLSCHLAG – kurze UI-Klänge synthetisieren (M5 Schritt 4).

Echte Aufnahmen (assets/audio, CC0/CC-BY) haben Vorrang. Dieses Skript erzeugt nur, was dort
fehlt: Klick, Tablet-Tipp, Kasse, Erfolgs-Jingle und Gong; seit Playtest-Runde 2 (Paket A) auch
der Motor der Bodenfahrzeuge (Leerlauf- und Last-Schleife), Reifen-Abrollen, Fahrtwind und die
Hupe sowie (Teil 3) das Holz-„Tock“ und die Münzen der Übergabe beim Holzankauf. Schleifen sind nahtlos (ganzzahlige Zahl von Zündtakten, periodisches Rauschen per FFT). Die Ergebnisse sind eigene Werke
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


# --- Fahrzeuge (Playtest-Runde 2, Paket A) ---------------------------------------------------
# Eigener Zufallsgenerator, damit die älteren Klänge (RNG oben) unverändert bleiben.
VRNG = np.random.default_rng(20261130)
# Grundfrequenz der Zündung bei Tonhöhe 1 (Hz); die Schleifenlänge enthält ganze Takte.
ENGINE_F0 = 40.0
ENGINE_LOOP_S = 2.0


def _periodic_noise(n: int, low: float, high: float, tilt: float = 0.0) -> np.ndarray:
    """Periodisches Rauschen (Länge n, nahtlos) im Band low..high Hz; tilt < 0 = dunkler."""
    spec = VRNG.standard_normal(n // 2 + 1) + 1j * VRNG.standard_normal(n // 2 + 1)
    f = np.fft.rfftfreq(n, 1.0 / RATE)
    band = (f >= low) & (f <= high)
    shape = np.where(band, 1.0, 0.0) * np.power(np.maximum(f, 1.0), tilt)
    # weiche Bandkanten
    shape *= 1.0 / (1.0 + (low / np.maximum(f, 1.0)) ** 4) / (1.0 + (f / max(high, 1.0)) ** 4)
    x = np.fft.irfft(spec * shape, n)
    return x / (np.max(np.abs(x)) + 1e-12)


def _circular(kernel: np.ndarray, impulses: np.ndarray) -> np.ndarray:
    """Zirkulare Faltung (nahtlose Schleife)."""
    n = impulses.size
    k = np.zeros(n)
    k[: min(n, kernel.size)] = kernel[:n]
    return np.fft.irfft(np.fft.rfft(impulses) * np.fft.rfft(k), n)


def _engine(harsh: float, pop_freq: float, pop_decay: float, rumble: float, noise: float) -> np.ndarray:
    """Verbrennungsmotor als nahtlose Schleife: Zündimpulse (leicht unregelmäßig) regen eine
    gedämpfte Auspuff-Resonanz an, dazu Grundton-Brummen und gefiltertes Rauschen."""
    n = int(ENGINE_LOOP_S * RATE)
    cycles = int(round(ENGINE_F0 * ENGINE_LOOP_S))
    imp = np.zeros(n)
    for k in range(cycles):
        at = int(round(k * n / cycles + VRNG.normal(0.0, 6.0))) % n
        # Vierzylinder: jeder vierte Takt etwas stärker, dazu Zufall
        imp[at] += (1.15 if k % 4 == 0 else 1.0) * (0.85 + 0.3 * VRNG.random())
    t = _t(0.06)
    pop = np.sin(2 * np.pi * pop_freq * t) * np.exp(-t / pop_decay)
    pop += harsh * np.sin(2 * np.pi * pop_freq * 2.7 * t) * np.exp(-t / (pop_decay * 0.5))
    body = _circular(pop, imp)
    tt = np.arange(n) / RATE
    hum = np.sin(2 * np.pi * ENGINE_F0 * tt) + 0.5 * np.sin(2 * np.pi * ENGINE_F0 * 2 * tt + 0.7)
    hum += 0.25 * np.sin(2 * np.pi * ENGINE_F0 * 0.5 * tt + 1.3)
    roar = _periodic_noise(n, 80.0, 900.0 + 2500.0 * harsh, -0.6)
    # Rauschen im Zündtakt moduliert (das „Knattern“)
    roar *= 0.6 + 0.4 * np.maximum(np.sin(2 * np.pi * ENGINE_F0 * tt), 0.0)
    x = body / (np.max(np.abs(body)) + 1e-12) + rumble * hum / 1.6 + noise * roar
    x = np.tanh(1.6 * x)
    return x / (np.max(np.abs(x)) + 1e-12) * 10 ** (-3.0 / 20)


def engine_idle() -> np.ndarray:
    """Leerlauf: weiches Tuckern, viel Grundton, wenig Rauschen."""
    return _engine(harsh=0.15, pop_freq=110.0, pop_decay=0.012, rumble=0.9, noise=0.18)


def engine_load() -> np.ndarray:
    """Last: härter, mehr Obertöne und Auspuff-Rauschen."""
    return _engine(harsh=0.55, pop_freq=170.0, pop_decay=0.009, rumble=0.55, noise=0.45)


def tire_roll() -> np.ndarray:
    """Reifen auf Schotter/Erde: dunkles Rauschen mit leichtem Knirschen, nahtlos."""
    n = int(3.0 * RATE)
    x = _periodic_noise(n, 60.0, 700.0, -0.8)
    grit = _periodic_noise(n, 1500.0, 5000.0, 0.0)
    env = 0.5 + 0.5 * np.abs(_periodic_noise(n, 2.0, 30.0))
    x = x + 0.25 * grit * env
    return x / (np.max(np.abs(x)) + 1e-12) * 10 ** (-3.0 / 20)


def wind() -> np.ndarray:
    """Fahrtwind: breites Rauschen, langsam an- und abschwellend, nahtlos."""
    n = int(4.0 * RATE)
    x = _periodic_noise(n, 150.0, 2500.0, -0.5)
    gust = 0.65 + 0.35 * _periodic_noise(n, 0.25, 1.5)
    x *= gust
    return x / (np.max(np.abs(x)) + 1e-12) * 10 ** (-3.0 / 20)


def horn() -> np.ndarray:
    """Hupe: zwei Töne (große Terz) mit Obertönen, leicht rau, 0,55 s."""
    t = _t(0.55)
    out = np.zeros_like(t)
    for f in (415.0, 523.0):
        for h, a in ((1, 1.0), (2, 0.6), (3, 0.45), (4, 0.25), (5, 0.15)):
            out += a * np.sin(2 * np.pi * f * h * t + 0.3 * h)
    out = np.tanh(0.9 * out)
    env = np.clip(t / 0.015, 0.0, 1.0) * np.clip((0.55 - t) / 0.06, 0.0, 1.0)
    return _normalize(out * env, -3.0)


def log_knock() -> np.ndarray:
    """Holz auf Holz: dumpfes „Tock“ (Stamm landet auf der Waage bzw. auf der Trage)."""
    out = np.zeros(int(0.35 * RATE))
    wood = ((1.0, 1.0), (2.31, 0.55), (3.9, 0.25), (6.1, 0.1))
    _place(out, _tone(196, 0.3, 0.045, wood, attack=0.001), 0.0)
    _place(out, 0.5 * _noise_burst(0.05, 0.008, 1800), 0.0)
    return _normalize(out, -3.0)


def coin() -> np.ndarray:
    """Münzen: zwei helle, kurze „Tings“ (Geld fliegt in die Tasche)."""
    out = np.zeros(int(0.45 * RATE))
    ring = ((1.0, 1.0), (2.7, 0.4), (5.1, 0.2))
    _place(out, _tone(3136, 0.3, 0.09, ring), 0.0)
    _place(out, 0.7 * _tone(3951, 0.3, 0.08, ring), 0.06)
    _place(out, 0.3 * _noise_burst(0.03, 0.004, 6000), 0.0)
    return _normalize(out, -4.0)


# --- Wetter (M5.13 Punkt 4) -----------------------------------------------------------------
# Eigener Zufallsgenerator, damit alle älteren Klänge unverändert bleiben.
WRNG = np.random.default_rng(20261203)
RAIN_LOOP_S = 6.0


def _band_noise(n: int, low: float, high: float, tilt: float = 0.0) -> np.ndarray:
    """Rauschen (Länge n, periodisch) im Band low..high Hz aus dem Wetter-Generator."""
    spec = WRNG.standard_normal(n // 2 + 1) + 1j * WRNG.standard_normal(n // 2 + 1)
    f = np.fft.rfftfreq(n, 1.0 / RATE)
    shape = np.where((f >= low) & (f <= high), 1.0, 0.0) * np.power(np.maximum(f, 1.0), tilt)
    shape *= 1.0 / (1.0 + (low / np.maximum(f, 1.0)) ** 4) / (1.0 + (f / max(high, 1.0)) ** 4)
    x = np.fft.irfft(spec * shape, n)
    return x / (np.max(np.abs(x)) + 1e-12)


def rain_loop() -> np.ndarray:
    """Tropenregen: dichtes Rauschen (Prasseln) mit tiefem Rauschteppich und vielen kleinen
    Tropfen, nahtlos."""
    n = int(RAIN_LOOP_S * RATE)
    hiss = _band_noise(n, 1800.0, 9000.0, -0.2)
    body = _band_noise(n, 300.0, 1600.0, -0.4)
    drops = np.zeros(n)
    idx = WRNG.integers(0, n, size=int(RAIN_LOOP_S * 220))
    drops[idx] = WRNG.uniform(0.2, 1.0, size=idx.size)
    ring = _band_noise(int(0.012 * RATE), 2500.0, 7000.0)
    ring *= np.exp(-np.arange(ring.size) / (0.002 * RATE))
    drops = _circular(ring, drops)
    swell = 0.82 + 0.18 * _band_noise(n, 0.1, 0.8)
    x = (0.55 * hiss + 0.45 * body + 0.9 * drops / (np.max(np.abs(drops)) + 1e-12)) * swell
    return x / (np.max(np.abs(x)) + 1e-12) * 10 ** (-3.0 / 20)


def _thunder(length: float, crack: float, rumble: tuple, rolls: int) -> np.ndarray:
    """Donner: kurzer Knall (je nach Nähe), dann tiefes, rollendes Grollen mit Echo-Wellen."""
    n = int(length * RATE)
    t = np.arange(n) / RATE
    low = _band_noise(n, 25.0, rumble[0], -0.8)
    mid = _band_noise(n, 80.0, rumble[1], -0.5)
    env = np.zeros(n)
    for k in range(rolls):
        at = WRNG.uniform(0.0, length * 0.55) if k else 0.0
        amp = 1.0 if k == 0 else WRNG.uniform(0.25, 0.7)
        tau = WRNG.uniform(0.5, 1.4)
        e = np.where(t >= at, np.exp(-np.maximum(t - at, 0.0) / tau) * np.clip((t - at) / 0.08, 0.0, 1.0), 0.0)
        env = np.maximum(env, amp * e)
    x = (low * 0.8 + mid * 0.5) * env
    snap = _band_noise(n, 400.0, 5000.0, -0.3) * np.exp(-t / 0.09) * crack
    x = x + snap
    return _normalize(np.tanh(1.4 * x), -2.0)


def thunder_near() -> np.ndarray:
    return _thunder(5.0, 1.1, (220.0, 700.0), 4)


def thunder_mid() -> np.ndarray:
    return _thunder(6.0, 0.45, (160.0, 420.0), 5)


def thunder_far() -> np.ndarray:
    return _thunder(7.0, 0.1, (110.0, 260.0), 6)


# --- Teleporter-Warp (B14) -------------------------------------------------------------------
# Eigener Zufallsgenerator, damit alle älteren Klänge unverändert bleiben.
PRNG = np.random.default_rng(20261205)


def _sweep(seconds: float, f0: float, f1: float) -> np.ndarray:
    """Sinus mit exponentiell gleitender Frequenz f0 -> f1 (Phase aus der Summe)."""
    t = _t(seconds)
    f = f0 * (f1 / f0) ** (t / seconds)
    return np.sin(2 * np.pi * np.cumsum(f) / RATE)


def _lowpass(x: np.ndarray, cutoff: float) -> np.ndarray:
    # Tiefpass über FFT-Maske (kein scipy nötig).
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(x.size, 1.0 / RATE)
    return np.fft.irfft(spec / (1.0 + (f / cutoff) ** 4), x.size)


def warp_out() -> np.ndarray:
    """Abflug: steigendes Schwirren (gleitende Töne plus Rauschen) bis zum tiefen Schlag beim
    Szenentausch (0,7 s), danach leiser Tunnel-Nachhall."""
    n = int(1.6 * RATE)
    t = np.arange(n) / RATE
    rise = np.clip(t / 0.7, 0.0, 1.0)
    x = np.zeros(n)
    for f0, f1, a in ((90.0, 520.0, 0.5), (180.0, 1100.0, 0.35), (360.0, 2600.0, 0.18)):
        sw = _sweep(0.7, f0, f1)
        x[: sw.size] += a * sw * rise[: sw.size] ** 1.6
    hiss = PRNG.standard_normal(n)
    hiss = _lowpass(hiss, 5000.0) - _lowpass(hiss, 900.0)
    x += 0.25 * hiss * rise**2 * (t < 0.7)
    thump = _sweep(0.5, 120.0, 38.0) * _env(_t(0.5), 0.004, 0.16)
    _place(x, 1.1 * thump, 0.7)
    tail = _lowpass(PRNG.standard_normal(n), 700.0) * np.exp(-np.maximum(t - 0.7, 0.0) / 0.35)
    x += 0.5 * tail * (t >= 0.7)
    return _normalize(np.tanh(1.3 * x), -3.0)


def warp_in() -> np.ndarray:
    """Ankunft (Materialisieren): fallendes Schimmern, ein heller Perlen-Akkord und ein weicher
    tiefer Ton, der den Raum füllt."""
    n = int(1.4 * RATE)
    t = np.arange(n) / RATE
    x = np.zeros(n)
    fall = np.clip(1.0 - t / 0.75, 0.0, 1.0)
    for f0, f1, a in ((3200.0, 700.0, 0.3), (2100.0, 420.0, 0.35), (1300.0, 260.0, 0.3)):
        sw = _sweep(0.75, f0, f1)
        x[: sw.size] += a * sw * np.sin(np.pi * np.clip(t[: sw.size] / 0.75, 0, 1)) ** 0.8
    sparkle = PRNG.standard_normal(n)
    sparkle = _lowpass(sparkle, 9000.0) - _lowpass(sparkle, 3500.0)
    x += 0.22 * sparkle * fall**2
    for k, f in enumerate((523.25, 659.25, 783.99)):
        _place(x, 0.28 * _tone(f, 0.9, 0.25, ((1.0, 1.0), (2.0, 0.3), (3.0, 0.1))), 0.55 + 0.04 * k)
    low = np.sin(2 * np.pi * 55.0 * t) * _env(t, 0.25, 0.5) * 0.7
    x += low
    return _normalize(np.tanh(1.2 * x), -3.0)


SOUNDS = {
    "ui_click": ui_click,
    "ui_tap": ui_tap,
    "cash": cash,
    "success": success,
    "gong": gong,
    "engine_idle": engine_idle,
    "engine_load": engine_load,
    "tire_roll": tire_roll,
    "wind": wind,
    "horn": horn,
    "log_knock": log_knock,
    "coin": coin,
    "rain_loop": rain_loop,
    "thunder_near": thunder_near,
    "thunder_mid": thunder_mid,
    "thunder_far": thunder_far,
    "warp_out": warp_out,
    "warp_in": warp_in,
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
    ap.add_argument("--only", nargs="*", default=None, help="nur diese Klänge schreiben")
    args = ap.parse_args()
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in SOUNDS.items():
        if args.only is not None and name not in args.only:
            continue
        samples = fn()
        write_wav(out / f"{name}.wav", samples)
        print(f"GEN_AUDIO: {name}.wav {samples.size / RATE:.2f} s")


if __name__ == "__main__":
    main()
