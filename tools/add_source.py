#!/usr/bin/env python3
"""Add a CopyDrawer/*.swift file to project.pbxproj if it is not already there."""
import sys
from pathlib import Path

PBX = Path(__file__).resolve().parents[1] / "CopyDrawer.xcodeproj" / "project.pbxproj"

def next_ids(text, count):
    """Allocate unused 24-hex IDs in the C0D8… range."""
    used = set()
    i = 0
    while True:
        start = text.find("C0D8", i)
        if start < 0:
            break
        token = text[start:start+24]
        if len(token) == 24 and all(c in "0123456789ABCDEFabcdef" for c in token):
            used.add(token.upper())
        i = start + 4
    out = []
    n = 0x100
    while len(out) < count:
        cand = f"C0D80000000000000000{n:04X}"
        n += 1
        if cand not in used:
            out.append(cand)
            used.add(cand)
    return out

def main(names):
    t = PBX.read_text()
    added = []
    for name in names:
        if f"/* {name} */" in t:
            print(f"already in pbxproj: {name}")
            continue
        file_id, build_id = next_ids(t, 2)
        t = t.replace(
            "/* End PBXBuildFile section */",
            f"\t\t{build_id} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_id} /* {name} */; }};\n/* End PBXBuildFile section */",
            1,
        )
        t = t.replace(
            "/* End PBXFileReference section */",
            f"\t\t{file_id} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = \"<group>\"; }};\n/* End PBXFileReference section */",
            1,
        )
        # Insert into CopyDrawer group: after last known new file, else after PopoverController
        group_anchor = "\t\t\t\tC0D8000000000000000000A4 /* CopyDrawerIntents.swift */,\n"
        if group_anchor not in t:
            group_anchor = "\t\t\t\tAFAFDB77ADA728A2DDED88D4 /* PopoverController.swift */,\n"
        t = t.replace(
            group_anchor,
            group_anchor + f"\t\t\t\t{file_id} /* {name} */,\n",
            1,
        )
        src_anchor = "\t\t\t\tC0D8000000000000000000B4 /* CopyDrawerIntents.swift in Sources */,\n"
        if src_anchor not in t:
            src_anchor = "\t\t\t\t5A048A5962D239BE0A1D024E /* SettingsView.swift in Sources */,\n"
        t = t.replace(
            src_anchor,
            src_anchor + f"\t\t\t\t{build_id} /* {name} in Sources */,\n",
            1,
        )
        added.append(name)
        print(f"added {name} file={file_id} build={build_id}")
        # IDs are based on current text; loop continues on updated t
    if added:
        PBX.write_text(t)
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
