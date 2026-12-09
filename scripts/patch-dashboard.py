#!/usr/bin/env python3
"""Make dashboard/app.py readable on Alpine, where systemctl and hostname -I do not exist.

Idempotent. Matches the strings in NOEMA RNSGate FULL 1.2.2 and 1.2.3.
"""
import pathlib
import sys

path = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "/root/NOEMA-RNSGate-FULL/dashboard/app.py")
text = path.read_text()
changed = 0

svc_old = '''@app.route("/api/services")
def svc_list():
    return jsonify([
        {"name": s, "status": sh(f"systemctl is-active {s}")[0], "enabled": sh(f"systemctl is-enabled {s}")[0]}
        for s in SERVICES
    ])
'''
svc_new = '''def _svc_state(name):
    if not (os.path.isfile("/bin/systemctl") or os.path.isfile("/usr/bin/systemctl")):
        if name == "dashboard":
            return "active", "n/a"
        probe = {
            "noema_lxmf_bridge": "noema_lxmf_bridge.py",
            "i2pd": "i2pd",
            "nomadnet": "nomadnet",
            "noema-voice": "noema-voice-server",
            "rbrowser": "rBrowser.py",
            "wardrive_bot": "wardrive_bot.py",
            "wardrive_map": "map_server.py",
            "noema-radio": "radio_lxst.py",
        }.get(name)
        if not probe:
            return "inactive", "n/a"
        out, _ = sh("ps")
        return ("active" if probe in out else "inactive"), "n/a"
    st = sh(f"systemctl is-active {name} 2>/dev/null")[0].splitlines()
    en = sh(f"systemctl is-enabled {name} 2>/dev/null")[0].splitlines()
    st = st[0].strip() if st else "inactive"
    en = en[0].strip() if en else "n/a"
    if st not in ("active", "inactive", "failed", "activating", "deactivating"):
        st = "inactive"
    return st, en

@app.route("/api/services")
def svc_list():
    rows = []
    for s in SERVICES:
        st, en = _svc_state(s)
        rows.append({"name": s, "status": st, "enabled": en})
    return jsonify(rows)
'''

ip_old = '''    ip,_   = sh("hostname -I | awk '{print $1}'")
'''
ip_new = '''    ip = ""
    try:
        import socket as _sk
        _s = _sk.socket(_sk.AF_INET, _sk.SOCK_DGRAM)
        _s.connect(("10.255.255.255", 1))
        ip = _s.getsockname()[0]
        _s.close()
    except Exception:
        ip = ""
'''

i2p_old = '''def _i2p_running():
    out, _ = sh("systemctl is-active i2pd 2>/dev/null || echo inactive")
    return out.strip() == "active"
'''
i2p_new = '''def _i2p_running():
    if os.path.isfile("/bin/systemctl") or os.path.isfile("/usr/bin/systemctl"):
        out, _ = sh("systemctl is-active i2pd 2>/dev/null || echo inactive")
        return out.strip() == "active"
    out, _ = sh("ps")
    return "i2pd" in out
'''

nomad_old = '''def nomadnet_status():
    running, _ = sh("systemctl is-active nomadnet 2>/dev/null")
'''
nomad_new = '''def nomadnet_status():
    if os.path.isfile("/bin/systemctl") or os.path.isfile("/usr/bin/systemctl"):
        running, _ = sh("systemctl is-active nomadnet 2>/dev/null")
    else:
        _ps, _ = sh("ps")
        running = "active" if "nomadnet" in _ps else "inactive"
'''

# `free` column "used" counts cache. On a 3.5 GB phone that painted 96% while
# about 1.1 GB was still available. HomeDroid's own plaque uses MemAvailable.
ram_old = '''    mem,_  = sh("LC_ALL=C free -m | awk '/^Mem:/{print $2,$3}'")
'''
ram_new = '''    mem = ""
    try:
        _mi = {}
        for _line in open("/proc/meminfo"):
            _k, _v = _line.split(":", 1)
            _mi[_k] = int(_v.split()[0])
        _tot = _mi["MemTotal"] // 1024
        _avail = _mi.get("MemAvailable", _mi.get("MemFree", 0)) // 1024
        mem = f"{_tot} {_tot - _avail}"
    except Exception:
        mem = ""
'''

for old, new, name in (
    (svc_old, svc_new, "services"),
    (ip_old, ip_new, "ip"),
    (i2p_old, i2p_new, "i2p"),
    (nomad_old, nomad_new, "nomadnet"),
    (ram_old, ram_new, "ram"),
):
    if old in text:
        text = text.replace(old, new, 1)
        changed += 1
        print("patched", name)
    elif new in text:
        print("already", name)
    else:
        raise SystemExit(f"pattern missing: {name}")

if changed:
    path.write_text(text)
print("ok", path)
