// SPDX-License-Identifier: GPL-3.0-or-later
#include <sys/socket.h>
#include <sys/ioctl.h>
#include <fcntl.h>
#include <sys/un.h>
#include <sys/types.h>
#include <string.h>
#include <unistd.h>
#include <stdio.h>
#include <errno.h>

int main(void) {
    struct sockaddr_un path = {.sun_family = AF_UNIX};
    int server = socket(AF_UNIX, SOCK_STREAM, 0);
    int client = socket(AF_UNIX, SOCK_STREAM, 0);
    if (server < 0 || client < 0)
        return 1;
    snprintf(path.sun_path, sizeof(path.sun_path), "/tmp/local-%d.sock", getpid());
    path.sun_len = SUN_LEN(&path);
    int yes = 1;
    int no = 0;
    if (ioctl(server, FIOCLEX) || !(fcntl(server, F_GETFD) & FD_CLOEXEC) || ioctl(server, FIONCLEX) ||
        (fcntl(server, F_GETFD) & FD_CLOEXEC))
        return 10;
    if (ioctl(client, FIONBIO, &yes) || !(fcntl(client, F_GETFL) & O_NONBLOCK) ||
        ioctl(client, FIONBIO, &no) || (fcntl(client, F_GETFL) & O_NONBLOCK))
        return 11;
    fprintf(stderr, "PASS descriptor close-on-exec and nonblocking switches\n");
    if (setsockopt(client, SOL_SOCKET, SO_OOBINLINE, &yes, sizeof(yes))) return 12;
    int inlineData = 0;
    socklen_t size = sizeof(inlineData);
    if (getsockopt(client, SOL_SOCKET, SO_OOBINLINE, &inlineData, &size) ||
        size != sizeof(inlineData) || !inlineData)
        return 13;
    if (setsockopt(server, SOL_SOCKET, SO_REUSEADDR, &yes, sizeof(yes))) {
        perror("setsockopt");
        return 2;
    }
    if (bind(server, (struct sockaddr *)&path, path.sun_len)) {
        perror("bind");
        return 3;
    }
    if (listen(server, 2)) {
        perror("listen");
        return 4;
    }
    struct sockaddr_un name = {0};
    socklen_t len = sizeof(name);
    if (getsockname(server, (struct sockaddr *)&name, &len) || name.sun_family != AF_UNIX)
        return 5;
    if (connect(client, (struct sockaddr *)&path, path.sun_len)) {
        perror("connect");
        return 6;
    }
    len = sizeof(name);
    if (getpeername(client, (struct sockaddr *)&name, &len) || name.sun_family != AF_UNIX)
        return 7;
    int peer = accept(server, NULL, NULL);
    if (peer < 0) {
        perror("accept");
        return 8;
    }
    char data[2] = {0};
    if (write(client, "ok", 2) != 2 || shutdown(client, SHUT_WR) || read(peer, data, 2) != 2 ||
        memcmp(data, "ok", 2) || read(peer, data, 2) != 0)
        return 9;
    close(peer);
    close(server);
    close(client);
    unlink(path.sun_path);
    fprintf(stderr, "PASS Unix socket listen, addresses, accept, transfer and half-close\n");
    return 0;
}
