#ifndef JUGO_DECODER_H
#define JUGO_DECODER_H

#include <stdint.h>

typedef struct {
    uint8_t payload[10];
    float frequency_hz;
    float time_offset_s;
    float snr_db;
} jugo_decode_t;

int jugo_decode_wav(const char *path, jugo_decode_t *out, int max);

#endif
