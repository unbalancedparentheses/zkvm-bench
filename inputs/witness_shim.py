#!/usr/bin/env python3
"""A local JSON-RPC endpoint that serves `debug_executionWitness` from ethrex-replay caches.

Free public RPCs do not expose `debug_executionWitness`. ethrex-replay builds the same witness
(its cache's `witness` field is the RPC format: state, keys, codes, headers) from `eth_getProof`.
This shim answers `debug_executionWitness` / `debug_executionWitnessByBlockHash` from those
caches, and forwards every other call to an upstream RPC. For a block it has no cache for it answers
"Method not found", the one error ethrex-replay treats as "fall back to eth_getProof"; so ethrex-replay
itself also runs through the shim (the free RPCs answer with other messages, which it does not accept). Pointing ZisK's input-gen and Pico's
rsp at it gives every prover the same witness bytes.

    witness_shim.py --caches DIR --upstream URL [--port 8545]

DIR holds ethrex-replay cache files (cache_<network>_<block>.json, one block each).
"""

import argparse
import json
import random
import threading
import time
import urllib.error
import re
import sys
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path


def load_caches(root):
    by_number, by_hash = {}, {}
    for path in sorted(Path(root).glob("*.json")):
        m = re.search(r"_(\d+)\.json$", path.name)
        if not m:
            continue
        number = int(m.group(1))
        by_number[number] = path
    return by_number, by_hash


class Shim(BaseHTTPRequestHandler):
    caches = {}
    upstreams = []
    turn = 0
    lock = threading.Lock()
    witness_cache = {}

    def log_message(self, fmt, *args):
        sys.stderr.write("shim: " + fmt % args + "\n")

    def witness(self, number):
        if number not in self.witness_cache:
            path = self.caches.get(number)
            if path is None:  # fetched after start: rescan
                Shim.caches, _ = load_caches(Shim.cache_dir)
                path = self.caches.get(number)
            if path is None:
                return None
            self.witness_cache[number] = json.loads(path.read_text())["witness"]
        return self.witness_cache[number]

    def forward(self, body):
        # Free tiers rate-limit (429) and hiccup (5xx): rotate over the upstreams, back off and retry.
        # A JSON-RPC error that looks like a rate limit or a pruned/too-old state also moves to the next one.
        delay = 0.5
        for attempt in range(12):
            with Shim.lock:
                Shim.turn += 1
                url = self.upstreams[Shim.turn % len(self.upstreams)]
            req = urllib.request.Request(
                url, data=body, headers={"content-type": "application/json", "user-agent": "curl/8.5.0"}
            )
            try:
                with urllib.request.urlopen(req, timeout=120) as r:
                    data = r.read()
                low = data[:400].lower()
                if b'"error"' in low and any(k in low for k in (b"rate", b"limit", b"window", b"missing trie", b"not available", b"pruned", b"upgrade")):
                    if attempt == 11:
                        return data
                else:
                    return data
            except urllib.error.HTTPError as e:
                if e.code != 429 and e.code < 500 or attempt == 11:
                    raise
            except (urllib.error.URLError, TimeoutError):
                if attempt == 11:
                    raise
            time.sleep(delay + random.random() * delay)
            delay = min(delay * 2, 8)

    def answer(self, call):
        method, params = call.get("method"), call.get("params") or []
        if method == "debug_executionWitness":
            tag = params[0]
            number = int(tag, 16) if isinstance(tag, str) and tag.startswith("0x") else int(tag)
            w = self.witness(number)
            if w is None:
                return {"jsonrpc": "2.0", "id": call.get("id"),
                        "error": {"code": -32601, "message": f"Method not found (no cached witness for block {number})"}}
            return {"jsonrpc": "2.0", "id": call.get("id"), "result": w}
        if method == "debug_executionWitnessByBlockHash":
            header = json.loads(self.forward(json.dumps({
                "jsonrpc": "2.0", "id": 1, "method": "eth_getBlockByHash", "params": [params[0], False]
            }).encode()))["result"]
            return self.answer({"id": call.get("id"), "method": "debug_executionWitness",
                                "params": [header["number"]]})
        return json.loads(self.forward(json.dumps(call).encode()))

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("content-length", 0)))
        call = json.loads(body)
        try:
            out = [self.answer(c) for c in call] if isinstance(call, list) else self.answer(call)
        except Exception as e:  # report upstream failures as JSON-RPC errors
            cid = call[0].get("id") if isinstance(call, list) and call else (call.get("id") if isinstance(call, dict) else None)
            out = {"jsonrpc": "2.0", "id": cid, "error": {"code": -32603, "message": str(e)}}
        data = json.dumps(out).encode()
        self.send_response(200)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--caches", required=True)
    ap.add_argument("--upstream", required=True, help="one URL, or several separated by commas (rotated)")
    ap.add_argument("--port", type=int, default=8545)
    a = ap.parse_args()
    Shim.cache_dir = a.caches
    Shim.caches, _ = load_caches(a.caches)
    Shim.upstreams = a.upstream.split(",")
    print(f"shim: {len(Shim.caches)} cached blocks, upstreams {Shim.upstreams}, port {a.port}", file=sys.stderr)
    ThreadingHTTPServer(("127.0.0.1", a.port), Shim).serve_forever()


if __name__ == "__main__":
    main()
