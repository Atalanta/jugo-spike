#include "jugo_encoder.h"

#include <math.h>
#include <stdlib.h>

#include <common/wave.h>
#include <ft8/constants.h>
#include <ft8/encode.h>

enum {
    SAMPLE_RATE = 12000,
    LEAD_SAMPLES = SAMPLE_RATE / 2,
    TAIL_SECONDS = 1
};

#define GFSK_CONST_K 5.336446f
#define AMPLITUDE 0.2f

typedef struct {
    int symbols;
    float symbol_period;
    float symbol_bt;
    float slot_time;
    void (*encode)(const uint8_t *payload, uint8_t *tones);
} protocol_t;

static const protocol_t FT8 = { FT8_NN, FT8_SYMBOL_PERIOD, 2.0f, FT8_SLOT_TIME, ft8_encode };
static const protocol_t FT4 = { FT4_NN, FT4_SYMBOL_PERIOD, 1.0f, FT4_SLOT_TIME, ft4_encode };

static void gfsk_pulse(const protocol_t *protocol, int samples_per_symbol, float *pulse)
{
    for (int i = 0; i < 3 * samples_per_symbol; ++i) {
        float t = i / (float)samples_per_symbol - 1.5f;
        float arg1 = GFSK_CONST_K * protocol->symbol_bt * (t + 0.5f);
        float arg2 = GFSK_CONST_K * protocol->symbol_bt * (t - 0.5f);
        pulse[i] = (erff(arg1) - erff(arg2)) / 2;
    }
}

static int synthesize(const protocol_t *protocol, const uint8_t *tones, float frequency_hz, float *signal)
{
    int samples_per_symbol = (int)(0.5f + SAMPLE_RATE * protocol->symbol_period);
    int wave_length = protocol->symbols * samples_per_symbol;
    int dphi_length = wave_length + 2 * samples_per_symbol;
    float dphi_peak = 2 * M_PI / samples_per_symbol;
    float *dphi = malloc(dphi_length * sizeof(float));
    float *pulse = malloc(3 * samples_per_symbol * sizeof(float));

    if (dphi == NULL || pulse == NULL) {
        free(dphi);
        free(pulse);
        return -1;
    }

    for (int i = 0; i < dphi_length; ++i) {
        dphi[i] = 2 * M_PI * frequency_hz / SAMPLE_RATE;
    }

    gfsk_pulse(protocol, samples_per_symbol, pulse);

    for (int i = 0; i < protocol->symbols; ++i) {
        int base = i * samples_per_symbol;
        for (int j = 0; j < 3 * samples_per_symbol; ++j) {
            dphi[j + base] += dphi_peak * tones[i] * pulse[j];
        }
    }

    for (int j = 0; j < 2 * samples_per_symbol; ++j) {
        dphi[j] += dphi_peak * pulse[j + samples_per_symbol] * tones[0];
        dphi[j + wave_length] += dphi_peak * pulse[j] * tones[protocol->symbols - 1];
    }

    float phase = 0;
    for (int k = 0; k < wave_length; ++k) {
        signal[k] = sinf(phase);
        phase = fmodf(phase + dphi[k + samples_per_symbol], 2 * M_PI);
    }

    int ramp = samples_per_symbol / 8;
    for (int i = 0; i < ramp; ++i) {
        float envelope = (1 - cosf(2 * M_PI * i / (2 * ramp))) / 2;
        signal[i] *= envelope;
        signal[wave_length - 1 - i] *= envelope;
    }

    free(dphi);
    free(pulse);
    return 0;
}

int jugo_encode_wav(const uint8_t *payload, int protocol_id, float frequency_hz, const char *path)
{
    const protocol_t *protocol = protocol_id == JUGO_ENCODE_FT4 ? &FT4 : &FT8;
    int total_samples = (int)((protocol->slot_time - TAIL_SECONDS) * SAMPLE_RATE);
    uint8_t tones[FT4_NN];
    float *signal = calloc(total_samples, sizeof(float));

    if (signal == NULL) {
        return -1;
    }

    protocol->encode(payload, tones);

    if (synthesize(protocol, tones, frequency_hz, signal + LEAD_SAMPLES) < 0) {
        free(signal);
        return -1;
    }

    for (int i = 0; i < total_samples; ++i) {
        signal[i] *= AMPLITUDE;
    }

    int result = save_wav(signal, total_samples, SAMPLE_RATE, path);

    free(signal);
    return result;
}
