#ifndef JUGO_ENCODER_H
#define JUGO_ENCODER_H

#include <stdint.h>

enum {
    JUGO_ENCODE_FT8 = 0,
    JUGO_ENCODE_FT4 = 1
};

int jugo_encode_wav(const uint8_t *payload, int protocol, float frequency_hz, float level, const char *path);

#endif
