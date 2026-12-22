"""Small PixelLab v2 client for the Bee Defense art pipeline (stdlib only).

Reads the token from the PIXELLAB_API_TOKEN environment variable.

  python tools/pixellab/pixellab.py balance
  python tools/pixellab/pixellab.py manifest art/assets.json            # dry run: lists what would be made
  python tools/pixellab/pixellab.py manifest art/assets.json --go       # generates missing files
  python tools/pixellab/pixellab.py manifest art/assets.json --go --only wasp --force

Each manifest entry calls one endpoint with the given body and writes PNGs to `out`.
Synchronous endpoints (create-image-pixflux, create-image-bitforge) return the image directly.
Endpoints that return a background_job_id are polled at /background-jobs/{id}.
See docs/pixellab-api.md for the endpoint notes.
"""
import argparse
import base64
import json
import os
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

BASE_URL = "https://api.pixellab.ai/v2"
REPO_ROOT = Path(__file__).resolve().parents[2]


def _token() -> str:
    tok = os.environ.get("PIXELLAB_API_TOKEN")
    if not tok:
        sys.exit("PIXELLAB_API_TOKEN is not set")
    return tok


def request(method: str, path: str, body: dict | None = None, timeout: int = 300) -> dict:
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(BASE_URL + path, data=data, method=method)
    req.add_header("Authorization", "Bearer " + _token())
    if data is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return json.loads(resp.read())
    except urllib.error.HTTPError as e:
        sys.exit(f"{method} {path} failed: HTTP {e.code}: {e.read().decode(errors='replace')[:500]}")


def wait_for_job(job_id: str, poll: float = 3.0, limit: float = 600.0) -> dict:
    start = time.time()
    while time.time() - start < limit:
        job = request("GET", f"/background-jobs/{job_id}")
        if job["status"] == "completed":
            return job.get("last_response") or {}
        if job["status"] == "failed":
            sys.exit(f"job {job_id} failed: {json.dumps(job)[:500]}")
        time.sleep(poll)
    sys.exit(f"job {job_id} timed out")


def find_images(obj) -> list[bytes]:
    """Collect every Base64Image ({"type": "base64", "base64": ...}) in a response, in order."""
    found = []
    if isinstance(obj, dict):
        if isinstance(obj.get("base64"), str):
            found.append(base64.b64decode(obj["base64"]))
        else:
            for v in obj.values():
                found += find_images(v)
    elif isinstance(obj, list):
        for v in obj:
            found += find_images(v)
    return found


def with_files(obj):
    """Replace {"file": "path"} in a body with the image as Base64Image (paths from the repo root)."""
    if isinstance(obj, dict):
        if set(obj) == {"file"}:
            data = (REPO_ROOT / obj["file"]).read_bytes()
            return {"type": "base64", "base64": base64.b64encode(data).decode(), "format": "png"}
        return {k: with_files(v) for k, v in obj.items()}
    if isinstance(obj, list):
        return [with_files(v) for v in obj]
    return obj


def generate(entry: dict) -> list[bytes]:
    resp = request("POST", "/" + entry["endpoint"], with_files(entry["body"]))
    if "background_job_id" in resp and not find_images(resp):
        tileset_id = resp.get("tileset_id")
        resp = wait_for_job(resp["background_job_id"])
        tileset_id = tileset_id or (resp.get("last_response") or {}).get("tileset_id")
        if tileset_id:
            return tileset_images(entry, tileset_id)
    usage = resp.get("usage")
    if usage:
        print(f"  usage: {usage}")
    return find_images(resp)


def tileset_images(entry: dict, tileset_id: str) -> list[bytes]:
    """A finished tileset: saves its tiles' corners next to the output as JSON, and returns the
    sheet first and then each tile (in the same order as the JSON)."""
    t = request("GET", f"/tilesets/{tileset_id}")
    tiles = t["tileset"]["tiles"]
    info = [{"file": k + 1, "id": x["id"], "corners": x["corners"], "pattern_4x4": x["pattern_4x4"]} for k, x in enumerate(tiles)]
    out = REPO_ROOT / entry["out"]
    out.parent.mkdir(parents=True, exist_ok=True)
    out.with_suffix(".json").write_text(json.dumps({"tileset_id": tileset_id, "metadata": t.get("metadata"), "tiles": info}, indent=1))
    sheet = find_images(t.get("sheet")) if t.get("sheet") else []
    return (sheet or [b""])[:1] + [base64.b64decode(x["image"]["base64"] if isinstance(x["image"], dict) else x["image"]) for x in tiles]


def cmd_balance(_args) -> None:
    print(json.dumps(request("GET", "/balance"), indent=2))


def cmd_manifest(args) -> None:
    manifest = json.loads(Path(args.manifest).read_text())
    for entry in manifest["assets"]:
        if args.only and entry["id"] not in args.only:
            continue
        out = REPO_ROOT / entry["out"]
        if out.exists() and not args.force:
            print(f"skip {entry['id']}: {entry['out']} exists")
            continue
        print(f"{'make' if args.go else 'would make'} {entry['id']} via {entry['endpoint']} -> {entry['out']}")
        if not args.go:
            continue
        images = generate(entry)
        if not images:
            sys.exit(f"no image in response for {entry['id']}")
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_bytes(images[0])
        for k, extra in enumerate(images[1:], start=1):
            out.with_name(f"{out.stem}_{k}{out.suffix}").write_bytes(extra)
        print(f"  wrote {len(images)} image(s)")


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    sub.add_parser("balance").set_defaults(fn=cmd_balance)
    m = sub.add_parser("manifest")
    m.add_argument("manifest")
    m.add_argument("--go", action="store_true", help="actually call the API (spends generations)")
    m.add_argument("--force", action="store_true", help="regenerate files that already exist")
    m.add_argument("--only", nargs="*", help="asset ids to include")
    m.set_defaults(fn=cmd_manifest)
    args = p.parse_args()
    args.fn(args)


if __name__ == "__main__":
    main()
