import os
import sys

import matplotlib
import numpy as np

from lib import *

matplotlib.use('Agg')
import matplotlib.pyplot as plt

FLOOR = -30.0
PRODUCTION = 'P  production (B1, measured constants)'
SHOWN = ['A  score/2', 'W1 wf, in-group bins', 'W3 wf, flank median', 'W5 wf, dB mean, flank', 'B1 wf, local baseline p25',
         'B3 wf, global baseline p10', 'R1 refined, in-group bins', 'R3 refined, time-med, own', 'R4 refined, time-med, flank']


def heading(text):
    print('\n' + text + '\n' + '-' * len(text))


def rms(errors):
    return float(np.sqrt(np.mean(np.square(errors))))


def finite(values):
    values = np.asarray(values, float)
    return values[~np.isnan(values)]


def real_recordings():
    pairs, reference_rows, unmatched = matched(load_probe('probe.tsv'))
    pairs = [p for p in pairs if p['ref'] > -24]
    for p in pairs:
        for name, estimator in ESTIMATORS.items():
            value = estimator(p)
            p['est:' + name] = FLOOR if value != value else value
    reference = np.array([p['ref'] for p in pairs], float)
    estimates = {name: np.array([p['est:' + name] for p in pairs]) for name in ESTIMATORS}
    files = sorted({p['file'] for p in pairs})
    test_files = set(np.random.default_rng(7).choice(files, len(files) // 2, replace=False))
    is_test = np.array([p['file'] in test_files for p in pairs])
    groups = np.array([p['group'] for p in pairs])
    return pairs, reference_rows, unmatched, reference, estimates, is_test, groups


def synthetic_grid():
    rows = [r for r in load_probe('synth.tsv') if truth_of(r) >= -16]
    truth = np.array([truth_of(r) for r in rows], float)
    estimates = {name: np.array([estimator(r) for r in rows]) for name, estimator in ESTIMATORS.items()}
    return rows, truth, estimates


def comparison_table(pairs, reference_rows, unmatched, reference, estimates, is_test, groups, synthetic):
    heading('Estimators against WSJT-X (real recordings) and against known SNR (synthetic)')
    print('%d decodes matched to WSJT-X rows above the -24 dB floor; %d of %d WSJT-X rows had no matching decode.' % (len(pairs), unmatched, reference_rows))
    print('Held-out error is the estimate plus a median offset fitted on the training set, minus WSJT-X. The synthetic columns use no fitting.\n')
    splits = [(~is_test, is_test), (groups == '20m_busy', groups != '20m_busy'), (groups != '20m_busy', groups == '20m_busy')]
    _, truth, syn = synthetic
    print('%-40s | %-19s | %-23s | %-24s | %s' % ('', 'real, unfitted', 'real, held-out RMSE', 'held-out half', 'synthetic'))
    print('%-40s | %6s %6s %5s | %7s %7s %7s | %6s %6s %6s %5s | %6s %6s' % ('estimator', 'bias', 'sd', 'corr', 'half', 'b->o', 'o->b', 'bias', 'sd', 'p95', '<=2dB', 'bias', 'sd'))
    for name in ESTIMATORS:
        e = estimates[name]
        raw = e - reference
        held = [rms(e[test] + np.median(reference[train] - e[train]) - reference[test]) for train, test in splits]
        half = e[is_test] + np.median(reference[~is_test] - e[~is_test]) - reference[is_test]
        s = syn[name] - truth
        s = s[~np.isnan(s)]
        print('%-40s | %+6.2f %6.2f %5.2f | %7.2f %7.2f %7.2f | %+6.2f %6.2f %6.2f %4.0f%% | %+6.2f %6.2f' % (
            name, raw.mean(), raw.std(), np.corrcoef(e, reference)[0, 1], held[0], held[1], held[2],
            half.mean(), half.std(), np.percentile(np.abs(half), 95), (np.abs(half) <= 2).mean() * 100, s.mean(), s.std()))
    print('\nWSJT-X reports integers, which adds 0.29 dB of sd to any comparison.')


def neighbour_and_level_breakdown(pairs, reference, estimates, is_test):
    heading('Held-out error by distance to the nearest other decode')
    nearest = np.array([p['nn'] for p in pairs])
    for name in ['W3 wf, flank median', 'B1 wf, local baseline p25', 'B3 wf, global baseline p10', 'R4 refined, time-med, flank', 'R1 refined, in-group bins']:
        e = estimates[name]
        error = e + np.median(reference[~is_test] - e[~is_test]) - reference
        parts = []
        for low, high in [(0, 50), (50, 100), (100, 1e9)]:
            m = is_test & (nearest >= low) & (nearest < high)
            parts.append('%d-%s Hz n=%3d bias %+5.1f sd %4.1f' % (low, 'inf' if high > 1e8 else int(high), m.sum(), error[m].mean(), error[m].std()))
        print('%-30s ' % name + ' | '.join(parts))
    heading('Held-out error by WSJT-X SNR')
    for name in ['W3 wf, flank median', 'B1 wf, local baseline p25', 'B3 wf, global baseline p10', 'R4 refined, time-med, flank']:
        e = estimates[name]
        error = e + np.median(reference[~is_test] - e[~is_test]) - reference
        parts = []
        for low, high in [(-23, -12), (-12, -2), (-2, 8), (8, 21)]:
            m = is_test & (reference >= low) & (reference < high)
            parts.append('[%d,%d) bias %+5.1f sd %4.1f' % (low, high, error[m].mean(), error[m].std()))
        print('%-30s ' % name + ' | '.join(parts))


def baseline_constant():
    heading('Lower-quartile baseline against the true noise power (noise-only recordings)')
    a = np.loadtxt('noise.tsv')
    decibels = 10 * np.log10(a[:, 3] / a[:, 4])
    print('%d measurements: mean %.3f dB, sd %.3f dB, median %.3f dB' % (len(decibels), decibels.mean(), decibels.std(), np.median(decibels)))
    for low, high in [(0, 24), (24, 60), (60, 360), (360, 400), (400, 450)]:
        m = (a[:, 2] >= low) & (a[:, 2] < high)
        print('  freq_offset [%3d,%3d): n=%5d mean %.3f sd %.3f' % (low, high, m.sum(), decibels[m].mean(), decibels[m].std()))
    print('  median over time alone would sit %.3f dB below the mean for exponential power' % (-10 * math.log10(1 / LN2)))


def threshold():
    heading('Noise subtraction and decode threshold (production estimator, grid frequencies)')
    rows = load_probe('thresh.tsv') + [r for r in load_probe('synth.tsv') if -12 < truth_of(r) <= 10]
    sent = {}
    for path in open('thresh.txt'):
        sent[truth_of({'file': path.strip()})] = sent.get(truth_of({'file': path.strip()}), 0) + 1
    print('%5s %6s %7s | %-26s | %-26s | %s' % ('SNR', 'sent', 'decoded', 'subtracting 1: bias sd', 'not subtracting: bias sd', 'S/N <= 1'))
    for level in sorted({truth_of(r) for r in rows}):
        selected = [r for r in rows if truth_of(r) == level]
        with_ = np.array([production(r, True) for r in selected]) - level
        without = np.array([production(r, False) for r in selected]) - level
        total = sent.get(level)
        rate = '%6.0f%%' % (100 * len(selected) / total) if total else '      -'
        print('%+5d %6s %s | %+6.2f %6.2f              | %+6.2f %6.2f                | %d' % (
            level, total or '-', rate, finite(with_).mean(), finite(with_).std(), finite(without).mean(), finite(without).std(), int(np.isnan(with_).sum())))


def signal_loss():
    heading('Signal loss in the Hann window (random frequencies, SNR >= -14 dB)')
    rows = load_probe('randsyn.tsv')
    for r in rows:
        r['truth'] = truth_of(r)
        r['f0'] = float(re.search(r'_([\d.]+)\.wav', r['file']).group(1))
    high = [r for r in rows if r['truth'] >= -14]
    bias = np.array([production(r) - SIGNAL_LOSS_DB - r['truth'] for r in high])
    d = np.linspace(-0.5, 0.5, 100001)
    scallop = (np.sinc(d) / (1 - d ** 2)) ** 2
    print('theory: time occupancy %.2f dB; Hann scalloping %.2f dB at half a bin, %.2f dB averaged over a bin' % (
        10 * math.log10((0.5 + 1 / math.pi) ** 2), 10 * math.log10(scallop[0]), 10 * math.log10(scallop.mean())))
    print('measured loss with the signal at random frequencies: %.2f dB (sd %.2f dB, n=%d)' % (-bias.mean(), bias.std(), len(bias)))
    offsets = np.array([abs(((r['f0'] / 3.125) + 0.5) % 1 - 0.5) for r in high])
    for low, upper in [(0, .1), (.1, .2), (.2, .3), (.3, .4), (.4, .5)]:
        m = (offsets >= low) & (offsets < upper)
        print('  distance from the nearest 3.125 Hz bin centre [%.1f,%.1f) bins: n=%3d loss %.2f dB' % (low, upper, m.sum(), -bias[m].mean()))
    print('\nProduction estimator, errors in dB by true SNR (constants as committed):')
    print('%5s %5s %6s %6s %8s' % ('SNR', 'n', 'bias', 'sd', 'decoded'))
    for level in range(-20, 11):
        selected = [r for r in rows if r['truth'] == level]
        errors = np.array([production(r) - level for r in selected])
        print('%+5d %5d %+6.2f %6.2f %7.0f%%' % (level, len(selected), errors.mean(), errors.std(), 100 * len(selected) / 40))


def interference():
    heading('A loud neighbour (+6 dB) beside a target at -8 dB')
    rows = [r for r in load_probe('inter.tsv') if r['text'].startswith('CQ 2E0IHM')]
    names = ['A  score/2', 'W1 wf, in-group bins', 'W3 wf, flank median', 'W7 wf, time-median, flank', 'B1 wf, local baseline p25',
             'B3 wf, global baseline p10', 'R1 refined, in-group bins', 'R4 refined, time-med, flank', PRODUCTION]
    print('%-8s %3s ' % ('offset', 'n') + ' '.join('%7s' % n.split()[0] for n in names) + '   (error in dB, unfitted)')
    groups = [('none', [r for r in rows if r['file'].endswith('none.wav')])]
    for offset in [-200, -100, -50, -25, -12.5, 12.5, 25, 50, 100, 200]:
        groups.append(('%+.1f' % offset, [r for r in rows if os.path.basename(r['file']).startswith('d%+06.1f_' % offset)]))
    for label, selected in groups:
        if not selected:
            print('%-8s %3d  (target not decoded)' % (label, 0))
            continue
        print('%-8s %3d ' % (label, len(selected)) + ' '.join('%+7.1f' % (np.mean([ESTIMATORS[n](r) for r in selected]) + 8) for n in names))


def draw(pairs, reference, estimates, is_test, synthetic):
    figure, axes = plt.subplots(3, 3, figsize=(15, 15))
    for axis, name in zip(axes.flat, SHOWN):
        e = estimates[name]
        offset = np.median(reference[~is_test] - e[~is_test])
        y = e + offset
        jitter = np.random.default_rng(1).uniform(-0.3, 0.3, len(reference))
        axis.scatter((reference + jitter)[~is_test], y[~is_test], s=8, c='tab:blue', alpha=0.35, label='fit half')
        axis.scatter((reference + jitter)[is_test], y[is_test], s=8, c='tab:orange', alpha=0.5, label='held-out half')
        axis.plot([-24, 22], [-24, 22], 'k-', lw=1)
        error = y[is_test] - reference[is_test]
        axis.set_title('%s\nheld-out: bias %+.1f dB, sd %.1f dB, offset %+.1f' % (name, error.mean(), error.std(), offset), fontsize=10)
        axis.set_xlabel('WSJT-X SNR (dB)')
        axis.set_ylabel('estimate + offset (dB)')
        axis.set_xlim(-26, 22)
        axis.set_ylim(-35, 40)
        axis.grid(alpha=0.3)
    axes.flat[0].legend(loc='upper left', fontsize=8)
    figure.suptitle('Estimated against WSJT-X SNR, %d decodes from the shipped recordings' % len(pairs), fontsize=13)
    figure.tight_layout()
    figure.savefig('scatter_real.png', dpi=110)

    _, truth, syn = synthetic
    figure, axes = plt.subplots(3, 3, figsize=(15, 15))
    for axis, name in zip(axes.flat, SHOWN):
        values = syn[name]
        axis.scatter(truth + np.random.default_rng(2).uniform(-0.4, 0.4, len(truth)), values, s=9, c='tab:green', alpha=0.6)
        axis.plot([-18, 11], [-18, 11], 'k-', lw=1)
        error = finite(values - truth)
        axis.set_title('%s\nbias %+.1f dB, sd %.1f dB (no fitting)' % (name, error.mean(), error.std()), fontsize=10)
        axis.set_xlabel('true SNR in 2500 Hz (dB)')
        axis.set_ylabel('estimate (dB)')
        axis.set_xlim(-18, 11)
        axis.set_ylim(-32, 40) if name.startswith('A') else axis.set_ylim(-30, 14)
        axis.grid(alpha=0.3)
    figure.suptitle('Estimated against known SNR, white Gaussian noise, signals made by Jugo', fontsize=13)
    figure.tight_layout()
    figure.savefig('scatter_synthetic.png', dpi=110)


def production_scatter(pairs, reference, estimates):
    figure, axis = plt.subplots(figsize=(7, 7))
    e = estimates[PRODUCTION]
    axis.scatter(reference + np.random.default_rng(3).uniform(-0.3, 0.3, len(reference)), e, s=8, alpha=0.4)
    axis.plot([-24, 22], [-24, 22], 'k-', lw=1)
    error = e - reference
    axis.set_title('Production estimator, no fitting: bias %+.1f dB, sd %.1f dB' % (error.mean(), error.std()))
    axis.set_xlabel('WSJT-X SNR (dB)')
    axis.set_ylabel('Jugo SNR (dB)')
    axis.grid(alpha=0.3)
    figure.tight_layout()
    figure.savefig('scatter_production.png', dpi=110)


def production_against_wsjtx(pairs, reference, estimates):
    heading('Production estimator against WSJT-X, no fitting')
    difference = estimates[PRODUCTION] - reference
    print('all recordings: n=%d bias %+.2f dB, sd %.2f dB, median %+.2f dB' % (len(difference), difference.mean(), difference.std(), np.median(difference)))
    for group in ['20m_busy', '191111', 'websdr']:
        m = np.array([p['group'] == group for p in pairs])
        print('  %-9s n=%3d bias %+.2f dB, sd %.2f dB' % (group, m.sum(), difference[m].mean(), difference[m].std()))
    offsets = np.array([p['time'] - (p['ref_dt'] + 0.5) for p in pairs])
    print('\nTime offset (a separate finding): decode time_offset minus (WSJT-X dt + 0.5 s): mean %.3f s, sd %.3f s' % (offsets.mean(), offsets.std()))


INJECTED = {600: 'CQ 2E0IHM IO90', 1100: 'CQ DX K1ABC FN42', 1650: 'G4ABC 2E0IHM -10', 2200: '2E0IHM G4ABC R-12', 2700: 'G4ABC 2E0IHM RR73'}


def load_jt9():
    decodes = {}
    for line in open('jt9.tsv'):
        name, text = line.rstrip('\n').split('\t')
        m = re.match(r'\s*(\d+)\s+(-?\d+)\s+(-?[\d.]+)\s+(\d+)\s+~\s+(.*?)\s*$', text)
        if m:
            decodes.setdefault(name, []).append(dict(snr=int(m.group(2)), freq=float(m.group(4)), text=m.group(5)))
    return decodes


def find(candidates, frequency, text):
    for c in candidates:
        if abs(c['freq'] - frequency) <= 4 and normal(c['text']).startswith(normal(text)):
            return c
    return None


def by_file(rows):
    grouped = {}
    for r in rows:
        grouped.setdefault(r['file'], []).append(r)
    return grouped


def versions_on_real(jt9):
    heading('Two WSJT-X versions and Jugo on the real recordings')
    pairs, _, _ = matched(load_probe('probe.tsv'))
    rows = []
    for p in [p for p in pairs if p['ref'] > -24]:
        q = find(jt9.get(p['file'], []), p['freq'], p['text'].replace('<...>', ''))
        if q:
            rows.append((p, q))
    j = np.array([production(p) for p, q in rows])
    w = np.array([q['snr'] for p, q in rows], float)
    shipped = np.array([p['ref'] for p, q in rows], float)
    print('%d decodes found by Jugo, by the shipped WSJT-X reference and by jt9 3.0.2' % len(rows))
    print('%-34s %7s %6s %7s' % ('difference', 'bias', 'sd', 'median'))
    for name, d in [('Jugo - shipped reference', j - shipped), ('Jugo - jt9 3.0.2', j - w), ('jt9 3.0.2 - shipped reference', w - shipped)]:
        print('%-34s %+7.2f %6.2f %+7.2f' % (name, d.mean(), d.std(), np.median(d)))
    print('correlations: Jugo and jt9 %.2f, jt9 and shipped %.2f, Jugo and shipped %.2f' % (np.corrcoef(j, w)[0, 1], np.corrcoef(w, shipped)[0, 1], np.corrcoef(j, shipped)[0, 1]))
    for group in ['20m_busy', '191111', 'websdr']:
        m = np.array([p['group'] == group for p, q in rows])
        print('  %-9s n=%3d  Jugo - jt9 %+5.2f (sd %.2f)   jt9 - shipped %+5.2f (sd %.2f)' % (
            group, m.sum(), (j - w)[m].mean(), (j - w)[m].std(), (w - shipped)[m].mean(), (w - shipped)[m].std()))


def table_by_level(title, probe_rows, jt9, sent, truth, name_filter=lambda r: True):
    heading(title)
    print('%5s %5s | %-30s | %-30s' % ('SNR', 'sent', 'Jugo: decoded  bias  sd', 'jt9 3.0.2: decoded  bias  sd'))
    levels = sorted(set(truth(f) for f in sent))
    for level in levels:
        files = [f for f in sent if truth(f) == level]
        jugo, other = [], []
        for f in files:
            jugo += [production(r) - level for r in by_file(probe_rows).get(f, []) if name_filter(r)]
            other += [q['snr'] - level for q in jt9.get(f, []) if name_filter(q)]
        def cell(values):
            return '%5d  %+6.2f %5.2f' % (len(values), np.mean(values), np.std(values)) if values else '%5d       -     -' % 0
        print('%+5d %5d | %-30s | %-30s' % (level, len(files), cell(jugo), cell(other)))


def synthetic_with_jt9(jt9):
    sent = [l.strip() for l in open('synth.txt')] + [l.strip() for l in open('thresh_near.txt')]
    probe = load_probe('synth.tsv') + load_probe('thresh.tsv')
    table_by_level('Jugo and WSJT-X 3.0.2 on Jugo synthetic signals (white noise, known SNR)', probe, jt9, sent, lambda f: truth_of({'file': f}))


def simulator(jt9):
    sent = [l.strip() for l in open('ft8sim.txt')]
    probe = load_probe('ft8sim.tsv')
    table_by_level('Jugo and WSJT-X 3.0.2 on signals from the WSJT-X simulator (ft8sim)', probe, jt9, sent, lambda f: truth_of({'file': f}))


def neighbour_with_jt9(jt9):
    heading('A loud neighbour (+6 dB) beside a target at -8 dB, WSJT-X 3.0.2 alongside Jugo')
    probe = by_file(load_probe('inter.tsv'))
    print('%-8s %-18s %-18s' % ('offset', 'Jugo error (dB)', 'jt9 error (dB)'))
    for offset in [-200, -100, -50, -25, -12.5, 12.5, 25, 50, 100, 200]:
        jugo, other = [], []
        for seed in range(4):
            name = [f for f in probe if os.path.basename(f) == 'd%+06.1f_%d.wav' % (offset, seed)]
            path = name[0] if name else None
            for r in probe.get(path, []):
                if r['text'].startswith('CQ 2E0IHM'):
                    jugo.append(production(r) + 8)
            for f in jt9:
                if os.path.basename(f) == 'd%+06.1f_%d.wav' % (offset, seed):
                    other += [q['snr'] + 8 for q in jt9[f] if q['text'].startswith('CQ 2E0IHM')]
        cell = lambda v: '%+6.2f (n=%d)' % (np.mean(v), len(v)) if v else 'not decoded'
        print('%-8s %-18s %-18s' % ('%+.1f' % offset, cell(jugo), cell(other)))


def injection(jt9):
    heading('Synthetic signals injected into real recorded band noise')
    print('Nominal SNR uses the time-median noise density within 150 Hz of the signal, measured on the recording with an FFT.')
    probe = by_file(load_probe('inject.tsv'))
    files = [l.strip() for l in open('inject.txt')]
    records = []
    for f in files:
        m = re.search(r'r(\d+)_f(\d+)_s([+-]\d+)\.wav', f)
        frequency, level = int(m.group(2)), int(m.group(3))
        text = INJECTED[frequency]
        jugo = find(probe.get(f, []), frequency, text)
        other = find(jt9.get(f, []), frequency, text)
        records.append((level, int(m.group(1)), jugo, other))
    print('%5s %5s | %-26s | %-26s | %s' % ('SNR', 'sent', 'Jugo: decoded bias sd', 'jt9: decoded bias sd', 'Jugo - jt9 (both decoded)'))
    for level in sorted({r[0] for r in records}):
        selected = [r for r in records if r[0] == level]
        jugo = [production(r[2]) - level for r in selected if r[2]]
        other = [r[3]['snr'] - level for r in selected if r[3]]
        both = [production(r[2]) - r[3]['snr'] for r in selected if r[2] and r[3]]
        cell = lambda v: '%5d %+6.2f %5.2f' % (len(v), np.mean(v), np.std(v)) if v else '%5d' % 0
        print('%+5d %5d | %-26s | %-26s | %s' % (level, len(selected), cell(jugo), cell(other), '%+6.2f sd %.2f (n=%d)' % (np.mean(both), np.std(both), len(both)) if both else '-'))
    both = [(production(r[2]) - r[3]['snr'], r[1], r[0]) for r in records if r[2] and r[3] and r[0] >= -12]
    recordings = sorted({b[1] for b in both})
    spread = [np.mean([b[0] for b in both if b[1] == k]) for k in recordings]
    print('\nJugo - jt9 for levels >= -12 dB, averaged per base recording: mean %+.2f dB, sd across %d recordings %.2f dB, range %+.2f to %+.2f' % (
        np.mean(spread), len(spread), np.std(spread), min(spread), max(spread)))


def main():
    pairs, reference_rows, unmatched, reference, estimates, is_test, groups = real_recordings()
    synthetic = synthetic_grid()
    comparison_table(pairs, reference_rows, unmatched, reference, estimates, is_test, groups, synthetic)
    neighbour_and_level_breakdown(pairs, reference, estimates, is_test)
    baseline_constant()
    threshold()
    signal_loss()
    interference()
    production_against_wsjtx(pairs, reference, estimates)
    jt9 = load_jt9()
    versions_on_real(jt9)
    synthetic_with_jt9(jt9)
    simulator(jt9)
    neighbour_with_jt9(jt9)
    injection(jt9)
    draw(pairs, reference, estimates, is_test, synthetic)
    production_scatter(pairs, reference, estimates)


main()
