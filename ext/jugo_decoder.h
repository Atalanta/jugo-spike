#ifndef JUGO_DECODER_H
#define JUGO_DECODER_H

#include <stdint.h>

typedef struct {
    uint8_t payload[10];
    float frequency_hz;
    float time_offset_s;
    float snr_db;
} jugo_decode_t;

enum {
    JUGO_PROTOCOL_FT8 = 0,
    JUGO_PROTOCOL_FT4 = 1
};

int jugo_decode_wav(const char *path, int protocol, jugo_decode_t *out, int max);

#endif
