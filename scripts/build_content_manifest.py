#!/usr/bin/env python3
"""Validate FitTrack ContentBundle JSON files and generate/check manifest.json.

Usage:
  python3 scripts/build_content_manifest.py          # Update manifest.json (bumps contentVersion if hashes changed)
  python3 scripts/build_content_manifest.py --check  # Validate schemas, SHA-256 digests, and byte sizes without writing
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
BUNDLE_DIR = REPO_ROOT / "FitTrack" / "Resources" / "ContentBundle"
MANIFEST_PATH = BUNDLE_DIR / "manifest.json"

REQUIRED_FILES = [
    "exercises.json",
    "exercise_aliases.json",
    "exercise_names_vi.json",
    "exercise_guides.json",
    "programs.json",
    "mobility_pools.json",
    "ai_coach_config.json",
    "feature_flags.json",
    "l10n_overrides.json",
]

SEMVER_RE = re.compile(r"^\d+\.\d+(\.\d+)?$")

VALID_STRESS_TAGS = frozenset({
    "lumbarAxialCompression",
    "lumbarShearHinge",
    "lumbarFlexionRotation",
    "lumbarHyperextension",
    "deepKneeFlexion",
    "patellarShear",
    "highImpactLower",
    "overheadShoulderLoad",
    "anteriorShoulderStress",
    "shoulderExternalRotationBar",
    "wristExtensionLoad",
    "elbowFlexionShear",
    "deepHipFlexionAdduction",
    "hipFlexorLoad",
    "ankleDorsiflexionAchilles",
    "cervicalTrapCompression",
})


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(65536), b""):
            h.update(chunk)
    return h.hexdigest()


def load_json(path: Path) -> Any:
    try:
        with path.open("r", encoding="utf-8") as f:
            return json.load(f)
    except Exception as exc:
        raise ValueError(f"Invalid JSON in {path.name}: {exc}") from exc


def validate_content_file(name: str, data: Any) -> None:
    if name == "exercises.json":
        if not isinstance(data, list) or not data:
            raise ValueError("exercises.json must be a non-empty array")
        for idx, item in enumerate(data):
            if not isinstance(item, dict):
                raise ValueError(f"exercises.json[{idx}] must be an object")
            for key in ("id", "name", "muscleGroup", "equipment", "kind"):
                if key not in item or not isinstance(item[key], str) or not item[key].strip():
                    raise ValueError(f"exercises.json[{idx}] missing non-empty string '{key}'")
            if "stressTags" in item and item["stressTags"] is not None:
                tags = item["stressTags"]
                if not isinstance(tags, list) or not all(isinstance(t, str) for t in tags):
                    raise ValueError(f"exercises.json[{idx}]['stressTags'] must be an array of strings")
                unknown = sorted(set(tags) - VALID_STRESS_TAGS)
                if unknown:
                    raise ValueError(
                        f"exercises.json[{idx}] ('{item['id']}') has unknown stressTags: {unknown}"
                    )

    elif name == "exercise_aliases.json":
        if not isinstance(data, dict):
            raise ValueError("exercise_aliases.json must be an object")
        for ex_id, alias_list in data.items():
            if not isinstance(ex_id, str) or not ex_id.strip():
                raise ValueError(f"exercise_aliases.json key must be a non-empty string (got {ex_id!r})")
            if not isinstance(alias_list, list) or not all(isinstance(a, str) and a.strip() for a in alias_list):
                raise ValueError(f"exercise_aliases.json['{ex_id}'] must be an array of non-empty strings")

    elif name == "exercise_names_vi.json":
        if not isinstance(data, dict):
            raise ValueError("exercise_names_vi.json must be an object")
        for ex_id, vi_name in data.items():
            if not isinstance(ex_id, str) or not ex_id.strip():
                raise ValueError(f"exercise_names_vi.json key must be a non-empty string (got {ex_id!r})")
            if not isinstance(vi_name, str) or not vi_name.strip():
                raise ValueError(f"exercise_names_vi.json['{ex_id}'] must be a non-empty string")

    elif name == "exercise_guides.json":
        if not isinstance(data, dict):
            raise ValueError("exercise_guides.json must be an object")
        for lang in ("en", "vi"):
            lang_map = data.get(lang)
            if not isinstance(lang_map, dict):
                raise ValueError(f"exercise_guides.json['{lang}'] must be an object")
            for ex_id, steps in lang_map.items():
                if not isinstance(ex_id, str) or not isinstance(steps, list) or not all(isinstance(s, str) for s in steps):
                    raise ValueError(f"exercise_guides.json['{lang}']['{ex_id}'] must be an array of strings")

    elif name == "programs.json":
        if not isinstance(data, list) or not data:
            raise ValueError("programs.json must be a non-empty array")
        for idx, prog in enumerate(data):
            if not isinstance(prog, dict):
                raise ValueError(f"programs.json[{idx}] must be an object")
            for key in ("id", "titleKey", "days"):
                if key not in prog:
                    raise ValueError(f"programs.json[{idx}] missing '{key}'")
            if not isinstance(prog["days"], list) or not prog["days"]:
                raise ValueError(f"programs.json[{idx}]['days'] must be a non-empty array")

    elif name == "mobility_pools.json":
        if not isinstance(data, dict):
            raise ValueError("mobility_pools.json must be an object")
        for pool_name in ("warmup", "cooldown"):
            pool = data.get(pool_name)
            if not isinstance(pool, dict) or not pool:
                raise ValueError(f"mobility_pools.json['{pool_name}'] must be a non-empty object")
            for profile, specs in pool.items():
                if not isinstance(specs, list):
                    raise ValueError(f"mobility_pools.json['{pool_name}']['{profile}'] must be an array")
                for s_idx, spec in enumerate(specs):
                    if not isinstance(spec, dict) or "exerciseId" not in spec or "repRange" not in spec:
                        raise ValueError(f"mobility_pools.json['{pool_name}']['{profile}'][{s_idx}] invalid")

    elif name == "ai_coach_config.json":
        if not isinstance(data, dict):
            raise ValueError("ai_coach_config.json must be an object")
        for key in ("primaryModels", "backupModels"):
            models = data.get(key)
            if not isinstance(models, list) or not models:
                raise ValueError(f"ai_coach_config.json['{key}'] must be a non-empty array")
            for m in models:
                if not isinstance(m, dict) or "model" not in m or "thinkingLevel" not in m:
                    raise ValueError(f"ai_coach_config.json['{key}'] entries require 'model' and 'thinkingLevel'")
        for key in ("hedgeDelaySeconds", "requestTimeoutSeconds", "overallSuggestDeadlineSeconds"):
            val = data.get(key)
            if not isinstance(val, (int, float)) or val <= 0:
                raise ValueError(f"ai_coach_config.json['{key}'] must be a positive number")
        live = data.get("liveCoach")
        if not isinstance(live, dict):
            raise ValueError("ai_coach_config.json['liveCoach'] must be an object")

    elif name == "feature_flags.json":
        if not isinstance(data, dict):
            raise ValueError("feature_flags.json must be an object")
        for key in ("aiAutofillEnabled", "liveCoachEnabled", "spotifyBarEnabled", "mobilityPrescriptionsEnabled"):
            if not isinstance(data.get(key), bool):
                raise ValueError(f"feature_flags.json['{key}'] must be a boolean")
        ann = data.get("announcement")
        if ann is not None and not isinstance(ann, dict):
            raise ValueError("feature_flags.json['announcement'] must be null or an object")

    elif name == "l10n_overrides.json":
        if not isinstance(data, dict):
            raise ValueError("l10n_overrides.json must be an object")
        for lang in ("en", "vi"):
            mapping = data.get(lang)
            if not isinstance(mapping, dict) or not all(isinstance(k, str) and isinstance(v, str) for k, v in mapping.items()):
                raise ValueError(f"l10n_overrides.json['{lang}'] must be a string-to-string object")


def compute_files_metadata() -> dict[str, dict[str, Any]]:
    files_meta: dict[str, dict[str, Any]] = {}
    loaded: dict[str, Any] = {}
    for name in REQUIRED_FILES:
        path = BUNDLE_DIR / name
        if not path.is_file():
            raise FileNotFoundError(f"Missing required content bundle file: {path}")
        payload = load_json(path)
        validate_content_file(name, payload)
        loaded[name] = payload
        files_meta[name] = {
            "sha256": sha256_file(path),
            "sizeBytes": path.stat().st_size,
        }
    exercise_ids = {item["id"] for item in loaded["exercises.json"]}
    unknown_vi_ids = sorted(set(loaded["exercise_names_vi.json"].keys()) - exercise_ids)
    if unknown_vi_ids:
        raise ValueError(f"exercise_names_vi.json contains unknown exercise IDs: {unknown_vi_ids[:10]}")
    return files_meta


def validate_manifest_structure(manifest: Any) -> None:
    if not isinstance(manifest, dict):
        raise ValueError("manifest.json must be an object")
    for key in ("schemaVersion", "contentVersion"):
        if not isinstance(manifest.get(key), int) or manifest[key] < 1:
            raise ValueError(f"manifest.json['{key}'] must be a positive integer")
    min_ver = manifest.get("minAppVersion")
    if not isinstance(min_ver, str) or not SEMVER_RE.match(min_ver):
        raise ValueError(f"manifest.json['minAppVersion'] must be semver (got {min_ver!r})")
    for key in ("publishedAt", "titleEN", "titleVI", "releaseNotesEN", "releaseNotesVI"):
        if not isinstance(manifest.get(key), str):
            raise ValueError(f"manifest.json['{key}'] must be a string")
    if not isinstance(manifest.get("files"), dict):
        raise ValueError("manifest.json['files'] must be an object")


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate and build FitTrack ContentBundle manifest.json")
    parser.add_argument("--check", action="store_true", help="Validate only; do not modify manifest.json")
    parser.add_argument("--min-app-version", default="2.2.0", help="Minimum compatible app version")
    args = parser.parse_args()

    if not BUNDLE_DIR.is_dir():
        print(f"ERROR: Bundle directory does not exist: {BUNDLE_DIR}", file=sys.stderr)
        return 1

    try:
        computed_files = compute_files_metadata()
    except Exception as exc:
        print(f"ERROR: Content validation failed: {exc}", file=sys.stderr)
        return 1

    existing: dict[str, Any] | None = None
    if MANIFEST_PATH.is_file():
        try:
            existing = load_json(MANIFEST_PATH)
            validate_manifest_structure(existing)
        except Exception as exc:
            if args.check:
                print(f"ERROR: Existing manifest.json is invalid: {exc}", file=sys.stderr)
                return 1
            print(f"WARN: Rebuilding invalid manifest.json ({exc})", file=sys.stderr)
            existing = None

    if args.check:
        if existing is None:
            print("ERROR: manifest.json is missing", file=sys.stderr)
            return 1
        recorded = existing["files"]
        if set(recorded.keys()) != set(computed_files.keys()):
            print(
                f"ERROR: manifest.json files mismatch. Expected {sorted(computed_files.keys())}, got {sorted(recorded.keys())}",
                file=sys.stderr,
            )
            return 1
        for name, meta in computed_files.items():
            if recorded.get(name) != meta:
                print(
                    f"ERROR: Digest/size mismatch for {name}. manifest={recorded.get(name)}, actual={meta}",
                    file=sys.stderr,
                )
                return 1
        total_bytes = sum(m["sizeBytes"] for m in computed_files.values())
        print(f"OK: ContentBundle v{existing['contentVersion']} valid ({len(computed_files)} files, {total_bytes} bytes)")
        return 0

    changed = existing is None or existing.get("files") != computed_files
    if existing is None:
        version = 1
        title_en = "Initial FitTrack Content Bundle"
        title_vi = "Gói nội dung FitTrack ban đầu"
        notes_en = "Includes built-in exercises, form guides, workout programs, mobility pools, and AI coach defaults."
        notes_vi = "Bao gồm bài tập mặc định, hướng dẫn kỹ thuật, chương trình tập, bài khởi động/giãn cơ và cấu hình AI coach."
        published_at = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        min_app_version = args.min_app_version
    elif changed:
        version = int(existing["contentVersion"]) + 1
        title_en = existing.get("titleEN") or f"Content Update v{version}"
        title_vi = existing.get("titleVI") or f"Cập nhật nội dung v{version}"
        notes_en = existing.get("releaseNotesEN") or "Updated exercises, guides, programs, or coach configuration."
        notes_vi = existing.get("releaseNotesVI") or "Đã cập nhật bài tập, hướng dẫn, chương trình hoặc cấu hình coach."
        published_at = dt.datetime.now(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
        min_app_version = existing.get("minAppVersion") or args.min_app_version
    else:
        version = int(existing["contentVersion"])
        title_en = existing["titleEN"]
        title_vi = existing["titleVI"]
        notes_en = existing["releaseNotesEN"]
        notes_vi = existing["releaseNotesVI"]
        published_at = existing["publishedAt"]
        min_app_version = existing["minAppVersion"]

    manifest = {
        "schemaVersion": 1,
        "contentVersion": version,
        "minAppVersion": min_app_version,
        "publishedAt": published_at,
        "titleEN": title_en,
        "titleVI": title_vi,
        "releaseNotesEN": notes_en,
        "releaseNotesVI": notes_vi,
        "files": computed_files,
    }

    with MANIFEST_PATH.open("w", encoding="utf-8", newline="\n") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")

    total_bytes = sum(m["sizeBytes"] for m in computed_files.values())
    status = "updated" if changed else "unchanged"
    print(f"OK: manifest.json {status} (contentVersion={version}, {len(computed_files)} files, {total_bytes} bytes)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
