"""Build a manual ZIP from the reviewed runtime allowlist, offline."""
import argparse
from hashlib import sha256
from io import BytesIO
from pathlib import Path
import zipfile

from build import ROOT, VERSION, runtime_data


def render():
    data = runtime_data()
    buf = BytesIO()
    with zipfile.ZipFile(buf, "w") as archive:
        for name, content in sorted(data.items()):
            entry = zipfile.ZipInfo("scripts/" + name, (1980, 1, 1, 0, 0, 0))
            entry.create_system = 0
            entry.external_attr = 32
            archive.writestr(entry, content, zipfile.ZIP_DEFLATED, compresslevel=9)
    with zipfile.ZipFile(buf) as archive:
        expected = {"scripts/" + k: v for k, v in data.items()}
        if archive.testzip() or archive.namelist() != sorted(expected):
            raise ValueError("Unexpected ZIP inventory or CRC")
        for name, content in expected.items():
            if archive.read(name) != content:
                raise ValueError(name)
    return buf.getvalue()


def main():
    release = "0.8" if VERSION == "0.8.0" else VERSION
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--verify", action="store_true")
    parser.add_argument("--output", type=Path, default=ROOT / "releases" / ("v" + release))
    args = parser.parse_args()
    name = "RydeMe.v" + release + ".zip"
    data = render()
    digest = sha256(data).hexdigest()
    files = {name: data, "SHA256SUMS.txt": (digest + "  " + name + "\n").encode()}
    if not args.verify:
        args.output.mkdir(exist_ok=True, parents=True)
        for path in files:
            if (args.output / path).exists():
                raise FileExistsError(path)
        for path, content in files.items():
            with (args.output / path).open("xb") as dest:
                dest.write(content)
    for path, content in files.items():
        if (args.output / path).read_bytes() != content:
            raise ValueError("Release differs from clean build of " + path)
    print(name, len(data), digest)


if __name__ == "__main__":
    main()
