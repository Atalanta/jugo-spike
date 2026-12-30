#include "jugo_encoder.h"

#include <math.h>
#include <stdlib.h>

#include <common/wave.h>
#include <ft8/constants.h>
#include <ft8/encode.h>

enum {
    SAMPLE_RATE = 12000,
    LEAD_SAMPLES = SAMPLE_RATE / 2,
    TOTAL_SAMPLES = 14 * SAMPLE_RATE
};

#define SYMBOL_BT 2.0f
#define GFSK_CONST_K 5.336446f

static void gfsk_pulse(int samples_per_symbol, float *pulse)
{
    for (int i = 0; i < 3 * samples_per_symbol; ++i) {
        float t = i / (float)samples_per_symbol - 1.5f;
        float arg1 = GFSK_CONST_K * SYMBOL_BT * (t + 0.5f);
        float arg2 = GFSK_CONST_K * SYMBOL_BT * (t - 0.5f);
        pulse[i] = (erff(arg1) - erff(arg2)) / 2;
    }
}

static int synthesize(const uint8_t *tones, float frequency_hz, float *signal)
{
    int samples_per_symbol = (int)(0.5f + SAMPLE_RATE * FT8_SYMBOL_PERIOD);
    int wave_length = FT8_NN * samples_per_symbol;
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

    gfsk_pulse(samples_per_symbol, pulse);

    for (int i = 0; i < FT8_NN; ++i) {
        int base = i * samples_per_symbol;
        for (int j = 0; j < 3 * samples_per_symbol; ++j) {
            dphi[j + base] += dphi_peak * tones[i] * pulse[j];
        }
    }

    for (int j = 0; j < 2 * samples_per_symbol; ++j) {
        dphi[j] += dphi_peak * pulse[j + samples_per_symbol] * tones[0];
        dphi[j + wave_length] += dphi_peak * pulse[j] * tones[FT8_NN - 1];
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

int jugo_encode_wav(const uint8_t *payload, float frequency_hz, float level, const char *path)
{
    uint8_t tones[FT8_NN];
    float *signal = calloc(TOTAL_SAMPLES, sizeof(float));

    if (signal == NULL) {
        return -1;
    }

    ft8_encode(payload, tones);

    if (synthesize(tones, frequency_hz, signal + LEAD_SAMPLES) < 0) {
        free(signal);
        return -1;
    }

    for (int i = 0; i < TOTAL_SAMPLES; ++i) {
        signal[i] *= level;
    }

    int result = save_wav(signal, TOTAL_SAMPLES, SAMPLE_RATE, path);

    free(signal);
    return result;
}
