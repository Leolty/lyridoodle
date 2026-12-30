#!/usr/bin/env python3
"""Translates the app's Metal shader for the browser, so the animals on the
project page are the ones on the Dock. Writes docs/page/coat.js."""
import json, pathlib, re

root = pathlib.Path(__file__).resolve().parent.parent
source = "".join(
    re.search(r'#"""\n(.*?)"""#', (root / f"Sources/Lyridoodle/{name}.swift").read_text(), re.S)[1]
    for name in ("Form", "Coat"))

def sub(pattern, new, flags=0):
    global source
    source, n = re.subn(pattern, new, source, flags=flags)
    assert n, f"The shader has changed. Nothing matches {pattern}"

sub(r"//.*", "")
sub(r"#include.*|using namespace.*|constant bool \w+ \[\[.*", "")
sub(r"vertex float4 tileVertex.*?\n    }\n", "", re.S)
sub(r"constexpr float3 rgb.*?\n    }\n", "", re.S)
sub(r"rgb\(0x(\w\w)(\w\w)(\w\w)\)",
    lambda m: "vec3(" + ",".join(f"{int(m[i], 16) / 255:.5f}" for i in (1, 2, 3)) + ")")

# Buffers become uniforms, so nobody has to pass them on.
sub(r"struct Skull \{.*?\};", lambda m: m[0] + "\nuniform Bone b[25];uniform Skull k;"
    "uniform vec4 info,face,paint;uniform float tall;out vec4 color_;\n", re.S)
sub(r"constant (Bone \*b|Skull &k|float4 &face|float4 &paint)(?=[,)])", "@")
own = r"\b(faceSpace|spine|sampleAt|mass|field|bodyDye|fromTip|tailDye|shadeAt|sculptHead|faceDye|lashAt|eyeColor)\("
def strip(text):
    out, at = "", 0
    for m in re.finditer(own, text):
        if m.end() < at: continue
        depth, i = 1, m.end()
        while depth:
            depth += {"(": 1, ")": -1}.get(text[i], 0)
            i += 1
        parts, level, last = [], 0, m.end()
        for j in range(m.end(), i):
            if text[j] == "(": level += 1
            if text[j] == ")": level -= 1
            if (text[j] == "," and level == 0) or j == i - 1:
                parts.append(text[last:j]); last = j + 1
        # `face` and `paint` are handed on by name only to the shading.
        gone = {"@", "b", "k"} | ({"face", "paint"} if m[1] == "shadeAt" else set())
        kept = [strip(p) for p in parts if p.strip() not in gone]
        out += text[at:m.end()] + ",".join(kept) + ")"
        at = i
    return out + text[at:]
source = strip(source)

sub(r"constant Ear &e=", "Ear e=")
sub(r"constant Ear &ear=", "Ear ear=")
sub(r"constant Ear &e", "Ear e")
sub(r"thread Field &", "inout Field ")
sub(r"thread (float3?) &", r"inout \1 ")
sub(r"constant (Dye \w+)=\{(.*?)\};", r"const \1=Dye(\2);")
sub(r"constant float3", "const vec3")
sub(r"Dye paint=\{(.*?)\};", r"Dye paint=Dye(\1);")
sub(r"Dye\{(.*?)\}(?=[;:\n])", r"Dye(\1)", re.S)
sub(r"fragment float4 draw\(.*?\) \{", "void main() {vec2 pixel=vec2(gl_FragCoord.x,tall-gl_FragCoord.y);", re.S)
sub(r"Dye (\w+)=dog\?(.*?)\s*:(yellow|brown|orange|Dye\(.*?\));", r"Dye \1;if(dog)\1=\2;else \1=\3;", re.S)
sub(r"return result;", "color_=result;")

# Words that mean something else over here.
for word in ("out", "flat", "cast"):
    source = re.sub(rf"\b{word}\b(?! vec4 color_)", word + "_", source)
sub(r"\bfloat([234])\b", r"vec\1")
sub(r"\brsqrt\b", "inversesqrt")
sub(r"\batan2\b", "atan")
sub(r"\bsmoothstep\b", "slope_")
sub(r"f\.side=(.*?);", r"f.side=\1?1:0;")
sub(r"200\*f\.side\+90", "200.*float(f.side)+90.")
sub(r"(\d)f\b", r"\1")

# Whole numbers are not numbers with a point, except where something is counted.
counted = re.compile(
    r"for\(int[^{;]*;[^;]*;[^)]*\)|\[[^\]]*\]|\bi\s*(?:==|<|>)\s*\d+|uniform Bone b\[25\]|\?1:0;|"
    r"\b[A-Za-z_]\w*|\d*\.\d*(?:e-?\d+)?|\d+e-?\d+|\d+")
source = counted.sub(lambda m: m[0] + "." if m[0].isdigit() else m[0], source)
sub(r"(vec[34] )([^;(){}\n]*?=0\.[^;(){}\n]*);", lambda m: m[1] + m[2].replace("=0.", f"={m[1].strip()}(0.)") + ";")

sub(r"f\.pad=50\.", "f.pad=vec3(50.)")

head = """precision highp float;precision highp int;
#define saturate(x) clamp(x,0.,1.)
float slope_(float a,float b,float x){float t=clamp((x-a)/(b-a),0.,1.);return t*t*(3.-2.*t);}
"""
source = re.sub(r"\n\s*\n+", "\n", re.sub(r"^    ", "", head + source, flags=re.M))
(root / "docs/page/coat.js").write_text(
    "// Translated from Sources/Lyridoodle/Form.swift and Coat.swift by Tools/shader.py.\n"
    f"export default String.raw`{source}`;\n")
