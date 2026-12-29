#!/usr/bin/env python3
"""Turns a voice recording into a clip the watch can play: 8 kHz AMR at 12.2 kbit/s.

    python3 make-clip.py recording.m4a ../src/speech/medicine-ar.amr

Needs ffmpeg and libopencore-amrnb0. The level is set after the change to 8 kHz,
so the loudest sound stays 3 dB under the limit and does not crackle.
"""
import array, ctypes, subprocess, sys

RATE, PEAK = 8000, 10 ** (-3 / 20)
CLEAN = ','.join([
    'aresample=48000', 'highpass=f=200', 'afftdn=nr=10',
    'silenceremove=start_periods=1:start_threshold=-42dB:start_silence=0.05', 'areverse',
    'silenceremove=start_periods=1:start_threshold=-42dB:start_silence=0.1', 'areverse',
    'equalizer=f=2500:t=q:w=1:g=3',                      # clearer words on a tiny speaker
    'dynaudnorm=f=250:g=9:p=0.7:m=8',
    'acompressor=threshold=-18dB:ratio=3:attack=5:release=80',
    'lowpass=f=3500',
])

source, target = sys.argv[1:3]
raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', source, '-vn', '-af', CLEAN,
                      '-ac', '1', '-ar', str(RATE), '-f', 'f32le', '-'], capture_output=True, check=True).stdout
sound = array.array('f', raw)
gain = PEAK / max(map(abs, sound))
# 0.3 s of silence first: a speaker that is waking up swallows the first sound.
pcm = array.array('h', [0] * int(RATE * 0.3)) + array.array('h', [round(v * gain * 32767) for v in sound])
pcm.extend([0] * (-len(pcm) % 160))

lib = ctypes.CDLL('libopencore-amrnb.so.0')
lib.Encoder_Interface_init.restype = ctypes.c_void_p
encoder = ctypes.c_void_p(lib.Encoder_Interface_init(0))
out = b'#!AMR\n'
for i in range(0, len(pcm), 160):
    frame = (ctypes.c_ubyte * 64)()
    size = lib.Encoder_Interface_Encode(encoder, 7, (ctypes.c_short * 160)(*pcm[i:i + 160]), frame, 0)
    out += bytes(frame[:size])
with open(target, 'wb') as f:
    f.write(out)
print(f'{target}: {len(pcm) / RATE:.1f} s, {len(out)} bytes')
