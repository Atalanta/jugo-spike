#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <common/monitor.h>
#include <common/wave.h>
#include <ft8/decode.h>
#include <ft8/encode.h>
#include <ft8/message.h>

enum { RATE = 12000, MAXC = 140, MIN_SCORE = 10, ITER = 25, OSR = 2, MAXD = 200, NSYM = 79, SYMLEN = 1920 };
#define SYMBOL_S 0.16
#define TONE_HZ 6.25

typedef struct {
    ftx_candidate_t cand;
    ftx_message_t msg;
    uint8_t tones[NSYM];
    double freq, time;
} found_t;

static int cmpf(const void *a, const void *b) { double d = *(const double *)a - *(const double *)b; return (d > 0) - (d < 0); }

static double median(double *v, int n)
{
    qsort(v, n, sizeof *v, cmpf);
    return n % 2 ? v[n / 2] : 0.5 * (v[n / 2 - 1] + v[n / 2]);
}

static int wf_db(const ftx_waterfall_t *wf, const ftx_candidate_t *c, int k, int tone, double *db)
{
    int block = c->time_offset + k;
    int bin = c->freq_offset + tone;
    if (block < 0 || block >= wf->num_blocks || bin < 0 || bin >= wf->num_bins) return 0;
    long off = (((long)block * wf->time_osr + c->time_sub) * wf->freq_osr + c->freq_sub) * wf->num_bins + bin;
    *db = WF_ELEM_MAG(wf->mag[off]);
    return 1;
}

#define J0 (-12)
#define NJ 32
#define JIDX(j) ((j) - J0)

static int is_flank(int j) { return j <= -4 || j >= 11; }

static void features(double P[NSYM][NJ], const uint8_t *tones, double out[10])
{
    double s_lin = 0, s_db = 0, in_lin = 0, in_db = 0, ws = 0, fl = 0, flmed = 0, fl_db = 0;
    int ns = 0, nin = 0, nws = 0, nfl = 0;
    for (int k = 0; k < NSYM; k++) {
        double sp = P[k][JIDX(tones[k])];
        if (!(sp == sp)) continue;
        s_lin += sp; s_db += 10 * log10(sp); ns++;

        double lin = 0, db = 0; int n = 0;
        for (int j = 0; j < 8; j++) {
            if (j == tones[k] || (k > 0 && j == tones[k - 1]) || (k < NSYM - 1 && j == tones[k + 1])) continue;
            double v = P[k][JIDX(j)]; if (!(v == v)) continue;
            lin += v; db += 10 * log10(v); n++;
        }
        if (n) { in_lin += lin / n; in_db += db / n; nin++; }

        double v = P[k][JIDX((tones[k] + 4) % 8)];
        if (v == v) { ws += v; nws++; }

        double vals[NJ]; int nf = 0; double sum = 0, sdb = 0;
        for (int j = J0; j < J0 + NJ; j++) {
            if (!is_flank(j)) continue;
            double x = P[k][JIDX(j)]; if (!(x == x)) continue;
            vals[nf++] = x; sum += x; sdb += 10 * log10(x);
        }
        if (nf >= 6) { fl += sum / nf; flmed += median(vals, nf); fl_db += sdb / nf; nfl++; }
    }

    double own = 0; int nown = 0;
    double flank_tm[NJ]; int nft = 0;
    for (int j = J0; j < J0 + NJ; j++) {
        double col[NSYM]; int n = 0;
        for (int k = 0; k < NSYM; k++) { double x = P[k][JIDX(j)]; if (x == x) col[n++] = x; }
        if (n < 40) continue;
        double m = median(col, n);
        if (j >= 0 && j < 8) { own += m; nown++; }
        if (is_flank(j)) flank_tm[nft++] = m;
    }
    out[0] = ns ? s_lin / ns : NAN;  out[1] = ns ? s_db / ns : NAN;
    out[2] = nin ? in_lin / nin : NAN; out[3] = nin ? in_db / nin : NAN;
    out[4] = nws ? ws / nws : NAN;
    out[5] = nfl ? fl / nfl : NAN; out[6] = nfl ? flmed / nfl : NAN; out[7] = nfl ? fl_db / nfl : NAN;
    out[8] = nown == 8 ? own / 8 : NAN;
    out[9] = nft >= 6 ? median(flank_tm, nft) : NAN;
}

static void waterfall_matrix(const ftx_waterfall_t *wf, const found_t *f, double P[NSYM][NJ])
{
    for (int k = 0; k < NSYM; k++)
        for (int j = J0; j < J0 + NJ; j++) {
            double db;
            P[k][JIDX(j)] = wf_db(wf, &f->cand, k, j, &db) ? pow(10, db / 10) : NAN;
        }
}

static double tone_power(const float *x, int total, long start, double freq)
{
    if (start < 0 || start + SYMLEN > total || freq < 100 || freq > 3300) return NAN;
    double w = 2 * M_PI * freq / RATE, c = cos(w), s = sin(w), cr = 1, ci = 0, re = 0, im = 0;
    for (int n = 0; n < SYMLEN; n++) {
        re += x[start + n] * cr; im -= x[start + n] * ci;
        double t = cr * c - ci * s; ci = cr * s + ci * c; cr = t;
    }
    return re * re + im * im;
}

static double signal_sum(const float *x, int total, const found_t *f, double t0, double freq)
{
    double sum = 0;
    for (int k = 0; k < NSYM; k++) {
        double p = tone_power(x, total, lround((t0 + k * SYMBOL_S) * RATE), freq + TONE_HZ * f->tones[k]);
        if (p == p) sum += p;
    }
    return sum;
}

static void dft_matrix(const float *x, int total, double t0, double freq, double P[NSYM][NJ])
{
    for (int k = 0; k < NSYM; k++) {
        long st = lround((t0 + k * SYMBOL_S) * RATE);
        for (int j = J0; j < J0 + NJ; j++) P[k][JIDX(j)] = tone_power(x, total, st, freq + TONE_HZ * j);
    }
}

static double quantile(double *v, int n, double q)
{
    qsort(v, n, sizeof *v, cmpf);
    return v[(int)(q * (n - 1))];
}

static void baseline_features(const ftx_waterfall_t *wf, const found_t *f, double out[4])
{
    int nb = wf->num_bins;
    double *spectrum = malloc(nb * sizeof *spectrum);
    double col[512];
    for (int b = 0; b < nb; b++) {
        int n = 0;
        for (int blk = 0; blk < wf->num_blocks; blk++) {
            long off = (((long)blk * wf->time_osr + f->cand.time_sub) * wf->freq_osr + f->cand.freq_sub) * nb + b;
            col[n++] = pow(10, WF_ELEM_MAG(wf->mag[off]) / 10);
        }
        spectrum[b] = median(col, n);
    }
    double local[512]; int nl = 0;
    for (int b = 0; b < nb; b++) {
        int rel = b - f->cand.freq_offset;
        if (rel >= -24 && rel <= 31 && !(rel >= -2 && rel <= 10)) local[nl++] = spectrum[b];
    }
    double all[512]; memcpy(all, spectrum, nb * sizeof *spectrum);
    double loc2[512]; memcpy(loc2, local, nl * sizeof *local);
    out[0] = quantile(local, nl, 0.25);
    out[1] = median(loc2, nl);
    out[2] = quantile(all, nb, 0.10);
    out[3] = quantile(spectrum, nb, 0.25);
    free(spectrum);
}

static int already(const found_t *fs, int n, const ftx_message_t *m)
{
    for (int i = 0; i < n; i++) if (!memcmp(fs[i].msg.payload, m->payload, FTX_PAYLOAD_LENGTH_BYTES)) return 1;
    return 0;
}


static int noise_mode(const monitor_t *mon)
{
    const ftx_waterfall_t *wf = &mon->wf;
    for (int ts = 0; ts < 2; ts++)
        for (int fs = 0; fs < 2; fs++) {
            double total = 0; long n = 0;
            for (int blk = 0; blk < wf->num_blocks; blk++)
                for (int b = 0; b < wf->num_bins; b++) {
                    long off = (((long)blk * wf->time_osr + ts) * wf->freq_osr + fs) * wf->num_bins + b;
                    total += pow(10, WF_ELEM_MAG(wf->mag[off]) / 10); n++;
                }
            double truth = total / n;
            for (int fo = 0; fo + 8 <= wf->num_bins; fo += 12) {
                found_t f; memset(&f, 0, sizeof f);
                f.cand.time_sub = ts; f.cand.freq_sub = fs; f.cand.freq_offset = fo;
                double bl[4]; baseline_features(wf, &f, bl);
                printf("%d\t%d\t%d\t%.6g\t%.6g\n", ts, fs, fo, bl[0], truth);
            }
        }
    return 0;
}

int main(int argc, char **argv)
{
    if (argc < 2) return 2;
    int rate = RATE, total = (int)(FT8_SLOT_TIME * RATE);
    float *x = malloc(total * sizeof *x);
    if (!x || load_wav(x, &total, &rate, argv[1]) < 0) return 1;

    monitor_t mon;
    monitor_config_t cfg = { .f_min = 200, .f_max = 3000, .sample_rate = rate, .time_osr = OSR, .freq_osr = OSR, .protocol = FTX_PROTOCOL_FT8 };
    monitor_init(&mon, &cfg);
    for (int pos = 0; pos + mon.block_size <= total; pos += mon.block_size) monitor_process(&mon, x + pos);

    if (argc > 2 && !strcmp(argv[2], "noise")) return noise_mode(&mon);

    ftx_candidate_t cands[MAXC];
    int nc = ftx_find_candidates(&mon.wf, MAXC, cands, MIN_SCORE);
    static found_t fs[MAXD];
    int n = 0;
    for (int i = 0; i < nc && n < MAXD; i++) {
        ftx_message_t m; ftx_decode_status_t st;
        if (!ftx_decode_candidate(&mon.wf, &cands[i], ITER, &m, &st) || already(fs, n, &m)) continue;
        found_t *f = &fs[n++];
        f->cand = cands[i]; f->msg = m;
        ft8_encode(m.payload, f->tones);
        double bin = mon.min_bin + cands[i].freq_offset + (double)cands[i].freq_sub / OSR;
        f->freq = bin / SYMBOL_S;
        f->time = (cands[i].time_offset + (double)cands[i].time_sub / OSR) * SYMBOL_S;
    }

    for (int i = 0; i < n; i++) {
        found_t *f = &fs[i];
        char text[64] = "";
        ftx_message_offsets_t offs;
        ftx_message_decode(&f->msg, NULL, text, &offs);
        static double P[NSYM][NJ];
        double w[10], d0[10], d1[10];

        waterfall_matrix(&mon.wf, f, P);
        features(P, f->tones, w);

        double t0 = f->time - SYMBOL_S;
        dft_matrix(x, total, t0, f->freq, P);
        features(P, f->tones, d0);

        double best = -1, bt = t0, bf = f->freq;
        for (int ti = -4; ti <= 4; ti++)
            for (int fi = -4; fi <= 4; fi++) {
                double tt = t0 + 0.02 * ti, ff = f->freq + 0.5 * fi;
                double sm = signal_sum(x, total, f, tt, ff);
                if (sm > best) { best = sm; bt = tt; bf = ff; }
            }
        dft_matrix(x, total, bt, bf, P);
        features(P, f->tones, d1);

        printf("%s\t%.3f\t%.3f\t%d\t%s", argv[1], f->freq, f->time, f->cand.score, text);
        for (int j = 0; j < 10; j++) printf("\t%.6g", w[j]);
        for (int j = 0; j < 10; j++) printf("\t%.6g", d0[j]);
        printf("\t%.3f\t%.3f", bf, bt);
        for (int j = 0; j < 10; j++) printf("\t%.6g", d1[j]);
        double bl[4]; baseline_features(&mon.wf, f, bl);
        for (int j = 0; j < 4; j++) printf("\t%.6g", bl[j]);
        printf("\n");
    }
    monitor_free(&mon);
    free(x);
    return 0;
}
