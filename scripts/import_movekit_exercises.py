#!/usr/bin/env python3
"""Import MoveKit exercise metadata into FitTrack-iOS and simplefittrack.

Exercise metadata adapted from MoveKit (https://movekit.com), licensed under CC BY 4.0.
Media, preview, and poster URLs are strictly excluded.

Usage:
  python scripts/import_movekit_exercises.py --dry-run
  python scripts/import_movekit_exercises.py --apply
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import unicodedata
from collections import Counter
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
MOVEKIT_PATH = REPO_ROOT / "_tmp_movekit" / "exercises.json"
DEDUP_REPORT_PATH = REPO_ROOT / "_tmp_movekit" / "dedup_report.json"

IOS_EXERCISES_PATH = REPO_ROOT / "FitTrack" / "Resources" / "ContentBundle" / "exercises.json"
IOS_ALIASES_PATH = REPO_ROOT / "FitTrack" / "Resources" / "ContentBundle" / "exercise_aliases.json"
IOS_SEED_SWIFT_PATH = REPO_ROOT / "FitTrack" / "Services" / "SeedData.swift"
IOS_L10N_SWIFT_PATH = REPO_ROOT / "FitTrack" / "Services" / "AppLocalization.swift"

WEB_ROOT = REPO_ROOT.parent / "simplefittrack"
WEB_SEED_TS_PATH = WEB_ROOT / "src" / "utils" / "seedData.ts"
WEB_MOVEKIT_TS_PATH = WEB_ROOT / "src" / "utils" / "movekitExercises.ts"

VALID_MUSCLE_GROUPS = frozenset({
    "Chest",
    "Front delts",
    "Middle delts",
    "Rear delts",
    "Biceps",
    "Triceps",
    "Forearms",
    "Lats",
    "Upper back",
    "Lower back",
    "Neck",
    "Abs",
    "Glutes",
    "Hamstrings",
    "Quadriceps",
    "Abductors",
    "Adductors",
    "Calves",
    "Olympic",
    "Full-body",
    "Other",
    "Cardio",
})

VALID_KINDS = frozenset({"strength", "reps", "cardio"})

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

VARIATION_RE = re.compile(
    r"\bVariation\s+(One|Two|Three|Four|Five|Six|Seven|Eight|Nine|Ten|\d+)\b",
    re.IGNORECASE,
)

LOADED_EQUIPMENT = frozenset({
    "Barbell",
    "Dumbbell",
    "Kettlebell",
    "Cable",
    "Machine",
    "EZ Bar",
    "Smith Machine",
    "Weight Plate",
    "Medicine Ball",
    "Sled",
    "Wrist Roller",
    "Backpack",
})

REPS_DEFAULT_EQUIPMENT = frozenset({
    "Bodyweight",
    "Resistance Band",
    "Suspension Straps",
    "Slider",
    "Stability Ball",
    "Foam Roller",
    "Towel",
    "Dowel",
    "Jump Rope",
    "Battle Ropes",
})

BW_ANCHORS = frozenset({
    "Bench",
    "Box",
    "Chair",
    "Wall",
    "Pull-up Bar",
    "Dip Bars",
    "Pole",
    "Stability Ball",
    "Barbell",
    "Squat Rack",
})

PASSIVE_FIXTURES = frozenset({
    "Bench",
    "Box",
    "Chair",
    "Wall",
    "Squat Rack",
    "Pull-up Bar",
    "Dip Bars",
    "Landmine",
    "Pole",
})

LOAD_PRIORITY = [
    "Barbell",
    "Dumbbell",
    "Kettlebell",
    "Cable Machine",
    "Machine",
    "Band",
    "Suspension Straps",
    "Medicine Ball",
    "Weight Plate",
    "Sled",
    "Battle Ropes",
    "Wrist Roller",
    "Backpack",
    "Slider",
    "Stability Ball",
    "Foam Roller",
    "Towel",
    "Dowel",
    "Bodyweight",
]

EQUIP_NORMALIZE = {
    "Cable Machine": "Cable",
    "Band": "Resistance Band",
    "Bicycle": "Stationary Bike",
    "Pull-up Bar": "Bodyweight",
    "Dip Bars": "Bodyweight",
    "Bench": "Bodyweight",
    "Box": "Bodyweight",
    "Chair": "Bodyweight",
    "Wall": "Bodyweight",
    "Squat Rack": "Bodyweight",
    "Pole": "Bodyweight",
    "Landmine": "Barbell",
}

REP_CARDIO_RE = re.compile(
    r"\b(burpee|jumping[\s-]?jack|jump[\s-]?rope|mountain[\s-]?climber|high[\s-]?knee|"
    r"bear[\s-]?crawl|shadow[\s-]?box|squat[\s-]?thrust|battle[\s-]?rope)\b",
    re.IGNORECASE,
)

DISTANCE_CARDIO_RE = re.compile(
    r"\b(run|running|jog|walk|hik|cycl|bike|ride|spin|swim|row|elliptical|"
    r"stair|climber|ski[\s-]?erg|arc[\s-]?trainer|treadmill|versaclimber)\b",
    re.IGNORECASE,
)

OLYMPIC_RE = re.compile(r"\b(clean|snatch|jerk)\b", re.IGNORECASE)

LAT_KEYWORDS_RE = re.compile(
    r"\blat\b|pulldown|pull-down|pull-up|pull up|pullup|chin-up|chin up|chinup|"
    r"pullover|straight-arm|straight arm|single-arm.*row|one-arm.*row|"
    r"dumbbell row|meadows row|kroc row|muscle-up|muscle up|rope climb|underhand.*row",
    re.IGNORECASE,
)

UPPER_BACK_KEYWORDS_RE = re.compile(
    r"barbell.*row|bent-over.*row|bent over.*row|pendlay|t-bar|chest-supported|"
    r"chest supported|seal row|seated.*row|cable.*row|inverted row|trx row|"
    r"suspension.*row|shrug|kelso|scapular|wall slide|face pull|rhomboid|"
    r"thoracic|\btrap|high row|wide-grip.*row|wide grip.*row|band pull-apart|pull apart",
    re.IGNORECASE,
)

REAR_DELT_KEYWORDS_RE = re.compile(
    r"rear delt|reverse fly|reverse pec|face pull|pull-apart|pull apart|"
    r"external rotation|cuban|bent-over.*raise|bent over.*raise|prone [ytw]|"
    r"posterior|rear lateral",
    re.IGNORECASE,
)

FRONT_DELT_KEYWORDS_RE = re.compile(
    r"front raise|anterior|overhead.*press|shoulder press|military press|"
    r"arnold press|pike push|handstand|landmine press|z[\s-]?press|push press|"
    r"bradford|seated.*press|standing.*press|press.*shoulder",
    re.IGNORECASE,
)

MIDDLE_DELT_KEYWORDS_RE = re.compile(
    r"lateral raise|side raise|upright row|scaption|y-raise|lu raise|side lateral",
    re.IGNORECASE,
)

# Pass 3 curated overrides: movekit_slug -> existing FitTrack anchor ID
MANUAL_DUPLICATE_MAP: dict[str, str] = {
    "trail-run": "outdoor-running",
    "treadmill-run": "outdoor-running",
    "rowing-machine-steady-state": "rowing-machine",
    "barbell-back-squat": "back-squat-barbell",
    "weighted-pull-ups": "pull-up",
    "conventional-deadlift": "deadlift-barbell",
    "barbell-deadlift": "deadlift-barbell",
    "pull-up-bodyweight": "pull-up-bodyweight",
    "pull-ups": "pull-up-bodyweight",
    "chin-ups": "chin-up-bodyweight",
    "weighted-chin-ups": "chin-up-weighted",
    "weighted-dips": "dip-weighted",
    "parallel-bar-dip": "dip-bodyweight",
    "barbell-bent-over-row": "barbell-row",
    "one-arm-dumbbell-row": "dumbbell-row",
    "single-arm-dumbbell-row": "dumbbell-row",
    "seated-cable-row": "seated-row-cable",
    "lat-pulldown-wide-grip": "lat-pulldown",
    "standing-barbell-overhead-press": "overhead-press",
    "seated-dumbbell-shoulder-press": "seated-shoulder-press-dumbbell",
    "standing-dumbbell-lateral-raise": "lateral-raise",
    "dumbbell-reverse-fly": "rear-delt-fly-dumbbell",
    "dumbbell-biceps-curl": "bicep-curl-dumbbell",
    "barbell-biceps-curl": "bicep-curl-barbell",
    "cable-triceps-pushdown": "tricep-pushdown",
    "lying-leg-curl": "leg-curl",
    "machine-seated-leg-curl": "seated-leg-curl",
    "machine-leg-extension": "leg-extension",
    "machine-leg-press": "leg-press",
    "machine-hip-abduction": "hip-abduction-machine",
    "machine-hip-adduction": "hip-adduction-machine",
    "machine-standing-calf-raise": "standing-calf-raise",
    "machine-seated-calf-raise": "seated-calf-raise",
    "barbell-hip-thrust": "hip-thrust-barbell",
    "barbell-glute-bridge": "glute-bridge-barbell",
    "dumbbell-glute-bridge": "glute-bridge-dumbbell",
    "barbell-sumo-deadlift": "sumo-deadlift-barbell",
    "barbell-romanian-deadlift": "romanian-deadlift",
    "dumbbell-romanian-deadlift": "romanian-deadlift-dumbbell",
    "dumbbell-walking-lunge": "walking-lunge-dumbbell",
    "dumbbell-reverse-lunge": "reverse-lunge-dumbbell",
    "dumbbell-step-up": "step-up-dumbbell",
    "dumbbell-bulgarian-split-squat": "bulgarian-split-squat",
    "cable-pallof-press": "pallof-press",
    "cable-face-pull": "face-pull",
    "cable-chest-fly": "chest-fly-cable",
    "machine-chest-fly": "chest-fly-machine",
    "machine-chest-press": "chest-press-machine",
    "machine-incline-chest-press": "incline-chest-press-machine",
    "machine-hack-squat": "hack-squat-machine",
    "machine-hip-thrust": "hip-thrust-machine",
    "dumbbell-incline-bench-press": "incline-db-press",
    "barbell-incline-bench-press": "incline-bench-press-barbell",
    "barbell-close-grip-bench-press": "close-grip-bench-press",
    "dumbbell-shrugs": "shrugs-dumbbell",
    "ez-bar-preacher-curl": "preacher-curl",
    "ez-bar-skullcrusher": "french-press",
    "barbell-skullcrusher": "skull-crusher-barbell",
    "reverse-crunch": "reverse-abs-crunch",
    "standard-push-up": "push-up",
    "push-ups": "push-up",
    "sit-ups": "sit-up",
    "plank-hold": "plank",
    "side-plank-hold": "side-plank",
    "forearm-plank": "plank",
    "machine-back-extension": "back-extension-weighted",
    "cable-rope-overhead-tricep-extension": "overhead-tricep-extension-cable",
    "landmine-t-bar-rows": "t-bar-row",
}

MANUAL_KEEP_SLUGS: frozenset[str] = frozenset()

DIRECT_MUSCLE_MAP = {
    "Adductors": "Adductors",
    "Biceps": "Biceps",
    "Calves": "Calves",
    "Chest": "Chest",
    "Forearms": "Forearms",
    "Glutes": "Glutes",
    "Hamstrings": "Hamstrings",
    "Neck": "Neck",
    "Quadriceps": "Quadriceps",
    "Triceps": "Triceps",
    "Lower Back": "Lower back",
    "Core": "Abs",
    "Trapezius": "Upper back",
    "Tibialis": "Calves",
}


def strip_diacritics(text: str) -> str:
    text = text.replace("đ", "d").replace("Đ", "D")
    nfkd = unicodedata.normalize("NFKD", text)
    return "".join(ch for ch in nfkd if not unicodedata.combining(ch))


def fold_for_search(text: str) -> str:
    return strip_diacritics(text).lower().strip()


def parse_ios_anchor_ids() -> list[str]:
    """Parse immutable built-in exercise IDs from FitTrack/Services/SeedData.swift."""
    content = IOS_SEED_SWIFT_PATH.read_text(encoding="utf-8")
    start = content.index("public static let compiledDefaultExercises")
    end = content.index("public static var defaultExerciseIDs")
    block = content[start:end]
    ids = re.findall(r'ExerciseDefinition\(\s*id:\s*"([^"]+)"', block)
    if not ids:
        raise ValueError("Failed to parse anchor IDs from SeedData.swift")
    return ids


def parse_ios_search_aliases() -> dict[str, list[str]]:
    """Parse searchAliasesByID from FitTrack/Services/AppLocalization.swift."""
    content = IOS_L10N_SWIFT_PATH.read_text(encoding="utf-8")
    start = content.index("public static let searchAliasesByID")
    end = content.index("public static func localizedName", start)
    block = content[start:end]
    aliases: dict[str, list[str]] = {}
    for m in re.finditer(r'"([^"]+)"\s*:\s*\[([^\]]*)\]', block):
        ex_id = m.group(1)
        items = re.findall(r'"([^"]+)"', m.group(2))
        if items:
            aliases[ex_id] = items
    return aliases


def parse_web_anchor_ids() -> list[str]:
    """Parse original anchor IDs from simplefittrack/src/utils/seedData.ts."""
    content = WEB_SEED_TS_PATH.read_text(encoding="utf-8")
    start = content.index("export const DEFAULT_EXERCISES")
    end = content.index("];", start)
    block = content[start:end]
    ids = re.findall(r"id:\s*'([^']+)'", block)
    if not ids:
        raise ValueError("Failed to parse anchor IDs from simplefittrack seedData.ts")
    return ids


def map_equipment(mk: dict[str, Any]) -> str:
    name_lower = mk["name"].strip().lower()
    mk_equip: list[str] = list(mk.get("equipment") or [])
    patterns: list[str] = list(mk.get("movementPattern") or [])

    # Step A: Name promotion
    if re.search(r"\bez[\s-]?bar\b", name_lower):
        return "EZ Bar"
    if "smith machine" in name_lower:
        return "Smith Machine"

    # Step B: Cardio equipment specificity
    if "Cardio" in patterns:
        if "treadmill" in name_lower:
            return "Treadmill"
        if "rowing" in name_lower:
            return "Rowing Machine"
        if any(k in name_lower for k in ("stair", "climber", "versaclimber")):
            return "Stair Climber"
        if "elliptical" in name_lower or "arc trainer" in name_lower:
            return "Elliptical"
        if any(k in name_lower for k in ("bike", "cycling", "spin", "ride")) or "Bicycle" in mk_equip:
            return "Stationary Bike"
        if "jump rope" in name_lower:
            return "Jump Rope"
        if (
            any(k in name_lower for k in ("run", "jog", "walk", "hik"))
            and "high-knee" not in name_lower
            and "high knee" not in name_lower
        ):
            if "Machine" in mk_equip:
                return "Treadmill"
            if "Bodyweight" in mk_equip:
                return "Outdoor / Treadmill"

    # Step C: Bodyweight-anchor preservation
    if (
        mk_equip
        and mk_equip[0] == "Bodyweight"
        and "weighted" not in name_lower
        and all(e in BW_ANCHORS for e in mk_equip[1:])
    ):
        return "Bodyweight"

    # Step D: Weighted bodyweight preservation
    if set(mk_equip) == {"Pull-up Bar", "Weight Plate"}:
        return "Bodyweight"

    # Step E: Primary load priority over remaining items
    candidates = [e for e in mk_equip if e not in PASSIVE_FIXTURES]
    if not candidates:
        candidates = mk_equip

    chosen = None
    for prio in LOAD_PRIORITY:
        if prio in candidates:
            chosen = prio
            break
    if chosen is None:
        chosen = candidates[0] if candidates else "Bodyweight"

    return EQUIP_NORMALIZE.get(chosen, chosen)


def map_role(mk: dict[str, Any], equipment: str) -> str | None:
    patterns = list(mk.get("movementPattern") or [])
    if "Stretch" in patterns:
        return "stretch"
    if "Mobility" in patterns:
        if equipment not in {"Barbell", "Dumbbell", "Kettlebell", "Machine", "Cable", "Smith Machine", "EZ Bar"}:
            return "warmup"
        if patterns == ["Mobility"]:
            return "warmup"
    return None


def map_muscle(
    muscle: str,
    name_lower: str,
    aliases_lower: str,
    patterns: list[str],
    force_type: str | None,
) -> str:
    if muscle in DIRECT_MUSCLE_MAP:
        return DIRECT_MUSCLE_MAP[muscle]

    haystack = f"{name_lower} {aliases_lower}"

    if muscle == "Back":
        if LAT_KEYWORDS_RE.search(name_lower):
            return "Lats"
        if UPPER_BACK_KEYWORDS_RE.search(name_lower):
            return "Upper back"
        if LAT_KEYWORDS_RE.search(haystack):
            return "Lats"
        if UPPER_BACK_KEYWORDS_RE.search(haystack):
            return "Upper back"
        return "Lats"

    if muscle == "Shoulders":
        if REAR_DELT_KEYWORDS_RE.search(name_lower) or (
            force_type == "pull" and "upright row" not in name_lower
        ):
            return "Rear delts"
        if FRONT_DELT_KEYWORDS_RE.search(name_lower):
            return "Front delts"
        if MIDDLE_DELT_KEYWORDS_RE.search(name_lower):
            return "Middle delts"
        if REAR_DELT_KEYWORDS_RE.search(haystack):
            return "Rear delts"
        if FRONT_DELT_KEYWORDS_RE.search(haystack):
            return "Front delts"
        return "Middle delts"

    raise ValueError(f"Unmapped MoveKit muscle: {muscle!r}")


def map_muscles(mk: dict[str, Any], role: str | None) -> tuple[str, list[str]]:
    name_lower = mk["name"].strip().lower()
    aliases_lower = " ".join(mk.get("aliases") or []).lower()
    patterns = list(mk.get("movementPattern") or [])
    force_type = mk.get("forceType")

    mapped_primary = [
        map_muscle(m, name_lower, aliases_lower, patterns, force_type)
        for m in (mk.get("primaryMuscles") or [])
    ]
    mapped_secondary = [
        map_muscle(m, name_lower, aliases_lower, patterns, force_type)
        for m in (mk.get("secondaryMuscles") or [])
    ]

    if "Cardio" in patterns:
        primary = "Cardio"
        sec_raw = mapped_primary + mapped_secondary
    elif "Hip Abduction" in patterns:
        primary = "Abductors"
        sec_raw = mapped_primary + mapped_secondary
    elif (
        OLYMPIC_RE.search(name_lower)
        and role is None
        and "clean-grip" not in name_lower
        and "clean grip" not in name_lower
    ):
        primary = "Olympic"
        sec_raw = mapped_primary + mapped_secondary
    else:
        primary = mapped_primary[0]
        sec_raw = mapped_primary[1:] + mapped_secondary

    seen: set[str] = {primary}
    secondary: list[str] = []
    for m in sec_raw:
        if m not in seen:
            seen.add(m)
            secondary.append(m)

    assert primary in VALID_MUSCLE_GROUPS, f"Invalid primary muscle {primary!r}"
    for m in secondary:
        assert m in VALID_MUSCLE_GROUPS, f"Invalid secondary muscle {m!r}"

    return primary, secondary


def infer_kind(mk: dict[str, Any], equipment: str, role: str | None) -> str:
    name = mk["name"].strip()
    name_lower = name.lower()
    patterns = list(mk.get("movementPattern") or [])

    if "Cardio" in patterns:
        if DISTANCE_CARDIO_RE.search(name) and not REP_CARDIO_RE.search(name):
            return "cardio"
        return "reps"

    if role in ("warmup", "stretch") and equipment not in LOADED_EQUIPMENT:
        return "reps"

    if (
        equipment in REPS_DEFAULT_EQUIPMENT
        and "weighted" not in name_lower
        and mk.get("implementsNeeded") is None
    ):
        return "reps"

    return "strength"


def compute_stress_tags(
    name: str,
    equipment: str,
    muscle_group: str,
    role: str | None,
    patterns: list[str],
) -> list[str]:
    """Port of InjurySafetyEngine.inferredStressTags enhanced with MoveKit movementPattern."""
    n = fold_for_search(name)
    equip = fold_for_search(equipment)

    is_chest_supported = bool(
        re.search(r"\b(chest[\s-]?supported|seal\s*row|tua\s*nguc|may\s*tua)\b", n)
    )
    is_core_safe = bool(
        re.search(r"\b(dead[\s-]?bug|pallof|plank|bo\s*chet)\b", n)
    )
    tags: set[str] = set()

    def matches(pattern: str) -> bool:
        return bool(re.search(pattern, n))

    # Lumbar shear / unsupported hinge & row
    if not is_chest_supported and matches(
        r"\b(t[\s-]?bar|barbell\s*row|pendlay|bent[\s-]?over|landmine\s*row|good\s*morning|"
        r"deadlift|rdl|romanian|stiff[\s-]?leg|back\s*extension|hyperextension|"
        r"kettlebell\s*swing|pull[\s-]?through|keo\s*lung\s*cui|keo\s*t[\s-]?bar)\b"
    ):
        tags.add("lumbarShearHinge")
    if matches(r"\b(back\s*extension|hyperextension|cobra)\b"):
        tags.add("lumbarHyperextension")

    # Axial spinal compression
    if matches(
        r"\b(back\s*squat|front\s*squat|zercher|barbell\s*squat|hack\s*squat|"
        r"standing\s*(calf|overhead|military)|barbell\s*overhead|military\s*press|"
        r"push\s*press|deadlift|sumo\s*deadlift)\b"
    ):
        tags.add("lumbarAxialCompression")

    # Lumbar flexion / rotation
    if not is_core_safe and matches(
        r"\b(sit[\s-]?up|crunch|russian\s*twist|ab\s*wheel|dragon\s*flag|"
        r"hanging\s*leg|burpee|rowing\s*machine|gap\s*bung|xoay\s*eo)\b"
    ):
        tags.add("lumbarFlexionRotation")

    # Knee / patellar / hip flexion
    if matches(r"\b(squat|lunge|split\s*squat|step[\s-]?up|leg\s*press|sissy\s*squat|pistol|hack)\b"):
        tags.add("deepKneeFlexion")
        tags.add("deepHipFlexionAdduction")
    if matches(r"\bleg\s*extension\b"):
        tags.add("patellarShear")

    # High impact lower
    if matches(r"\b(run|running|sprint|jog|jump|box\s*jump|burpee|plyo|stair|chay\s*bo|nhay\s*day)\b"):
        tags.add("highImpactLower")

    # Shoulder overhead & anterior
    if matches(
        r"\b(overhead|military|arnold|shoulder\s*press|behind[\s-]?the[\s-]?neck|"
        r"upright\s*row|pull[\s-]?up|chin[\s-]?up|pullover|day\s*vai|keo\s*xa|hit\s*xa)\b"
    ):
        tags.add("overheadShoulderLoad")
    if matches(
        r"\b(bench\s*press|incline\s*press|incline\s*db|incline\s*dumbbell|dip|"
        r"chest\s*fly|pec\s*deck|crossover|xa\s*kep|chong\s*day)\b"
    ) and not matches(r"\breverse\s*pec\b"):
        tags.add("anteriorShoulderStress")
    if matches(r"\b(back\s*squat|behind[\s-]?the[\s-]?neck)\b"):
        tags.add("shoulderExternalRotationBar")

    # Wrist & elbow
    if matches(
        r"\b(push[\s-]?up|dip|barbell\s*bench|incline\s*bench\s*press\s*\(barbell\)|"
        r"close[\s-]?grip|ab\s*wheel|burpee|skull[\s-]?crusher|french\s*press|"
        r"preacher|barbell\s*curl|ez[\s-]?bar|chong\s*day|hit\s*dat)\b"
    ):
        tags.add("wristExtensionLoad")
    if matches(
        r"\b(curl|dip|skull[\s-]?crusher|french\s*press|tricep\s*extension|"
        r"overhead\s*tricep|pull[\s-]?up|chin[\s-]?up)\b"
    ) and not matches(r"\b(leg\s*curl|hamstring\s*curl|nordic\s*curl|hammer\s*curl)\b"):
        tags.add("elbowFlexionShear")

    # Hip flexor & groin
    if matches(r"\b(hip\s*adduct|groin|sumo|sit[\s-]?up|leg\s*raise|russian\s*twist|khep\s*dui)\b"):
        tags.add("deepHipFlexionAdduction")
    if matches(r"\b(sit[\s-]?up|leg\s*raise|russian\s*twist|hip\s*flexor|leg\s*swing)\b"):
        tags.add("hipFlexorLoad")

    # Ankle / calf
    if matches(r"\b(calf|calves|incline\s*treadmill|stair|bap\s*chan|nhon\s*chan)\b") or muscle_group == "Calves":
        tags.add("ankleDorsiflexionAchilles")

    # Neck & upper traps
    if matches(
        r"\b(shrug|neck|cau\s*vai|behind[\s-]?the[\s-]?neck|upright\s*row|"
        r"overhead|military|deadlift|back\s*squat)\b"
    ):
        tags.add("cervicalTrapCompression")

    # Pattern enhancements from MoveKit
    if "Plyometric" in patterns and muscle_group in {
        "Quadriceps", "Hamstrings", "Glutes", "Calves", "Cardio", "Full-body", "Adductors", "Abductors"
    }:
        tags.add("highImpactLower")

    if (
        "Hinge" in patterns
        and not is_chest_supported
        and equipment in {"Barbell", "Dumbbell", "Kettlebell", "Cable", "Weight Plate", "Smith Machine"}
        and muscle_group in {"Hamstrings", "Glutes", "Lower back", "Upper back", "Lats"}
        and not matches(r"\b(glute\s*bridge|hip\s*thrust)\b")
    ):
        tags.add("lumbarShearHinge")

    if ("Squat" in patterns or "Lunge" in patterns) and role != "stretch":
        tags.add("deepKneeFlexion")
        tags.add("deepHipFlexionAdduction")

    if "Rotation" in patterns and muscle_group == "Abs" and not is_core_safe:
        tags.add("lumbarFlexionRotation")

    # Muscle-group fallbacks
    if not tags and muscle_group == "Lower back" and not is_core_safe:
        tags.add("lumbarShearHinge")
    if not tags and "barbell" in equip and muscle_group == "Upper back" and not is_chest_supported:
        tags.add("lumbarShearHinge")

    result = sorted(tags)
    assert set(result) <= VALID_STRESS_TAGS, f"Invalid stress tags: {set(result) - VALID_STRESS_TAGS}"
    return result


# --- Canonicalization for Pass 2 Deduplication ---

EQUIP_TOKEN_RES = [
    r"\bsmith\s+machine\b",
    r"\bresistance\s+band\b",
    r"\bez[\s-]?bar\b",
    r"\bbarbell\b",
    r"\bdumbbell\b",
    r"\bcable\b",
    r"\bmachine\b",
    r"\bbodyweight\b",
    r"\bkettlebell\b",
    r"\bband\b",
    r"\bbanded\b",
]

PLURAL_AND_ABBR_SUBS = [
    (r"\bdb\b", "dumbbell"),
    (r"\bbb\b", "barbell"),
    (r"\bez[\s-]?bar\b", "ez bar"),
    (r"\b(one|1|single)\s+arm\b", "single arm"),
    (r"\b(one|1|single)\s+leg\b", "single leg"),
    (r"\bpullups\b|\bpull\s+ups\b", "pull up"),
    (r"\bpushups\b|\bpush\s+ups\b", "push up"),
    (r"\bchinups\b|\bchin\s+ups\b", "chin up"),
    (r"\bsitups\b|\bsit\s+ups\b", "sit up"),
    (r"\bburpees\b", "burpee"),
    (r"\bjumping\s+jacks\b", "jumping jack"),
    (r"\bcrunches\b", "crunch"),
    (r"\bsquats\b", "squat"),
    (r"\blunges\b", "lunge"),
    (r"\bcurls\b", "curl"),
    (r"\braises\b", "raise"),
    (r"\brows\b", "row"),
    (r"\bpresses\b", "press"),
    (r"\bdips\b", "dip"),
    (r"\bshrugs\b", "shrug"),
    (r"\bextensions\b", "extension"),
    (r"\bflyes\b|\bflies\b", "fly"),
    (r"\bpushdowns\b", "pushdown"),
    (r"\bpulldowns\b", "pulldown"),
    (r"\bdeadlifts\b", "deadlift"),
    (r"\bkickbacks\b|\bkicks\b", "kickback"),
    (r"\btwists\b", "twist"),
    (r"\bplanks\b", "plank"),
    (r"\bswings\b", "swing"),
    (r"\bswitches\b", "switch"),
    (r"\bbiceps\b", "bicep"),
    (r"\btriceps\b", "tricep"),
]


def canonical_name_parts(name: str) -> tuple[str, str]:
    """Return (base_movement, qualifier) for equipment-aware dedup."""
    s = fold_for_search(name)

    # Detect weighted / assisted qualifiers before stripping parens
    qualifier = ""
    if re.search(r"\bweighted\b", s):
        qualifier = "weighted"
    elif re.search(r"\bassisted\b", s):
        qualifier = "assisted"

    # Strip parentheticals that only contain equipment/bodyweight/weighted/assisted notes
    def paren_repl(m: re.Match[str]) -> str:
        inner = m.group(1).strip()
        if re.fullmatch(
            r"(barbell|dumbbell|cable|machine|bodyweight|ez[\s-]?bar|kettlebell|"
            r"smith\s+machine|resistance\s+band|band|weighted|assisted|rear\s+foot\s+on\s+bench)",
            inner,
        ):
            return " "
        return f" {inner} "

    s = re.sub(r"\(([^)]*)\)", paren_repl, s)
    s = re.sub(r"[^a-z0-9]+", " ", s).strip()

    for pat, repl in PLURAL_AND_ABBR_SUBS:
        s = re.sub(pat, repl, s)

    for eq_pat in EQUIP_TOKEN_RES:
        s = re.sub(eq_pat, " ", s)

    s = re.sub(r"\s+", " ", s).strip()
    return s, qualifier


def equipment_compatible(mk_equip: str, anchor_equip: str, base_movement: str) -> bool:
    if mk_equip == anchor_equip:
        return True
    cardio_pair = {mk_equip, anchor_equip}
    if cardio_pair <= {"Treadmill", "Outdoor / Treadmill"} and any(
        k in base_movement for k in ("run", "walk", "jog")
    ):
        return True
    return False


def jaccard_tokens(a: str, b: str) -> float:
    ta = set(a.split())
    tb = set(b.split())
    if not ta or not tb:
        return 0.0
    return len(ta & tb) / len(ta | tb)


def load_anchor_exercises(anchor_ids: list[str]) -> list[dict[str, Any]]:
    current = json.loads(IOS_EXERCISES_PATH.read_text(encoding="utf-8"))
    by_id = {e["id"]: e for e in current}
    anchors: list[dict[str, Any]] = []
    missing = []
    for aid in anchor_ids:
        if aid in by_id:
            anchors.append(by_id[aid])
        else:
            missing.append(aid)
    if missing:
        raise ValueError(f"Anchor IDs from SeedData.swift missing in exercises.json: {missing}")
    return anchors


def strip_for_web(ex: dict[str, Any]) -> dict[str, Any]:
    """Strip iOS-only fields (role, stressTags) for simplefittrack ExerciseDefinition parity."""
    out: dict[str, Any] = {
        "id": ex["id"],
        "name": ex["name"],
        "muscleGroup": ex["muscleGroup"],
    }
    if ex.get("secondaryMuscles"):
        out["secondaryMuscles"] = ex["secondaryMuscles"]
    out["equipment"] = ex["equipment"]
    out["kind"] = ex["kind"]
    if ex.get("isUnilateral") is True:
        out["isUnilateral"] = True
    return out


def format_ts_exercise_array(name: str, exercises: list[dict[str, Any]]) -> str:
    json_body = json.dumps(exercises, ensure_ascii=False, indent=2)
    return f"export const {name}: readonly ExerciseDefinition[] = {json_body};\n"


def format_ts_alias_map(name: str, aliases: dict[str, list[str]]) -> str:
    json_body = json.dumps(aliases, ensure_ascii=False, indent=2, sort_keys=True)
    return f"export const {name}: Readonly<Record<string, readonly string[]>> = {json_body};\n"


def run_security_and_schema_assertions(
    ios_exercises: list[dict[str, Any]],
    ios_aliases: dict[str, list[str]],
    web_synced_core: list[dict[str, Any]],
    web_movekit: list[dict[str, Any]],
    web_anchor_ids: list[str],
) -> None:
    forbidden_substrings = ("previews.movekit.com", "https://movekit.com/exercises/", '"poster"', '"preview"')

    ios_json = json.dumps(ios_exercises, ensure_ascii=False)
    aliases_json = json.dumps(ios_aliases, ensure_ascii=False)
    for label, blob in (("ios_exercises", ios_json), ("ios_aliases", aliases_json)):
        for bad in forbidden_substrings:
            assert bad not in blob, f"Forbidden substring {bad!r} found in {label}"
        assert "http://" not in blob and "https://" not in blob, f"Unexpected URL found in {label}"

    # Unique IDs & schema checks on iOS
    seen_ids: set[str] = set()
    for ex in ios_exercises:
        eid = ex["id"]
        assert eid not in seen_ids, f"Duplicate ID: {eid}"
        seen_ids.add(eid)
        assert ex["muscleGroup"] in VALID_MUSCLE_GROUPS, f"Invalid muscleGroup on {eid}: {ex['muscleGroup']}"
        assert ex["kind"] in VALID_KINDS, f"Invalid kind on {eid}: {ex['kind']}"
        assert isinstance(ex["equipment"], str) and ex["equipment"].strip(), f"Empty equipment on {eid}"
        if "secondaryMuscles" in ex:
            sec = ex["secondaryMuscles"]
            assert ex["muscleGroup"] not in sec, f"Self-referencing secondaryMuscle on {eid}"
            assert len(sec) == len(set(sec)), f"Duplicate secondaryMuscles on {eid}"
            for m in sec:
                assert m in VALID_MUSCLE_GROUPS, f"Invalid secondaryMuscle on {eid}: {m}"
        if "role" in ex:
            assert ex["role"] in {"warmup", "stretch"}, f"Invalid role on {eid}: {ex['role']}"
        if "stressTags" in ex:
            assert set(ex["stressTags"]) <= VALID_STRESS_TAGS, f"Invalid stressTags on {eid}"
        for forbidden_key in ("poster", "preview", "url", "aliases", "durationSeconds", "packs", "met", "difficulty", "mechanic", "forceType", "implementsNeeded", "movementPattern"):
            assert forbidden_key not in ex, f"Forbidden key {forbidden_key!r} on {eid}"

    # Web parity check
    web_ids = set(web_anchor_ids) | {e["id"] for e in web_synced_core} | {e["id"] for e in web_movekit}
    assert web_ids == seen_ids, (
        f"ID parity mismatch! Only in iOS: {sorted(seen_ids - web_ids)[:10]}, "
        f"Only in Web: {sorted(web_ids - seen_ids)[:10]}"
    )


def main() -> int:
    parser = argparse.ArgumentParser(description="Import MoveKit exercises into FitTrack-iOS and simplefittrack")
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--dry-run", action="store_true", help="Analyze and emit dedup report without modifying repo files")
    mode.add_argument("--apply", action="store_true", help="Write generated files to both FitTrack-iOS and simplefittrack")
    args = parser.parse_args()

    if not MOVEKIT_PATH.is_file():
        print(f"ERROR: Missing {MOVEKIT_PATH}", file=sys.stderr)
        return 1

    mk_data = json.loads(MOVEKIT_PATH.read_text(encoding="utf-8"))
    mk_exercises: list[dict[str, Any]] = mk_data["exercises"]

    anchor_ids = parse_ios_anchor_ids()
    anchors = load_anchor_exercises(anchor_ids)
    ios_existing_aliases = parse_ios_search_aliases()
    web_anchor_ids = parse_web_anchor_ids()
    web_anchor_id_set = set(web_anchor_ids)

    anchor_by_id = {e["id"]: e for e in anchors}

    # Build canonical index of anchor exercises (name + existing searchAliasesByID)
    anchor_canonical_entries: list[tuple[str, str, str, str]] = []  # (anchor_id, base, qual, equip)
    for ex in anchors:
        aid = ex["id"]
        eq = ex["equipment"]
        for cand in [ex["name"]] + ios_existing_aliases.get(aid, []):
            base, qual = canonical_name_parts(cand)
            if base:
                anchor_canonical_entries.append((aid, base, qual, eq))

    filtered_variations: list[dict[str, Any]] = []
    dropped_duplicates: list[dict[str, Any]] = []
    near_misses: list[dict[str, Any]] = []
    imported_ios: list[dict[str, Any]] = []
    imported_aliases: dict[str, list[str]] = {}
    used_ids: set[str] = set(anchor_ids)

    for mk in mk_exercises:
        slug = mk["slug"].strip()
        name = mk["name"].strip()
        mk_aliases = [a.strip() for a in (mk.get("aliases") or []) if isinstance(a, str) and a.strip()]

        # 1. Variation filter
        if VARIATION_RE.search(name):
            filtered_variations.append({"slug": slug, "name": name, "aliases": mk_aliases})
            continue

        # Map equipment early so Pass 2 dedup is equipment-aware
        equipment = map_equipment(mk)
        role = map_role(mk, equipment)
        muscle_group, secondary_muscles = map_muscles(mk, role)
        kind = infer_kind(mk, equipment, role)
        stress_tags = compute_stress_tags(
            name=name,
            equipment=equipment,
            muscle_group=muscle_group,
            role=role,
            patterns=list(mk.get("movementPattern") or []),
        )

        # Deduplication (unless explicitly kept)
        dup_match: tuple[str, str] | None = None  # (matched_anchor_id, rule)
        if slug not in MANUAL_KEEP_SLUGS:
            # Pass 1: exact slug == id
            if slug in anchor_by_id:
                dup_match = (slug, "pass1_exact_slug")
            # Pass 3: manual override table
            elif slug in MANUAL_DUPLICATE_MAP and MANUAL_DUPLICATE_MAP[slug] in anchor_by_id:
                dup_match = (MANUAL_DUPLICATE_MAP[slug], "pass3_manual_override")
            # Pass 2: equipment-aware canonical name / alias match
            else:
                mk_cands = [canonical_name_parts(c) for c in ([name] + mk_aliases)]
                for aid, abase, aqual, aequip in anchor_canonical_entries:
                    if not equipment_compatible(equipment, aequip, abase):
                        continue
                    for mbase, mqual in mk_cands:
                        if mbase == abase and mqual == aqual:
                            dup_match = (aid, f"pass2_canonical({mbase}|{mqual or '-'}|{equipment})")
                            break
                    if dup_match:
                        break

        if dup_match:
            matched_id, rule = dup_match
            dropped_duplicates.append({
                "slug": slug,
                "name": name,
                "equipment": equipment,
                "matchedAnchorId": matched_id,
                "matchedAnchorName": anchor_by_id[matched_id]["name"],
                "rule": rule,
            })
            continue

        # Check near-misses for audit report
        mbase_primary, _ = canonical_name_parts(name)
        best_sim = 0.0
        best_anchor: dict[str, Any] | None = None
        for ex in anchors:
            if not equipment_compatible(equipment, ex["equipment"], mbase_primary):
                continue
            abase, _ = canonical_name_parts(ex["name"])
            sim = jaccard_tokens(mbase_primary, abase)
            if sim > best_sim:
                best_sim = sim
                best_anchor = ex
        if best_sim >= 0.72 and best_anchor is not None:
            near_misses.append({
                "slug": slug,
                "name": name,
                "equipment": equipment,
                "candidateAnchorId": best_anchor["id"],
                "candidateAnchorName": best_anchor["name"],
                "candidateAnchorEquipment": best_anchor["equipment"],
                "similarity": round(best_sim, 3),
            })

        # Guarantee unique ID
        assert slug not in used_ids, f"Unexpected ID collision: {slug}"
        used_ids.add(slug)

        # Build strict allowlist object (zero media URLs, zero aliases inside ExerciseDefinition)
        record: dict[str, Any] = {
            "id": slug,
            "name": name,
            "muscleGroup": muscle_group,
            "equipment": equipment,
            "kind": kind,
        }
        if secondary_muscles:
            record["secondaryMuscles"] = secondary_muscles
        if mk.get("isUnilateral") is True:
            record["isUnilateral"] = True
        if role is not None:
            record["role"] = role
        record["stressTags"] = stress_tags

        imported_ios.append(record)

        # Deduplicated search aliases (exclude exact match with canonical name)
        folded_name = fold_for_search(name)
        dedup_aliases: list[str] = []
        seen_alias_fold: set[str] = {folded_name}
        for alias in mk_aliases:
            fa = fold_for_search(alias)
            if fa and fa not in seen_alias_fold:
                seen_alias_fold.add(fa)
                dedup_aliases.append(alias)
        if dedup_aliases:
            imported_aliases[slug] = dedup_aliases

    # Combine anchors (immutable prefix) + imported MoveKit exercises
    final_ios_exercises = anchors + imported_ios
    web_synced_core = [strip_for_web(ex) for ex in anchors if ex["id"] not in web_anchor_id_set]
    web_movekit = [strip_for_web(ex) for ex in imported_ios]

    # Run strict assertions before writing anything
    run_security_and_schema_assertions(
        final_ios_exercises,
        imported_aliases,
        web_synced_core,
        web_movekit,
        web_anchor_ids,
    )

    stats = {
        "movekitInputTotal": len(mk_exercises),
        "filteredVariations": len(filtered_variations),
        "droppedDuplicates": len(dropped_duplicates),
        "nearMissCount": len(near_misses),
        "importedMovekitCount": len(imported_ios),
        "iosAnchorCount": len(anchors),
        "iosFinalTotal": len(final_ios_exercises),
        "webAnchorCount": len(web_anchor_ids),
        "webSyncedCoreCount": len(web_synced_core),
        "webFinalTotal": len(web_anchor_ids) + len(web_synced_core) + len(web_movekit),
        "aliasEntryCount": len(imported_aliases),
        "importedKindCounts": dict(Counter(e["kind"] for e in imported_ios).most_common()),
        "importedRoleCounts": dict(Counter(e.get("role", "standard") for e in imported_ios).most_common()),
        "importedEquipmentCounts": dict(Counter(e["equipment"] for e in imported_ios).most_common()),
        "importedMuscleCounts": dict(Counter(e["muscleGroup"] for e in imported_ios).most_common()),
        "importedUnilateralCount": sum(1 for e in imported_ios if e.get("isUnilateral") is True),
    }

    report = {
        "stats": stats,
        "filtered_variations": filtered_variations,
        "dropped_duplicates": dropped_duplicates,
        "near_misses": sorted(near_misses, key=lambda x: (-x["similarity"], x["slug"])),
    }

    DEDUP_REPORT_PATH.parent.mkdir(parents=True, exist_ok=True)
    DEDUP_REPORT_PATH.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(json.dumps(stats, indent=2))

    if args.apply:
        IOS_EXERCISES_PATH.write_text(
            json.dumps(final_ios_exercises, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
            newline="\n",
        )
        IOS_ALIASES_PATH.write_text(
            json.dumps(imported_aliases, ensure_ascii=False, indent=2, sort_keys=True) + "\n",
            encoding="utf-8",
            newline="\n",
        )

        # Write simplefittrack module
        ts_header = (
            "// Auto-generated by FitTrack-iOS/scripts/import_movekit_exercises.py\n"
            "// Exercise metadata adapted from MoveKit (https://movekit.com), licensed under CC BY 4.0.\n"
            "// Media, preview, and poster URLs are strictly excluded.\n\n"
            "import type { ExerciseDefinition } from '../types/fitness';\n\n"
        )
        ts_content = (
            ts_header
            + format_ts_exercise_array("SYNCED_CORE_EXERCISES", web_synced_core)
            + "\n"
            + format_ts_exercise_array("MOVEKIT_EXERCISES", web_movekit)
            + "\n"
            + format_ts_alias_map("EXERCISE_SEARCH_ALIASES", imported_aliases)
        )
        WEB_MOVEKIT_TS_PATH.write_text(ts_content, encoding="utf-8", newline="\n")
        print(f"APPLIED: wrote {IOS_EXERCISES_PATH.name}, {IOS_ALIASES_PATH.name}, and {WEB_MOVEKIT_TS_PATH.name}")
    else:
        print(f"DRY RUN: wrote report to {DEDUP_REPORT_PATH}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
