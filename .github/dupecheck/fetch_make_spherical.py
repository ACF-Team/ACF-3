"""Unpacks the Make Spherical addon, which is only on the Workshop, into the folder given as the argument."""
import io
import lzma
import pathlib
import struct
import sys
import urllib.request

URL = "https://cdn.steamusercontent.com/ugc/577859993205492430/F45BE2FB4A1C33793647B61AED0DEEC1A4842209/"

# Steam appends a few bytes after the compressed data, which the decompressor leaves unused
packed = urllib.request.urlopen(URL, timeout=60).read()
gma = io.BytesIO(lzma.LZMADecompressor(lzma.FORMAT_ALONE).decompress(packed))


def unpack(layout):
    return struct.unpack(layout, gma.read(struct.calcsize(layout)))[0]


def string():
    return b"".join(iter(lambda: gma.read(1), b"\0")).decode()


assert gma.read(4) == b"GMAD", "not a GMA file"
version = unpack("<b")
gma.read(16)  # Author's SteamID and the upload time
if version > 1:
    while string():
        pass
for _ in range(3):  # Name, description, author
    string()
unpack("<i")  # Addon version

files = []
while unpack("<I"):
    name, size = string(), unpack("<q")
    unpack("<I")  # CRC
    files.append((name, size))

root = pathlib.Path(sys.argv[1]).resolve()
for name, size in files:
    path = (root / name).resolve()
    assert path.is_relative_to(root), f"unsafe path: {name}"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(gma.read(size))
    print(name)
