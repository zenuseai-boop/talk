#!/usr/bin/env python3
"""Idempotent patcher for the generated android/ and ios/ folders.
- Copies Firebase configs when provided (via root file or GOOGLE_SERVICES_JSON_B64 CI secret).
- Conditionally applies the google-services Gradle plugin ONLY when google-services.json exists,
  so CI builds succeed cleanly both before and after Firebase setup!
- Ensures minSdk >= 23, androidx.core:core-ktx, iOS Info.plist keys, and iOS AppIcon PNGs.
"""
import base64
import os
import plistlib
import re
import shutil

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


def firebase_files():
    """Copy google-services.json / GoogleService-Info.plist if available. Returns True if Android config exists."""
    dst = os.path.join(A, "app", "google-services.json")
    b64 = os.environ.get("GOOGLE_SERVICES_JSON_B64", "").strip()
    src = os.path.join(ROOT, "google-services.json")
    has_android_gs = False
    if b64:
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        with open(dst, "wb") as f:
            f.write(base64.b64decode(b64))
        print("google-services.json written from CI secret")
        has_android_gs = True
    elif os.path.exists(src):
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy(src, dst)
        print("google-services.json copied from project root")
        has_android_gs = True
    elif os.path.exists(dst):
        has_android_gs = True
    else:
        print("INFO: google-services.json not supplied -> building in standalone mode (Firebase plugin skipped).")

    ios_dst = os.path.join(ROOT, "ios", "Runner", "GoogleService-Info.plist")
    ios_src = os.path.join(ROOT, "GoogleService-Info.plist")
    if os.path.exists(ios_src) and os.path.isdir(os.path.dirname(ios_dst)):
        shutil.copy(ios_src, ios_dst)
        print("GoogleService-Info.plist copied")
    return has_android_gs


def patch_settings(enable_gs):
    if not enable_gs:
        return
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
        print("!! Could not find Android plugin line in", p)
        return
    ind = m.group(1)
    line = (
        f'{ind}id("com.google.gms.google-services") version "{GS_VERSION}" apply false'
        if kts
        else f'{ind}id "com.google.gms.google-services" version "{GS_VERSION}" apply false'
    )
    s = s[:m.end()] + "\n" + line + s[m.end():]
    write(p, s)
    print("patched", os.path.basename(p))


def patch_app(enable_gs):
    p = first(os.path.join(A, "app", "build.gradle.kts"), os.path.join(A, "app", "build.gradle"))
    if not p:
        print("!! app/build.gradle(.kts) not found")
        return
    s = read(p)
    kts = p.endswith(".kts")

    if enable_gs and "com.google.gms.google-services" not in s:
        pat = re.compile(r'^(\s*)id\(?\s*["\']dev\.flutter\.flutter-gradle-plugin["\'].*$', re.M)
        m = pat.search(s)
        if m:
            ind = m.group(1)
            line = f'{ind}id("com.google.gms.google-services")' if kts else f'{ind}id "com.google.gms.google-services"'
            s = s[:m.end()] + "\n" + line + s[m.end():]

    # Firebase + modern Flutter plugins require minSdk >= 23
    s = re.sub(r'minSdk(Version)?\s*=?\s*flutter\.minSdkVersion', 'minSdk = 23' if kts else 'minSdkVersion 23', s)

    if "core-ktx" not in s:
        s += (
            '\ndependencies {\n    implementation("androidx.core:core-ktx:1.13.1")\n}\n'
            if kts
            else "\ndependencies {\n    implementation 'androidx.core:core-ktx:1.13.1'\n}\n"
        )
    write(p, s)
    print("patched", os.path.relpath(p, ROOT))


def patch_ios():
    p = os.path.join(ROOT, "ios", "Runner", "Info.plist")
    if os.path.exists(p):
        with open(p, "rb") as f:
            d = plistlib.load(f)
        d["CFBundleDisplayName"] = "Mochi Chat"
        q = d.setdefault("LSApplicationQueriesSchemes", [])
        if "sms" not in q:
            q.append("sms")
        bg = d.setdefault("UIBackgroundModes", [])
        if "remote-notification" not in bg:
            bg.append("remote-notification")
        d.setdefault("NSPhotoLibraryUsageDescription", "Send photos and videos in your chat.")
        d.setdefault("NSCameraUsageDescription", "Take photos and make video calls in Mochi Chat.")
        d.setdefault("NSMicrophoneUsageDescription", "Record voice notes and make voice calls in Mochi Chat.")
        with open(p, "wb") as f:
            plistlib.dump(d, f)
        print("patched ios Info.plist")

    # Apply Mochi 1024x1024 App Icon to iOS AppIcon.appiconset if present
    master_icon = os.path.join(ROOT, "assets", "icon", "app_icon.png")
    iconset = os.path.join(ROOT, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
    if os.path.exists(master_icon) and os.path.isdir(iconset):
        try:
            from PIL import Image
            base = Image.open(master_icon).convert("RGB")
            for fn in os.listdir(iconset):
                if fn.endswith(".png"):
                    fp = os.path.join(iconset, fn)
                    cur = Image.open(fp)
                    sz = cur.size
                    cur.close()
                    base.resize(sz, Image.Resampling.LANCZOS).save(fp, format="PNG", optimize=True)
            print("updated iOS AppIcon.appiconset from assets/icon/app_icon.png")
        except Exception:
            # Pillow optional on CI; copy 1024x1024 marketing icon at minimum
            dst_1024 = os.path.join(iconset, "Icon-App-1024x1024@1x.png")
            if os.path.exists(dst_1024):
                shutil.copy(master_icon, dst_1024)
                print("copied 1024x1024 iOS AppIcon")


if __name__ == "__main__":
    has_gs = firebase_files()
    patch_settings(has_gs)
    patch_app(has_gs)
    patch_ios()
