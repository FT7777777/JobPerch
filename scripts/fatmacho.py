#!/usr/bin/env python3
"""Join an amd64 and an arm64 macOS binary into one universal binary (like `lipo -create`)."""
import struct, sys
CPU = {"amd64": (0x01000007, 3), "arm64": (0x0100000C, 0)}
out, amd, arm = sys.argv[1], sys.argv[2], sys.argv[3]
slices, datas, off = [], [], 0x4000
for arch, path in (("amd64", amd), ("arm64", arm)):
    d = open(path, "rb").read()
    off = (off + 0x3FFF) & ~0x3FFF
    slices.append((CPU[arch][0], CPU[arch][1], off, len(d), 14)); datas.append((off, d)); off += len(d)
hdr = struct.pack(">II", 0xCAFEBABE, len(slices)) + b"".join(struct.pack(">iiIII", *s) for s in slices)
buf = bytearray(off); buf[:len(hdr)] = hdr
for o, d in datas: buf[o:o + len(d)] = d
open(out, "wb").write(bytes(buf))
