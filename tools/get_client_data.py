#!/usr/bin/env python3
"""Download only the client files export_data.py needs (a few MB of dbc and map files).

Reads them straight out of the big wowgaming/client-data archive with HTTP range requests,
so the 1+ GB archive is never downloaded.   Usage: python tools/get_client_data.py --out client-data
"""
import argparse, io, os, urllib.request, zipfile

URL = "https://github.com/wowgaming/client-data/releases/download/v19/data.zip"
DBC = {"worldmaparea.dbc", "areatable.dbc", "itemextendedcost.dbc", "lock.dbc", "areatrigger.dbc"}
CONTINENTS = ("000", "001", "530", "571")      # map files are named <map><x><y>.map


class RemoteFile(io.RawIOBase):
    def __init__(self, url):
        head = urllib.request.urlopen(urllib.request.Request(url, headers={"Range": "bytes=0-0"}))
        self.url, self.size, self.pos = url, int(head.headers["Content-Range"].split("/")[1]), 0

    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos

    def seek(self, offset, whence=0):
        self.pos = offset if whence == 0 else self.pos + offset if whence == 1 else self.size + offset
        return self.pos

    def readinto(self, buf):
        if self.pos >= self.size:
            return 0
        end = min(self.pos + len(buf), self.size) - 1
        data = urllib.request.urlopen(urllib.request.Request(
            self.url, headers={"Range": f"bytes={self.pos}-{end}"})).read()
        buf[:len(data)] = data
        self.pos += len(data)
        return len(data)


ap = argparse.ArgumentParser()
ap.add_argument("--out", default="client-data")
out = ap.parse_args().out
archive = zipfile.ZipFile(io.BufferedReader(RemoteFile(URL), 1 << 20))
os.makedirs(f"{out}/dbc", exist_ok=True)
os.makedirs(f"{out}/maps", exist_ok=True)
count = 0
for name in archive.namelist():
    low = name.lower()
    base = low.split("/")[-1]
    if base in DBC:
        folder = "dbc"
    elif low.endswith(".map") and "maps/" in low and base[:3] in CONTINENTS:
        folder = "maps"
    else:
        continue
    with open(f"{out}/{folder}/{name.split('/')[-1]}", "wb") as f:
        f.write(archive.read(name))
    count += 1
print(f"Saved {count} files to {out}/")
