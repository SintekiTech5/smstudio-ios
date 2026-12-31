#include "RNNoiseShim.h"

#include <math.h>
#include <stdlib.h>

#include "rnnoise.h"

enum { kSMStudioRnNoiseFrameSize = 480 };

struct SMStudioRnNoise {
    DenoiseState *state;
    float input[kSMStudioRnNoiseFrameSize];
    float output[kSMStudioRnNoiseFrameSize];
};

SMStudioRnNoise *smstudio_rnnoise_create(void) {
    if (rnnoise_get_frame_size() != kSMStudioRnNoiseFrameSize) {
        return NULL;
    }

    SMStudioRnNoise *processor = calloc(1, sizeof(*processor));
    if (processor == NULL) {
        return NULL;
    }

    processor->state = rnnoise_create(NULL);
    if (processor->state == NULL) {
        free(processor);
        return NULL;
    }
    return processor;
}

int32_t smstudio_rnnoise_process(
    SMStudioRnNoise *processor,
    float *samples,
    size_t frame_count
) {
    if (processor == NULL || processor->state == NULL || samples == NULL ||
        frame_count != kSMStudioRnNoiseFrameSize) {
        return 0;
    }

    const float minimum = -1.0f;
    const float maximum = 32767.0f / 32768.0f;
    for (size_t index = 0; index < frame_count; ++index) {
        float sample = isfinite(samples[index]) ? samples[index] : 0.0f;
        sample = fminf(maximum, fmaxf(minimum, sample));
        processor->input[index] = sample * 32768.0f;
    }

    rnnoise_process_frame(processor->state, processor->output, processor->input);

    for (size_t index = 0; index < frame_count; ++index) {
        float sample = processor->output[index] / 32768.0f;
        samples[index] = isfinite(sample)
            ? fminf(maximum, fmaxf(minimum, sample))
            : 0.0f;
    }
    return 1;
}

void smstudio_rnnoise_destroy(SMStudioRnNoise *processor) {
    if (processor == NULL) {
        return;
    }
    rnnoise_destroy(processor->state);
    free(processor);
}
