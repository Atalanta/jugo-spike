#ifndef JUGO_ENCODER_H
#define JUGO_ENCODER_H

#include <stdint.h>

int jugo_encode_wav(const uint8_t *payload, float frequency_hz, float level, const char *path);

#endif
