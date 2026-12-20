"""Local Xiaomi light transport and property mapping."""
import json
import secrets
import socket
import struct
import time
from hashlib import md5
from ipaddress import IPv4Address

from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
from cryptography.hazmat.primitives.padding import PKCS7


class Rejected(ValueError):
    pass


class Light:
    def __init__(self, bulb):
        self.bulb = bulb
        self.address = (str(IPv4Address(bulb["ip"])), 54321)
        self.token = bytes.fromhex(bulb["token"])
        if len(self.token) != 16:
            raise ValueError("Expected a 32-digit hex token")
        key = md5(self.token).digest()
        self.cipher = Cipher(algorithms.AES(key), modes.CBC(md5(key + self.token).digest()))
        self.request = secrets.randbelow(5000)
        self.synced = None

    def call(self, method, params):
        self.request += 1
        body = json.dumps(dict(id=self.request, method=method, params=params),
                          separators=(",", ":")).encode() + b"\0"
        pad = PKCS7(128).padder()
        enc = self.cipher.encryptor()
        payload = enc.update(pad.update(body) + pad.finalize()) + enc.finalize()
        for attempt in range(2):
            try:
                with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as sock:
                    sock.connect(self.address)
                    sock.settimeout(2)
                    if attempt or self.synced is None or time.monotonic() - self.synced > 60:
                        sock.send(b"!1\x00\x20" + b"\xff" * 28)
                        hello = sock.recv(4096)
                        if len(hello) != 32 or hello[:2] != b"!1":
                            raise ValueError("Invalid miIO handshake")
                        self.did, self.stamp = struct.unpack_from(">II", hello, 8)
                        self.synced = time.monotonic()
                    stamp = self.stamp + 1 + int(time.monotonic() - self.synced)
                    header = struct.pack(">2sHIII", b"!1", 32 + len(payload), 0,
                                         self.did, stamp & 0xffffffff)
                    sock.send(header + md5(header + self.token + payload).digest() + payload)
                    deadline = time.monotonic() + 2.5
                    while time.monotonic() < deadline:
                        sock.settimeout(max(.001, deadline - time.monotonic()))
                        packet = sock.recv(8192)
                        if len(packet) <= 32 or packet[:2] != b"!1":
                            continue
                        checksum = md5(packet[:16] + self.token + packet[32:]).digest()
                        if not secrets.compare_digest(packet[16:32], checksum):
                            raise ValueError("Invalid reply checksum. Check bulb token.")
                        dec = self.cipher.decryptor()
                        data = dec.update(packet[32:]) + dec.finalize()
                        pad = PKCS7(128).unpadder()
                        raw = pad.update(data) + pad.finalize()
                        reply = json.loads(raw.split(b"\0")[0])
                        if int(reply["id"]) != self.request:
                            continue
                        if "error" in reply:
                            raise Rejected("Bulb rejected " + method)
                        return reply["result"]
                    raise TimeoutError
            except TimeoutError:
                if attempt:
                    raise TimeoutError("No response. Check Wi-Fi, IP and token.") from None

    def prop(self, name):
        service, prop = self.bulb["properties"][name]
        return dict(did=str(self.bulb.get("did") or self.did), siid=service, piid=prop)

    def read(self):
        if self.bulb.get("properties"):
            # The first handshake supplies the device ID for manually added lights.
            if not hasattr(self, "did") and not self.bulb.get("did"):
                self.call("miIO.info", [])
            names = list(self.bulb["properties"])
            result = self.call("get_properties", [self.prop(k) for k in names])
            values = {(p["siid"], p["piid"]): p["value"] for p in result
                      if p.get("code", 0) == 0 and "value" in p}
            state = {k: values.get(tuple(self.bulb["properties"][k])) for k in names}
        else:
            names = ["power", "bright", "ct", "rgb"]
            result = self.call("get_prop", names + ["color_mode"])
            state = dict(zip(names, result))
            if len(result) > 4:
                state["mode"] = str(result[4])
        if str(state.get("power")).lower() not in ("true", "false", "on", "off", "1", "0"):
            raise Rejected("Cannot read power")
        out = {"power": str(state["power"]).lower() in ("on", "true", "1")}
        for key in ("bright", "ct", "rgb"):
            if str(state.get(key)).isdigit():
                out[key] = int(state[key])
        self.colour_mode = state.get("mode") in ("1", "3")
        return out

    def write(self, key, value):
        if self.bulb.get("properties"):
            result = self.call("set_properties", [dict(self.prop(key), value=value)])
            if not result or result[0].get("code") != 0:
                raise Rejected("Property rejected")
        else:
            if key == "power":
                value = "on" if value else "off"
            method = "set_ct_abx" if key == "ct" else "set_" + key
            self.call(method, [value, "smooth", 300])


def connect(bulb):
    light = Light(bulb)
    try:
        state = light.read()
    except (Rejected, TimeoutError):
        if light.synced is None or bulb.get("properties"):
            raise
        from cloud import light_spec
        info = light.call("miIO.info", [])
        bulb["did"] = str(info.get("did") or bulb.get("did") or light.did)
        bulb["properties"] = light_spec(info.get("model") or bulb.get("model"), bulb.get("type"))
        state = light.read()
    return light, state
