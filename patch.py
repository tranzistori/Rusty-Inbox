import hashlib, sys, zlib, re
from pathlib import Path

EXPECTED = 'e9a72a4713199e319958d850123122ef59724534f42492dfa2fc3eca4e9c7481'
OLD = b'backend.file_info_json(String(url))'
NEW = br'backend.file_info_json(String(url).replace(/^file:\/\/\/([A-Za-z]:\/)/, "$1"))'

def rewrite_resource(b, off, transform):
    length = int.from_bytes(b[off-8:off-4], 'big')
    expected = int.from_bytes(b[off-4:off], 'big')
    raw = zlib.decompress(b[off:off+length-4])
    assert len(raw) == expected
    modified = transform(raw)
    # Remove standalone QML comments to fit within the existing resource slot.
    modified = re.sub(rb'(?m)^[ \t]*//[^\r\n]*', b'', modified)
    compressed = zlib.compress(modified, 9)
    assert len(compressed) <= length - 4, (len(compressed), length-4)
    b[off-8:off-4] = (len(compressed)+4).to_bytes(4, 'big')
    b[off-4:off] = len(modified).to_bytes(4, 'big')
    b[off:off+length-4] = compressed + bytes(length-4-len(compressed))
    assert zlib.decompress(b[off:off+len(compressed)]) == modified
    print('resource', hex(off), 'slot', length-4, 'compressed', len(compressed), 'plain', len(modified))

def composer(s):
    assert s.count(OLD)==1
    return s.replace(OLD,NEW)

source, destination = map(Path,sys.argv[1:3])
b=bytearray(source.read_bytes())
assert hashlib.sha256(b).hexdigest() == EXPECTED, 'unexpected executable: refusing to patch'
rewrite_resource(b,0xbecdf0,composer)
destination.write_bytes(b)
print('sha256',hashlib.sha256(b).hexdigest())
