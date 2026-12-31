#ifndef SMSTUDIO_RNNOISE_SHIM_H
#define SMSTUDIO_RNNOISE_SHIM_H

#include <stddef.h>
#include <stdint.h>

typedef struct SMStudioRnNoise SMStudioRnNoise;

SMStudioRnNoise *smstudio_rnnoise_create(void);
int32_t smstudio_rnnoise_process(
    SMStudioRnNoise *processor,
    float *samples,
    size_t frame_count
);
void smstudio_rnnoise_destroy(SMStudioRnNoise *processor);

#endif
