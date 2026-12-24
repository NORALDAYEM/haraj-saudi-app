"""نسخة المتصفح من تطبيق الإدارة.

  prepare   اسم الصفحة واتجاهها وأيقونتها قبل البناء
  pack      يجمع build/web في admin-web.tar.gz مع بصمته في admin-web.json
"""
import hashlib, json, os, shutil, sys, tarfile
from datetime import datetime, timezone


def prepare():
    page = "web/index.html"
    s = open(page, encoding="utf-8").read()
    for a, b in [("<html>", '<html lang="ar" dir="rtl">'), ("<title>haraj_saudi_app</title>", "<title>حراج الإدارة</title>")]:
        if s.count(a) != 1:
            sys.exit(f"admin web: {a} not found")
        s = s.replace(a, b)
    s = s.replace("A new Flutter project.", "لوحة إدارة حراج السعودية").replace('content="haraj_saudi_app"', 'content="حراج الإدارة"')
    s = s.replace("</head>", '  <meta name="robots" content="noindex, nofollow">\n</head>')
    open(page, "w", encoding="utf-8").write(s)
    m = json.load(open("web/manifest.json", encoding="utf-8"))
    m.update(name="حراج الإدارة", short_name="حراج الإدارة", description="لوحة إدارة حراج السعودية", lang="ar", dir="rtl")
    json.dump(m, open("web/manifest.json", "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    icon = "admin_app/assets/icon/admin_icon.png"
    shutil.copy(icon, "web/favicon.png")
    for name in os.listdir("web/icons"):
        shutil.copy(icon, os.path.join("web/icons", name))


def pack():
    root = "build/web"
    # محركات لا يستخدمها هذا البناء وملفات تتبع الأخطاء: تكبّر التحميل بلا فائدة.
    for base, _, files in os.walk(root):
        for f in files:
            if f.endswith((".symbols", ".map")) or f.startswith(("skwasm", "wimp")):
                os.remove(os.path.join(base, f))
    with tarfile.open("admin-web.tar.gz", "w:gz", format=tarfile.GNU_FORMAT) as tar:
        for base, dirs, files in os.walk(root):
            dirs.sort()
            for f in sorted(files):
                path = os.path.join(base, f)
                if os.path.islink(path):
                    sys.exit(f"admin web: unexpected link {path}")
                tar.add(path, os.path.relpath(path, root))
    data = open("admin-web.tar.gz", "rb").read()
    apk = "haraj-admin.apk"
    json.dump({
        "sha256": hashlib.sha256(data).hexdigest(),
        "build": int(os.environ.get("ADMIN_BUILD") or 0),
        "apkSize": os.path.getsize(apk) if os.path.exists(apk) else 0,
        "builtAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }, open("admin-web.json", "w"))
    print(f"admin web: {len(data) / 1e6:.1f} MB")


{"prepare": prepare, "pack": pack}[sys.argv[1]]()
