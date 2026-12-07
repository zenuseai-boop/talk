#!/usr/bin/env python3
"""Idempotent patcher for the generated android/ and ios/ folders."""
import base64, os, plistlib, re, shutil, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A = os.path.join(ROOT, "android")
GS_VERSION = "4.4.2"


def read(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


def write(p, s):
    with open(p, "w", encoding="utf-8") as f:
        f.write(s)


def first(*paths):
    for p in paths:
        if os.path.exists(p):
            return p
    return None


# ---------------------------------------------------------------- settings
def patch_settings():
    p = first(os.path.join(A, "settings.gradle.kts"), os.path.join(A, "settings.gradle"))
    if not p:
        return
    s = read(p)
    if "com.google.gms.google-services" in s:
        return
    kts = p.endswith(".kts")
    pat = re.compile(r'^(\s*)id\(?\s*["\']com\.android\.application["\'].*$', re.M)
    m = pat.search(s)
    if not m:
        print("!! Could not find the Android plugin line in", p, "- add the google-services plugin manually (see README).")
        return
    ind = m.group(1)
    line = (f'{ind}id("com.google.gms.google-services") version "{GS_VERSION}" apply false'
            if kts else f'{ind}id "com.google.gms.google-services" version "{GS_VERSION}" apply false')
    s = s[:m.end()] + "\n" + line + s[m.end():]
    write(p, s)
    print("patched", os.path.basename(p))


# ------------------------------------------------------------ app/build.gradle
def patch_app():
    p = first(os.path.join(A, "app", "build.gradle.kts"), os.path.join(A, "app", "build.gradle"))
    if not p:
        print("!! app/build.gradle(.kts) not found")
        return
    s = read(p)
    kts = p.endswith(".kts")
    if "com.google.gms.google-services" not in s:
        pat = re.compile(r'^(\s*)id\(?\s*["\']dev\.flutter\.flutter-gradle-plugin["\'].*$', re.M)
        m = pat.search(s)
        if m:
            ind = m.group(1)
            line = f'{ind}id("com.google.gms.google-services")' if kts else f'{ind}id "com.google.gms.google-services"'
            s = s[:m.end()] + "\n" + line + s[m.end():]
        else:
            print("!! flutter-gradle-plugin line not found; add the google-services plugin manually")
    # Firebase needs minSdk >= 23
    s = re.sub(r'minSdk(Version)?\s*=?\s*flutter\.minSdkVersion', 'minSdk = 23' if kts else 'minSdkVersion 23', s)
    # compileSdk must be >= 36 (new androidx libs); never lower what Flutter already uses
    if "mochi-compile-sdk" not in s:
        if kts:
            s, n = re.subn(r'compileSdk(Version)?\s*=\s*flutter\.compileSdkVersion',
                           'compileSdk = maxOf(flutter.compileSdkVersion, 36) // mochi-compile-sdk', s)
        else:
            s, n = re.subn(r'compileSdk(Version)?\s+flutter\.compileSdkVersion',
                           'compileSdkVersion Math.max(flutter.compileSdkVersion, 36) // mochi-compile-sdk', s)
        if n == 0:
            print("!! compileSdk line not found in app gradle; check it is >= 36")
    if "core-ktx" not in s:
        s += ('\ndependencies {\n    implementation("androidx.core:core-ktx:1.13.1")\n}\n' if kts
              else "\ndependencies {\n    implementation 'androidx.core:core-ktx:1.13.1'\n}\n")
    write(p, s)
    print("patched", os.path.relpath(p, ROOT))


# ------------------------------------------- compileSdk >= 36 for every module
MARK = "mochi-compile-sdk"
# Groovy script applied from SETTINGS (not the root build file). gradle.beforeProject runs
# before every project is evaluated, so our afterEvaluate hook is always registered before the
# plugin's own build.gradle runs and before AGP locks the DSL. (Hooking from the root build
# file is too late: Flutter's template calls evaluationDependsOn(":app"), which can evaluate
# the plugin modules first, and then compileSdk can no longer be changed.)
SDK_SCRIPT = """// mochi-compile-sdk: plugins such as file_picker still compile against android-34 but
// their androidx dependencies (flutter_plugin_android_lifecycle) need compileSdk >= 36.
gradle.beforeProject { p ->
    if (p.path == ':app' || p == p.rootProject) return
    p.afterEvaluate {
        try {
            def ext = p.extensions.findByName('android')
            if (ext == null) return
            int cur = 0
            try { cur = ext.compileSdkVersion.toString().replaceAll('[^0-9]', '').toInteger() } catch (Throwable t) { }
            if (cur == 0) {
                try { cur = ext.compileSdk.toString().replaceAll('[^0-9]', '').toInteger() } catch (Throwable t) { }
            }
            if (cur < 36) {
                try { ext.compileSdk = 36 } catch (Throwable t) { ext.compileSdkVersion(36) }
                println "mochi: compileSdk ${cur} -> 36 for ${p.path}"
            }
        } catch (Throwable e) {
            println "mochi: could not raise compileSdk for ${p.path}: ${e}"
        }
    }
}
"""


def patch_sdk_hook():
    write(os.path.join(A, "mochi_compile_sdk.gradle"), SDK_SCRIPT)
    p = first(os.path.join(A, "settings.gradle.kts"), os.path.join(A, "settings.gradle"))
    if not p:
        print("!! android/settings.gradle(.kts) not found")
        return
    s = read(p)
    if MARK in s:
        return
    if p.endswith(".kts"):
        s += '\n// mochi-compile-sdk\napply(from = "mochi_compile_sdk.gradle")\n'
    else:
        s += "\n// mochi-compile-sdk\napply from: 'mochi_compile_sdk.gradle'\n"
    write(p, s)
    print("patched", os.path.basename(p), "(compileSdk >= 36 for plugins)")


# --------------------------------------------------------- Firebase configs
def firebase_files():
    dst = os.path.join(A, "app", "google-services.json")
    b64 = os.environ.get("GOOGLE_SERVICES_JSON_B64")
    src = os.path.join(ROOT, "google-services.json")
    if b64:
        with open(dst, "wb") as f:
            f.write(base64.b64decode(b64))
        print("google-services.json written from CI secret")
    elif os.path.exists(src):
        shutil.copy(src, dst)
        print("google-services.json copied")
    else:
        print("!! google-services.json missing -> put it in the project root (or android/app/) before building")

    ios_dst = os.path.join(ROOT, "ios", "Runner", "GoogleService-Info.plist")
    ios_src = os.path.join(ROOT, "GoogleService-Info.plist")
    if os.path.exists(ios_src) and os.path.isdir(os.path.dirname(ios_dst)):
        shutil.copy(ios_src, ios_dst)
        print("GoogleService-Info.plist copied (add it to the Runner target in Xcode once)")


# -------------------------------------------------------------------- iOS
def patch_ios():
    p = os.path.join(ROOT, "ios", "Runner", "Info.plist")
    if not os.path.exists(p):
        return
    with open(p, "rb") as f:
        d = plistlib.load(f)
    q = d.setdefault("LSApplicationQueriesSchemes", [])
    if "sms" not in q:
        q.append("sms")
    bg = d.setdefault("UIBackgroundModes", [])
    if "remote-notification" not in bg:
        bg.append("remote-notification")
    d.setdefault("NSPhotoLibraryUsageDescription", "Send photos in your chat.")
    d.setdefault("NSCameraUsageDescription", "Send photos in your chat.")
    with open(p, "wb") as f:
        plistlib.dump(d, f)
    print("patched ios Info.plist")


if __name__ == "__main__":
    patch_settings()
    patch_sdk_hook()
    patch_app()
    firebase_files()
    patch_ios()
