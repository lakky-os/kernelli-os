#!/usr/bin/env python3
# ============================================================
# make_update.py — сборка пакета обновления Kernelli OS
# для публикации в GitHub-репозитории обновлений.
#
# Пакет обновления = tar.zst, содержащий:
#   usr/... etc/...            — файлы с АБСОЛЮТНЫМИ путями
#                                (распаковывается в / с правами root)
#   update.sh                  — необязательный post-apply скрипт
#                                (вызывается как: update.sh <старая версия>)
#   info.json                  — метаданные
#
# Пример:
#   ./make_update.py --version 1.6.1 --notes "Исправления меню" \
#       --dir ./payload-1.6.1 --out ./dist
#
# После сборки:
#   dist/kerneliols-update-1.6.1.tar.zst
#   dist/manifest.json          — положить в корень репозитория обновлений
#   dist/kerneliols-update-1.6.1.tar.zst.sha256
#
# Публикация (README в репозитории обновлений):
#   1. Загрузите tar.zst в GitHub Releases тега vX.Y.Z
#      (или в любое место репозитория — тогда URL raw.githubusercontent).
#   2. Обновите manifest.json в корне репозитория (url + sha256 + notes).
#   3. kos-updater подхватит обновление автоматически.
# ============================================================
import argparse, hashlib, json, os, shutil, subprocess, sys, tarfile, tempfile
from datetime import date

def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

def main():
    ap = argparse.ArgumentParser(description="Сборка пакета обновления Kernelli OS")
    ap.add_argument("--version", required=True, help="новая версия, например 1.6.1")
    ap.add_argument("--notes", default="", help="текст «Что нового» (ru)")
    ap.add_argument("--dir", required=True, help="каталог с payload (usr/, etc/, update.sh)")
    ap.add_argument("--out", default="./dist", help="каталог результатов")
    ap.add_argument("--repo-url", default="https://github.com/lakky-os/kerneliols-updates",
                    help="URL репозитория обновлений (для подсказки url в манифесте)")
    ap.add_argument("--channel", default="stable")
    ap.add_argument("--min-version", default=None, help="минимальная версия для обновления")
    args = ap.parse_args()

    payload_dir = os.path.abspath(args.dir)
    if not os.path.isdir(payload_dir):
        sys.exit(f"нет каталога {payload_dir}")

    os.makedirs(args.out, exist_ok=True)
    pkg_name = f"kerneliols-update-{args.version}.tar.zst"
    pkg_path = os.path.join(args.out, pkg_name)

    update_sh = os.path.join(payload_dir, "update.sh")
    if not os.path.exists(update_sh):
        with open(update_sh, "w") as f:
            f.write("#!/bin/bash\n"
                    "# post-apply: старая версия = $1\n"
                    "set -e\n"
                    "# пример: обновить кэш меню\n"
                    "update-desktop-database /usr/share/applications 2>/dev/null || true\n"
                    "jgmenu_run pmenu 2>/dev/null || true\n"
                    "exit 0\n")
        os.chmod(update_sh, 0o755)

    info = {
        "version": args.version,
        "channel": args.channel,
        "date": date.today().isoformat(),
    }

    tmp = tempfile.mkdtemp(prefix="kos-update-")
    tar_root = os.path.join(tmp, "root")
    shutil.copytree(payload_dir, tar_root, symlinks=True)
    with open(os.path.join(tar_root, "info.json"), "w") as f:
        json.dump(info, f, ensure_ascii=False, indent=2)

    # python tarfile не умеет zstd напрямую: сначала tar, затем zstd.
    # zstd CLI может отсутствовать — тогда модуль zstandard (pip).
    plain_tar = pkg_path[:-4] + ".tar"
    with tarfile.open(plain_tar, "w") as tar:
        for name in sorted(os.listdir(tar_root)):
            tar.add(os.path.join(tar_root, name), arcname=name)
            print(f"  + {name}")
    zstd_bin = shutil.which("zstd")
    if zstd_bin:
        subprocess.run([zstd_bin, "-q", "-19", "-f", "--rm", plain_tar, "-o", pkg_path], check=True)
    else:
        try:
            import zstandard
        except ImportError:
            sys.exit("нужен zstd в PATH или 'pip install zstandard'")
        with open(plain_tar, "rb") as fi, open(pkg_path, "wb") as fo:
            zstandard.ZstdCompressor(level=19).copy_stream(fi, fo)
        os.remove(plain_tar)

    digest = sha256_file(pkg_path)
    with open(pkg_path + ".sha256", "w") as f:
        f.write(f"{digest}  {pkg_name}\n")

    # шаблон manifest.json
    release_url = f"{args.repo_url}/releases/download/v{args.version}/{pkg_name}"
    manifest = {
        "channel": args.channel,
        "version": args.version,
        "date": date.today().isoformat(),
        "notes": args.notes,
        "min_version": args.min_version or "",
        "url": release_url,
        "sha256": digest,
    }
    manifest_path = os.path.join(args.out, "manifest.json")
    with open(manifest_path, "w") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")

    print(f"\nПакет:        {pkg_path}")
    print(f"SHA256:       {digest}")
    print(f"Манифест:     {manifest_path}")
    print(f"\nДальше: загрузите пакет в GitHub Releases тега v{args.version}")
    print("и положите manifest.json в корень репозитория обновлений.")

if __name__ == "__main__":
    main()
