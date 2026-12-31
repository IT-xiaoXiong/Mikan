"""Translate the four small, bounded Metal passes to D3D11 full-screen pixel passes."""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / ".build/windows"
PREFIX = """#define MIKAN_CUSTOM 1
cbuffer Uniforms : register(b0) { CatParams c; };
Texture2D<float4> sourceTex : register(t0);
Texture2D<float4> atlas : register(t1);
SamplerState clamped : register(s0);
float4 triangleVS(uint vid : SV_VertexID) : SV_POSITION {
    return float4(vid == 1 ? 3.0 : -1.0, vid == 2 ? -3.0 : 1.0, 0, 1);
}
"""


def convert(src):
    s = src[src.index("struct Cap2D"):]
    pos = s.index("constant float3 kSticker")
    s = s[:pos] + PREFIX + s[pos:]
    s, count = re.subn(r"kernel void (\w+)\([^{}]*?\) \{", r"float4 \1(float4 posCS : SV_POSITION) : SV_TARGET {\n    uint2 id = uint2(posCS.xy);", s)
    if count != 4:
        raise ValueError("Check Metal entry points")
    # The same 373 vectors are bound at b0 for all four programs. Pixel
    # centers and top-left texture origins are identical on these two APIs.
    s = re.sub(r",\s*constant CatParams &c", "", s)
    s = re.sub(r",\s*c(?=[,)])", "", s)
    s = re.sub(r"constant (Cap2D|Ellip2D) &", r"\1 ", s)
    s = s.replace("constant ", "static const ").replace("uchar ", "uint ")
    s = re.sub(r"    if \(id\.x >= .*?\) return;", "", s)
    s = s.replace("uint res = out.get_width();", "uint res = uint(c.counts.z);")
    s = s.replace("uint W = out.get_width(), H = out.get_height();", "uint W = uint(c.view.x), H = W;")
    s = s.replace("uint w = src.get_width(), h = src.get_height();", "uint w = uint(c.counts.z), h = w;")
    s = re.sub(r"    constexpr sampler .*?;", "", s)
    s = s.replace("field.sample(s, texUV)", "sourceTex.SampleLevel(clamped, texUV, 0)")
    s = s.replace(", texture2d<float, access::sample> atlas", "").replace(",atlas)", ")")
    s = s.replace("atlas.sample(artwork,atlasUV,level(lod))", "atlas.SampleLevel(clamped,atlasUV,lod)")
    s = re.sub(r"src\.read\((uint2\([^)]*\)|id)\)", r"sourceTex[\1]", s)
    s = re.sub(r"out\.write\((.*?),\s*id\);\s*(?:return;)?", r"return \1;" + "\n", s)
    s = re.sub(r"dst\.write\((.*?), id\);", r"return \1;", s)
    s = s.replace("mix(", "lerp(").replace("fract(", "frac(")
    s = re.sub(r"\b(line|point|linear)\b", r"pet_\1", s)
    s = re.sub(r"float([234])\(([0-9.]+)\)", r"((float\1)\2)", s)
    # FXC evaluates both arms of a ternary. Keep both indices in range.
    s = s.replace("i < 4 ? c.sAlpha[0][i] : c.sAlpha[1][i - 4]", "c.sAlpha[i >> 2][i & 3]")
    s = s.replace("int n = int(letters[glyph-1][i]);", "uint n = letters[glyph-1][i];")
    s = s.replace("float2(n/10-3,4-n%10)", "float2(int(n/10)-3,4-int(n%10))")
    # A soft edge may cover a pixel outside every hard-part box.
    s = s.replace("float bestD = 10.0;", "float bestD = 11.0;")
    # Give FXC an explicit initialized return value through nested branches.
    for vector, name in [("float4", "expressions"), ("float3", "silverCoat"), ("float4", "workFriends")]:
        start = s.index("{", s.index(f"inline {vector} {name}(")) + 1
        end = s.index("\n}", start)
        body = s[start:end]
        if re.search(r"\b(for|while|switch)\s*\(", body):
            raise ValueError(f"Check early exits in {name}")
        body = re.sub(r"\breturn ([^;]+);", r"{ resultInk = \1; break; }", body)
        s = (s[:start] + f"\n    {vector} resultInk = 0;\n    [unroll(1)] do {{" + body
             + "\n    } while (false);\n    return resultInk;" + s[end:])
    # Older HLSL gives a 'for' index function scope. Make it block-local.
    for match in reversed(list(re.finditer(r"for \(int i = 0; i < .*?\) \{", s))):
        level, end = 1, match.end()
        while level:
            level += (s[end] == "{") - (s[end] == "}")
            end += 1
        s = s[:match.start()] + "{ " + s[match.start():end] + " }" + s[end:]
    # HLSL requires all columns, even after the 98 sentinel.
    def glyph(m):
        values = [v.strip() for v in m[1].split(",") if v.strip()]
        return "{" + ",".join(values + ["98"] * (16-len(values))) + "},"
    s, rows = re.subn(r"\{([\d, ]+98)\},", glyph, s)
    if rows != 26 or any(x in s for x in ("[[", ".write(", "constant ", "src.read")):
        raise ValueError("Unrecognized Metal layout")
    return s


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    hlsl = convert((ROOT/"Resources/Mikan.metal").read_text(encoding="utf8"))
    params = hlsl.split("struct CatParams {")[1].split("};")[0]
    fields = re.findall(r"(float4|Cap2D|Ellip2D)\s+\w+(?:\[(\d+)\])?;", params)
    vectors = sum((1 if kind == "float4" else 4) * int(count or 1) for kind, count in fields)
    host = (ROOT/"Windows/pet_host.h").read_text(encoding="utf8")
    header = params.split("Cap2D caps")[0]
    names = re.findall(r"float4\s+(\w+)", header)
    header_count = sum(int(n or 1) for n in re.findall(r"float4\s+\w+(?:\[(\d+)\])?;", header))
    if header_count != 69 or vectors != 373 or names[-9:] != [
            "traits", "clearance", "notchClip", "coatStyle", "stripe2", "neckAnchor", "eye2", "workPanel", "expression"]:
        raise ValueError("Check custom coat vectors after notchClip")
    if not re.search(rf"\bVECTORS\s*=\s*{vectors}\b", host):
        raise ValueError("Check HLSL CatParams against pet_host.h")
    (OUT / "Mikan.hlsl").write_text(hlsl, encoding="utf8")
