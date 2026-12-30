import glob
import os
import sys
import wave

import numpy as np

SAMPLE_RATE = 12000
SIGMA = 0.1
BANDWIDTH_RATIO = 2500 / (SAMPLE_RATE / 2)
ACTIVE = slice(6000, 6000 + int(12.64 * SAMPLE_RATE))


def read(path):
    with wave.open(path) as w:
        return np.frombuffer(w.readframes(w.getnframes()), dtype='<i2').astype(np.float64) / 32768


def write(path, samples):
    with wave.open(path, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SAMPLE_RATE)
        w.writeframes(np.round(np.clip(samples, -1, 1) * 32767).astype('<i2').tobytes())


def scaled(clean, snr):
    power = np.mean(clean[ACTIVE] ** 2)
    return clean * np.sqrt(SIGMA ** 2 * 10 ** (snr / 10) * BANDWIDTH_RATIO / power)


def emit(directory, name, samples, listing):
    os.makedirs(directory, exist_ok=True)
    path = os.path.abspath(os.path.join(directory, name))
    write(path, samples)
    listing.append(path)


def save(listing, name):
    with open(name, 'w') as f:
        f.write('\n'.join(listing) + '\n')


def grid_set(rng):
    listing = []
    for snr in range(-24, 11, 2):
        for index in range(8):
            clean = read('clean/grid%d.wav' % index)
            for seed in range(2):
                emit('synth', 's%+03d_m%d_%d.wav' % (snr, index, seed), scaled(clean, snr) + rng.normal(0, SIGMA, len(clean)), listing)
    save(listing, 'synth.txt')


def threshold_set(rng):
    listing = []
    for snr in range(-27, -11):
        for index in range(8):
            clean = read('clean/grid%d.wav' % index)
            for seed in range(10):
                emit('thresh', 's%+03d_m%d_%d.wav' % (snr, index, seed), scaled(clean, snr) + rng.normal(0, SIGMA, len(clean)), listing)
    save(listing, 'thresh.txt')


def random_frequency_set(rng):
    listing = []
    for path in sorted(glob.glob('clean/random*.wav')):
        clean = read(path)
        tag = os.path.basename(path)[:-4]
        for snr in range(-20, 11):
            emit('randsyn', 's%+03d_%s.wav' % (snr, tag), scaled(clean, snr) + rng.normal(0, SIGMA, len(clean)), listing)
    save(listing, 'randsyn.txt')


def interference_set(rng):
    listing = []
    target = read('clean/target.wav')
    for offset in [-200, -100, -50, -25, -12.5, 12.5, 25, 50, 100, 200]:
        interferer = read('clean/interferer%s.wav' % offset)
        for seed in range(4):
            mix = scaled(target, -8) + scaled(interferer, 6) + rng.normal(0, SIGMA, len(target))
            emit('inter', 'd%+06.1f_%d.wav' % (offset, seed), mix, listing)
    emit('inter', 'none.wav', scaled(target, -8) + rng.normal(0, SIGMA, len(target)), listing)
    save(listing, 'inter.txt')


def noise_set(rng):
    listing = []
    for index in range(120):
        emit('noise', 'n%03d.wav' % index, rng.normal(0, SIGMA, 15 * SAMPLE_RATE), listing)
    save(listing, 'noise.txt')


if __name__ == '__main__':
    os.chdir(sys.argv[1])
    for seed, build in enumerate([grid_set, threshold_set, random_frequency_set, interference_set, noise_set]):
        build(np.random.default_rng(1000 + seed))
