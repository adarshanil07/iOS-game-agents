#!/usr/bin/env python3 -I
"""T-140 audio generator (art-audio). Own work, CC0. Procedural, seamless loops.
Every clip is built from sinusoids at integer multiples of 1/LEN Hz and noise made in the
frequency domain on the same grid, so each clip is exactly periodic over its length (loop
points 0..LEN with no seam). Loudness: BS.1770 K-weighted integrated, normalised to -16 LUFS.
Usage: python3 -I gen_audio.py <outdir_for_wav>; then convert.sh (afconvert, macOS) makes CAF (ima4).
Build-tool dependencies (not shipped): numpy (BSD-3) and scipy (BSD-3)."""
import sys, json, numpy as np
from scipy import signal
from scipy.io import wavfile
SR = 44100
rng = np.random.default_rng(406)  # seed fixed: deterministic output

def lufs(x):
    b1 = [1.53512485958697, -2.69169618940638, 1.19839281085285]; a1 = [1, -1.69065929318241, 0.73248077421585]
    b2 = [1, -2, 1]; a2 = [1, -1.99004745483398, 0.99007225036621]
    y = signal.lfilter(b2, a2, signal.lfilter(b1, a1, x))
    return -0.691 + 10*np.log10(np.mean(y**2))

def pnoise(n, lo, hi, slope=0.0):
    """Periodic band-limited noise (random phase on the FFT grid). slope: dB/oct-ish tilt exponent."""
    f = np.fft.rfftfreq(n, 1/SR); mag = np.zeros_like(f)
    m = (f >= lo) & (f <= hi); mag[m] = (np.maximum(f[m], 1.0)/1000.0) ** slope
    ph = rng.uniform(0, 2*np.pi, len(f)); sp = mag*np.exp(1j*ph); sp[0] = 0
    x = np.fft.irfft(sp, n); return x/np.max(np.abs(x))

def engine(rpm, secs=2.0):
    n = int(SR*secs); t = np.arange(n)/SR
    f0 = round(rpm/60*2*secs)/secs   # 4-cylinder firing rate, snapped to the loop grid
    x = np.zeros(n)
    for h, a in [(1,1.0),(2,.7),(3,.5),(4,.35),(5,.25),(6,.18),(8,.1),(10,.06)]:
        x += a*np.sin(2*np.pi*h*f0*t + h*0.7)
    x *= 1 + 0.25*np.sin(2*np.pi*(f0/2)*t)           # every-other-firing unevenness
    x += 0.15*pnoise(n, 80, 3000, -0.5)*(0.5+rpm/6000)    # intake/mechanical hiss
    sos = signal.butter(2, 600 + rpm*0.9, 'low', fs=SR, output='sos')
    y = signal.sosfilt(sos, np.concatenate([x, x, x]))[n:2*n]  # warm filter, settled on a repeat
    return y, f0

def tyre(secs=4.0):
    n = int(SR*secs); t = np.arange(n)/SR
    x = pnoise(n, 1500, 7000, 0.3)
    for f, a in [(1100,.6),(1650,.4),(2200,.25)]:
        x += a*np.sin(2*np.pi*f*t + 0.9*np.sin(2*np.pi*(1/secs)*2*t))
    return x*(0.8+0.2*np.sin(2*np.pi*(3/secs)*t))

def wind(secs=4.0):
    n = int(SR*secs); t = np.arange(n)/SR
    x = pnoise(n, 60, 6000, -0.8) + 0.5*pnoise(n, 20, 160, 0.0)
    return x*(0.85+0.15*np.sin(2*np.pi*(1/secs)*t))

def traffic(secs=8.0):
    n = int(SR*secs); t = np.arange(n)/SR
    x = pnoise(n, 40, 900, -1.0)
    for k in range(6):   # distant passes: swells of filtered noise
        c = rng.uniform(0, secs); w = rng.uniform(.6, 1.5); d = (t-c+secs/2) % secs - secs/2
        x += rng.uniform(.3, .8)*np.exp(-(d/w)**2)*pnoise(n, 100, 1800, -0.6)
    for f in (55, 82.5):
        x += .3*np.sin(2*np.pi*f*t)
    return x

def save(name, x, target=-16.0):
    x = x - np.mean(x); x = x*10**((target-lufs(x))/20)
    pk = np.max(np.abs(x))
    if pk > 0.89: x = x*0.89/pk; 
    wavfile.write(f"{sys.argv[1]}/{name}.wav", SR, (x*32767).astype(np.int16))
    return dict(lufs=round(lufs(x),2), peakDb=round(20*np.log10(np.max(np.abs(x))),2), samples=len(x))

man = {}
for nm, rpm in [("idle",900),("low",2200),("mid",3800),("high",5600)]:
    x, f0 = engine(rpm); man[f"engine_{nm}"] = dict(rpm=rpm, firingHz=f0, **save(f"wz_engine_{nm}", x))
man["tyre_skid"] = save("wz_tyre_skid", tyre()); man["wind_road"] = save("wz_wind_road", wind())
man["traffic_bed"] = save("wz_traffic_bed", traffic())
json.dump(man, open(f"{sys.argv[1]}/stats.json", "w"), indent=1)
