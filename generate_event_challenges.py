#!/usr/bin/env python3
"""Export Fallout 76 challenges matching an EditorID prefix using mapekz fo76-tools `esm`.

Replaces `! FO76 Export Challenges.pas`.
Output format: fullName|requiredCount|challengeFrequency|reward+reward2|formid
"""
import argparse
import json
import os
import subprocess
import sys

DEFAULT_ESM = os.environ.get("FO76_ESM_PATH", "/home/todd/fo76data/SeventySix.esm")
DEFAULT_BIN = os.environ.get(
    "FO76_ESM_BIN",
    "/home/todd/src/fo76-tools-latest-6ed8bbf-x86_64-unknown-linux-gnu/esm",
)
DEFAULT_OUT = os.environ.get(
    "FO76_CHALLENGES_OUT", "/home/todd/src/76Challenges/dmp_event_challenges.txt"
)
DEFAULT_PREFIX = os.environ.get("FO76_CHALLENGE_PREFIX", "DE2026")


class EsmClient:
    def __init__(self, esm_bin, esm_path):
        self.esm_bin = esm_bin
        self.esm_path = esm_path
        self._cache = {}

    def list_challenges(self):
        proc = subprocess.run(
            [
                self.esm_bin,
                "list",
                "--esm",
                self.esm_path,
                "--type",
                "CHAL",
                "--limit",
                "all",
                "--json",
            ],
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"esm list failed: {proc.stderr[:500]}")
        return json.loads(proc.stdout)

    def get_record(self, form_id):
        key = form_id.lower()
        if key in self._cache:
            return self._cache[key]
        proc = subprocess.run(
            [self.esm_bin, "get", "--esm", self.esm_path, "--json", form_id],
            capture_output=True,
            text=True,
        )
        if proc.returncode != 0:
            raise RuntimeError(f"esm get failed ({form_id}): {proc.stderr[:500]}")
        record = json.loads(proc.stdout)
        self._cache[key] = record
        return record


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
        return {0: "Daily", 1: "Weekly", 2: "Monthly", 4: "Event"}.get(value, str(value))
    return str(value) if value is not None else ""


def score_reward(client, chal_record):
    """Walk CHAL -> Rewards[0] -> DNAM (GMRW) -> Rewards List[0] -> QRCX (GLOB) -> FLTV."""
    rewards = (chal_record.get("fields") or {}).get("Rewards") or []
    if not rewards:
        return ""

    gmrw_id = (rewards[0].get("Reward") or {}).get("Reward Record")
    if not gmrw_id:
        return ""

    gmrw = client.get_record(gmrw_id)
    rewards_list = (gmrw.get("fields") or {}).get("Rewards List") or []
    if not rewards_list:
        return ""

    glob_id = (rewards_list[0].get("Reward") or {}).get("SCORE Reward Amount")
    if not glob_id:
        return ""

    glob = client.get_record(glob_id)
    value = (glob.get("fields") or {}).get("Value")
    if value is None:
        return ""
    return text_value(value)


def main():
    parser = argparse.ArgumentParser(
        description="Export Fallout 76 challenges by EditorID prefix using fo76-tools esm."
    )
    parser.add_argument("--esm", default=DEFAULT_ESM, help="Path to SeventySix.esm")
    parser.add_argument("--bin", default=DEFAULT_BIN, help="Path to esm binary")
    parser.add_argument("--out", default=DEFAULT_OUT, help="Output file path")
    parser.add_argument(
        "--prefix",
        default=DEFAULT_PREFIX,
        help="EditorID prefix to match (default: DE2026)",
    )
    args = parser.parse_args()

    client = EsmClient(args.bin, args.esm)
    records = client.list_challenges()
    matching = [
        r for r in records if (r.get("editor_id") or "").startswith(args.prefix)
    ]

    lines = []
    for row in matching:
        form_id = row["form_id"]
        record = client.get_record(form_id)
        fields = record.get("fields") or {}
        editor_id = fields.get("Editor ID") or record.get("editor_id") or row.get("editor_id") or ""
        form_hex = form_id.replace("0x", "").replace("0X", "").upper().zfill(8)

        full_name = fields.get("Name") or ""
        required_count = text_value(fields.get("Required Count"))
        challenge_frequency = frequency_name(fields.get("Challenge Frequency"))
        reward = text_value(fields.get("Reward Display"))
        reward2 = score_reward(client, record)

        if form_hex == "00843ECA":
            reward = "⭐⭐⭐⭐📦"

        line = f"{full_name}|{required_count}|{challenge_frequency}|{reward}{reward2}|{form_hex}"
        lines.append(line)
        print(editor_id)

    if lines:
        with open(args.out, "w", encoding="utf-8", newline="") as handle:
            handle.write("\r\n".join(lines))
            handle.write("\r\n")
        print(f"wrote {len(lines)} lines to {args.out}", file=sys.stderr)
    else:
        print(f"no challenges matched prefix {args.prefix!r}", file=sys.stderr)


if __name__ == "__main__":
    main()
