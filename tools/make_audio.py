"""Renders every sound in assets/audio for The Last Lighthouse.

All audio is synthesised from scratch by tools/audiokit.py (no samples, no
third-party recordings), so it is original and reproducible:

    python3 tools/make_audio.py          # needs numpy, scipy, soundfile

Sound effects are 16-bit mono WAV; the two music loops are stereo Ogg Vorbis.
The four layers the blueprint asks for: tap (interface), success (a ship
found, a ship home, a night won), failure (a reef warning, a wreck, a night
lost) and ambience (the harbour tune and the slower night-watch tune).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np

import audiokit as ak

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
KEY = 62  # D4 - the music is in D dorian, so every chime agrees with it
fx = ak.SFX(key=KEY, voice="epiano", scale="dorian")
low = ak.SFX(key=KEY - 12, voice="marimba", scale="dorian")
bell = ak.SFX(key=KEY + 12, voice="bell", scale="dorian")


def mono(parts):
    return ak._mono(parts)


def radio(seed):
    """A short burst of radio static under a two-note chirp: the shore radio."""
    n = int(0.32 * 44100)
    hiss = ak.bandpass(ak.noise(n, seed=seed), 900.0, 3200.0) * ak.perc(n, a=0.01, tau=0.12) * 0.35
    return mono([(hiss, 0.0, 0.0), (fx.pickup(0), 0.06, -4.0), (fx.pickup(2), 0.14, -4.0)])


SOUNDS = {
    # --- interface (tap layer)
    "tap": (low.tap(), dict(loud_db=-20)),
    "back": (low.back(), dict(loud_db=-20)),
    "toggle_on": (low.toggle(True), dict(loud_db=-20, max_len=0.25)),
    "toggle_off": (low.toggle(False), dict(loud_db=-20, max_len=0.25)),
    "beam_on": (fx.whoosh(True), dict(loud_db=-22, max_len=0.45, verb=0.25)),
    "beam_off": (fx.whoosh(False), dict(loud_db=-25, max_len=0.35, verb=0.2)),
    "page": (fx.page(), dict(loud_db=-20, max_len=0.5)),
    # --- the watch (success layer)
    "lamp": (mono([(bell.chime(0), 0.0, 0.0), (bell.chime(4), 0.2, -2.0)]), dict(loud_db=-16, max_len=1.4, verb=0.4)),
    "signal": (radio(5), dict(loud_db=-19, max_len=0.5, verb=0.1)),
    "caught": (bell.chime(2), dict(loud_db=-20, max_len=0.9, verb=0.35)),
    "rescued": (mono([(radio(9), 0.0, -2.0), (bell.success(), 0.12, 0.0)]), dict(loud_db=-15, max_len=1.6, verb=0.3)),
    "upgrade": (bell.unlock(), dict(loud_db=-16, verb=0.25)),
    "win": (bell.win(), dict(loud_db=-14, verb=0.35)),
    # --- trouble (failure layer: a bell buoy, not an alarm)
    "warn": (mono([(low.warning(), 0.0, 0.0)]), dict(loud_db=-18, max_len=0.7, verb=0.3)),
    "wreck": (mono([(low.thud(), 0.0, 0.0), (low.crumble(), 0.05, -4.0)]), dict(loud_db=-17, max_len=0.9, verb=0.2)),
    "flare": (fx.zip(), dict(loud_db=-24, max_len=0.4)),
    "nope": (low.error(), dict(loud_db=-22, max_len=0.3)),
    "lose": (low.lose(), dict(loud_db=-16, verb=0.3)),
}

# Ambience: a gentle, salty harbour tune for the menus...
THEME = dict(
    bpm=84, root=50, mode="dorian", bars=16, seed=1313, prog=[0, 3, 6, 4, 0, 3, 5, 4],
    reverb=dict(decay=2.0, bright=0.45, wet_db=-9), peak_db=-5.0,
    tracks=[
        dict(type="pad", gain=-25, send=0.5, kw=dict(cutoff=1100.0)),
        dict(type="bass", pattern="whole", gain=-16),
        dict(type="arp", inst="pluck", pattern="sparse", gain=-20, oct=1, send=0.35),
        dict(type="melody", inst="epiano", style="calm", gain=-17, oct=1, send=0.35),
        dict(type="drums", pattern="none", gain=-30),
    ],
)
# ...and a slow, watchful one for the night.
WATCH = dict(
    bpm=70, root=50, mode="dorian", bars=16, seed=1414, prog=[0, 6, 3, 4, 0, 6, 5, 4],
    reverb=dict(decay=2.4, bright=0.35, wet_db=-8), peak_db=-6.0,
    tracks=[
        dict(type="pad", gain=-22, send=0.6, kw=dict(cutoff=900.0)),
        dict(type="bass", pattern="half", gain=-17),
        dict(type="arp", inst="bell", pattern="sparse", gain=-25, oct=1, send=0.45),
        dict(type="melody", inst="epiano", style="calm", gain=-21, oct=0, send=0.4),
        dict(type="drums", pattern="none", gain=-30),
    ],
)


def main():
    os.makedirs(OUT, exist_ok=True)
    print(f"{'sound':16s} {'sec':>5s} {'peak':>7s} {'rms':>7s} {'centroid':>9s}")
    for name, (raw, opts) in SOUNDS.items():
        x = ak.finish_sfx(raw, **opts)
        assert np.isfinite(x).all() and len(x) > 200, name
        ak.save_wav(os.path.join(OUT, name + ".wav"), x)
        st = ak.stats(x)
        print(f"{name:16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")
    for track, spec in (("theme", THEME), ("watch", WATCH)):
        song = ak.Song(spec).render()
        assert np.isfinite(song).all()
        ak.save_ogg(os.path.join(OUT, track + ".ogg"), song)
        st = ak.stats(song)
        print(f"{track + ' (music)':16s} {st['sec']:5.2f} {st['peak_db']:7.1f} {st['rms_db']:7.1f} {st['centroid_hz']:9d}")


if __name__ == "__main__":
    main()
