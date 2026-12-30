"""Bundle compiled shaders, artwork and sounds in the Windows executables."""
from pathlib import Path
import struct
import plistlib
import json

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


# VS_VERSION_INFO uses UTF-16LE and aligned nodes. Use the same product
# version and build as Info.plist so Explorer can identify each release.
info = plistlib.loads((out.parents[1]/"Resources/Info.plist").read_bytes())
version = info["CFBundleShortVersionString"]
(out / "product.h").write_text(
    f'#define MIKAN_VERSION "{version}"\n#define MIKAN_VERSION_W L"{version}"\n', encoding="ascii")
build = int(info["CFBundleVersion"])
(out / "version.nsh").write_text(
    f'!define MIKAN_VERSION "{version}"\n!define MIKAN_BUILD {build}\n', encoding="ascii")


def wide(s):
    return (s + "\0").encode("utf-16le")


def node(key, value=b"", children=()):
    text = isinstance(value, str)
    data = wide(value) if text else value
    block = struct.pack("<HHH", 0, len(data)//2 if text else len(data), int(text)) + wide(key)
    for item in (data, *children):
        block += bytes(-len(block) % 4) + item
    return struct.pack("<H", len(block)) + block[2:]


def version_record():
    major, minor, patch = map(int, version.split("."))
    ms, ls = (major << 16) | minor, (patch << 16) | build
    fixed = struct.pack("<13I", 0xfeef04bd, 0x10000, ms, ls, ms, ls, 63, 0, 0x40004, 1, 0, 0, 0)
    values = {"ProductName": "Mikan", "FileDescription": "蜜柑 · Mikan",
              "ProductVersion": version, "FileVersion": f"{version}.{build}",
              "LegalCopyright": "Copyright (c) 2026 Mikan contributors"}
    table = node("040904B0", children=[node(k,v) for k,v in values.items()])
    languages = node("Translation", struct.pack("<HH", 0x0409, 1200))
    return node("VS_VERSION_INFO", fixed, [node("StringFileInfo", children=[table]),
                                         node("VarFileInfo", children=[languages])])


sizes = [16, 32, 128, 256]
group = struct.pack("<HHH", 0, 1, len(sizes))
workmates = (out.parents[1] / "Resources/Workmates.rgba").read_bytes()
if len(workmates) != sum(4 * side * side for side in (256, 128, 64, 32, 16)):
    raise ValueError("Expected five tightly packed RGBA8 levels in Workmates.rgba")
with (out / "Mikan.res").open("wb") as dst:
    dst.write(resource(0, 0, b""))
    for i, size in enumerate(sizes, 1):
        data = (out / "icon.iconset" / f"icon_{size}x{size}.png").read_bytes()
        group += struct.pack("<BBBBHHIH", size % 256, size % 256, 0, 0, 1, 32, len(data), i)
        dst.write(resource(3, i, data))
    dst.write(resource(14, 1, group))
    dst.write(resource(16, 1, version_record()))
    dst.write(resource(10, 1, workmates))  # RT_RCDATA, shared by the app and D3D tests

# Bundle the same table as the macOS app. Keep keys sorted for wcscmp.
translations = json.loads((out.parents[1] / "Resources/Interface.json").read_text(encoding="utf-8"))
with (out / "translations.h").open("w", encoding="utf-8") as dst:
    dst.write("static const struct { const wchar_t *source,*translation; } strings[]={\n")
    for key, text in sorted(translations.items(), key=lambda row: row[0].encode("utf-16-be")):
        dst.write("    {L%s,L%s},\n" % (json.dumps(key, ensure_ascii=False), json.dumps(text, ensure_ascii=False)))
    dst.write("};\n")

with (out / "extras.h").open("w", encoding="ascii") as dst:
    items = {"faces": out.parents[1] / "Resources/Cats.png", "itemFrames": out / "items.png"}
    items.update({f"cue{i}": out / f"cue{i}.wav" for i in range(1, 21)})
    for name, path in items.items():
        data = path.read_bytes()
        dst.write(f"static const unsigned char {name}[] = {{\n")
        for i in range(0, len(data), 24):
            dst.write(",".join(map(str, data[i:i+24])) + ",\n")
        dst.write("};\n")
