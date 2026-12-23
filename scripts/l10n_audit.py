#!/usr/bin/env python3
"""Audit and batch-export FitTrack localization catalogs.

Usage:
  python scripts/l10n_audit.py --verify
  python scripts/l10n_audit.py --dump-batch 1a [--out path.json]
  python scripts/l10n_audit.py --dump-batch 1b [--out path.json]
  python scripts/l10n_audit.py --dump-batch 1c [--out path.json]
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import Counter
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
MAIN_XCSTRINGS = REPO_ROOT / "FitTrack" / "Resources" / "Localizable.xcstrings"
WIDGET_XCSTRINGS = REPO_ROOT / "FitTrackWidgets" / "Resources" / "Localizable.xcstrings"
EXERCISES_JSON = REPO_ROOT / "FitTrack" / "Resources" / "ContentBundle" / "exercises.json"
EXERCISE_NAMES_VI_JSON = REPO_ROOT / "FitTrack" / "Resources" / "ContentBundle" / "exercise_names_vi.json"

# Matches Apple printf-style format specifiers (skipping literal %% and prose percentages like "100% Free")
FORMAT_SPEC_RE = re.compile(
    r"%(?:(?:\d+)\$)?[-+#0]*(?:\d+|\*)?(?:\.(?:\d+|\*))?(?:hh|h|ll|l|q|z|t|j)?[@dDiIuUxXoOeEfFgGcCsSpaA%]"
)


def extract_specifiers(text: str) -> list[str]:
    specs = []
    for m in FORMAT_SPEC_RE.finditer(text):
        tok = m.group(0)
        if tok == "%%":
            continue
        specs.append(tok)
    return specs


def load_xcstrings(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text(encoding="utf-8"))


def get_vi_value(entry: dict[str, Any]) -> str | None:
    loc = entry.get("localizations", {}).get("vi", {})
    unit = loc.get("stringUnit")
    if isinstance(unit, dict):
        return unit.get("value")
    return None


def get_en_value(key: str, entry: dict[str, Any]) -> str:
    loc = entry.get("localizations", {}).get("en", {})
    unit = loc.get("stringUnit")
    if isinstance(unit, dict) and isinstance(unit.get("value"), str):
        return unit["value"]
    return key


def verify_xcstrings(path: Path, label: str) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    warnings: list[str] = []
    data = load_xcstrings(path)
    strings = data.get("strings", {})

    for key, entry in strings.items():
        vi = get_vi_value(entry)
        en = get_en_value(key, entry)
        if vi is None or not vi.strip():
            errors.append(f"[{label}] Empty or missing VI for key: {key!r}")
            continue
        en_specs = extract_specifiers(en)
        vi_specs = extract_specifiers(vi)
        if Counter(en_specs) != Counter(vi_specs):
            errors.append(
                f"[{label}] Format specifier mismatch for {key!r}: EN={en_specs} vs VI={vi_specs} (VI={vi!r})"
            )
        if len(en) <= 18 and len(en) >= 4 and len(vi) > len(en) * 1.8 and (len(vi) - len(en)) >= 8:
            ratio = len(vi) / len(en)
            warnings.append(
                f"[{label}] Truncation risk ({ratio:.1f}x): {en!r} ({len(en)}) -> {vi!r} ({len(vi)})"
            )
    return errors, warnings


def classify_swift_file(rel: str) -> str:
    if "Injury" in rel:
        return "Injury"
    if "Survey" in rel or "Onboarding" in rel or "Personalization" in rel or "FitnessProfile" in rel:
        return "Survey & Profile"
    if "Views/Workout" in rel or "RestTimer" in rel or "LiveActivity" in rel or "Audio" in rel:
        return "Workout & Rest"
    if "Coach" in rel or "AI" in rel:
        return "AI Coach"
    if "Views/Settings" in rel or "ContentUpdate" in rel or "UpdateChecker" in rel or "Diagnostics" in rel:
        return "Settings & Updates"
    if "Views/Stats" in rel or "Analytics" in rel:
        return "Stats & Analytics"
    if "Views/Home" in rel or "HealthKit" in rel or "Programs" in rel or "Program" in rel:
        return "Home & Programs"
    if "Views/Exercises" in rel or "Exercise" in rel:
        return "Exercises & Library"
    return "Models & Shared"


AREA_PRIORITY = [
    "Injury",
    "Survey & Profile",
    "Workout & Rest",
    "AI Coach",
    "Settings & Updates",
    "Stats & Analytics",
    "Home & Programs",
    "Exercises & Library",
    "Models & Shared",
    "Unmatched/Dynamic",
]

BATCH_AREAS = {
    "1a": ["Injury", "Survey & Profile", "Workout & Rest"],
    "1b": ["AI Coach", "Settings & Updates", "Stats & Analytics"],
    "1c": ["Home & Programs", "Exercises & Library", "Models & Shared", "Unmatched/Dynamic"],
}


def map_keys_to_primary_area(main_strings: dict[str, Any]) -> tuple[dict[str, str], dict[str, list[str]]]:
    swift_files = sorted((REPO_ROOT / "FitTrack").rglob("*.swift"))
    key_areas: dict[str, set[str]] = {k: set() for k in main_strings}
    for sf in swift_files:
        rel = sf.relative_to(REPO_ROOT / "FitTrack").as_posix()
        area = classify_swift_file(rel)
        text = sf.read_text(encoding="utf-8", errors="ignore")
        lits = set(re.findall(r'"((?:[^"\\]|\\.)*)"', text))
        for lit in lits:
            if lit in key_areas:
                key_areas[lit].add(area)

    primary: dict[str, str] = {}
    all_areas: dict[str, list[str]] = {}
    for k, areas in key_areas.items():
        if not areas:
            primary[k] = "Unmatched/Dynamic"
            all_areas[k] = ["Unmatched/Dynamic"]
        else:
            ordered = sorted(areas, key=lambda a: AREA_PRIORITY.index(a))
            primary[k] = ordered[0]
            all_areas[k] = ordered
    return primary, all_areas


def cmd_verify() -> int:
    errors: list[str] = []
    warnings: list[str] = []

    e, w = verify_xcstrings(MAIN_XCSTRINGS, "Main")
    errors.extend(e)
    warnings.extend(w)

    e, w = verify_xcstrings(WIDGET_XCSTRINGS, "Widgets")
    errors.extend(e)
    warnings.extend(w)

    exercises = json.loads(EXERCISES_JSON.read_text(encoding="utf-8"))
    ex_ids = {item["id"] for item in exercises}
    vi_names = json.loads(EXERCISE_NAMES_VI_JSON.read_text(encoding="utf-8"))
    if not isinstance(vi_names, dict):
        errors.append("[ExercisesVI] exercise_names_vi.json must be a JSON object")
    else:
        for ex_id, vi_val in vi_names.items():
            if not isinstance(ex_id, str) or not ex_id.strip():
                errors.append(f"[ExercisesVI] Invalid key: {ex_id!r}")
            elif ex_id not in ex_ids:
                errors.append(f"[ExercisesVI] Unknown exercise ID: {ex_id!r}")
            if not isinstance(vi_val, str) or not vi_val.strip():
                errors.append(f"[ExercisesVI] Empty VI name for {ex_id!r}")

    main_count = len(load_xcstrings(MAIN_XCSTRINGS).get("strings", {}))
    widget_count = len(load_xcstrings(WIDGET_XCSTRINGS).get("strings", {}))
    print(f"Summary: Main={main_count} keys, Widgets={widget_count} keys, ExercisesVI={len(vi_names)}/{len(ex_ids)}")
    print(f"Errors: {len(errors)}, Truncation warnings: {len(warnings)}")
    for err in errors:
        print(f"  ERROR: {err}", file=sys.stderr)
    for warn in warnings[:25]:
        print(f"  WARN: {warn}")
    if len(warnings) > 25:
        print(f"  ... ({len(warnings) - 25} more truncation warnings)")
    return 1 if errors else 0


def cmd_dump_batch(batch: str, out_path: str | None) -> int:
    main_strings = load_xcstrings(MAIN_XCSTRINGS).get("strings", {})
    widget_strings = load_xcstrings(WIDGET_XCSTRINGS).get("strings", {})
    primary, all_areas = map_keys_to_primary_area(main_strings)

    target_areas = BATCH_AREAS[batch]
    sections: dict[str, list[dict[str, Any]]] = {}
    if batch == "1a":
        sections["Widgets"] = [
            {
                "key": k,
                "en": get_en_value(k, v),
                "vi": get_vi_value(v) or "",
            }
            for k, v in widget_strings.items()
        ]
    for area in target_areas:
        sections[area] = []
    for k, entry in main_strings.items():
        p_area = primary[k]
        if p_area in target_areas:
            sections[p_area].append({
                "key": k,
                "en": get_en_value(k, entry),
                "vi": get_vi_value(entry) or "",
                "areas": all_areas[k],
            })

    payload = {
        "batch": batch,
        "counts": {name: len(items) for name, items in sections.items()},
        "sections": sections,
    }
    text = json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
    if out_path:
        Path(out_path).write_text(text, encoding="utf-8", newline="\n")
        print(f"Wrote batch {batch} dump to {out_path}: {payload['counts']}")
    else:
        print(text)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="FitTrack localization audit & batch dump CLI")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--verify", action="store_true", help="Validate xcstrings and exercise_names_vi.json")
    group.add_argument("--dump-batch", choices=["1a", "1b", "1c"], help="Dump deduplicated UI copy batch as JSON")
    parser.add_argument("--out", help="Optional output file path for --dump-batch")
    args = parser.parse_args()

    if args.verify:
        return cmd_verify()
    return cmd_dump_batch(args.dump_batch, args.out)


if __name__ == "__main__":
    raise SystemExit(main())
