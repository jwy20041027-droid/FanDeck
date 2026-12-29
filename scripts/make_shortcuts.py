#!/usr/bin/env python3
"""Build and sign the FanDeck Shortcuts used by Control Center.

macOS only lists ControlWidget extensions backed by an Apple-issued signing
identity. FanDeck's local/ad-hoc build therefore exposes its four presets
through the built-in Shortcuts controls instead: each shortcut simply opens
`fandeck://<preset>`, which the running app forwards to the root helper.

Usage: python3 scripts/make_shortcuts.py
"""

from __future__ import annotations

import plistlib
import subprocess
import sys
import uuid
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "Resources" / "Shortcuts"
BUILD_DIR = ROOT / ".build" / "shortcuts-unsigned"
SHORTCUTS_CLIENT_VERSION = "5206.0.6.501"

PRESETS = [
    ("follow", "FanDeck 跟随系统", "恢复由 macOS 自动调节风扇"),
    ("low", "FanDeck 低速", "低速 · 使用 FanDeck 主界面保存的自定义转速（默认约 2,500 RPM）"),
    ("medium", "FanDeck 中速", "中速 · 使用 FanDeck 主界面保存的自定义转速（默认约 3,500 RPM）"),
    ("high", "FanDeck 高速", "高速 · 使用 FanDeck 主界面保存的自定义转速（默认约 5,500 RPM）"),
]

# SF Symbols-like glyph numbers are opaque; 59511 renders the fan-ish default
# icon, and the start colour is an ARGB value matching each FanDeck preset.
ICON_COLORS = {
    "follow": 0xFF7C83FF,
    "low": 0xFF36D6B4,
    "medium": 0xFF4FA8FF,
    "high": 0xFFFF785A,
}


def make_workflow(name: str, preset: str) -> dict:
    url_uuid = str(uuid.uuid4()).upper()
    return {
        "WFWorkflowActions": [
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.url",
                "WFWorkflowActionParameters": {
                    "UUID": url_uuid,
                    "WFURLActionURL": f"fandeck://{preset}",
                },
            },
            {
                "WFWorkflowActionIdentifier": "is.workflow.actions.openurl",
                "WFWorkflowActionParameters": {
                    "WFInput": {
                        "Value": {
                            "OutputName": "URL",
                            "OutputUUID": url_uuid,
                            "Type": "ActionOutput",
                        },
                        "WFSerializationType": "WFTextTokenAttachment",
                    }
                },
            },
        ],
        # Must match the host's Shortcuts build. Hard-coding an older client
        # version (e.g. 2700.0.4) makes Shortcuts crash while previewing the
        # import on macOS 26+.
        "WFWorkflowClientVersion": SHORTCUTS_CLIENT_VERSION,
        "WFWorkflowHasOutputFallback": False,
        "WFWorkflowIcon": {
            "WFWorkflowIconGlyphNumber": 59511,
            "WFWorkflowIconStartColor": ICON_COLORS[preset],
        },
        "WFWorkflowImportQuestions": [],
        "WFWorkflowMinimumClientVersion": 900,
        "WFWorkflowMinimumClientVersionString": "900",
        "WFWorkflowName": name,
        "WFWorkflowOutputContentItemClasses": [],
        "WFWorkflowTypes": [],
    }


def main() -> int:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    BUILD_DIR.mkdir(parents=True, exist_ok=True)
    for preset, name, _ in PRESETS:
        unsigned = BUILD_DIR / f"{name}.shortcut"
        signed = OUT_DIR / f"{name}.shortcut"
        with unsigned.open("wb") as handle:
            plistlib.dump(make_workflow(name, preset), handle, fmt=plistlib.FMT_XML)
        result = subprocess.run(
            [
                "shortcuts",
                "sign",
                # "anyone" needs Apple's online signing service (and fails when
                # CloudKit is unavailable); the local "people-who-know-me"
                # signature is sufficient for shortcuts imported on this Mac.
                "--mode",
                "people-who-know-me",
                "--input",
                str(unsigned),
                "--output",
                str(signed),
            ],
            capture_output=True,
            text=True,
        )
        if result.returncode != 0 or not signed.exists():
            sys.stderr.write(
                f"failed to sign {name}: {result.stderr or result.stdout}\n"
            )
            return 1
        print(f"signed {signed.relative_to(ROOT)} ({signed.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
