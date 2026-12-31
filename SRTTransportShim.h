#ifndef SRTTransportShim_h
#define SRTTransportShim_h

#include <stddef.h>
#include <stdint.h>

enum {
    RNC_SRT_TIMEOUT = 1,
    RNC_SRT_STOPPED = 2,
    RNC_SRT_ACCEPT_TIMEOUT = 1,
    RNC_SRT_ACCEPT_STOPPED = 2
};

int rnc_srt_connect(const char *numericHost,
                    uint16_t port,
                    const char *passphrase,
                    int *socketOut,
                    char *errorOut,
                    size_t errorCapacity);
int rnc_srt_send(int socket, const uint8_t *bytes, size_t length);
int rnc_srt_receive(int socket,
                    uint8_t *bytes,
                    size_t capacity,
                    int timeoutMilliseconds,
                    int *bytesRead,
                    char *errorOut,
                    size_t errorCapacity);
void rnc_srt_close(int socket);
const char *rnc_srt_last_error(void);

int rnc_srt_listener_create(uint16_t port,
                            const char *passphrase,
                            intptr_t *listenerOut,
                            uint16_t *boundPortOut,
                            char *errorOut,
                            size_t errorCapacity);
int rnc_srt_listener_accept(intptr_t listener,
                            int timeoutMilliseconds,
                            int *socketOut,
                            char *errorOut,
                            size_t errorCapacity);
void rnc_srt_listener_stop(intptr_t listener);
void rnc_srt_listener_destroy(intptr_t listener);

#endif
