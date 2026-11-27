"""Fetch only the Windows release template from the official Godot ZIP via HTTP ranges."""

import argparse
import io
import json
import pathlib
import urllib.request
import zipfile


class RemoteZip(io.RawIOBase):
    def __init__(self, url, size):
        self.url, self.size, self.position = url, size, 0

    def seekable(self):
        return True

    def seek(self, offset, whence=0):
        self.position = offset if whence == 0 else (self.position if whence == 1 else self.size) + offset
        return self.position

    def tell(self):
        return self.position

    def read(self, count=-1):
        count = min(self.size - self.position, count if count >= 0 else self.size)
        if count <= 0:
            return b""
        request = urllib.request.Request(self.url, headers={
            "Range": f"bytes={self.position}-{self.position + count - 1}",
            "User-Agent": "shop-keeper-build",
        })
        with urllib.request.urlopen(request, timeout=120) as response:
            if response.status != 206:
                raise RuntimeError("Download server did not honor HTTP Range; refusing a full archive download")
            data = response.read()
        if len(data) != count:
            raise RuntimeError(f"Truncated HTTP range: expected {count}, got {len(data)}")
        self.position += len(data)
        return data


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", default="4.7.2")
    parser.add_argument("--output", type=pathlib.Path, default=pathlib.Path("build/templates/windows_release_x86_64.exe"))
    args = parser.parse_args()
    request = urllib.request.Request(
        f"https://api.github.com/repos/godotengine/godot-builds/releases/tags/{args.version}-stable",
        headers={"User-Agent": "shop-keeper-build"},
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        release = json.load(response)
    asset = next(asset for asset in release["assets"] if asset["name"] == f"Godot_v{args.version}-stable_export_templates.tpz")
    with zipfile.ZipFile(RemoteZip(asset["browser_download_url"], asset["size"])) as archive:
        entry = next(name for name in archive.namelist() if name.endswith("/windows_release_x86_64.exe"))
        data = archive.read(entry)  # zipfile also verifies the entry's CRC.
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_bytes(data)
    print(f"Official Godot {args.version} Windows template: {args.output} ({len(data):,} bytes)")


if __name__ == "__main__":
    main()
