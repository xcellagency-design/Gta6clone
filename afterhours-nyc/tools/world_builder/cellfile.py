"""AHC1 cell container.

  bytes 0-3   magic "AHC1"
  bytes 4-7   uint32 LE header length
  header      UTF-8 JSON: raw_size, meshes, props, collision (byte offsets into payload)
  payload     one zstd frame; all arrays little-endian float32 / int32

Arrays are stored in exactly the layout Godot's PackedByteArray.to_*_array()
expects, so the loader does no per-element work in script.
"""
import json, struct
import numpy as np, zstandard

class CellWriter:
    def __init__(self, cx, cz, size):
        self.h = {"v": 1, "cx": cx, "cz": cz, "size": size, "meshes": [], "props": {}, "collision": {}, "tris": 0}
        self.buf = bytearray()
    def _put(self, a, dt):
        off = len(self.buf); self.buf += np.ascontiguousarray(a, dtype=dt).tobytes(); return off
    def mesh(self, name, pos, nrm, idx, uv=None, uv2=None, col=None, lines=False):
        if len(pos) == 0 or len(idx) == 0: return
        m = {"n": name, "vc": len(pos), "ic": int(np.size(idx)), "p": self._put(pos, "<f4"), "i": self._put(idx, "<i4")}
        if nrm is not None: m["nr"] = self._put(nrm, "<f4")
        if uv is not None: m["uv"] = self._put(uv, "<f4")
        if uv2 is not None: m["u2"] = self._put(uv2, "<f4")
        if col is not None: m["c"] = self._put(col, "<f4")
        if lines: m["lines"] = 1
        else: self.h["tris"] += int(np.size(idx)) // 3
        self.h["meshes"].append(m)
    def collision(self, surface, tris):
        if len(tris): self.h["collision"][surface] = {"o": self._put(tris, "<f4"), "vc": int(np.size(tris)) // 3}
    def props(self, kind, rows):
        """rows: (x, y, z, yaw, scale, variant) per instance"""
        if len(rows): self.h["props"][kind] = {"o": self._put(np.asarray(rows, dtype=np.float32).reshape(-1, 6), "<f4"), "c": len(rows)}
    def save(self, path):
        self.h["raw_size"] = len(self.buf); h = json.dumps(self.h, separators=(",", ":")).encode()
        z = zstandard.ZstdCompressor(level=15).compress(bytes(self.buf))
        path.write_bytes(b"AHC1" + struct.pack("<I", len(h)) + h + z); return len(z) + len(h) + 8

def read(path):
    b = path.read_bytes(); assert b[:4] == b"AHC1", path
    n = struct.unpack("<I", b[4:8])[0]; h = json.loads(b[8:8 + n])
    return h, zstandard.ZstdDecompressor().decompress(b[8 + n:], max_output_size=max(1, h["raw_size"]))
