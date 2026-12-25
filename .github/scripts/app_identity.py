"""هوية تطبيق المستخدمين من لوحة الإدارة: الاسم والأيقونة، والأشكال البديلة التي يبدّل بينها التطبيق دون تحديث.

كل نسخة تحمل ستة مداخل ثابتة (Look1..Look6) حتى الفارغ منها، فلا يختفي مدخل مفعّل على جوال مستخدم بعد التحديث.
الاستخدام: app_identity.py <مجلد android/app/src/main>   مع BACKEND_URL، أو ملف JSON ثانٍ للاختبار.
"""
import io
import json
import os
import re
import shutil
import sys
import time
import urllib.request
from xml.sax.saxutils import quoteattr

SLOTS = range(1, 7)
SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}


def fetch():
    if len(sys.argv) > 2:
        return json.load(open(sys.argv[2], encoding="utf-8"))
    url = os.environ.get("BACKEND_URL", "").rstrip("/")
    # الخادم المجاني قد يكون نائماً عند أول طلب.
    for wait in (0, 20, 40):
        time.sleep(wait)
        try:
            return json.load(urllib.request.urlopen(url + "/api/public/branding", timeout=60))
        except Exception as e:
            print("branding:", e)
    print("::warning::تعذر قراءة هوية التطبيق من الخادم، فبقي الاسم والأيقونة المحفوظان في المستودع بلا أشكال بديلة.")
    return {}


def icon(res, name, url, bg):
    """يولّد الأيقونة العادية والمتكيفة باسم [name]، ويعيد False إن تعذر تنزيل صورتها."""
    try:
        from PIL import Image
        src = Image.open(io.BytesIO(open(url[7:], "rb").read() if url.startswith("file://") else urllib.request.urlopen(url, timeout=30).read())).convert("RGBA")
    except Exception as e:
        print(f"branding: {name} download failed:", e)
        return False
    bg = bg.lstrip("#") if re.fullmatch(r"#[0-9a-fA-F]{6}", bg or "") else "FFFFFF"
    rgb = tuple(int(bg[i:i + 2], 16) for i in (0, 2, 4))

    def paste(size, part, color):
        out = Image.new("RGBA", (size, size), color)
        inner = src.resize((int(size * part), int(size * part)), Image.LANCZOS)
        out.alpha_composite(inner, ((size - inner.width) // 2, (size - inner.height) // 2))
        return out

    for d, size in SIZES.items():
        os.makedirs(f"{res}/mipmap-{d}", exist_ok=True)
        paste(size, 0.8, rgb + (255,)).save(f"{res}/mipmap-{d}/{name}.png")
        paste(int(size * 108 / 48), 0.62, (0, 0, 0, 0)).save(f"{res}/mipmap-{d}/{name}_foreground.png")
    os.makedirs(f"{res}/values", exist_ok=True)
    open(f"{res}/values/{name}_background.xml", "w").write(
        f'<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="{name}_background">#{bg.upper()}</color>\n</resources>\n')
    os.makedirs(f"{res}/mipmap-anydpi-v26", exist_ok=True)
    open(f"{res}/mipmap-anydpi-v26/{name}.xml", "w").write(
        '<?xml version="1.0" encoding="utf-8"?>\n<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        f'    <background android:drawable="@color/{name}_background"/>\n    <foreground android:drawable="@mipmap/{name}_foreground"/>\n</adaptive-icon>\n')
    return True


def label(name):
    # @ و? في أول الاسم يقرؤهما أندرويد مرجعاً لمورد.
    return quoteattr(re.sub(r"^[@?\\]+", "", name.replace('"', "").replace("\\", "")).strip())


def main():
    root = sys.argv[1]
    res = f"{root}/res"
    path = f"{root}/AndroidManifest.xml"
    b = fetch()
    s = open(path, encoding="utf-8").read()
    if (b.get("appName") or "").strip():
        s = re.sub(r'android:label="[^"]*"', lambda _: "android:label=" + label(b["appName"]), s, count=1)
        print("branding: app name ->", b["appName"])
    if str(b.get("iconUrl") or "").startswith(("https://", "file://")) and icon(res, "ic_launcher", b["iconUrl"], b.get("iconBg")):
        print("branding: launcher icon generated from admin app")

    looks = {int(x.get("slot") or 0): x for x in b.get("looks") or [] if isinstance(x, dict)}
    activity = re.search(r'<activity\b[^>]*android:name="\.MainActivity".*?</activity>', s, re.S)
    assert activity, "MainActivity not found"
    filters = "\n            ".join(re.findall(r"<intent-filter>.*?</intent-filter>", activity.group(0), re.S))
    assert "android.intent.category.LAUNCHER" in filters
    aliases = []
    for n in SLOTS:
        x = looks.get(n) or {}
        ok = bool(re.fullmatch(r"r[a-f0-9]{12}", str(x.get("rev") or ""))) and icon(res, f"ic_look{n}", str(x.get("iconUrl")), x.get("iconBg"))
        aliases.append(
            f'\n        <activity-alias android:name=".Look{n}" android:targetActivity=".MainActivity" android:enabled="false" android:exported="true"'
            + (f' android:icon="@mipmap/ic_look{n}" android:label={label(x["name"])}' if ok else "") + ">\n"
            f'            <meta-data android:name="look_rev" android:value="{x["rev"] if ok else ""}"/>\n            {filters}\n        </activity-alias>')
        if ok:
            print(f"branding: look {n} ->", x["name"])
    assert ".Look1" not in s
    s = s.replace(activity.group(0), activity.group(0) + "".join(aliases), 1)
    open(path, "w", encoding="utf-8").write(s)

    made = [os.path.join(d, f) for d, _, fs in os.walk(root) for f in fs if f.startswith("MainActivity.")]
    assert len(made) == 1, made
    os.remove(made[0])
    shutil.copy("branding/user/kotlin/MainActivity.kt", os.path.join(os.path.dirname(made[0]), "MainActivity.kt"))


main()
