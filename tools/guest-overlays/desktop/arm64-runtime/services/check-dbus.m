// SPDX-License-Identifier: GPL-3.0-or-later
#include <dbus/dbus.h>
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv) {
    DBusError error;
    dbus_error_init(&error);
    DBusConnection *bus = argc > 1 ? dbus_connection_open_private(argv[1], &error) :
        dbus_bus_get_private(DBUS_BUS_SESSION, &error);
    if (!bus || (argc > 1 && !dbus_bus_register(bus, &error))) {
        fprintf(stderr, "D-Bus connection failed: %s\n", error.name ?: "unknown");
        return 1;
    }
    dbus_connection_set_exit_on_disconnect(bus, FALSE);
    const char *name = dbus_bus_get_unique_name(bus);
    if (!name || !dbus_bus_name_has_owner(bus, name, &error)) return 2;
    DBusMessage *call = dbus_message_new_method_call(DBUS_SERVICE_DBUS, DBUS_PATH_DBUS,
        DBUS_INTERFACE_DBUS, "GetNameOwner");
    if (!call || !dbus_message_append_args(call, DBUS_TYPE_STRING, &name, DBUS_TYPE_INVALID)) return 3;
    DBusMessage *reply = dbus_connection_send_with_reply_and_block(bus, call, 5000, &error);
    dbus_message_unref(call);
    const char *owner = NULL;
    if (!reply || !dbus_message_get_args(reply, &error, DBUS_TYPE_STRING, &owner, DBUS_TYPE_INVALID)
        || !owner || strcmp(name, owner)) return 4;
    dbus_message_unref(reply);
    dbus_connection_close(bus);
    dbus_connection_unref(bus);
    dbus_error_free(&error);
    puts("PASS private guest D-Bus registration and name-owner round trip");
    return 0;
}
