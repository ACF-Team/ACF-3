"""Checks the zip attached to a dupe submission issue, for .github/workflows/dupe-submission.yml.

Writes message.md (for the pull request, or the reply if there's nothing to open one with), changes.patch, commit.txt and every
chip's source to the output folder. Everything in the issue and the zip is untrusted.
"""
import os
import re
import subprocess
import sys
from pathlib import Path

SCRIPT = Path(__file__).with_name("dupe_submission.py")
REPO = SCRIPT.parents[2]
ZIP_LINK = re.compile(r"https://github\.com/user-attachments/files/\d+/[\w.%-]+\.zip(?![\w.%-])")
MAX_ZIP = 25 * 1024 * 1024  # GitHub's own limit for attachments
MAX_OUTPUT = 50_000  # GitHub's limit for a message is 65536 characters
MAINTAINERS = ("OWNER", "MEMBER", "COLLABORATOR")
RETRY = "Edit this issue to try again, no need to open a new one."


def fenced(text):
    """A code block that the text can't break out of, so mentions and links in it do nothing."""
    if len(text) > MAX_OUTPUT:
        text = text[:MAX_OUTPUT] + "\n(cut off, see the workflow run)"
    fence = "`" * max(3, 1 + max(map(len, re.findall("`+", text)), default=0))
    return f"{fence}text\n{text}\n{fence}"


def check(out):
    """Returns the message and the commit's bullets, None if there's nothing to open a pull request with."""
    links = sorted(set(ZIP_LINK.findall(os.environ["ISSUE_BODY"])))
    if len(links) != 1:
        found = "I couldn't find a zip in this issue." if not links else "This issue has more than one zip."
        return f"{found} Drag the one zip from the wiki's submission page into it and wait for the upload to finish. {RETRY}", None

    archive = out.parent / "submission.zip"
    try:
        subprocess.run(["curl", "-sSfL", "--proto", "=https", "--max-time", "60", "--max-filesize", str(MAX_ZIP), "-o", archive, links[0]], check=True)
    except subprocess.CalledProcessError:
        return f"I couldn't download the zip. {RETRY}", None

    # Maintainers also submit for other people, so the pack doesn't become theirs
    user = [] if os.environ["ASSOCIATION"] in MAINTAINERS else ["--github", os.environ["AUTHOR"]]
    command = [sys.executable, "-I", SCRIPT, "add", archive, "--dump-chips", out / "chips", *user]
    try:
        run = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=300)
    except subprocess.TimeoutExpired:
        return "Checking the zip took too long, a maintainer has to look at it.", None

    output = run.stdout.decode("utf-8", "replace").strip()
    if run.returncode:
        return f"I couldn't use this zip:\n\n{fenced(output)}\n\n{RETRY}", None

    for folder in ("data_static/acf_public_dupes", "materials/acf_public_dupes"):
        subprocess.run(["git", "-C", REPO, "add", "-A", folder], check=True)
    patch = subprocess.check_output(["git", "-C", REPO, "diff", "--cached", "--binary", "--no-renames"])
    if not patch:
        return f"This zip is the same as the published pack, so there's nothing to update. {RETRY}", None
    (out / "changes.patch").write_bytes(patch)

    message = f"Submitted by `{os.environ['AUTHOR']}` in #{os.environ['ISSUE']}."
    if (out / "chips").is_dir():
        message += f"\n\n**This submission has chips.** Read all of their code before merging, it's in the `dupe-submission` artifact of [this run]({os.environ['RUN_URL']})."
    return f"{message}\n\n{fenced(output)}", output.partition("\nCommit bullets ")[2].partition("\n")[2]


def main():
    out = Path(sys.argv[1]).resolve()
    out.mkdir(parents=True)
    message, commit = check(out)
    (out / "message.md").write_text(message + "\n", encoding="utf-8")
    if commit is not None:
        (out / "commit.txt").write_text(f"Update public dupes\n\n{commit}\n", encoding="utf-8")


if __name__ == "__main__":
    main()
