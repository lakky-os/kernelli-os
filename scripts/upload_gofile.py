#!/usr/bin/env python3
"""Загрузка icelive.zip на gofile.io — прямая ссылка для скачивания."""
import json, os, urllib.request

ZIP = "/home/z/my-project/download/icelive.zip"

def http(url, data=None, headers=None, files=None):
    req = urllib.request.Request(url, headers=headers or {})
    if files:
        boundary = "----KernelOSBoundary1234"
        body = b""
        for k, v in files.items():
            body += f"--{boundary}\r\n".encode()
            body += f'Content-Disposition: form-data; name="{k}"; filename="{os.path.basename(v)}"\r\n'.encode()
            body += b"Content-Type: application/octet-stream\r\n\r\n"
            with open(v, "rb") as f:
                body += f.read()
            body += b"\r\n"
        body += f"--{boundary}--\r\n".encode()
        req.data = body
        req.add_header("Content-Type", f"multipart/form-data; boundary={boundary}")
    elif data is not None:
        req.data = json.dumps(data).encode()
        req.add_header("Content-Type", "application/json")
    with urllib.request.urlopen(req, timeout=600) as r:
        return json.loads(r.read().decode())

srv = http("https://api.gofile.io/servers")
server = srv["data"]["servers"][0]["name"]
print("сервер:", server)
res = http(f"https://{server}.gofile.io/contents/uploadfile", files={"file": ZIP})
if res.get("status") == "ok":
    d = res["data"]
    print("Ссылка для скачивания:", d.get("downloadPage"))
    print("Прямая ссылка:", d.get("link"))
else:
    print("ОШИБКА:", res)
