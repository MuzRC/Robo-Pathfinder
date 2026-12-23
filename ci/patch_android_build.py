#!/usr/bin/env python3
import os
import re
import shutil
import sys
import xml.etree.ElementTree as ET

ANDROID_NS = "http://schemas.android.com/apk/res/android"
TOOLS_NS = "http://schemas.android.com/tools"
ET.register_namespace("android", ANDROID_NS)
ET.register_namespace("tools", TOOLS_NS)

BUILD_ROOT = os.path.join("android", "build")
SRC_PLUGIN_DIR = os.path.join("native_android", "robo_updater", "src")
SRC_RES_DIR = os.path.join("native_android", "robo_updater", "res")

REQUIRED_PERMISSIONS = [
    "android.permission.INTERNET",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.REQUEST_INSTALL_PACKAGES",
    "android.permission.WAKE_LOCK",
    "android.permission.FOREGROUND_SERVICE",
    "android.permission.FOREGROUND_SERVICE_DATA_SYNC",
    "android.permission.POST_NOTIFICATIONS",
]

PLUGIN_META_NAME = "org.godotengine.plugin.v2.RoboUpdater"
PLUGIN_CLASS = "com.muzrc.robopathfinder.updater.RoboUpdaterPlugin"
SERVICE_CLASS = "com.muzrc.robopathfinder.updater.ApkDownloadService"
PROVIDER_CLASS = "com.muzrc.robopathfinder.updater.UpdaterFileProvider"
PROVIDER_AUTHORITY = "${applicationId}.roboupdater.provider"


def detect_layout(build_root):
    if os.path.isfile(os.path.join(build_root, "AndroidManifest.xml")):
        manifest = os.path.join(build_root, "AndroidManifest.xml")
        java_dir = os.path.join(build_root, "src")
        res_dir = os.path.join(build_root, "res")
        return manifest, java_dir, res_dir

    app_manifest = os.path.join(build_root, "app", "src", "main", "AndroidManifest.xml")
    if os.path.isfile(app_manifest):
        return (
            app_manifest,
            os.path.join(build_root, "app", "src", "main", "java"),
            os.path.join(build_root, "app", "src", "main", "res"),
        )

    for root, _, files in os.walk(build_root):
        if "GodotApp.java" in files:
            # Walk up from com/godot/game
            rel_idx = root.replace("\\", "/").rfind("/com/godot/game")
            base = root[:rel_idx] if rel_idx != -1 else os.path.join(build_root, "src")
            parent = os.path.dirname(base)
            m_cand = os.path.join(parent, "AndroidManifest.xml")
            if not os.path.isfile(m_cand):
                m_cand = os.path.join(build_root, "AndroidManifest.xml")
            return m_cand, base, os.path.join(parent, "res")

    raise SystemExit(f"ERROR: Struktur android/build tidak dikenali di {build_root}")


def copy_tree_overlay(src, dst):
    if not os.path.isdir(src):
        raise SystemExit(f"ERROR: Folder sumber tiada: {src}")
    copied = 0
    for root, _, files in os.walk(src):
        rel = os.path.relpath(root, src)
        target_dir = dst if rel == "." else os.path.join(dst, rel)
        os.makedirs(target_dir, exist_ok=True)
        for fn in files:
            shutil.copy2(os.path.join(root, fn), os.path.join(target_dir, fn))
            copied += 1
    return copied


def ensure_permission(manifest_el, perm_name):
    a_name = f"{{{ANDROID_NS}}}name"
    for child in manifest_el.findall("uses-permission"):
        if child.get(a_name) == perm_name:
            return False
    el = ET.Element("uses-permission")
    el.set(a_name, perm_name)
    app_el = manifest_el.find("application")
    if app_el is not None:
        idx = list(manifest_el).index(app_el)
        manifest_el.insert(idx, el)
    else:
        manifest_el.append(el)
    return True


def patch_manifest(manifest_path):
    tree = ET.parse(manifest_path)
    root = tree.getroot()
    a_name = f"{{{ANDROID_NS}}}name"

    added_perms = []
    for perm in REQUIRED_PERMISSIONS:
        if ensure_permission(root, perm):
            added_perms.append(perm)

    app_el = root.find("application")
    if app_el is None:
        raise SystemExit(f"ERROR: Elemen <application> tiada dalam {manifest_path}")

    # 1. Remove old matching entries to guarantee idempotent update
    for md in list(app_el.findall("meta-data")):
        if md.get(a_name) == PLUGIN_META_NAME:
            app_el.remove(md)
    for svc in list(app_el.findall("service")):
        if svc.get(a_name) == SERVICE_CLASS:
            app_el.remove(svc)
    for prov in list(app_el.findall("provider")):
        if prov.get(a_name) == PROVIDER_CLASS:
            app_el.remove(prov)

    # 2. Register Godot Plugin v2 meta-data
    md_el = ET.SubElement(app_el, "meta-data")
    md_el.set(a_name, PLUGIN_META_NAME)
    md_el.set(f"{{{ANDROID_NS}}}value", PLUGIN_CLASS)

    # 3. Register Foreground Service (dataSync)
    svc_el = ET.SubElement(app_el, "service")
    svc_el.set(a_name, SERVICE_CLASS)
    svc_el.set(f"{{{ANDROID_NS}}}exported", "false")
    svc_el.set(f"{{{ANDROID_NS}}}foregroundServiceType", "dataSync")

    # 4. Register dedicated FileProvider subclass
    prov_el = ET.SubElement(app_el, "provider")
    prov_el.set(a_name, PROVIDER_CLASS)
    prov_el.set(f"{{{ANDROID_NS}}}authorities", PROVIDER_AUTHORITY)
    prov_el.set(f"{{{ANDROID_NS}}}exported", "false")
    prov_el.set(f"{{{ANDROID_NS}}}grantUriPermissions", "true")

    prov_md = ET.SubElement(prov_el, "meta-data")
    prov_md.set(a_name, "android.support.FILE_PROVIDER_PATHS")
    prov_md.set(f"{{{ANDROID_NS}}}resource", "@xml/robo_updater_file_paths")

    try:
        ET.indent(tree, space="    ", level=0)
    except AttributeError:
        pass

    tree.write(manifest_path, encoding="utf-8", xml_declaration=True)
    print(f"Manifest dikemas kini: {manifest_path}")
    print(f"  Kebenaran ditambah: {len(added_perms)} ({', '.join(added_perms) if added_perms else 'semua sudah ada'})")


def check_gradle_androidx(build_root):
    candidates = [
        os.path.join(build_root, "build.gradle"),
        os.path.join(build_root, "config.gradle"),
        os.path.join(build_root, "app", "build.gradle"),
    ]
    combined = ""
    found_files = []
    for path in candidates:
        if os.path.isfile(path):
            found_files.append(path)
            with open(path, "r", encoding="utf-8", errors="replace") as f:
                combined += "\n" + f.read()

    has_androidx = bool(re.search(r"androidx\.(core|fragment|appcompat)", combined))
    print(f"Fail Gradle diperiksa: {found_files} | androidx ditemui: {has_androidx}")
    if not has_androidx:
        bg = os.path.join(build_root, "build.gradle")
        if os.path.isfile(bg):
            with open(bg, "r", encoding="utf-8") as f:
                content = f.read()
            if "dependencies {" in content and "androidx.core:core:" not in content:
                content = content.replace(
                    "dependencies {",
                    'dependencies {\n    implementation "androidx.core:core:1.13.1"',
                    1,
                )
                with open(bg, "w", encoding="utf-8") as f:
                    f.write(content)
                print("Menambah dependency sandaran androidx.core:core:1.13.1 ke build.gradle.")


def main():
    build_root = sys.argv[1] if len(sys.argv) > 1 else BUILD_ROOT
    if not os.path.isdir(build_root):
        raise SystemExit(f"ERROR: Direktori {build_root} tidak wujud.")

    manifest_path, java_dir, res_dir = detect_layout(build_root)
    print(f"Struktur dikesan -> manifest={manifest_path} | java={java_dir} | res={res_dir}")

    n_java = copy_tree_overlay(SRC_PLUGIN_DIR, java_dir)
    n_res = copy_tree_overlay(SRC_RES_DIR, res_dir)
    print(f"Disalin {n_java} fail Java & {n_res} fail XML res.")

    patch_manifest(manifest_path)
    check_gradle_androidx(build_root)
    print("Selesai patch android/build untuk plugin RoboUpdater!")


if __name__ == "__main__":
    main()
