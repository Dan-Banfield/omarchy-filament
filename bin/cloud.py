"""One-time Xiaomi Home import. All browser and service cookies live in memory."""
import base64
import hashlib
import json
import secrets
import time
from http.cookiejar import CookieJar
from urllib.parse import urlencode, urlsplit
from urllib.request import build_opener, HTTPCookieProcessor, Request, urlopen

REGIONS = {"Europe / UK": "de", "United States": "us", "Singapore": "sg",
           "India": "i2", "Russia": "ru", "Mainland China": "cn"}


def account_url(url):
    target = urlsplit(url)
    if target.scheme != "https" or not (target.hostname or "").endswith(".xiaomi.com"):
        raise ValueError("Unexpected Xiaomi login address")
    return url


def sign_in(display):
    session = build_opener(HTTPCookieProcessor(CookieJar()))
    params = dict(_qrsize=480, qs="%3Fsid%3Dxiaomiio%26_json%3Dtrue",
                  callback="https://sts.api.io.mi.com/sts", _hasLogo="false",
                  sid="xiaomiio", serviceParam="", _locale="en_GB", _dc=int(time.time()*1000))
    url = "https://account.xiaomi.com/longPolling/loginUrl?" + urlencode(params)
    with session.open(url, timeout=15) as response:
        ticket = json.loads(read(response).removeprefix(b"&&&START&&&"))
    with session.open(account_url(ticket["qr"]), timeout=15) as response:
        image = read(response, 256000)
    if not image.startswith(b"\x89PNG"):
        raise ValueError("Xiaomi did not return a QR code")
    display(image, account_url(ticket["loginUrl"]))
    deadline = time.monotonic() + min(int(ticket["timeout"]), 300)
    while time.monotonic() < deadline:
        try:
            with session.open(account_url(ticket["lp"]), timeout=35) as response:
                login = json.loads(read(response).removeprefix(b"&&&START&&&"))
            if login.get("ssecurity") and login.get("location"):
                return login
            break
        except TimeoutError:
            continue
    raise ValueError("QR sign-in expired or declined. Request a new code.")


def read(response, limit=8_000_000):
    data = response.read(limit + 1)
    if len(data) > limit:
        raise ValueError("Response too large")
    return data


def b64(data):
    return base64.b64encode(data).decode()


def crypt(key, data):
    from cryptography.hazmat.decrepit.ciphers.algorithms import ARC4
    from cryptography.hazmat.primitives.ciphers import Cipher
    stream = Cipher(ARC4(key), None).encryptor()
    stream.update(bytes(1024))
    return stream.update(data) + stream.finalize()


def devices(region, login):
    if region not in REGIONS.values():
        raise ValueError("Unknown region")
    jar = CookieJar()
    session = build_opener(HTTPCookieProcessor(jar))
    location = login.get("location", "")
    target = urlsplit(location)
    if target.scheme != "https" or target.hostname != "sts.api.io.mi.com":
        raise ValueError("Xiaomi did not authorise Home access. Try signing in again.")
    with session.open(location, timeout=15) as response:
        read(response)
    token = next((c.value for c in jar if c.name == "serviceToken"), None)
    if not token:
        raise ValueError("Xiaomi did not return a service token")
    nonce = secrets.token_bytes(8) + (int(time.time()) // 60).to_bytes(4, "big")
    key = hashlib.sha256(base64.b64decode(login["ssecurity"]) + nonce).digest()
    path = "/home/device_list"
    params = {"data": '{"getVirtualModel":true,"getHuamiDevices":1,"get_split_device":false,"support_smart_home":true}'}

    def signature():
        fields = ["POST", path, *(f"{k}={v}" for k, v in params.items()), b64(key)]
        return b64(hashlib.sha1("&".join(fields).encode()).digest())

    params["rc4_hash__"] = signature()
    params = {k: b64(crypt(key, v.encode())) for k, v in params.items()}
    params.update(signature=signature(), ssecurity=login["ssecurity"], _nonce=b64(nonce))
    prefix = "" if region == "cn" else region + "."
    request = Request(f"https://{prefix}api.io.mi.com/app{path}", urlencode(params).encode(),
                      headers={"x-xiaomi-protocal-flag-cli": "PROTOCAL-HTTP2",
                               "MIOT-ENCRYPT-ALGORITHM": "ENCRYPT-RC4",
                               "User-Agent": "Android-7.1.1 APP/xiaomi.smarthome APPV/62830"})
    request.add_unredirected_header("Cookie", f"userId={login['userId']}; serviceToken={token}; yetAnotherServiceToken={token}")
    with urlopen(request, timeout=15) as response:
        body = read(response).strip()
    data = json.loads(body if body.startswith(b"{") else crypt(key, base64.b64decode(body)))
    if data.get("code") != 0:
        raise ValueError("Xiaomi device list request failed")
    return data["result"]["list"][:500]


def light_spec(model, urn):
    base = "https://miot-spec.org/miot-spec-v2/"
    if not urn:
        with urlopen(base + "instances?status=released", timeout=15) as response:
            entries = json.loads(read(response, 32_000_000))["instances"]
        matches = [e for e in entries if e["model"] == model]
        if not matches:
            raise ValueError("No MIoT definition for this model")
        urn = max(matches, key=lambda e: int(e.get("version", 0)))["type"]
    with urlopen(base + "instance?" + urlencode({"type": urn}), timeout=15) as response:
        spec = json.loads(read(response))
    names = {"on": "power", "brightness": "bright", "color-temperature": "ct", "color": "rgb"}
    for service in spec["services"]:
        if ":service:light:" not in service["type"]:
            continue
        props = {}
        for prop in service["properties"]:
            name = names.get(prop["type"].split(":")[3])
            if name and "write" in prop.get("access", []):
                props[name] = [int(service["iid"]), int(prop["iid"])]
        if "power" in props:
            return props
    raise ValueError("No controllable MIoT light service")
