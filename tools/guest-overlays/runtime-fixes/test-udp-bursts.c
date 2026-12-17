// Loopback only. Queue a burst before letting the consumer run.
#include <sys/socket.h>
#include <netinet/in.h>
#include <errno.h>
#include <stdio.h>
#include <unistd.h>
#include <string.h>

static int burst(int family, int resize) {
    int tx = socket(family, SOCK_DGRAM, 0);
    int rx = socket(family, SOCK_DGRAM, IPPROTO_UDP);
    if (rx < 0 || tx < 0) return 1;
    struct sockaddr_storage storage = {0};
    struct sockaddr *addr = (struct sockaddr *)&storage;
    socklen_t len = family == AF_INET ? sizeof(struct sockaddr_in) : sizeof(struct sockaddr_in6);
    addr->sa_family = family;
    addr->sa_len = len;
    if (family == AF_INET)
        ((struct sockaddr_in *)addr)->sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    else
        ((struct sockaddr_in6 *)addr)->sin6_addr = in6addr_loopback;
    if (bind(rx, addr, len) || getsockname(rx, addr, &len) || connect(tx, addr, len))
        return 2;
    int size = 32768;
    socklen_t optlen = sizeof(size);
    if (resize && setsockopt(rx, SOL_SOCKET, SO_RCVBUF, &size, optlen)) return 3;
    if (getsockopt(rx, SOL_SOCKET, SO_RCVBUF, &size, &optlen)) return 4;
    enum { count = 1024 };
    char payload[1200] = {0};
    for (int i = 0; i < count; ++i) {
        memcpy(payload, &i, sizeof(i));
        if (send(tx, payload, sizeof(payload), 0) != sizeof(payload)) return 5;
    }
    int received = 0;
    while (recv(rx, payload, sizeof(payload), MSG_DONTWAIT) == sizeof(payload)) {
        int sequence;
        memcpy(&sequence, payload, sizeof(sequence));
        if (sequence != received++) return 6;
    }
    if (errno != EAGAIN && errno != EWOULDBLOCK) return 7;
    close(rx);
    close(tx);
    printf("TEST v%d override=%d buffer=%d received=%d/%d\n",
           family == AF_INET ? 4 : 6, resize, size, received, count);
    return resize ? size != 65536 : received != count;
}

int main(void) {
    int result = 0;
    for (int resize = 0; resize <= 1; ++resize) {
        result |= burst(AF_INET, resize);
        result |= burst(AF_INET6, resize);
    }
    return result;
}
