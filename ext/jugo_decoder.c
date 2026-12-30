#include "jugo_decoder.h"

#include <math.h>
#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#include <common/monitor.h>
#include <common/wave.h>
#include <ft8/decode.h>
#include <ft8/encode.h>

enum {
    SAMPLE_RATE = 12000,
    MAX_CANDIDATES = 140,
    MIN_SCORE = 10,
    LDPC_ITERATIONS = 25,
    OVERSAMPLING = 2,
    MAX_BLOCKS = 192,
    BASELINE_WIDTHS_EACH_SIDE = 3,
    SIGNAL_GUARD_BELOW_BINS = 2,
    SIGNAL_GUARD_ABOVE_BINS = 3,
    MAX_BASELINE_BINS = 64
};

typedef struct {
    ftx_protocol_t protocol;
    float slot_time;
    int tones;
    int first_symbol;
    int symbol_count;
    void (*encode)(const uint8_t *payload, uint8_t *tones);
} protocol_t;

static const protocol_t FT8 = { FTX_PROTOCOL_FT8, FT8_SLOT_TIME, 8, 0, FT8_NN, ft8_encode };
static const protocol_t FT4 = { FTX_PROTOCOL_FT4, FT4_SLOT_TIME, 4, 1, FT4_NN - 2, ft4_encode };

static const double REFERENCE_BANDWIDTH_HZ = 2500.0;
static const double HANN_NOISE_BANDWIDTH_BINS = 1.5;
static const double BASELINE_QUANTILE = 0.25;
static const double BASELINE_BELOW_MEAN_DB = 2.094;
static const double SIGNAL_LOSS_DB = 1.75;
static const double MIN_POWER_RATIO = 1e-3;

_Static_assert(sizeof(jugo_decode_t) == 24, "jugo_decode_t must be 24 bytes");
_Static_assert(offsetof(jugo_decode_t, payload) == 0, "payload must be at offset 0");
_Static_assert(offsetof(jugo_decode_t, frequency_hz) == 12, "frequency_hz must be at offset 12");
_Static_assert(offsetof(jugo_decode_t, time_offset_s) == 16, "time_offset_s must be at offset 16");
_Static_assert(offsetof(jugo_decode_t, snr_db) == 20, "snr_db must be at offset 20");

static int already_decoded(const jugo_decode_t *out, int count, const ftx_message_t *message)
{
    for (int i = 0; i < count; i++) {
        if (memcmp(out[i].payload, message->payload, FTX_PAYLOAD_LENGTH_BYTES) == 0) {
            return 1;
        }
    }
    return 0;
}

static int compare_floats(const void *a, const void *b)
{
    float x = *(const float *)a;
    float y = *(const float *)b;
    return (x > y) - (x < y);
}

static float median(float *values, int count)
{
    qsort(values, count, sizeof(float), compare_floats);
    return count % 2 ? values[count / 2] : 0.5f * (values[count / 2 - 1] + values[count / 2]);
}

static float lower_quantile(float *values, int count, double quantile)
{
    qsort(values, count, sizeof(float), compare_floats);
    return values[(int)(quantile * (count - 1))];
}

static float bin_power(const ftx_waterfall_t *waterfall, const ftx_candidate_t *candidate, int block, int bin)
{
    long offset = (((long)block * waterfall->time_osr + candidate->time_sub) * waterfall->freq_osr + candidate->freq_sub)
                      * waterfall->num_bins
                  + bin;
    return powf(10.0f, WF_ELEM_MAG(waterfall->mag[offset]) / 10.0f);
}

static double signal_power(const protocol_t *protocol, const ftx_waterfall_t *waterfall, const ftx_candidate_t *candidate, const uint8_t *tones)
{
    double total = 0;
    int count = 0;

    for (int symbol = protocol->first_symbol; symbol < protocol->first_symbol + protocol->symbol_count; symbol++) {
        int block = candidate->time_offset + symbol;
        if (block < 0 || block >= waterfall->num_blocks) {
            continue;
        }
        total += bin_power(waterfall, candidate, block, candidate->freq_offset + tones[symbol]);
        count++;
    }
    return count ? total / count : 0;
}

static double noise_power(const protocol_t *protocol, const ftx_waterfall_t *waterfall, const ftx_candidate_t *candidate)
{
    float baseline[MAX_BASELINE_BINS];
    int bins = 0;
    int below = BASELINE_WIDTHS_EACH_SIDE * protocol->tones;
    int above = protocol->tones - 1 + BASELINE_WIDTHS_EACH_SIDE * protocol->tones;

    for (int offset = -below; offset <= above; offset++) {
        int bin = candidate->freq_offset + offset;
        if (bin < 0 || bin >= waterfall->num_bins) {
            continue;
        }
        if (offset >= -SIGNAL_GUARD_BELOW_BINS && offset < protocol->tones + SIGNAL_GUARD_ABOVE_BINS) {
            continue;
        }
        float column[MAX_BLOCKS];
        for (int block = 0; block < waterfall->num_blocks; block++) {
            column[block] = bin_power(waterfall, candidate, block, bin);
        }
        baseline[bins++] = median(column, waterfall->num_blocks);
    }
    return lower_quantile(baseline, bins, BASELINE_QUANTILE) * pow(10.0, BASELINE_BELOW_MEAN_DB / 10.0);
}

static float snr_db(const protocol_t *protocol, const monitor_t *monitor, const ftx_candidate_t *candidate, const ftx_message_t *message)
{
    uint8_t tones[FT4_NN];
    protocol->encode(message->payload, tones);

    const ftx_waterfall_t *waterfall = &monitor->wf;
    double ratio = signal_power(protocol, waterfall, candidate, tones) / noise_power(protocol, waterfall, candidate) - 1.0;
    double noise_bandwidth_hz = HANN_NOISE_BANDWIDTH_BINS / (monitor->symbol_period * waterfall->freq_osr);

    if (ratio < MIN_POWER_RATIO) {
        ratio = MIN_POWER_RATIO;
    }
    return (float)(10.0 * log10(ratio) + 10.0 * log10(noise_bandwidth_hz / REFERENCE_BANDWIDTH_HZ) + SIGNAL_LOSS_DB);
}

static void fill(const protocol_t *protocol, jugo_decode_t *decode, const monitor_t *monitor, const ftx_candidate_t *candidate, const ftx_message_t *message)
{
    const ftx_waterfall_t *waterfall = &monitor->wf;
    float bin = monitor->min_bin + candidate->freq_offset + (float)candidate->freq_sub / waterfall->freq_osr;
    float block = candidate->time_offset + (float)candidate->time_sub / waterfall->time_osr;

    memcpy(decode->payload, message->payload, FTX_PAYLOAD_LENGTH_BYTES);
    decode->frequency_hz = bin / monitor->symbol_period;
    decode->time_offset_s = block * monitor->symbol_period;
    decode->snr_db = snr_db(protocol, monitor, candidate, message);
}

static int decode_candidates(const protocol_t *protocol, const monitor_t *monitor, jugo_decode_t *out, int max)
{
    ftx_candidate_t candidates[MAX_CANDIDATES];
    int found = ftx_find_candidates(&monitor->wf, MAX_CANDIDATES, candidates, MIN_SCORE);
    int count = 0;

    for (int i = 0; i < found && count < max; i++) {
        ftx_message_t message;
        ftx_decode_status_t status;

        if (!ftx_decode_candidate(&monitor->wf, &candidates[i], LDPC_ITERATIONS, &message, &status)) {
            continue;
        }
        if (already_decoded(out, count, &message)) {
            continue;
        }
        fill(protocol, &out[count++], monitor, &candidates[i], &message);
    }
    return count;
}

int jugo_decode_wav(const char *path, int protocol_id, jugo_decode_t *out, int max)
{
    const protocol_t *protocol = protocol_id == JUGO_PROTOCOL_FT4 ? &FT4 : &FT8;
    int sample_rate = SAMPLE_RATE;
    int num_samples = (int)(protocol->slot_time * SAMPLE_RATE);
    float *signal = malloc(num_samples * sizeof(float));

    if (signal == NULL || load_wav(signal, &num_samples, &sample_rate, path) < 0) {
        free(signal);
        return -1;
    }

    monitor_t monitor;
    monitor_config_t config = {
        .f_min = 200,
        .f_max = 3000,
        .sample_rate = sample_rate,
        .time_osr = OVERSAMPLING,
        .freq_osr = OVERSAMPLING,
        .protocol = protocol->protocol
    };
    monitor_init(&monitor, &config);

    for (int pos = 0; pos + monitor.block_size <= num_samples; pos += monitor.block_size) {
        monitor_process(&monitor, signal + pos);
    }

    int count = decode_candidates(protocol, &monitor, out, max);

    monitor_free(&monitor);
    free(signal);
    return count;
}
