#!/usr/bin/env python3
"""Export Minerva's Gold Bullion leveled list inventory using mapekz fo76-tools `esm`.

Replaces `! Minerva export LVLO references.pas`.
Output format: listID|itemName|bullionValue
"""
import argparse
import json
import os
import re
import subprocess
import sys

DEFAULT_ESM = os.environ.get("FO76_ESM_PATH", "/home/todd/fo76data/SeventySix.esm")
DEFAULT_BIN = os.environ.get(
    "FO76_ESM_BIN",
    "/home/todd/src/fo76-tools-latest-6ed8bbf-x86_64-unknown-linux-gnu/esm",
)
DEFAULT_OUT = os.environ.get(
    "MINERVA_OUT", "/home/todd/src/76Challenges/dmp_minerva.txt"
)
MINERVA_FORM_ID = "0x005FFDEB"
MAX_DEPTH = 10


class EsmClient:
    def __init__(self, esm_bin, esm_path):
        self.esm_bin = esm_bin
        self.esm_path = esm_path
        self._cache = {}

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


def extract_list_id(list_record):
    fields = list_record.get("fields") or {}
    edid = fields.get("Editor ID") or list_record.get("editor_id") or ""
    marker = "GoldVendor_"
    idx = edid.find(marker)
    if idx != -1:
        return edid[idx + len(marker) :]
    # Match Pascal Copy(edid, 43, Length(edid)) (1-indexed).
    return edid[42:]


def format_numeric(value):
    if value is None:
        return ""
    try:
        return str(int(round(float(value))))
    except (TypeError, ValueError):
        return str(value)


def strip_plan_prefix(name):
    if name.startswith("Plan: "):
        return re.sub(r"Plan: ", "", name, count=1, flags=re.IGNORECASE)
    if name.startswith("Plan:"):
        return re.sub(r"Plan:", "", name, count=1, flags=re.IGNORECASE)
    return name


def export_inventory_entries(client, list_record, list_id, depth, lines):
    if not list_record or depth > MAX_DEPTH:
        return

    fields = list_record.get("fields") or {}
    entries = fields.get("Leveled List Entries") or []
    for entry in entries:
        ref = (entry.get("Leveled List Entry") or {}).get("Reference")
        if not ref:
            continue

        item_record = client.get_record(ref)
        sig = (item_record.get("header") or {}).get("signature")
        if sig == "LVLI":
            export_inventory_entries(client, item_record, list_id, depth + 1, lines)
            continue

        item_fields = item_record.get("fields") or {}
        item_name = strip_plan_prefix(item_fields.get("Name") or "")

        bullion_val = ""
        bvgo_id = item_fields.get("Gold Bullion Value")
        if bvgo_id:
            glob_record = client.get_record(bvgo_id)
            glob_val = (glob_record.get("fields") or {}).get("Value")
            if glob_val is not None:
                bullion_val = format_numeric(glob_val)

        if not bullion_val:
            data_val = (item_fields.get("Data") or {}).get("Value")
            if data_val is not None:
                bullion_val = format_numeric(data_val)

        line = f"{list_id}|{item_name}|{bullion_val}"
        print(line)
        lines.append(line)


def main():
    parser = argparse.ArgumentParser(
        description="Export Minerva's Gold Bullion inventory using fo76-tools esm."
    )
    parser.add_argument("--esm", default=DEFAULT_ESM, help="Path to SeventySix.esm")
    parser.add_argument("--bin", default=DEFAULT_BIN, help="Path to esm binary")
    parser.add_argument("--out", default=DEFAULT_OUT, help="Output file path")
    parser.add_argument(
        "--form-id", default=MINERVA_FORM_ID, help="Minerva root LVLI FormID"
    )
    args = parser.parse_args()

    client = EsmClient(args.bin, args.esm)
    root_record = client.get_record(args.form_id)
    if (root_record.get("header") or {}).get("signature") != "LVLI":
        raise RuntimeError(f"Record {args.form_id} is not an LVLI record")

    lines = []
    entries = (root_record.get("fields") or {}).get("Leveled List Entries") or []
    for entry in entries:
        ref = (entry.get("Leveled List Entry") or {}).get("Reference")
        if not ref:
            continue

        sub_list = client.get_record(ref)
        list_id = extract_list_id(sub_list)
        if "M" in list_id:
            continue

        export_inventory_entries(client, sub_list, list_id, 0, lines)

    if lines:
        lines.sort(key=lambda value: value.lower())
        with open(args.out, "w", encoding="utf-8", newline="") as handle:
            handle.write("\r\n".join(lines))
            handle.write("\r\n")
        print(f"wrote {len(lines)} lines to {args.out}", file=sys.stderr)
    else:
        print("no entries exported", file=sys.stderr)


if __name__ == "__main__":
    main()
