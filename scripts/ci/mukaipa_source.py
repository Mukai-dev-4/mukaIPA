#!/usr/bin/env python3
"""
mukaIPA: generate the app source (AltStore/SideStore "apps" JSON) for a freshly built IPA.

The JSON is uploaded as a release asset; the app reads it from
https://github.com/<repo>/releases/latest/download/source.json
to show mukaIPA in Browse and to offer self-updates.

Usage: mukaipa_source.py <ipa> <repo> <release_tag> <output_json>
"""
import datetime
import json
import os
import plistlib
import subprocess
import sys
import tempfile
import zipfile

BRAND_TINT = "E3121F"


def read_entitlements(binary_path):
    """Entitlement keys embedded by ldid (empty list if none / tool missing)."""
    try:
        out = subprocess.run(["ldid", "-e", binary_path], capture_output=True, check=True).stdout
        return list(plistlib.loads(out).keys()) if out.strip() else []
    except Exception as exc:  # noqa: BLE001 - best effort, never break the build here
        print(f"warning: could not read entitlements of {binary_path}: {exc}")
        return []


def main():
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    ipa_path, repo, tag, output = sys.argv[1:]

    with tempfile.TemporaryDirectory() as tmp:
        with zipfile.ZipFile(ipa_path) as zf:
            zf.extractall(tmp)

        payload = os.path.join(tmp, "Payload")
        app_dir = next(os.path.join(payload, d) for d in os.listdir(payload) if d.endswith(".app"))
        with open(os.path.join(app_dir, "Info.plist"), "rb") as f:
            info = plistlib.load(f)

        entitlements = set(read_entitlements(os.path.join(app_dir, info["CFBundleExecutable"])))
        plugins = os.path.join(app_dir, "PlugIns")
        if os.path.isdir(plugins):
            for appex in os.listdir(plugins):
                appex_dir = os.path.join(plugins, appex)
                appex_info_path = os.path.join(appex_dir, "Info.plist")
                if os.path.exists(appex_info_path):
                    with open(appex_info_path, "rb") as f:
                        appex_exec = plistlib.load(f).get("CFBundleExecutable")
                    if appex_exec:
                        entitlements |= set(read_entitlements(os.path.join(appex_dir, appex_exec)))

    privacy = {k: v for k, v in info.items() if k.startswith("NS") and k.endswith("UsageDescription")}

    base = f"https://github.com/{repo}"
    raw = f"https://raw.githubusercontent.com/{repo}/develop"
    icon_url = f"{raw}/AltStore/Resources/Icons.xcassets/AppIcon.appiconset/180.png"
    now = datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")

    version = {
        "version": info["CFBundleShortVersionString"],
        "date": now,
        "localizedDescription": f"Build {tag}",
        "downloadURL": f"{base}/releases/download/{tag}/mukaIPA.ipa",
        "size": os.path.getsize(ipa_path),
        "minOSVersion": info.get("MinimumOSVersion", "15.0"),
    }

    app = {
        "name": "mukaIPA",
        "bundleIdentifier": info["CFBundleIdentifier"],
        "developerName": repo.split("/")[0],
        "subtitle": "Подпись и установка IPA прямо на iPhone",
        "localizedDescription": "mukaIPA подписывает и устанавливает IPA-файлы прямо на iPhone "
                                "с вашим Apple ID, без компьютера. Основан на SideStore.",
        "iconURL": icon_url,
        "tintColor": BRAND_TINT,
        "category": "utilities",
        "appPermissions": {
            "entitlements": sorted(entitlements),
            "privacy": privacy,
        },
        "versions": [version],
    }

    source = {
        "name": "mukaIPA",
        "identifier": f"io.github.{repo.split('/')[0].lower()}.mukaipa",
        "subtitle": "Приложения mukaIPA",
        "description": "Официальный источник mukaIPA.",
        "iconURL": icon_url,
        "website": base,
        "tintColor": BRAND_TINT,
        "apps": [app],
        # Shown on the Home tab ("Новости") and in the source's news. Newest first.
        "news": [
            {
                "identifier": "mukaipa-home-2026-12",
                "title": "Новая «Главная»",
                "caption": "Статус настройки, быстрые действия, сроки подписей и лимиты Apple ID — "
                           "всё на одном экране. Приветствие теперь показывается только один раз.",
                "date": now,
                "tintColor": BRAND_TINT,
                "notify": False,
            },
            {
                "identifier": "mukaipa-telegram",
                "title": "Канал mukaIPA в Telegram",
                "caption": "Новости, обновления и помощь по установке — в канале @MuKaiTryer.",
                "date": "2026-12-01T00:00:00Z",
                "tintColor": "2AABEE",
                "url": "https://t.me/MuKaiTryer",
                "notify": False,
            },
        ],
    }

    with open(output, "w", encoding="utf-8") as f:
        json.dump(source, f, ensure_ascii=False, indent=2)
    print(json.dumps(source, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
