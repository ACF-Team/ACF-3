"""Turns the dupe check's server log into a Markdown report, and can write the measured values to pack.json.

The log comes from a server that runs the dupes' chips, so only known dupes and plain numbers are taken from it.
"""
import argparse
import json
import math
import pathlib
import re
import subprocess
import sys

PACKS = pathlib.Path(__file__).resolve().parents[2] / "data_static" / "acf_public_dupes"
VALUES = ("cost", "weight", "firepower", "mobility", "armor")


def read_log(path):
    log = re.sub(rb"\x1b\[[0-9;]*m", b"", path.read_bytes())
    rows, result = {}, b""
    for piece, end in re.findall(rb"ACFDUPE (?:\|(.*)\||(END))", log):  # Results are printed in pieces
        result += piece
        if not end:
            continue
        try:
            row = json.loads(result.decode("utf-8", "replace"))
            rows[row["dupe"]] = row
        except (ValueError, KeyError, TypeError):
            print(f"Ignoring a broken result: {result[:100]}", file=sys.stderr)
        result = b""
    return rows


def as_list(value):
    """util.TableToJSON writes an empty table as either [] or {}."""
    return value if isinstance(value, list) else []


def is_number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value) and value >= 0


def number(value):
    return int(value) if value == int(value) else value


class Markdown(str):
    """Text that is already safe to put in a table cell."""


def code(text):
    """Chip code with every symbol escaped, so mentions, links and Markdown in it do nothing."""
    return "<code>" + re.sub("[^A-Za-z0-9 ]", lambda symbol: f"&#{ord(symbol[0])};", str(text)[:120]) + "</code>"


def cell(text):
    """Makes text safe to put in a Markdown table cell."""
    if isinstance(text, Markdown):
        return text
    return re.sub(r"\s+", " ", str(text))[:200].replace("<", "&lt;").replace("|", "\\|")


def table(header, rows):
    lines = ["| " + " | ".join(header) + " |", "|" + "---|" * len(header)]
    return "\n".join(lines + ["| " + " | ".join(cell(c) for c in row) + " |" for row in rows])


def section(title, body, collapsed=False):
    if collapsed:
        return f"<details>\n<summary>{title}</summary>\n\n{body}\n\n</details>"
    return f"## {title}\n\n{body}"


def pending_values(revision, pack_file):
    """The measured values in an earlier revision of a pack, by dupe path."""
    path = pack_file.relative_to(PACKS.parents[1]).as_posix()
    try:
        pack = json.loads(subprocess.check_output(["git", "-C", str(PACKS), "show", f"{revision}:{path}"]))
    except subprocess.CalledProcessError:
        return {}  # A new pack
    return {dupe["path"]: dupe["measured"] for dupe in pack["dupes"]}


def unchanged_since(revision, dupe_file):
    return subprocess.call(["git", "-C", str(PACKS), "diff", "--quiet", revision, "--", str(dupe_file)]) == 0


def check(rows, write, only=None, pending=None):
    """Returns the report, how many dupes have a complete result, and how many fail a functional test."""
    incomplete, failures, optional, changes = [], [], [], []
    total = complete = 0

    for pack_file in sorted(PACKS.glob("*/pack.json")):
        pack = json.loads(pack_file.read_text(encoding="utf-8"))
        changed = False
        waiting = pending_values(pending, pack_file) if pending else {}

        for dupe in pack["dupes"]:
            name = f"{pack_file.parent.name}/{dupe['path']}"
            row = rows.get(name)

            if only is not None and name not in only:
                # Keep what an open pull request already measured, as long as the dupe hasn't changed since
                values = waiting.get(dupe["path"])
                dupe_file = pack_file.parent / f"{dupe['path']}.txt"
                if values and values != dupe["measured"] and unchanged_since(pending, dupe_file):
                    dupe["measured"] = values
                    changed = True
                continue

            total += 1

            if row is None:
                failures.append((name, "No result", 1, "The dupe was not checked, see the server log", ""))
                continue

            missing = as_list(row.get("missing"))
            for fault in as_list(row.get("faults")):
                lines = [f"Line {cell(line.get('line'))}: {code(line.get('code'))}" for line in as_list(fault.get("lines"))]
                message = Markdown("<br>".join(lines)) if lines else fault.get("message")
                entry = (name, fault.get("id"), fault.get("count"), message, fault.get("entity", ""))
                (optional if fault.get("optional") else failures).append(entry)

            if not row.get("baseplates"):
                failures.append((name, "Baseplate", 1, "No ACF baseplate, so nothing was autotested", ""))
            if missing:
                failures.append((name, "Missing entities", len(missing), "Did not spawn, so the dupe was not measured", missing[0]))
                continue
            if row.get("settled") is not True or not all(is_number(row.get(key)) for key in VALUES):
                incomplete.append((name, "cost or weight never settled"))
                continue

            complete += 1
            old = dupe["measured"]
            new = {key: number(row[key]) for key in VALUES}
            if all(new[key] == old.get(key) for key in VALUES):
                continue

            changes.append((name, *(new[key] if new[key] == old.get(key) else f"{old.get(key)} → {new[key]}" for key in VALUES)))
            dupe["measured"] = {**old, **new}
            changed = True

        if write and changed:
            pack_file.write_bytes((json.dumps(pack, indent="\t", ensure_ascii=False) + "\n").encode())

    failing = len({entry[0] for entry in failures})
    parts = [
        "# Public dupe check",
        f"{complete} of {total} dupes checked. {failing} with failing tests, "
        f"{len(changes)} with different measured values.",
    ]
    fault_header = ("Dupe", "Test", "Count", "First faults", "Entity")

    if incomplete:
        parts.append(section("Not fully checked", table(("Dupe", "Why"), incomplete)))
    if failures:
        parts.append(section("Failing tests", table(fault_header, failures)))
    if optional:
        parts.append(section(f"Warnings ({len(optional)})", table(fault_header, optional), True))
    if changes:
        header = ("Dupe", "Cost", "Weight (kg)", "Firepower", "Mobility", "Armor")
        parts.append(section("Measured value changes", table(header, changes)))

    return "\n\n".join(parts) + "\n", complete, failing


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("log", type=pathlib.Path, help="the GLuaTest server log")
    parser.add_argument("--report", type=pathlib.Path, help="file to add the report to, instead of printing it")
    parser.add_argument("--write", action="store_true", help="write the measured values to pack.json")
    parser.add_argument("--only", default="all", help='the dupes that were checked, separated by spaces, or "all"')
    parser.add_argument("--pending", help="revision whose measured values are kept for the dupes not checked")
    parser.add_argument("--strict", action="store_true", help="exit with an error if a dupe fails a functional test")
    args = parser.parse_args()

    only = None if args.only == "all" else set(args.only.split())
    report, complete, failing = check(read_log(args.log), args.write, only, args.pending)

    if args.write:  # It becomes a pull request's description, which has a size limit
        report = report[:60000]

    if args.report:
        with args.report.open("a", encoding="utf-8") as out:
            out.write(report)
    else:
        sys.stdout.reconfigure(encoding="utf-8")
        print(report)

    # Nothing checked at all means the check itself is broken
    return 1 if not complete or (args.strict and failing) else 0


if __name__ == "__main__":
    sys.exit(main())
