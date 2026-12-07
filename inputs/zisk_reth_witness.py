#!/usr/bin/env python3
"""Extract the execution witness from a zisk-eth-client reth input (.bin) as debug_executionWitness JSON.
Layout: ZiskStdin frames (8-byte LE length, payload, pad to 8); frame 2 = bincode(standard, varint) of
ExecutionWitness { state, codes, keys, headers: Vec<Bytes> } (tries that order, checks it consumes the frame)."""
import json, sys
def frames(buf):
    o = 0
    while o + 8 <= len(buf):
        n = int.from_bytes(buf[o:o+8], "little"); yield buf[o+8:o+8+n]; o += 8 + n + (-n % 8)
def varint(b, o):
    x = b[o]
    if x < 251: return x, o + 1
    w = {251: 2, 252: 4, 253: 8, 254: 16}[x]; return int.from_bytes(b[o+1:o+1+w], "little"), o + 1 + w
def vec_bytes(b, o):
    n, o = varint(b, o); out = []
    for _ in range(n):
        l, o = varint(b, o); out.append("0x" + b[o:o+l].hex()); o += l
    return out, o
buf = open(sys.argv[1], "rb").read()
fs = list(frames(buf)); w = fs[1]
o = 0; fields = []
for _ in range(4):
    v, o = vec_bytes(w, o); fields.append(v)
assert o == len(w), (o, len(w))
names = sys.argv[2].split(",") if len(sys.argv) > 2 else ["state", "codes", "keys", "headers"]
print(json.dumps(dict(zip(names, fields))))
