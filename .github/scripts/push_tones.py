"""يدمج النغمات التي رفعتها الإدارة في ملف التطبيق حتى يعزفها أندرويد والتطبيق مغلق."""
import json, os, re, sys, time, urllib.request

MAX_BYTES = 1024 * 1024
MAX_TONES = 30


def kind(b):
    if b[:4] == b"RIFF" and b[8:12] == b"WAVE":
        return "wav"
    if b[:4] == b"OggS":
        return "ogg"
    if b[4:8] == b"ftyp":
        return "m4a"
    if b[:3] == b"ID3" or (len(b) > 1 and b[0] == 0xFF and (b[1] & 0xE6) in (0xE2, 0xE4, 0xE6)):
        return "mp3"
    if len(b) > 1 and b[0] == 0xFF and (b[1] & 0xF6) == 0xF0:
        return "aac"
    return ""


def fetch(url, limit):
    with urllib.request.urlopen(url, timeout=60) as r:
        data = r.read(limit + 1)
    if len(data) > limit:
        raise ValueError("too large")
    return data


def main(out_dir):
    base = os.environ.get("BACKEND_URL", "").rstrip("/")
    tones = []
    for wait in (0, 15, 30):
        time.sleep(wait)
        try:
            tones = json.loads(fetch(base + "/api/public/push-tones", 256 * 1024)).get("tones", [])
            break
        except Exception as e:  # الخادم القديم أو النائم لا يوقف البناء.
            print("tones:", type(e).__name__)
    os.makedirs(out_dir, exist_ok=True)
    done = []
    for t in tones[:MAX_TONES]:
        tid, url = str(t.get("id", "")), str(t.get("url", ""))
        if not re.fullmatch(r"c[0-9a-f]{8}", tid) or not re.fullmatch(r"https://[^/\s]+/api/media/[a-f0-9]{32}", url):
            continue
        try:
            data = fetch(url, MAX_BYTES)
            ext = kind(data)
            if not ext:
                raise ValueError("not audio")
        except Exception as e:
            print(f"::warning::تعذر دمج النغمة {tid}: {type(e).__name__}")
            continue
        with open(os.path.join(out_dir, f"tone_{tid}.{ext}"), "wb") as f:
            f.write(data)
        done.append(tid)
    print(f"tones: {len(done)} bundled")
    env = os.environ.get("GITHUB_ENV")
    if env:
        with open(env, "a", encoding="utf-8") as f:
            f.write("PUSH_TONES=" + ",".join(done) + "\n")


if __name__ == "__main__":
    main(sys.argv[1])
