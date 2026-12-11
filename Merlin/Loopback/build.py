#!/usr/bin/env python3
"""编译固定版本上游程序，生成 RT-AX86U 软件中心离线安装包"""

import json
import os
from pathlib import Path
import re
import shlex
import shutil
import struct
import subprocess
import tarfile

ROOT = Path(__file__).resolve().parent
TARGET = "aarch64-unknown-linux-musl"


def check_elf(binary):
    data = binary.read_bytes()
    if data[:6] != b"\x7fELF\x02\x01" or struct.unpack_from("<H", data, 18)[0] != 183:
        raise RuntimeError("回环程序必须是小端 AArch64 ELF64")
    offset = struct.unpack_from("<Q", data, 32)[0]
    size, count = struct.unpack_from("<HH", data, 54)
    for index in range(count):
        kind = struct.unpack_from("<I", data, offset + index * size)[0]
        if kind in (2, 3):
            raise RuntimeError("安装包必须使用没有动态加载器和动态依赖的静态程序")


def main():
    metadata = json.loads((ROOT / "config.json.js").read_text())
    module = metadata["module"]
    version = metadata["version"]
    if not re.fullmatch(r"[a-z][a-z0-9]*", module):
        raise RuntimeError("目标软件中心按下划线拆分登记键，模块标识只能包含小写字母和数字")
    env = os.environ.copy()
    env["CARGO_TARGET_DIR"] = str(ROOT / "build" / "cargo")
    sysroot = Path(subprocess.check_output(["rustc", "--print", "sysroot"], cwd=ROOT, text=True).strip())
    version_info = subprocess.check_output(["rustc", "-vV"], cwd=ROOT, text=True)
    host = next(line.split(": ", 1)[1] for line in version_info.splitlines() if line.startswith("host: "))
    env["CARGO_TARGET_AARCH64_UNKNOWN_LINUX_MUSL_LINKER"] = str(sysroot / "lib/rustlib" / host / "bin/rust-lld")
    cargo_home = Path(env.get("CARGO_HOME", Path.home() / ".cargo")).absolute()
    flags = env["CARGO_ENCODED_RUSTFLAGS"].split("\x1f") if "CARGO_ENCODED_RUSTFLAGS" in env else shlex.split(env.get("RUSTFLAGS", ""))
    flags.extend((f"--remap-path-prefix={ROOT}=/src/loopback", f"--remap-path-prefix={cargo_home}=/src/dependencies", f"--remap-path-prefix={sysroot}=/rust-toolchain"))
    env["CARGO_ENCODED_RUSTFLAGS"] = "\x1f".join(flags)
    manifest = ROOT / "upstream/Cargo.toml"
    subprocess.run(["cargo", "build", "--manifest-path", str(manifest), "--locked", "--release", "--target", TARGET], cwd=ROOT, env=env, check=True)
    binary = ROOT / "build/cargo" / TARGET / "release/loopback"
    check_elf(binary)

    stage = ROOT / "build/package" / module
    if stage.exists():
        shutil.rmtree(stage)
    shutil.copytree(ROOT / module, stage)
    (stage / "version").write_text(version + "\n")
    (stage / "bin").mkdir()
    shutil.copyfile(binary, stage / "bin/loopback")
    (stage / "bin/loopback").chmod(0o755)
    for script in stage.rglob("*.sh"):
        script.chmod(0o755)

    notices = [
        "Third-party notices for loopback\n",
        "loopback / Unlicense\n" + (ROOT / "upstream/LICENSE").read_text(),
        "Upstream commit\n" + (ROOT / "upstream/COMMIT").read_text(),
    ]
    packages = json.loads(subprocess.check_output(["cargo", "metadata", "--manifest-path", str(manifest), "--locked", "--format-version", "1"], cwd=ROOT, env=env, text=True))["packages"]
    inventory = []
    for package in packages:
        inventory.append({key: package.get(key) for key in ("name", "version", "license", "source")})
        if package["source"] is None:
            continue
        package_dir = Path(package["manifest_path"]).parent
        for path in sorted(package_dir.iterdir()):
            if path.is_file() and path.name.upper().startswith(("LICENSE", "LICENCE", "COPYING", "NOTICE", "UNLICENSE")):
                notices.append(f"{package['name']} {package['version']} / {path.name}\n" + path.read_text())
    notices.append("Dependency inventory\n" + json.dumps(inventory, indent=2))
    for name in ("LICENSE-APACHE", "LICENSE-MIT", "COPYRIGHT"):
        path = sysroot / "share/doc/rust" / name
        if path.exists():
            notices.append(f"Rust / {name}\n" + path.read_text())
    (stage / "NOTICE").write_text("\n\n".join(notices) + "\n")

    for path in stage.rglob("*"):
        relative = path.relative_to(stage)
        if "sidestore" in str(relative).lower() or (path.is_file() and b"sidestore" in path.read_bytes().lower()):
            raise RuntimeError(f"发布资源包含旧名称：{relative}")

    release = ROOT / "release"
    release.mkdir(exist_ok=True)
    archive = release / f"{module}-{version}-ax86u.tar.gz"
    with tarfile.open(archive, "w:gz", format=tarfile.PAX_FORMAT) as output:
        output.add(stage, arcname=module, filter=tar_metadata)
    for prefix in (module, "sidestore"):
        for previous in release.glob(f"{prefix}-*-ax86u.tar.gz"):
            if previous != archive:
                previous.unlink()
    print(archive)
    print(f"{archive.stat().st_size:,} bytes; static AArch64; upstream {(ROOT / 'upstream/COMMIT').read_text().strip()}")


def tar_metadata(info):
    info.uid = info.gid = 0
    info.uname = info.gname = "root"
    info.mtime = 0
    return info


if __name__ == "__main__":
    main()
