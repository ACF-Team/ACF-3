"""Prints which dupes a change needs checked: "all", or the changed dupes separated by spaces."""
import re
import subprocess
import sys

CHECK_FILES = (".github/dupecheck/", ".github/workflows/dupecheck.yml", "lua/tests/acf_dupes/")


def changed(revisions):
    if not revisions:
        return "all"  # A manual run has nothing to compare with

    try:
        out = subprocess.check_output(["git", "diff", "--name-only", "--no-renames", "--diff-filter=d", "-z", revisions])
    except subprocess.CalledProcessError:
        return "all"  # There's nothing to compare with, such as on a new branch

    dupes = []
    for path in out.decode(errors="replace").split("\0"):
        if path.startswith(CHECK_FILES):
            return "all"

        if re.fullmatch(r"data_static/acf_public_dupes/[^/]+/.+\.txt", path):
            # The names end up in a shell command, so anything unusual checks every dupe instead
            match = re.fullmatch(r"data_static/acf_public_dupes/([\w-]+/[\w.-]+)\.txt", path, re.ASCII)
            if not match:
                return "all"
            dupes.append(match[1])

    return " ".join(dupes)


if __name__ == "__main__":
    print(changed(sys.argv[1]))
