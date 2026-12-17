// SPDX-License-Identifier: GPL-3.0-or-later
// One-way, on-demand text paste. No clipboard payload enters this process.
// Protocols: https://wayland.app/protocols/ext-data-control-v1
//            https://wayland.app/protocols/wlr-data-control-unstable-v1
#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <poll.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/stat.h>
#include <unistd.h>
#include <wayland-client.h>
#include "control.h"

struct endpoint {
    struct wl_display *display;
    struct wl_seat *seat;
    struct wl_interface protocol;
    struct ext_data_control_manager_v1 *manager;
    struct ext_data_control_device_v1 *device;
    uint32_t ext, wlr;
};

struct offer {
    struct ext_data_control_offer_v1 *object;
    int preference;
    char mime[48];
    bool sensitive;
};

static struct endpoint host, guest;
static struct offer *selection;
static struct ext_data_control_source_v1 *source;
static const char *const formats[] = {
    "text/plain;charset=utf-8",
    "text/plain; charset=utf-8",
    "UTF8_STRING",
    "text/plain",
};

static void release_offer(struct offer *item) {
    if (item) {
        ext_data_control_offer_v1_destroy(item->object);
        free(item);
    }
}

static void reset(void) {
    if (source)
        ext_data_control_source_v1_destroy(source);
    source = NULL;
    release_offer(selection);
    selection = NULL;
}

static void send_text(void *data, struct ext_data_control_source_v1 *from, const char *mime,
                      int fd) {
    (void)data;
    // Forward only a transfer pipe, never a guest file or device descriptor.
    struct stat status;
    if (source == from && selection && !fstat(fd, &status) && S_ISFIFO(status.st_mode)) {
        for (size_t i = 0; i < sizeof(formats) / sizeof(*formats); ++i) {
            if (!strcmp(mime, formats[i])) {
                ext_data_control_offer_v1_receive(selection->object, selection->mime, fd);
                break;
            }
        }
    }
    close(fd);
}

static void cancelled(void *data, struct ext_data_control_source_v1 *from) {
    (void)data;
    // An inner Copy has taken over. Leave it alone until the next host Copy.
    if (source == from)
        reset();
}

static const struct ext_data_control_source_v1_listener transfers = {
    .send = send_text,
    .cancelled = cancelled,
};

static void inspect_mime(void *data, struct ext_data_control_offer_v1 *object, const char *mime) {
    (void)object;
    struct offer *item = data;
    if (!strcasecmp(mime, "x-kde-passwordManagerHint") ||
        !strcasecmp(mime, "application/x-kde-passwordManagerHint"))
        item->sensitive = true;
    for (int i = 0; i < item->preference; ++i) {
        if (!strcasecmp(mime, formats[i])) {
            item->preference = i;
            memcpy(item->mime, mime, strlen(mime) + 1);
            break;
        }
    }
}

static const struct ext_data_control_offer_v1_listener types = {.offer = inspect_mime};

static void offered(void *data, struct ext_data_control_device_v1 *device,
                    struct ext_data_control_offer_v1 *object) {
    (void)data;
    (void)device;
    struct offer *item = calloc(1, sizeof(*item));
    if (!item)
        exit(1);
    item->object = object;
    item->preference = sizeof(formats) / sizeof(*formats);
    ext_data_control_offer_v1_add_listener(object, &types, item);
}

static void selected(void *data, struct ext_data_control_device_v1 *device,
                     struct ext_data_control_offer_v1 *object) {
    (void)device;
    struct offer *item = object ? ext_data_control_offer_v1_get_user_data(object) : NULL;
    if (data == &guest) {
        release_offer(item);
        return;
    }
    reset();
    if (!item || item->sensitive || !item->mime[0]) {
        release_offer(item);
        return;
    }
    selection = item;
    source = ext_data_control_manager_v1_create_data_source(guest.manager);
    if (!source)
        exit(1);
    ext_data_control_source_v1_add_listener(source, &transfers, NULL);
    for (size_t i = 0; i < sizeof(formats) / sizeof(*formats); ++i)
        ext_data_control_source_v1_offer(source, formats[i]);
    ext_data_control_device_v1_set_selection(guest.device, source);
}

static void primary(void *data, struct ext_data_control_device_v1 *device,
                    struct ext_data_control_offer_v1 *object) {
    (void)data;
    (void)device;
    if (object)
        release_offer(ext_data_control_offer_v1_get_user_data(object));
}

static void finished(void *data, struct ext_data_control_device_v1 *device) {
    (void)data;
    (void)device;
    exit(0);
}

static const struct ext_data_control_device_v1_listener events = {
    .data_offer = offered,
    .selection = selected,
    .finished = finished,
    .primary_selection = primary,
};

static void global(void *data, struct wl_registry *registry, uint32_t name, const char *interface,
                   uint32_t version) {
    (void)version;
    struct endpoint *end = data;
    if (!strcmp(interface, wl_seat_interface.name) && !end->seat)
        end->seat = wl_registry_bind(registry, name, &wl_seat_interface, 1);
    else if (!strcmp(interface, ext_data_control_manager_v1_interface.name))
        end->ext = name;
    else if (!strcmp(interface, "zwlr_data_control_manager_v1"))
        end->wlr = name;
}

static void removed(void *data, struct wl_registry *registry, uint32_t name) {
    (void)data;
    (void)registry;
    (void)name;
}

static const struct wl_registry_listener globals = {.global = global, .global_remove = removed};

static bool connect_endpoint(struct endpoint *end, const char *path) {
    end->display = wl_display_connect(path);
    if (!end->display)
        return false;
    struct wl_registry *registry = wl_display_get_registry(end->display);
    wl_registry_add_listener(registry, &globals, end);
    if (wl_display_roundtrip(end->display) < 0 || !end->seat || (!end->ext && !end->wlr))
        return false;
    // At version 1 the two protocols have identical clipboard opcodes and
    // arguments. Only the manager name is sent at bind time. No primary
    // selection requests are made (those would require zwlr version 2).
    end->protocol = ext_data_control_manager_v1_interface;
    if (!end->ext)
        end->protocol.name = "zwlr_data_control_manager_v1";
    end->manager = wl_registry_bind(registry, end->ext ? end->ext : end->wlr, &end->protocol, 1);
    wl_registry_destroy(registry);
    if (!end->manager)
        return false;
    end->device = ext_data_control_manager_v1_get_data_device(end->manager, end->seat);
    return end->device && !ext_data_control_device_v1_add_listener(end->device, &events, end);
}

int main(int argc, char **argv) {
    struct stat a, b;
    if (argc != 3 || argv[1][0] != '/' || argv[2][0] != '/' || getenv("WAYLAND_SOCKET") ||
        stat(argv[1], &a) || stat(argv[2], &b) || !S_ISSOCK(a.st_mode) || !S_ISSOCK(b.st_mode) ||
        (a.st_dev == b.st_dev && a.st_ino == b.st_ino))
        return 2;
    if (!connect_endpoint(&guest, argv[2]) || !connect_endpoint(&host, argv[1]))
        return 1;
    struct wl_display *displays[] = {host.display, guest.display};
    // This single thread is the sole reader. Flush both displays after
    // callbacks, as the send event on one requests a transfer on the other.
    for (;;) {
        struct pollfd fds[2];
        for (int i = 0; i < 2; ++i) {
            fds[i] = (struct pollfd){.fd = wl_display_get_fd(displays[i]), .events = POLLIN};
            if (wl_display_flush(displays[i]) < 0) {
                if (errno != EAGAIN)
                    return 1;
                fds[i].events |= POLLOUT;
            }
        }
        if (poll(fds, 2, -1) < 0) {
            if (errno == EINTR)
                continue;
            return 1;
        }
        for (int i = 0; i < 2; ++i) {
            if (fds[i].revents & (POLLERR | POLLHUP | POLLNVAL))
                return 0;
            if ((fds[i].revents & POLLIN) && wl_display_dispatch(displays[i]) < 0)
                return 1;
        }
    }
}
