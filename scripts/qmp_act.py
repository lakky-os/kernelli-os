#!/usr/bin/env python3
"""qmp_act.py — one-shot команды к живой QEMU через /tmp/qmp.sock.

  dump FILE            — screendump (ppm+png), печатает размер экрана
  key K1 K2 ...        — нажать комбинацию (qcode-имена: alt, t, ctrl, ...)
  type STR             — построчно отправить текст (для ввода в терминал)
  mouse X Y            — переместить курсор (координаты в пикселях гостя)
  click X Y [BTN]      — клик (left/right/middle)
  drag X1 Y1 X2 Y2     — перетащить: down в (X1,Y1), плавное движение, up в (X2,Y2)
  press BTN            — нажать кнопку мыши без отпускания (left/right)
  release BTN          — отпустить кнопку мыши
"""
import json, os, socket, sys, time

SOCK = "/tmp/qmp.sock"

def connect():
    s = socket.socket(socket.AF_UNIX)
    s.connect(SOCK)
    f = s.makefile("rwb")

    def readmsg():
        line = b""
        while True:
            c = f.read(1)
            if not c:
                return None
            line += c
            if line.endswith(b"\n"):
                return json.loads(line)

    def cmd(cid, **kw):
        kw["id"] = cid
        f.write((json.dumps(kw) + "\n").encode())
        f.flush()
        while True:
            m = readmsg()
            if m is None:
                raise RuntimeError("QMP closed")
            if m.get("id") == cid:
                if "error" in m:
                    raise RuntimeError(f"QMP error: {m['error']}")
                return m.get("return")

    readmsg()
    cmd(1, execute="qmp_capabilities")
    return f, readmsg, cmd

def main():
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        return
    act, rest = args[0], args[1:]
    f, readmsg, cmd = connect()
    cid = 100

    def events(evs, delay=0.0):
        cmd(cid, execute="input-send-event", arguments={"events": evs})
        if delay:
            time.sleep(delay)

    def abs_pt(x, y, W, H):
        return [{"type": "abs", "data": {"axis": "x", "value": int(x * 0x7FFF / W)}},
                {"type": "abs", "data": {"axis": "y", "value": int(y * 0x7FFF / H)}}]

    if act == "dump":
        path = rest[0]
        cmd(cid, execute="screendump", arguments={"filename": path})
        with open(path, "rb") as fp:
            hdr = fp.read(64)
        dims = hdr.split(b"\n")[1].split()
        print(f"dump: {path} {dims[0].decode()}x{dims[1].decode()}")
        try:
            from PIL import Image
            Image.open(path).save(path.replace(".ppm", ".png"))
        except Exception as e:
            print("png:", e)

    elif act == "key":
        keys = [{"type": "qcode", "data": k} for k in rest]
        cmd(cid, execute="send-key", arguments={"keys": keys})
        print("key:", rest)

    elif act in ("mouse", "click", "drag", "press", "release"):
        geom = os.environ.get("GUEST_RES", "1024x768")
        W, H = (int(v) for v in geom.split("x"))
        if act == "mouse":
            x, y = int(rest[0]), int(rest[1])
            events(abs_pt(x, y, W, H), 0.3)
            print(f"mouse -> ({x},{y})")
        elif act == "press":
            b = rest[0]
            events([{"type": "btn", "data": {"down": True, "button": b}}])
            print(f"press {b}")
        elif act == "release":
            b = rest[0]
            events([{"type": "btn", "data": {"down": False, "button": b}}])
            print(f"release {b}")
        elif act == "click":
            x, y = int(rest[0]), int(rest[1])
            b = rest[2] if len(rest) > 2 else "left"
            events(abs_pt(x, y, W, H), 0.4)
            events([{"type": "btn", "data": {"down": True, "button": b}}], 0.15)
            events([{"type": "btn", "data": {"down": False, "button": b}}], 0.2)
            print(f"click {b} -> ({x},{y})")
        elif act == "drag":
            x1, y1, x2, y2 = (int(v) for v in rest[:4])
            n = 14
            events(abs_pt(x1, y1, W, H), 0.4)
            events([{"type": "btn", "data": {"down": True, "button": "left"}}], 0.3)
            for i in range(1, n + 1):
                xi = x1 + (x2 - x1) * i // n
                yi = y1 + (y2 - y1) * i // n
                events(abs_pt(xi, yi, W, H), 0.12)
            events([{"type": "btn", "data": {"down": False, "button": "left"}}], 0.3)
            print(f"drag ({x1},{y1}) -> ({x2},{y2})")

    elif act == "type":
        shifted = {":": "semicolon", ">": "dot", "<": "dot", "?": "slash",
                   "(": "9", ")": "0", "!": "1", "@": "2", "#": "3", "~": "quoteleft",
                   "\"": "apostrophe"}
        for ch in rest[0]:
            kmap = {" ": "spc", "\n": "ret", "-": "minus", ".": "dot", "/": "slash",
                    "_": "shift", "=": "equal"}
            if ch == "_":
                ks = ["shift", "minus"]
            elif ch.isupper() and ch.isalpha():
                ks = ["shift", ch.lower()]
            elif ch in shifted:
                ks = ["shift", shifted[ch]]
            else:
                k = kmap.get(ch, ch if len(ch) == 1 else "spc")
                ks = [k]
            keys = [{"type": "qcode", "data": k} for k in ks]
            cmd(cid, execute="send-key", arguments={"keys": keys})
            time.sleep(0.06)
        print("typed:", rest[0][:40])

    else:
        print("неизвестное действие:", act)

if __name__ == "__main__":
    main()
