"""Include third-party licensing information with local builds."""
from pathlib import Path
import sys
from bootstrap import TOOLS

licenses = [
    ("Swift 6.4.2 — Swift project authors", "swift-LICENSE.txt"),
    ("WABT 1.0.42 — Copyright 2018 WebAssembly Community Group participants", "wabt-LICENSE"),
    ("Zig 0.14.1", "ziglang/LICENSE"),
    ("NSIS 3.13 (setup only)", "nsis-3.13/COPYING"),
    ("MinGW-w64", "ziglang/lib/libc/mingw/COPYING"),
    ("LLVM libc++", "ziglang/lib/libcxx/LICENSE.TXT"),
]
for path in ["LICENSE", "LICENSE-APACHE-LLVM", "LICENSE-APACHE", "LICENSE-MIT",
             "libc-top-half/musl/COPYRIGHT", "libc-bottom-half/cloudlibc/LICENSE"]:
    licenses.append((f"WASI libc — {path}", f"ziglang/lib/libc/wasi/{path}"))

output = Path(sys.argv[1] if len(sys.argv)>1 else "dist/Windows")
with open(output / "ThirdPartyNotices.txt", "w", encoding="utf8") as dst:
    for title, name in licenses:
        dst.write(title + "\n" + (TOOLS/name).read_text(encoding="utf8") + "\n\n")
