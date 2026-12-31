#include "SRTTransportShim.h"

#include <arpa/inet.h>
#include <netdb.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <srt/srt.h>

static int startupResult = -1;
static pthread_once_t startupToken = PTHREAD_ONCE_INIT;

typedef struct RncSrtListener {
    SRTSOCKET socket;
    int epoll;
    atomic_bool closed;
    pthread_mutex_t closeMutex;
} RncSrtListener;

static void start_srt_once(void) {
    startupResult = srt_startup();
}

static int ensure_srt_started(void) {
    pthread_once(&startupToken, start_srt_once);
    return startupResult;
}

static void set_srt_error(char *errorOut, size_t errorCapacity, const char *operation) {
    const char *detail = srt_getlasterror_str();
    snprintf(errorOut, errorCapacity, "%s: %s", operation,
             detail == NULL ? "unknown libsrt error" : detail);
}

static int is_srt_timeout(void) {
    const int error = srt_getlasterror(NULL);
    return error == SRT_ETIMEOUT || error == SRT_EASYNCRCV;
}

static int is_valid_passphrase(const char *passphrase) {
    if (passphrase == NULL || strlen(passphrase) != 64) return 0;
    for (size_t index = 0; index < 64; ++index) {
        const char character = passphrase[index];
        if (!((character >= '0' && character <= '9')
              || (character >= 'a' && character <= 'f'))) {
            return 0;
        }
    }
    return 1;
}

static void close_listener_socket(RncSrtListener *listener) {
    if (listener == NULL) return;
    pthread_mutex_lock(&listener->closeMutex);
    if (!atomic_exchange(&listener->closed, 1)) {
        const SRTSOCKET socket = listener->socket;
        listener->socket = SRT_INVALID_SOCK;
        if (socket != SRT_INVALID_SOCK) srt_close(socket);
    }
    pthread_mutex_unlock(&listener->closeMutex);
}

static void destroy_listener(RncSrtListener *listener) {
    if (listener == NULL) return;
    close_listener_socket(listener);
    if (listener->epoll != SRT_ERROR) {
        srt_epoll_release(listener->epoll);
        listener->epoll = SRT_ERROR;
    }
    pthread_mutex_destroy(&listener->closeMutex);
    free(listener);
}

int rnc_srt_connect(const char *numericHost,
                    uint16_t port,
                    const char *passphrase,
                    int *socketOut,
                    char *errorOut,
                    size_t errorCapacity) {
    if (numericHost == NULL || passphrase == NULL || socketOut == NULL
        || errorOut == NULL || errorCapacity == 0) {
        return -1;
    }

    errorOut[0] = '\0';
    *socketOut = SRT_INVALID_SOCK;
    if (!is_valid_passphrase(passphrase)) {
        snprintf(errorOut, errorCapacity, "The SRT passphrase must be a SHA-256 hexadecimal string.");
        return -1;
    }
    const size_t passphraseLength = strlen(passphrase);

    if (ensure_srt_started() == SRT_ERROR) {
        snprintf(errorOut, errorCapacity, "libsrt startup failed: %s", srt_getlasterror_str());
        return -1;
    }

    char portString[6];
    snprintf(portString, sizeof(portString), "%u", (unsigned int)port);

    struct addrinfo hints;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_DGRAM;
    hints.ai_protocol = IPPROTO_UDP;
    hints.ai_flags = AI_NUMERICHOST;

    struct addrinfo *addresses = NULL;
    int resolveResult = getaddrinfo(numericHost, portString, &hints, &addresses);
    if (resolveResult != 0) {
        snprintf(errorOut, errorCapacity, "Unable to parse resolved IP address: %s",
                 gai_strerror(resolveResult));
        return -1;
    }

    SRTSOCKET socket = srt_create_socket();
    if (socket == SRT_INVALID_SOCK) {
        snprintf(errorOut, errorCapacity, "Unable to create SRT socket: %s",
                 srt_getlasterror_str());
        freeaddrinfo(addresses);
        return -1;
    }

    SRT_TRANSTYPE transportType = SRTT_LIVE;
    int sender = 1;
    int messageApi = 1;
    int sendTimeoutMilliseconds = 2000;
    int connectTimeoutMilliseconds = 10000;
    int peerIdleTimeoutMilliseconds = 15000;
    int optionResult = srt_setsockopt(socket, 0, SRTO_TRANSTYPE,
                                      &transportType, sizeof(transportType));
    if (optionResult == SRT_ERROR) {
        snprintf(errorOut, errorCapacity, "Unable to configure SRT live mode: %s",
                 srt_getlasterror_str());
        srt_close(socket);
        freeaddrinfo(addresses);
        return -1;
    }

    optionResult = srt_setsockopt(socket, 0, SRTO_MESSAGEAPI,
                                  &messageApi, sizeof(messageApi));
    if (optionResult == SRT_ERROR) {
        snprintf(errorOut, errorCapacity, "Unable to configure SRT message mode: %s",
                 srt_getlasterror_str());
        srt_close(socket);
        freeaddrinfo(addresses);
        return -1;
    }

    optionResult = srt_setsockopt(socket, 0, SRTO_SENDER, &sender, sizeof(sender));
    if (optionResult == SRT_ERROR) {
        snprintf(errorOut, errorCapacity, "Unable to configure SRT caller mode: %s",
                 srt_getlasterror_str());
        srt_close(socket);
        freeaddrinfo(addresses);
        return -1;
    }

    optionResult = srt_setsockopt(socket, 0, SRTO_PEERIDLETIMEO,
                                  &peerIdleTimeoutMilliseconds,
                                  sizeof(peerIdleTimeoutMilliseconds));
    if (optionResult == SRT_ERROR) {
        snprintf(errorOut, errorCapacity, "Unable to configure SRT peer timeout: %s",
                 srt_getlasterror_str());
        srt_close(socket);
        freeaddrinfo(addresses);
        return -1;
    }

    optionResult = srt_setsockopt(socket, 0, SRTO_SNDTIMEO,
                                  &sendTimeoutMilliseconds, sizeof(sendTimeoutMilliseconds));
    if (optionResult == SRT_ERROR) {
        snprintf(errorOut, errorCapacity, "Unable to configure SRT send timeout: %s",
                 srt_getlasterror_str());
        srt_close(socket);
        freeaddrinfo(addresses);
        return -1;
    }

    optionResult = srt_setsockopt(socket, 0, SRTO_CONNTIMEO,
                                  &connectTimeoutMilliseconds,
                                  sizeof(connectTimeoutMilliseconds));
    if (optionResult == SRT_ERROR) {
        snprintf(errorOut, errorCapacity, "Unable to configure SRT connect timeout: %s",
                 srt_getlasterror_str());
        srt_close(socket);
        freeaddrinfo(addresses);
        return -1;
    }

    int keyLength = 16;
    if (srt_setsockopt(socket, 0, SRTO_PBKEYLEN,
                       &keyLength, sizeof(keyLength)) == SRT_ERROR
        || srt_setsockopt(socket, 0, SRTO_PASSPHRASE,
                          passphrase, (int)passphraseLength) == SRT_ERROR) {
        snprintf(errorOut, errorCapacity, "Unable to configure SRT encryption: %s",
                 srt_getlasterror_str());
        srt_close(socket);
        freeaddrinfo(addresses);
        return -1;
    }

    int connected = 0;
    for (struct addrinfo *address = addresses; address != NULL; address = address->ai_next) {
        if (srt_connect(socket, address->ai_addr, (int)address->ai_addrlen) != SRT_ERROR) {
            connected = 1;
            break;
        }
    }
    freeaddrinfo(addresses);

    if (!connected) {
        snprintf(errorOut, errorCapacity, "SRT connection failed: %s",
                 srt_getlasterror_str());
        srt_close(socket);
        return -1;
    }

    *socketOut = (int)socket;
    return 0;
}

int rnc_srt_listener_create(uint16_t port,
                            const char *passphrase,
                            intptr_t *listenerOut,
                            uint16_t *boundPortOut,
                            char *errorOut,
                            size_t errorCapacity) {
    if (listenerOut == NULL || boundPortOut == NULL || errorOut == NULL
        || errorCapacity == 0 || !is_valid_passphrase(passphrase)) {
        if (errorOut != NULL && errorCapacity > 0) {
            snprintf(errorOut, errorCapacity, "The SRT passphrase must be a SHA-256 hexadecimal string.");
        }
        return -1;
    }

    *listenerOut = 0;
    *boundPortOut = 0;
    errorOut[0] = '\0';
    if (ensure_srt_started() == SRT_ERROR) {
        set_srt_error(errorOut, errorCapacity, "libsrt startup failed");
        return -1;
    }

    RncSrtListener *listener = (RncSrtListener *)calloc(1, sizeof(*listener));
    if (listener == NULL) {
        snprintf(errorOut, errorCapacity, "Unable to allocate the SRT listener.");
        return -1;
    }
    listener->socket = SRT_INVALID_SOCK;
    listener->epoll = SRT_ERROR;
    atomic_init(&listener->closed, 0);
    if (pthread_mutex_init(&listener->closeMutex, NULL) != 0) {
        snprintf(errorOut, errorCapacity, "Unable to initialize the SRT listener lock.");
        free(listener);
        return -1;
    }

    listener->socket = srt_create_socket();
    if (listener->socket == SRT_INVALID_SOCK) {
        set_srt_error(errorOut, errorCapacity, "Unable to create the SRT listener socket");
        destroy_listener(listener);
        return -1;
    }

    SRT_TRANSTYPE transportType = SRTT_LIVE;
    int messageApi = 1;
    int peerIdleTimeoutMilliseconds = 15000;
    int receiveBufferBytes = 512 * 1024;
    int receiveTimeoutMilliseconds = 500;
    int keyLength = 16;
    int reuseAddress = 1;
    const size_t passphraseLength = strlen(passphrase);
    if (srt_setsockopt(listener->socket, 0, SRTO_TRANSTYPE,
                       &transportType, sizeof(transportType)) == SRT_ERROR
        || srt_setsockopt(listener->socket, 0, SRTO_MESSAGEAPI,
                          &messageApi, sizeof(messageApi)) == SRT_ERROR
        || srt_setsockopt(listener->socket, 0, SRTO_PEERIDLETIMEO,
                          &peerIdleTimeoutMilliseconds,
                          sizeof(peerIdleTimeoutMilliseconds)) == SRT_ERROR
        || srt_setsockopt(listener->socket, 0, SRTO_RCVBUF,
                          &receiveBufferBytes, sizeof(receiveBufferBytes)) == SRT_ERROR
        || srt_setsockopt(listener->socket, 0, SRTO_UDP_RCVBUF,
                          &receiveBufferBytes, sizeof(receiveBufferBytes)) == SRT_ERROR
        || srt_setsockopt(listener->socket, 0, SRTO_RCVTIMEO,
                          &receiveTimeoutMilliseconds,
                          sizeof(receiveTimeoutMilliseconds)) == SRT_ERROR
        || srt_setsockopt(listener->socket, 0, SRTO_SNDBUF,
                          &receiveBufferBytes, sizeof(receiveBufferBytes)) == SRT_ERROR
        || srt_setsockopt(listener->socket, 0, SRTO_PBKEYLEN,
                          &keyLength, sizeof(keyLength)) == SRT_ERROR
        || srt_setsockopt(listener->socket, 0, SRTO_PASSPHRASE,
                          passphrase, (int)passphraseLength) == SRT_ERROR
        || srt_setsockopt(listener->socket, 0, SRTO_REUSEADDR,
                          &reuseAddress, sizeof(reuseAddress)) == SRT_ERROR) {
        set_srt_error(errorOut, errorCapacity, "Unable to configure the SRT listener");
        destroy_listener(listener);
        return -1;
    }

    struct sockaddr_in address;
    memset(&address, 0, sizeof(address));
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_ANY);
    address.sin_port = htons(port);
    if (srt_bind(listener->socket, (struct sockaddr *)&address,
                 (int)sizeof(address)) == SRT_ERROR
        || srt_listen(listener->socket, SOMAXCONN) == SRT_ERROR) {
        set_srt_error(errorOut, errorCapacity, "Unable to bind or listen on the SRT port");
        destroy_listener(listener);
        return -1;
    }

    struct sockaddr_in boundAddress;
    int boundAddressLength = (int)sizeof(boundAddress);
    if (srt_getsockname(listener->socket, (struct sockaddr *)&boundAddress,
                        &boundAddressLength) == SRT_ERROR) {
        set_srt_error(errorOut, errorCapacity, "Unable to read the bound SRT port");
        destroy_listener(listener);
        return -1;
    }

    listener->epoll = srt_epoll_create();
    if (listener->epoll == SRT_ERROR) {
        set_srt_error(errorOut, errorCapacity, "Unable to create the SRT accept poller");
        destroy_listener(listener);
        return -1;
    }
    int events = SRT_EPOLL_IN;
    if (srt_epoll_add_usock(listener->epoll, listener->socket, &events) == SRT_ERROR) {
        set_srt_error(errorOut, errorCapacity, "Unable to register the SRT listener poller");
        destroy_listener(listener);
        return -1;
    }

    *listenerOut = (intptr_t)listener;
    *boundPortOut = ntohs(boundAddress.sin_port);
    return 0;
}

int rnc_srt_listener_accept(intptr_t listenerHandle,
                            int timeoutMilliseconds,
                            int *socketOut,
                            char *errorOut,
                            size_t errorCapacity) {
    RncSrtListener *listener = (RncSrtListener *)listenerHandle;
    if (listener == NULL || socketOut == NULL || errorOut == NULL
        || errorCapacity == 0 || timeoutMilliseconds < 0) {
        return -1;
    }
    *socketOut = SRT_INVALID_SOCK;
    errorOut[0] = '\0';
    if (atomic_load(&listener->closed)) return RNC_SRT_ACCEPT_STOPPED;

    SRTSOCKET readableSockets[1];
    int readableCount = 1;
    SRTSOCKET writableSockets[1];
    int writableCount = 0;
    const int waitResult = srt_epoll_wait(
        listener->epoll,
        readableSockets,
        &readableCount,
        writableSockets,
        &writableCount,
        timeoutMilliseconds,
        NULL,
        NULL,
        NULL,
        NULL
    );
    if (waitResult == 0 || (waitResult == SRT_ERROR && is_srt_timeout())) {
        return RNC_SRT_ACCEPT_TIMEOUT;
    }
    if (waitResult == SRT_ERROR || atomic_load(&listener->closed)) {
        if (atomic_load(&listener->closed)) return RNC_SRT_ACCEPT_STOPPED;
        set_srt_error(errorOut, errorCapacity, "SRT accept poll failed");
        return -1;
    }

    struct sockaddr_storage peerAddress;
    int peerAddressLength = (int)sizeof(peerAddress);
    pthread_mutex_lock(&listener->closeMutex);
    const SRTSOCKET listenerSocket = listener->socket;
    const SRTSOCKET clientSocket = listenerSocket == SRT_INVALID_SOCK
        ? SRT_INVALID_SOCK
        : srt_accept(listenerSocket, (struct sockaddr *)&peerAddress, &peerAddressLength);
    const int closed = atomic_load(&listener->closed);
    pthread_mutex_unlock(&listener->closeMutex);
    if (clientSocket == SRT_INVALID_SOCK) {
        if (closed) return RNC_SRT_ACCEPT_STOPPED;
        if (is_srt_timeout()) return RNC_SRT_ACCEPT_TIMEOUT;
        set_srt_error(errorOut, errorCapacity, "SRT accept failed");
        return -1;
    }
    *socketOut = (int)clientSocket;
    return 0;
}

int rnc_srt_send(int socket, const uint8_t *bytes, size_t length) {
    if (socket == SRT_INVALID_SOCK || bytes == NULL || length == 0 || length > INT32_MAX) {
        return SRT_ERROR;
    }
    return srt_sendmsg((SRTSOCKET)socket, (const char *)bytes, (int)length, -1, 1);
}

int rnc_srt_receive(int socket,
                    uint8_t *bytes,
                    size_t capacity,
                    int timeoutMilliseconds,
                    int *bytesRead,
                    char *errorOut,
                    size_t errorCapacity) {
    if (socket == SRT_INVALID_SOCK || bytes == NULL || capacity == 0
        || capacity > INT32_MAX || timeoutMilliseconds < 0 || bytesRead == NULL
        || errorOut == NULL || errorCapacity == 0) {
        return -1;
    }
    *bytesRead = 0;
    errorOut[0] = '\0';
    if (srt_setsockopt((SRTSOCKET)socket, 0, SRTO_RCVTIMEO,
                       &timeoutMilliseconds, sizeof(timeoutMilliseconds)) == SRT_ERROR) {
        set_srt_error(errorOut, errorCapacity, "Unable to configure the SRT receive timeout");
        return -1;
    }

    const int result = srt_recvmsg((SRTSOCKET)socket, (char *)bytes, (int)capacity);
    if (result == SRT_ERROR) {
        if (is_srt_timeout()) return RNC_SRT_TIMEOUT;
        set_srt_error(errorOut, errorCapacity, "SRT receive failed");
        return -1;
    }
    *bytesRead = result;
    return 0;
}

void rnc_srt_close(int socket) {
    if (socket != SRT_INVALID_SOCK) {
        srt_close((SRTSOCKET)socket);
    }
}

void rnc_srt_listener_stop(intptr_t listenerHandle) {
    close_listener_socket((RncSrtListener *)listenerHandle);
}

void rnc_srt_listener_destroy(intptr_t listenerHandle) {
    destroy_listener((RncSrtListener *)listenerHandle);
}

const char *rnc_srt_last_error(void) {
    return srt_getlasterror_str();
}
