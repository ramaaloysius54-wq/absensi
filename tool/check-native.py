"""Check Flutter ABIs and ELF load alignment inside a standalone Android APK."""
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile
import subprocess
import sys


def check(package):
    with ZipFile(package) as apk, TemporaryDirectory() as folder:
        names = apk.namelist()
        if len(names) != len(set(names)):
            raise SystemExit("Duplicate entry in APK")
        for abi, machine in (("arm64-v8a", 183), ("armeabi-v7a", 40), ("x86_64", 62)):
            prefix = f"lib/{abi}/"
            files = [item for item in names if item.startswith(prefix) and item.endswith(".so")]
            for library in ("libapp.so", "libflutter.so"):
                if prefix + library not in files:
                    raise SystemExit(f"Missing {prefix}{library}")
            for item in files:
                data = apk.read(item)
                if data[:4] != b"\x7fELF" or int.from_bytes(data[18:20], "little") != machine:
                    raise SystemExit(f"Wrong ELF architecture in {item}")
                so = Path(folder, "lib.so")
                so.write_bytes(data)
                headers = subprocess.check_output(["readelf", "-lW", str(so)], text=True)
                aligns = [int(line.split()[-1], 0) for line in headers.splitlines()
                          if line.lstrip().startswith("LOAD ")]
                if not aligns or (abi != "armeabi-v7a" and min(aligns) < 16384):
                    raise SystemExit(f"Check ELF page alignment in {item}")
                print(f"{item} · smallest LOAD alignment {min(aligns)}")


if __name__ == "__main__":
    check(sys.argv[1])
