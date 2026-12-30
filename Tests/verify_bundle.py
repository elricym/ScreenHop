"""Check a universal ad-hoc bundle's CodeDirectories. No certificate trust checks."""
import hashlib
import plistlib
import struct
import sys
from pathlib import Path

root = Path(sys.argv[1]) / "Contents"
info = (root / "Info.plist").read_bytes()
plist = plistlib.loads(info)
resources = (root / "_CodeSignature/CodeResources").read_bytes()
for path, slot in plistlib.loads(resources)["files2"].items():
    assert hashlib.sha256((root / path).read_bytes()).digest() == slot["hash2"]
data = (root / "MacOS" / plist["CFBundleExecutable"]).read_bytes()
assert struct.unpack_from(">II", data) == (0xCAFEBABE, 2)
archs = {0x1000007: "Intel", 0x100000C: "Apple Silicon"}
for index in range(2):
    cpu, _, start, size, align = struct.unpack_from(">5I", data, 8 + index * 20)
    name = archs.pop(cpu)
    assert start % (1 << align) == 0
    binary = data[start:start + size]
    magic, cputype, _, kind, ncmds = struct.unpack_from("<5I", binary)
    assert (magic, cputype, kind) == (0xFEEDFACF, cpu, 2)
    offset = 32
    sig = None
    version = None
    for _ in range(ncmds):
        cmd, length, loc, n = struct.unpack_from("<4I", binary, offset)
        if cmd == 0x1D:
            assert loc + n == size
            sig = binary[loc:loc + n]
        if cmd == 0x32:
            version = n
        offset += length
    assert version == 14 << 16
    magic, total, count = struct.unpack_from(">3I", sig)
    assert magic == 0xFADE0CC0 and total <= len(sig)
    blobs = {}
    for i in range(count):
        slot, pos = struct.unpack_from(">2I", sig, 12 + 8*i)
        length, = struct.unpack_from(">I", sig, pos+4)
        blobs[slot] = sig[pos:pos+length]
    cd = blobs[0]
    magic, _, _, flags, base, ident, special, pages, limit, width, alg, _, shift = struct.unpack_from(">9I4B", cd)
    assert magic == 0xFADE0C02 and flags & 2 and width == 32 and alg == 2
    assert cd[ident:].split(b"\x00")[0].decode() == plist["CFBundleIdentifier"]
    assert special == 3 and limit == size-len(sig)
    page = 1 << shift
    assert pages == (limit + page - 1) // page
    for number, content in [(-1, info), (-2, blobs[2]), (-3, resources)] + [
        (i, binary[i*page:min(limit, (i+1)*page)]) for i in range(pages)
    ]:
        p = base + width * number
        assert hashlib.sha256(content).digest() == cd[p:p+width], (name, number)
    print(f"PASS: {name}, macOS 14, ad-hoc integrity ({pages} pages and {special} metadata slots)")
