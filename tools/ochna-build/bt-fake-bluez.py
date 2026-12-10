#!/usr/bin/env python3
# OCHNA-G7: minimal stand-in for BlueZ on a private bus; replays a resume (hci0 removed, an adapter added)
# with one paired and trusted headset, and prints every call the Bluetooth applet makes.
import os
import time

import dbus
import dbus.mainloop.glib
import dbus.service
from gi.repository import GLib

OM = "org.freedesktop.DBus.ObjectManager"
PROPS = "org.freedesktop.DBus.Properties"
ADDR = "41:42:20:00:00:01"
START = time.monotonic()


def log(*words):
    print(f"{time.monotonic() - START:6.1f}", *words, flush=True)


class Root(dbus.service.Object):
    def __init__(self, bus):
        super().__init__(bus, "/")
        self.objects = {}

    @dbus.service.method(OM, out_signature="a{oa{sa{sv}}}")
    def GetManagedObjects(self):
        return {dbus.ObjectPath(p): {o.iface: o.props} for p, o in self.objects.items()}

    @dbus.service.signal(OM, signature="oa{sa{sv}}")
    def InterfacesAdded(self, path, interfaces):
        pass

    @dbus.service.signal(OM, signature="oas")
    def InterfacesRemoved(self, path, interfaces):
        pass


class Node(dbus.service.Object):
    def __init__(self, bus, root, path, iface, props):
        super().__init__(bus, path)
        self.path, self.iface, self.props, self.root = path, iface, dbus.Dictionary(props, signature="sv"), root
        root.objects[path] = self
        root.InterfacesAdded(dbus.ObjectPath(path), {iface: self.props})

    def drop(self):
        del self.root.objects[self.path]
        self.root.InterfacesRemoved(dbus.ObjectPath(self.path), [self.iface])
        self.remove_from_connection()

    def put(self, name, value):
        self.props[name] = value
        self.PropertiesChanged(self.iface, {name: value}, [])

    @dbus.service.method(PROPS, in_signature="ss", out_signature="v")
    def Get(self, iface, name):
        if name == "Powered":
            log("read Powered", self.path)
        return self.props[name]

    @dbus.service.method(PROPS, in_signature="s", out_signature="a{sv}")
    def GetAll(self, iface):
        return self.props

    @dbus.service.method(PROPS, in_signature="ssv")
    def Set(self, iface, name, value):
        log("set", name, bool(value), self.path)
        self.put(name, value)

    @dbus.service.signal(PROPS, signature="sa{sv}as")
    def PropertiesChanged(self, iface, changed, invalidated):
        pass


class Adapter(Node):
    def __init__(self, bus, root, name, powered):
        super().__init__(bus, root, f"/org/bluez/{name}", "org.bluez.Adapter1", {
            "Address": "00:00:00:00:00:01", "AddressType": "public", "Name": name, "Alias": name,
            "Powered": dbus.Boolean(powered), "Discovering": dbus.Boolean(False),
        })

    @dbus.service.method("org.bluez.Adapter1")
    def StartDiscovery(self):
        pass

    @dbus.service.method("org.bluez.Adapter1")
    def StopDiscovery(self):
        pass

    @dbus.service.method("org.bluez.Adapter1", in_signature="a{sv}")
    def SetDiscoveryFilter(self, wanted):
        pass


class Device(Node):
    def __init__(self, bus, root, adapter, connected, refusals):
        self.refusals = refusals
        super().__init__(bus, root, f"{adapter.path}/dev_{ADDR.replace(':', '_')}", "org.bluez.Device1", {
            "Address": ADDR, "AddressType": "public", "Name": "FakeHeadset", "Alias": "FakeHeadset",
            "Icon": "audio-headset", "Paired": dbus.Boolean(True), "Trusted": dbus.Boolean(True),
            "Connected": dbus.Boolean(connected), "Adapter": dbus.ObjectPath(adapter.path),
        })

    @dbus.service.method("org.bluez.Device1")
    def Connect(self):
        log("CONNECT", self.path)
        if self.refusals:
            self.refusals -= 1
            raise dbus.DBusException("page-timeout", name="org.bluez.Error.Failed")
        self.put("Connected", dbus.Boolean(True))


class Agents(dbus.service.Object):
    @dbus.service.method("org.bluez.AgentManager1", in_signature="os")
    def RegisterAgent(self, path, capability):
        log("agent registered")

    @dbus.service.method("org.bluez.AgentManager1", in_signature="o")
    def UnregisterAgent(self, path):
        log("agent unregistered")

    @dbus.service.method("org.bluez.AgentManager1", in_signature="o")
    def RequestDefaultAgent(self, path):
        pass


def main():
    dbus.mainloop.glib.DBusGMainLoop(set_as_default=True)
    bus = dbus.SystemBus()
    name = dbus.service.BusName("org.bluez", bus)
    root = Root(bus)
    agents = Agents(bus, "/org/bluez")
    adapter = Adapter(bus, root, "hci0", True)
    device = Device(bus, root, adapter, True, 0)
    loop = GLib.MainLoop()

    def sleep():
        log("--- remove hci0")
        device.drop()
        adapter.drop()
        GLib.timeout_add_seconds(2, wake)

    def wake():
        # BT_NEW_NAME=hci0 replays a resume where the adapter keeps its name
        name = os.environ.get("BT_NEW_NAME", "hci1")
        log(f"--- add {name} (unpowered)")
        new = Adapter(bus, root, name, False)
        # two pages are refused (the immediate attempts), so only a delayed retry can connect
        Device(bus, root, new, False, 2)

        def power():
            log(f"--- {name} powered")
            new.put("Powered", dbus.Boolean(True))

        GLib.timeout_add_seconds(1, power)

    GLib.timeout_add_seconds(15, sleep)
    GLib.timeout_add_seconds(60, loop.quit)
    log("fake BlueZ ready")
    loop.run()
    del name, agents


main()
