"""توقيع تطبيقات أندرويد بمفتاح ثابت من GitHub Secrets.

بلا مفتاح ثابت يوقّع كل بناء بمفتاح تجريبي جديد، فيرفض الجوال تثبيت التحديث فوق النسخة الموجودة.
  setup <مجلد المشروع>          يجهّز المفتاح ويجعل Gradle يستخدمه
  verify <ملف APK>              يوقف البناء إن لم يكن الملف موقّعاً بهذا المفتاح
"""
import base64, glob, os, re, subprocess, sys

STORE = os.environ.get("ANDROID_KEYSTORE_BASE64", "").strip()
PASSWORD = os.environ.get("ANDROID_KEYSTORE_PASSWORD", "").strip()
# القيمتان التاليتان اختياريتان.
ALIAS = os.environ.get("ANDROID_KEY_ALIAS", "").strip() or "haraj"
KEY_PASSWORD = os.environ.get("ANDROID_KEY_PASSWORD", "").strip() or PASSWORD


def fingerprint(text):
    m = re.search(r"SHA-?256[^:]*:\s*([0-9A-Fa-f:]{64,95})", text)
    return m.group(1).replace(":", "").lower() if m else sys.exit("signing: certificate not found")


def write(path, data):
    with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "wb") as f:
        f.write(data)


def setup(project):
    app = f"{project}/android/app"
    write(f"{app}/upload-keystore.jks", base64.b64decode("".join(STORE.split()), validate=True))
    esc = lambda v: v.replace("\\", "\\\\")
    props = {"storeFile": "upload-keystore.jks", "storePassword": PASSWORD, "keyAlias": ALIAS, "keyPassword": KEY_PASSWORD}
    write(f"{project}/android/key.properties", "".join(f"{k}={esc(v)}\n" for k, v in props.items()).encode())
    gradle = f"{app}/build.gradle.kts"
    s = open(gradle, encoding="utf-8").read()
    debug = 'signingConfigs.getByName("debug")'
    if s.count(debug) != 1 or s.count("\nandroid {") != 1:
        sys.exit("signing: unexpected build.gradle.kts")
    s = s.replace(debug, 'signingConfigs.getByName("release")')
    s = s.replace("\nandroid {", """
val signingProps = Properties().apply { rootProject.file("key.properties").inputStream().use { load(it) } }

android {
    signingConfigs {
        create("release") {
            storeFile = file(signingProps.getProperty("storeFile"))
            storePassword = signingProps.getProperty("storePassword")
            keyAlias = signingProps.getProperty("keyAlias")
            keyPassword = signingProps.getProperty("keyPassword")
        }
    }
""", 1)
    open(gradle, "w", encoding="utf-8").write("import java.util.Properties\n\n" + s)
    print("signing: fixed release key configured")


def verify(apk):
    tool = sorted(glob.glob(os.environ["ANDROID_HOME"] + "/build-tools/*/apksigner"))[-1]
    got = fingerprint(subprocess.run([tool, "verify", "--print-certs", apk], check=True, capture_output=True, text=True).stdout)
    store = glob.glob("**/android/app/upload-keystore.jks", recursive=True)[0]
    want = fingerprint(subprocess.run(
        ["keytool", "-J-Duser.language=en", "-list", "-v", "-keystore", store, "-alias", ALIAS, "-storepass:env", "SIGNING_PASSWORD"],
        check=True, capture_output=True, text=True, env={**os.environ, "SIGNING_PASSWORD": PASSWORD}).stdout)
    if got != want:
        sys.exit("signing: APK is not signed with the fixed key")
    print("signing: APK verified", got)


if bool(STORE) != bool(PASSWORD):
    sys.exit("signing: add both ANDROID_KEYSTORE_BASE64 and ANDROID_KEYSTORE_PASSWORD")
if not STORE:
    print("::warning::لا يوجد مفتاح توقيع ثابت، فلن يُثبَّت هذا البناء فوق نسخة سابقة.")
elif __name__ == "__main__":
    {"setup": setup, "verify": verify}[sys.argv[1]](sys.argv[2])
