#!/usr/bin/env python3
"""Export Fallout 76 SCORE challenges to 76Challenges/challenges.txt.

Replaces the xEdit .pas workflow. Requires mapekz fo76-tools `esm`,
plus a Fallout76/Data directory containing SeventySix.esm.
"""
import json
import os
import subprocess
import sys

ESM = os.environ.get("FO76_ESM_PATH", "/home/todd/fo76data/SeventySix.esm")
BIN = os.environ.get(
    "FO76_ESM_BIN",
    "/home/todd/src/fo76-tools-latest-6ed8bbf-x86_64-unknown-linux-gnu/esm",
)
OUT = os.environ.get("CHALLENGES_OUT", "/home/todd/src/76Challenges/dmp_challenges.txt")

GMRW_CACHE = {}
GLOB_CACHE = {}


def run(*args):
    proc = subprocess.run([BIN, *args], capture_output=True, text=True)
    if proc.returncode != 0:
        raise RuntimeError(f"esm failed ({' '.join(args)}): {proc.stderr[:500]}")
    return json.loads(proc.stdout)


def fetch_list():
    return run("list", "--esm", ESM, "--type", "CHAL", "--limit", "all", "--json")


def fetch_record(form_id):
    return run("get", "--esm", ESM, "--json", form_id)


def flair_for(editor_id):
    if "_Halloween_" in editor_id:
        return "🎃"
    if "Pitt_Challenge_" in editor_id:
        return "🪓"
    if ("_Love_" in editor_id) or ("_Valentines_" in editor_id):
        return "❤️"
    if "_ST_Patrick_" in editor_id:
        return "☘️"
    if "_Easter" in editor_id:
        return "🐰"
    if "BoS_Challenge_" in editor_id:
        return "⛈️"
    if "_RECURRING_" in editor_id:
        return "🔁"
    if "_Expeditions_" in editor_id:
        return "🗺️"
    if "_GoldStar" in editor_id:
        return "⭐"
    if "_SummerCamp_" in editor_id:
        return "🏕️"
    if "_Birthday_" in editor_id:
        return "🎂"
    if "_Week1" in editor_id:
        return "Week1"
    if "_Week2" in editor_id:
        return "Week2"
    return ""


def score_reward(chal_record):
    """Return the SCORE reward amount embedded through CHAL -> GMRW -> GLOB."""
    for reward_entry in chal_record.get("fields", {}).get("Rewards") or []:
        reward = reward_entry.get("Reward", {})
        gmrw_id = reward.get("Reward Record")
        if not gmrw_id:
            continue

        if gmrw_id not in GMRW_CACHE:
            GMRW_CACHE[gmrw_id] = fetch_record(gmrw_id)
        gmrw = GMRW_CACHE[gmrw_id]

        for list_entry in gmrw.get("fields", {}).get("Rewards List") or []:
            reward = list_entry.get("Reward", {})
            glob_id = reward.get("SCORE Reward Amount")
            if not glob_id:
                # Preserve any other FormID-less? Fall back to a record reference if present.
                for value in reward.values():
                    if isinstance(value, str) and value.lower().startswith("0x"):
                        glob_id = value
                        break
            if not glob_id:
                continue

            if glob_id not in GLOB_CACHE:
                GLOB_CACHE[glob_id] = fetch_record(glob_id)
            value = GLOB_CACHE[glob_id].get("fields", {}).get("Value")
            if value is None:
                continue
            try:
                return str(int(round(float(value))))
            except (TypeError, ValueError):
                return str(value)
    return ""


def text_value(value):
    if isinstance(value, bool):
        return str(value).lower()
    if isinstance(value, float) and value.is_integer():
        return str(int(value))
    return str(value) if value is not None else ""


def frequency_name(value):
    if isinstance(value, dict):
        value = value.get("name", value.get("Name", ""))
    if isinstance(value, int):
        return {0: "Daily", 1: "Weekly", 2: "Monthly", 3: "Event"}.get(value, str(value))
    return str(value)


def main():
    records = fetch_list()
    score_challenges = [
        r for r in records if (r.get("editor_id") or "").startswith("SCORE_")
    ]

    lines = []
    for index, row in enumerate(score_challenges, 1):
        form_id = row["form_id"]
        record = fetch_record(form_id)
        fields = record.get("fields", {})
        editor_id = fields.get("Editor ID") or record.get("editor_id") or row.get("editor_id")
        form_hex = form_id.replace("0x", "").replace("0X", "").upper().zfill(8)

        full_name = fields.get("Name", "")
        required_count = text_value(fields.get("Required Count", ""))
        frequency = frequency_name(fields.get("Challenge Frequency", ""))
        reward = score_reward(record)

        # xEdit's special-case for one legacy challenge FormID.
        if form_hex == "00843ECA":
            reward = "⭐⭐⭐⭐📦" + reward

        flair = flair_for(editor_id or "")
        line = f"{full_name}|{required_count}|{frequency}|{flair}|{reward}|{form_hex}"
        lines.append(line)

        if index % 100 == 0:
            print(f"processed {index}/{len(score_challenges)}", file=sys.stderr)

    # Delphi TStringList.Sort is case-insensitive; replacing '|' with '-'
    # reproduces its punctuation-before-digits ordering for the duplicate groups.
    lines.sort(key=lambda value: value.lower().replace("|", "-"))

    with open(OUT, "w", encoding="utf-8", newline="") as handle:
        handle.write("\r\n".join(lines))
        handle.write("\r\n")

    print(f"wrote {len(lines)} lines to {OUT}")


if __name__ == "__main__":
    main()
