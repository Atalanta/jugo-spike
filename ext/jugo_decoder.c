#include "jugo_decoder.h"

#include <stddef.h>
#include <stdlib.h>
#include <string.h>

#include <common/monitor.h>
#include <common/wave.h>
#include <ft8/decode.h>

enum {
    SAMPLE_RATE = 12000,
    MAX_CANDIDATES = 140,
    MIN_SCORE = 10,
    LDPC_ITERATIONS = 25,
    OVERSAMPLING = 2
};

_Static_assert(sizeof(jugo_decode_t) == 20, "jugo_decode_t must be 20 bytes");
_Static_assert(offsetof(jugo_decode_t, payload) == 0, "payload must be at offset 0");
_Static_assert(offsetof(jugo_decode_t, frequency_hz) == 12, "frequency_hz must be at offset 12");
_Static_assert(offsetof(jugo_decode_t, time_offset_s) == 16, "time_offset_s must be at offset 16");

static int already_decoded(const jugo_decode_t *out, int count, const ftx_message_t *message)
{
    for (int i = 0; i < count; i++) {
        if (memcmp(out[i].payload, message->payload, FTX_PAYLOAD_LENGTH_BYTES) == 0) {
            return 1;
        }
    }
    return 0;
}

static void fill(jugo_decode_t *decode, const monitor_t *monitor, const ftx_candidate_t *candidate, const ftx_message_t *message)
{
    const ftx_waterfall_t *waterfall = &monitor->wf;
    float bin = monitor->min_bin + candidate->freq_offset + (float)candidate->freq_sub / waterfall->freq_osr;
    float block = candidate->time_offset + (float)candidate->time_sub / waterfall->time_osr;

    memcpy(decode->payload, message->payload, FTX_PAYLOAD_LENGTH_BYTES);
    decode->frequency_hz = bin / monitor->symbol_period;
    decode->time_offset_s = block * monitor->symbol_period;
}

static int decode_candidates(const monitor_t *monitor, jugo_decode_t *out, int max)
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
        fill(&out[count++], monitor, &candidates[i], &message);
    }
    return count;
}

int jugo_decode_wav(const char *path, jugo_decode_t *out, int max)
{
    int sample_rate = SAMPLE_RATE;
    int num_samples = (int)(FT8_SLOT_TIME * SAMPLE_RATE);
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
        .protocol = FTX_PROTOCOL_FT8
    };
    monitor_init(&monitor, &config);

    for (int pos = 0; pos + monitor.block_size <= num_samples; pos += monitor.block_size) {
        monitor_process(&monitor, signal + pos);
    }

    int count = decode_candidates(&monitor, out, max);

    monitor_free(&monitor);
    free(signal);
    return count;
}
