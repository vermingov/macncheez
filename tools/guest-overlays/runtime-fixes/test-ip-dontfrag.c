// Exercise the boolean IP_DONTFRAG option in Darwin's netinet/in.h.
#include <sys/socket.h>
#include <netinet/in.h>
#include <unistd.h>
#include <errno.h>
#include <stdio.h>

int main(void)
{
    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return 1;
    const int values[] = {0, 1, 1, 0};
    for (unsigned i = 0; i < sizeof(values) / sizeof(values[0]); ++i) {
        int val = -1;
        socklen_t len = sizeof(val);
        if (i && setsockopt(fd, IPPROTO_IP, IP_DONTFRAG, values+i, sizeof(int))) return 2;
        if (getsockopt(fd, IPPROTO_IP, IP_DONTFRAG, &val, &len)) return 3;
        if (len != sizeof(val) || val != values[i]) return 4;
    }
    if (setsockopt(fd, IPPROTO_IP, IP_DONTFRAG, values, 1) != -1 || errno != EINVAL) return 5;
    close(fd);
    fprintf(stderr, "TEST dontfrag flags passed\n");
    return 0;
}
