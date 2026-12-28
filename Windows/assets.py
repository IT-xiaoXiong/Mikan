"""Bundle compiled shaders and the project's own app icon in a PE."""
from pathlib import Path
import struct

out = Path(__file__).resolve().parents[1] / ".build/windows"
with (out / "shaders.h").open("w", encoding="ascii") as dst:
    for name in ["triangleVS", "buildFields", "blurFieldH", "blurFieldV", "compositeCat"]:
        data = (out / (name + ".cso")).read_bytes()
        if not data.startswith(b"DXBC"):
            raise ValueError(name)
        dst.write("static const unsigned char " + name + "[] = {\n")
        for i in range(0, len(data), 24):
            dst.write(",".join(map(str, data[i:i+24])) + ",\n")
        dst.write("};\n")


def resource(kind, identifier, payload):
    # Win32 .res record with ordinal type/name. Pad to the next DWORD.
    header = struct.pack("<IIHHHHIHHII", len(payload), 32, 0xffff, kind,
                         0xffff, identifier, 0, 0x1030 if kind else 0, 0, 0, 0)
    return header + payload + bytes(-len(payload) % 4)


sizes = [16, 32, 128, 256]
group = struct.pack("<HHH", 0, 1, len(sizes))
with (out / "Mikan.res").open("wb") as dst:
    dst.write(resource(0, 0, b""))
    for i, size in enumerate(sizes, 1):
        data = (out / "icon.iconset" / f"icon_{size}x{size}.png").read_bytes()
        group += struct.pack("<BBBBHHIH", size % 256, size % 256, 0, 0, 1, 32, len(data), i)
        dst.write(resource(3, i, data))
    dst.write(resource(14, 1, group))
