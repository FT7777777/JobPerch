#!/usr/bin/env python3
"""
Build a compressed macOS disk image (.dmg) without a Mac.

The image holds an ISO 9660 file system with Rock Ridge extensions (real names,
Unix permissions and symlinks, which macOS reads), wrapped in Apple's UDIF
container with zlib-compressed chunks ("UDZO", the usual .dmg format).

Usage: mkdmg.py OUT.dmg "Volume Name" SOURCE_FOLDER
Everything in SOURCE_FOLDER (files, folders, symlinks, permissions) goes on the disk.
"""
import base64, os, plistlib, stat, struct, sys, time, uuid, zlib

SECTOR = 2048

# ---------------------------------------------------------------- ISO 9660 ----

def both16(v): return struct.pack("<H", v) + struct.pack(">H", v)
def both32(v): return struct.pack("<I", v) + struct.pack(">I", v)

def dir_date(t):
    tm = time.gmtime(t)
    return bytes([tm.tm_year - 1900, tm.tm_mon, tm.tm_mday, tm.tm_hour, tm.tm_min, tm.tm_sec, 0])

def vol_date(t):
    return time.strftime("%Y%m%d%H%M%S", time.gmtime(t)).encode() + b"00" + b"\x00"

class Node:
    def __init__(self, path, name, parent):
        self.path, self.name, self.parent = path, name, parent
        st = os.lstat(path) if path else None
        self.st = st
        self.is_dir = path is None or stat.S_ISDIR(st.st_mode)
        self.is_link = st is not None and stat.S_ISLNK(st.st_mode)
        self.children = []
        self.lba = 0
        self.size = 0
        self.iso_name = b""
        self.dir_num = 0

def rr_entries(node, is_self=False, is_root_self=False, ce=None):
    """System-use area for a directory record (Rock Ridge)."""
    out = b""
    if is_root_self:
        out += b"SP" + bytes([7, 1, 0xBE, 0xEF, 0])
    if node.is_link:
        mode = 0o120755
    elif node.is_dir:
        mode = 0o040755
    else:
        mode = 0o100755 if (node.st.st_mode & 0o111) else 0o100644
    nlink = 2 + sum(1 for c in node.children if c.is_dir) if node.is_dir else 1
    out += b"PX" + bytes([36, 1]) + both32(mode) + both32(nlink) + both32(0) + both32(0)
    t = node.st.st_mtime if node.st else time.time()
    out += b"TF" + bytes([5 + 14, 1, 0x06]) + dir_date(t) + dir_date(t)
    if not is_self and node.name is not None:
        nm = node.name.encode("utf-8")
        out += b"NM" + bytes([5 + len(nm), 1, 0]) + nm
    if node.is_link:
        target = os.readlink(node.path)
        comps = b""
        parts = target.split("/")
        if target.startswith("/"):
            comps += bytes([0x08, 0])
            parts = parts[1:]
        for p in parts:
            if p == "":
                continue
            if p == ".":
                comps += bytes([0x02, 0])
            elif p == "..":
                comps += bytes([0x04, 0])
            else:
                b = p.encode()
                comps += bytes([0, len(b)]) + b
        out += b"SL" + bytes([5 + len(comps), 1, 0]) + comps
    if ce is not None:
        lba, length = ce
        out += b"CE" + bytes([28, 1]) + both32(lba) + both32(0) + both32(length)
    return out

ER = (b"ER" + bytes([8 + 10 + 84 + 135, 1, 10, 84, 135, 1]) + b"RRIP_1991A"
      + b"THE ROCK RIDGE INTERCHANGE PROTOCOL PROVIDES SUPPORT FOR POSIX FILE SYSTEM SEMANTICS"
      + b"PLEASE CONTACT DISC PUBLISHER FOR SPECIFICATION SOURCE.  SEE PUBLISHER IDENTIFIER IN PRIMARY VOLUME DESCRIPTOR FOR CONTACT INFORMATION.")

def dir_record(node, name_bytes, extent, size, sysuse):
    flags = 2 if node.is_dir and not node.is_link else 0
    t = node.st.st_mtime if node.st else time.time()
    rec = (bytes([0, 0]) + both32(extent) + both32(size) + dir_date(t) + bytes([flags, 0, 0])
           + both16(1) + bytes([len(name_bytes)]) + name_bytes)
    if len(name_bytes) % 2 == 0:
        rec += b"\x00"
    rec += sysuse
    if len(rec) % 2:
        rec += b"\x00"
    assert len(rec) <= 255, "directory record too long"
    return bytes([len(rec)]) + rec[1:]

def build_iso(src, volname):
    root = Node(None, None, None)
    root.st = os.stat(src)
    def walk(node, path):
        for name in sorted(os.listdir(path)):
            if name == ".DS_Store":
                continue
            child = Node(os.path.join(path, name), name, node)
            node.children.append(child)
            if child.is_dir and not child.is_link:
                walk(child, child.path)
    walk(root, src)

    # ISO names: short unique uppercase names; Rock Ridge NM carries the real name.
    dirs = []
    queue = [root]
    while queue:  # breadth-first: required order for the path table
        d = queue.pop(0)
        dirs.append(d)
        for i, c in enumerate(d.children):
            if c.is_dir and not c.is_link:
                c.iso_name = b"D%05d" % i
                queue.append(c)
            else:
                c.iso_name = b"F%05d.;1" % i
    for n, d in enumerate(dirs, 1):
        d.dir_num = n

    # Layout: 16 system sectors, PVD, terminator, 4 path-table sectors, CE sector, then directories, then files.
    lba = 16 + 2
    pt_l, pt_m = lba, lba + 1
    lba += 2
    ce_lba = lba
    lba += 1

    def records_for(d):
        recs = []
        self_su = rr_entries(d, is_self=True, is_root_self=(d is root), ce=(ce_lba, len(ER)) if d is root else None)
        recs.append(("self", d, self_su))
        parent = d.parent or d
        recs.append(("parent", parent, rr_entries(parent, is_self=True)))
        for c in d.children:
            recs.append(("child", c, rr_entries(c)))
        return recs

    def dir_size(d):
        used, total = 0, 0
        for kind, n, su in records_for(d):
            name = b"\x00" if kind == "self" else b"\x01" if kind == "parent" else n.iso_name
            ln = len(dir_record(n, name, 0, 0, su))
            if used + ln > SECTOR:
                total += SECTOR
                used = 0
            used += ln
        return total + SECTOR

    for d in dirs:
        d.size = dir_size(d)
        d.lba = lba
        lba += d.size // SECTOR
    files = []
    def collect(d):
        for c in d.children:
            if c.is_dir and not c.is_link:
                collect(c)
            elif not c.is_link:
                c.size = c.st.st_size
                c.lba = lba_box[0]
                lba_box[0] += max(1, (c.size + SECTOR - 1) // SECTOR)
                files.append(c)
    lba_box = [lba]
    for d in dirs:
        for c in d.children:
            if not (c.is_dir and not c.is_link) and not c.is_link:
                c.size = c.st.st_size
                c.lba = lba_box[0]
                lba_box[0] += max(1, (c.size + SECTOR - 1) // SECTOR)
                files.append(c)
    total_sectors = lba_box[0]

    img = bytearray(total_sectors * SECTOR)
    def put(at_lba, data):
        img[at_lba * SECTOR: at_lba * SECTOR + len(data)] = data

    # Directories
    for d in dirs:
        buf, cur = bytearray(), bytearray()
        for kind, n, su in records_for(d):
            if kind == "self":
                rec = dir_record(d, b"\x00", d.lba, d.size, su)
            elif kind == "parent":
                rec = dir_record(n, b"\x01", n.lba, n.size, su)
            else:
                rec = dir_record(n, n.iso_name, n.lba if not n.is_link else 0, n.size if not n.is_link else 0, su)
            if len(cur) + len(rec) > SECTOR:
                buf += cur + bytes(SECTOR - len(cur))
                cur = bytearray()
            cur += rec
        buf += cur + bytes(SECTOR - len(cur))
        put(d.lba, buf)
    put(ce_lba, ER)

    # Files
    for f in files:
        with open(f.path, "rb") as fh:
            put(f.lba, fh.read())

    # Path tables
    pl, pm = bytearray(), bytearray()
    for d in dirs:
        name = b"\x00" if d is root else d.iso_name
        parent = (d.parent or d).dir_num
        pad = b"\x00" if len(name) % 2 else b""
        pl += bytes([len(name), 0]) + struct.pack("<I", d.lba) + struct.pack("<H", parent) + name + pad
        pm += bytes([len(name), 0]) + struct.pack(">I", d.lba) + struct.pack(">H", parent) + name + pad
    assert len(pl) <= SECTOR
    put(pt_l, pl)
    put(pt_m, pm)

    # Primary volume descriptor
    now = time.time()
    vid = "".join(ch if ch.isalnum() else "_" for ch in volname.upper())[:32].encode()
    root_rec = dir_record(root, b"\x00", root.lba, root.size, b"")
    pvd = bytearray(SECTOR)
    pvd[0:8] = b"\x01CD001\x01\x00"
    pvd[8:40] = b"MACOS".ljust(32)
    pvd[40:72] = vid.ljust(32)
    pvd[80:88] = both32(total_sectors)
    pvd[120:124] = both16(1)
    pvd[124:128] = both16(1)
    pvd[128:132] = both16(SECTOR)
    pvd[132:140] = both32(len(pl))
    pvd[140:144] = struct.pack("<I", pt_l)
    pvd[148:152] = struct.pack(">I", pt_m)
    pvd[156:156 + 34] = root_rec[:34]
    pvd[190:318] = vid.ljust(128)
    pvd[318:446] = b"WFH SCOUT".ljust(128)
    pvd[446:574] = b"WFH SCOUT".ljust(128)
    pvd[574:702] = b"MKDMG.PY".ljust(128)
    pvd[702:739] = b" " * 37
    pvd[739:776] = b" " * 37
    pvd[776:813] = b" " * 37
    pvd[813:830] = vol_date(now)
    pvd[830:847] = vol_date(now)
    pvd[847:864] = b"0" * 16 + b"\x00"
    pvd[864:881] = b"0" * 16 + b"\x00"
    pvd[881] = 1
    put(16, pvd)
    term = bytearray(SECTOR)
    term[0:7] = b"\xffCD001\x01"
    put(17, term)
    return bytes(img)

# ---------------------------------------------------------------- UDIF -------

CHUNK_SECTORS = 2048  # 512-byte sectors per chunk (1 MB)

def crc_checksum(crc):
    return struct.pack(">II", 2, 32) + struct.pack(">I", crc) + bytes(124)

def build_udif(raw):
    assert len(raw) % 512 == 0
    sectors = len(raw) // 512
    fork = bytearray()
    chunks = []
    for start in range(0, sectors, CHUNK_SECTORS):
        n = min(CHUNK_SECTORS, sectors - start)
        piece = raw[start * 512:(start + n) * 512]
        if piece.count(0) == len(piece):
            chunks.append((0x00000000, start, n, len(fork), 0))  # all zero
            continue
        comp = zlib.compress(piece, 9)
        chunks.append((0x80000005, start, n, len(fork), len(comp)))
        fork += comp
    chunks.append((0xFFFFFFFF, sectors, 0, len(fork), 0))
    blk_crc = zlib.crc32(raw) & 0xFFFFFFFF
    mish = (b"mish" + struct.pack(">IQQQII", 1, 0, sectors, 0, 0x208, 0) + bytes(24)
            + crc_checksum(blk_crc) + struct.pack(">I", len(chunks)))
    for typ, sec, cnt, off, ln in chunks:
        mish += struct.pack(">IIQQQQ", typ, 0, sec, cnt, off, ln)
    plist = plistlib.dumps({"resource-fork": {"blkx": [{
        "Attributes": "0x0050", "CFName": "whole disk (Apple_ISO : 0)", "Data": bytes(mish),
        "ID": "-1", "Name": "whole disk (Apple_ISO : 0)"}]}})
    data_crc = zlib.crc32(bytes(fork)) & 0xFFFFFFFF
    master_crc = zlib.crc32(struct.pack(">I", blk_crc)) & 0xFFFFFFFF
    xml_off = len(fork)
    koly = (b"koly" + struct.pack(">III", 4, 512, 1) + struct.pack(">QQQQQ", 0, 0, len(fork), 0, 0)
            + struct.pack(">II", 1, 1) + uuid.uuid4().bytes + crc_checksum(data_crc)
            + struct.pack(">QQ", xml_off, len(plist)) + bytes(120) + crc_checksum(master_crc)
            + struct.pack(">I", 1) + struct.pack(">Q", sectors) + bytes(12))
    assert len(koly) == 512, len(koly)
    return bytes(fork) + plist + koly

def main():
    out, volname, src = sys.argv[1], sys.argv[2], sys.argv[3]
    iso = build_iso(src, volname)
    with open(out, "wb") as f:
        f.write(build_udif(iso))
    if os.environ.get("MKDMG_ISO"):
        with open(os.environ["MKDMG_ISO"], "wb") as f:
            f.write(iso)

if __name__ == "__main__":
    main()
