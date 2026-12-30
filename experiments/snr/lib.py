import glob
import math
import os
import re

import numpy as np

WAVS = os.environ.get('JUGO_FT8_TEST_WAVS', '')
LN2 = math.log(2)
HANN_ENBW_DB = 10 * math.log10(4.6875 / 2500)
RECT_ENBW_DB = 10 * math.log10(6.25 / 2500)
BASELINE_BELOW_MEAN_DB = 2.094
SIGNAL_LOSS_DB = 1.75
FEATURES = ['s_lin', 's_db', 'n_in', 'n_in_db', 'n_ws', 'n_fl', 'n_flmed', 'n_fl_db', 'tm_own', 'tm_fl']
COLUMNS = (
    ['file', 'freq', 'time', 'score', 'text']
    + ['w_' + f for f in FEATURES]
    + ['d0_' + f for f in FEATURES]
    + ['bf', 'bt']
    + ['d1_' + f for f in FEATURES]
    + ['w_bl_loc25', 'w_bl_loc50', 'w_bl_glob10', 'w_bl_glob25']
)


def load_probe(path):
    rows = []
    for line in open(path):
        row = dict(zip(COLUMNS, line.rstrip('\n').split('\t')))
        for column in COLUMNS:
            if column not in ('file', 'text'):
                row[column] = float(row[column])
        rows.append(row)
    return rows


def power_ratio_db(signal, noise, bandwidth_db, subtract=True):
    ratio = signal / noise - (1.0 if subtract else 0.0)
    return 10 * math.log10(ratio) + bandwidth_db if ratio > 0 else float('nan')


def ratio(prefix, signal, noise, bandwidth_db, scale=1.0):
    return lambda r: power_ratio_db(r[prefix + '_' + signal], r[prefix + '_' + noise] * scale, bandwidth_db)


def production(r, subtract=True):
    noise = r['w_bl_loc25'] * 10 ** (BASELINE_BELOW_MEAN_DB / 10)
    value = power_ratio_db(r['w_s_lin'], noise, HANN_ENBW_DB, subtract)
    return value + SIGNAL_LOSS_DB


ESTIMATORS = {
    'A  score/2': lambda r: 0.5 * r['score'],
    'W1 wf, in-group bins': ratio('w', 's_lin', 'n_in', HANN_ENBW_DB),
    'W2 wf, tone+4 bin': ratio('w', 's_lin', 'n_ws', HANN_ENBW_DB),
    'W3 wf, flank median': ratio('w', 's_lin', 'n_flmed', HANN_ENBW_DB),
    'W4 wf, dB mean, in-group': lambda r: r['w_s_db'] - r['w_n_in_db'] + HANN_ENBW_DB,
    'W5 wf, dB mean, flank': lambda r: r['w_s_db'] - r['w_n_fl_db'] + HANN_ENBW_DB,
    'W6 wf, time-median, own': ratio('w', 's_lin', 'tm_own', HANN_ENBW_DB, 1 / LN2),
    'W7 wf, time-median, flank': ratio('w', 's_lin', 'tm_fl', HANN_ENBW_DB, 1 / LN2),
    'B1 wf, local baseline p25': ratio('w', 's_lin', 'bl_loc25', HANN_ENBW_DB, 1 / LN2),
    'B2 wf, local baseline p50': ratio('w', 's_lin', 'bl_loc50', HANN_ENBW_DB, 1 / LN2),
    'B3 wf, global baseline p10': ratio('w', 's_lin', 'bl_glob10', HANN_ENBW_DB, 1 / LN2),
    'B4 wf, global baseline p25': ratio('w', 's_lin', 'bl_glob25', HANN_ENBW_DB, 1 / LN2),
    'D1 dft, in-group bins': ratio('d0', 's_lin', 'n_in', RECT_ENBW_DB),
    'D2 dft, time-median, own': ratio('d0', 's_lin', 'tm_own', RECT_ENBW_DB, 1 / LN2),
    'D3 dft, time-median, flank': ratio('d0', 's_lin', 'tm_fl', RECT_ENBW_DB, 1 / LN2),
    'R1 refined, in-group bins': ratio('d1', 's_lin', 'n_in', RECT_ENBW_DB),
    'R2 refined, tone+4 bin': ratio('d1', 's_lin', 'n_ws', RECT_ENBW_DB),
    'R3 refined, time-med, own': ratio('d1', 's_lin', 'tm_own', RECT_ENBW_DB, 1 / LN2),
    'R4 refined, time-med, flank': ratio('d1', 's_lin', 'tm_fl', RECT_ENBW_DB, 1 / LN2),
    'P  production (B1, measured constants)': production,
}


def oracle_rows(wav):
    rows = []
    for line in open(wav[:-4] + '.txt'):
        m = re.match(r'^\s*(\d+)\s+(-?\d+)\s+(-?[\d.]+)\s+(\d+)\s+~\s+(.*?)\s*$', line)
        if m:
            rows.append(dict(snr=int(m.group(2)), dt=float(m.group(3)), freq=float(m.group(4)), text=m.group(5)))
    return rows


def normal(text):
    return ' '.join(text.split()).upper()


def real_wavs():
    return sorted(glob.glob(WAVS + '/*.wav') + glob.glob(WAVS + '/*/*.wav'))


def matched(probe):
    by_file = {}
    for row in probe:
        by_file.setdefault(row['file'], []).append(row)
    pairs, reference_rows, unmatched = [], 0, 0
    for wav in real_wavs():
        if not os.path.exists(wav[:-4] + '.txt'):
            continue
        ours = by_file.get(wav, [])
        used = set()
        for reference in oracle_rows(wav):
            reference_rows += 1
            best, distance = None, 1e9
            for index, row in enumerate(ours):
                gap = abs(row['freq'] - reference['freq'])
                same = normal(reference['text']).startswith(normal(row['text'])) or '<...>' in row['text']
                if index not in used and same and gap <= 4.0 and gap < distance:
                    best, distance = index, gap
            if best is None:
                unmatched += 1
                continue
            used.add(best)
            row = dict(ours[best])
            row['ref'] = reference['snr']
            row['ref_dt'] = reference['dt']
            row['group'] = '20m_busy' if '20m_busy' in wav else ('191111' if '191111' in wav else 'websdr')
            row['nn'] = min([abs(o['freq'] - row['freq']) for o in ours if o is not ours[best]] or [1e9])
            pairs.append(row)
    return pairs, reference_rows, unmatched


def truth_of(row):
    return int(re.search(r's([+-]\d+)_', os.path.basename(row['file'])).group(1))
