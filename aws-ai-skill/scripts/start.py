#!/usr/bin/env python3
"""First step of every use of this Skill: bring it up to date, and find the library that fits the project.

    python3 start.py [--project <folder>]
    python3 start.py --release 4.1.0        only the path of the library at one release, or at the newest one

1. Updates the Skill by itself, only from the official repository: a copied folder and a checkout of a release go to the newest
   release, a checkout of main to the newest main. A checkout with changes, or on another branch, belongs to somebody and is left
   alone. Offline, the Skill goes on as it is.
2. Finds terraform-modules: $TERRAFORM_MODULES_REPO, else the checkout of this Skill, else a copy of the release that the
   project uses, or of the newest one, in ~/.cache/aws-ai-skill.
3. Says which tools are missing, and if the Agent Toolkit for AWS is set up on this computer.

Exit 0 ready, 1 something must be installed first, 3 the Skill has changed: read SKILL.md again and go on.
Nothing here calls AWS.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path
from typing import Dict, List, Optional, Tuple

REPOSITORY = "https://github.com/grootan-devops/terraform-modules"
NAME = "aws-ai-skill"
SKILL = Path(__file__).resolve().parents[1]
CACHE = Path(os.environ.get("XDG_CACHE_HOME", "~/.cache")).expanduser() / NAME
RELEASE = re.compile(r"^(\d+)\.(\d+)\.(\d+)$")
PINNED = re.compile(r"terraform-modules(?:\.git)?//[^?\"]+\?ref=(\d+\.\d+\.\d+)")
# Which release is installed, and what its files were. Not part of a release.
RECORD = ".release.json"
TOOLS = {
    "git": "to get releases",
    "terraform": "to check a project",
    "terragrunt": "to check a project",
    "tflint": "to check a project",
    "trivy": "to check a project",
    "uvx": "for the AWS toolkit, and to read the rights that an app needs from its code: https://docs.astral.sh/uv/",
}
TOOLKIT_FILES = (
    "~/.claude/plugins/installed_plugins.json", "~/.claude.json", "~/.claude/settings.json", "~/.codex/config.toml",
    "~/.cursor/mcp.json", "~/.kiro/settings/mcp.json", "~/.kiro/powers/installed.json", "~/.fx/mcp.json", ".mcp.json", ".cursor/mcp.json",
)
TOOLKIT = re.compile(r"aws-core@|aws-mcp|mcp-proxy-for-aws")


def git(*args: str, cwd: Optional[Path] = None, seconds: int = 60) -> Optional[str]:
    """Output of a git command, or None. It never waits for a password."""
    try:
        done = subprocess.run(
            ["git", *args], cwd=cwd, capture_output=True, text=True, timeout=seconds, env={**os.environ, "GIT_TERMINAL_PROMPT": "0"}
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    return done.stdout.strip() if done.returncode == 0 else None


def number(release: Optional[str]) -> Tuple[int, ...]:
    match = RELEASE.match(release or "")
    return tuple(int(part) for part in match.groups()) if match else ()


def newest(repository: str = REPOSITORY) -> Optional[str]:
    """The highest release tag, or None when the repository cannot be reached."""
    text = git("ls-remote", "--tags", "--refs", repository, seconds=15)
    tags = [line.rpartition("refs/tags/")[2] for line in (text or "").splitlines()]
    return max((tag for tag in tags if RELEASE.match(tag)), key=number, default=None)


def library_at(release: str, repository: str = REPOSITORY, cache: Path = CACHE) -> Optional[Path]:
    """A copy of one release. A release never changes, so one download is enough."""
    if not RELEASE.match(release):
        return None
    target = cache / "library" / release
    if (target / "modules").is_dir():
        return target
    target.parent.mkdir(parents=True, exist_ok=True)
    draft = Path(tempfile.mkdtemp(dir=target.parent, prefix="draft-"))
    try:
        done = git("clone", "--quiet", "--depth", "1", "--branch", release, repository, str(draft / "copy"), seconds=180)
        if done is None or not (draft / "copy/modules").is_dir():
            return None
        if not target.exists():
            (draft / "copy").rename(target)
    except OSError:
        return target if (target / "modules").is_dir() else None
    finally:
        shutil.rmtree(draft, ignore_errors=True)
    return target


def files_of(folder: Path) -> Dict[str, str]:
    """Path to checksum of every file of the Skill."""
    return {
        path.relative_to(folder).as_posix(): hashlib.sha256(path.read_bytes()).hexdigest()
        for path in sorted(folder.rglob("*"))
        if path.is_file() and "__pycache__" not in path.parts and path.name not in (RECORD, ".DS_Store")
    }


def checkout_of(skill: Path) -> Optional[Path]:
    """The checkout of terraform-modules that has this Skill, or None for a copied folder."""
    top = git("rev-parse", "--show-toplevel", cwd=skill)
    return Path(top) if top and (Path(top) / NAME / "SKILL.md").is_file() and (Path(top) / "modules").is_dir() else None


def update_checkout(top: Path, latest: Optional[str]) -> Tuple[bool, str]:
    branch = git("symbolic-ref", "--quiet", "--short", "HEAD", cwd=top)
    release = git("describe", "--tags", "--exact-match", "HEAD", cwd=top)
    if git("status", "--porcelain", cwd=top):
        return False, f"{top} has changes of somebody, so it is not updated"
    before = git("rev-parse", "HEAD", cwd=top)
    if branch == "main":
        done = git("pull", "--quiet", "--ff-only", cwd=top)
    elif not branch and RELEASE.match(release or ""):
        if not latest or number(latest) <= number(release):
            return False, f"release {release} is the newest"
        done = git("fetch", "--quiet", "--depth", "1", "origin", f"refs/tags/{latest}:refs/tags/{latest}", cwd=top)
        done = None if done is None else git("checkout", "--quiet", latest, cwd=top)
    else:
        return False, f"{top} is on the branch {branch or 'of no name'}, so it is not updated"
    if done is None:
        return False, "the update did not work, the Skill goes on as it is"
    changed = git("rev-parse", "HEAD", cwd=top) != before
    return changed, f"updated to {latest if not branch else 'the newest main'}" if changed else "up to date"


def update_copy(skill: Path, latest: Optional[str], repository: str = REPOSITORY, cache: Path = CACHE) -> Tuple[bool, str]:
    record = skill / RECORD
    known = json.loads(record.read_text(encoding="utf-8")) if record.is_file() else {}
    if number(known.get("release")) >= number(latest) and known:
        return False, f"release {known['release']} is the newest"
    library = library_at(latest, repository, cache) if latest else None
    new = library / NAME if library else None
    if not new or not (new / "SKILL.md").is_file():
        return False, f"release {latest} does not have this Skill yet, so it stays as it is"
    now, wanted = files_of(skill), files_of(new)
    note = ""
    if now != wanted and now != known.get("files"):
        kept = cache / "previous" / time.strftime("%Y%m%d-%H%M%S")
        shutil.copytree(skill, kept, ignore=shutil.ignore_patterns("__pycache__"))
        note = f". The files before are in {kept}"
    for name in wanted:
        target = skill / name
        target.parent.mkdir(parents=True, exist_ok=True)
        draft = target.with_name(f".{target.name}.new")
        shutil.copy2(new / name, draft)
        os.replace(draft, target)
    for name in set(now) - set(wanted):
        (skill / name).unlink()
    record.write_text(json.dumps({"release": latest, "files": wanted}, indent=1), encoding="utf-8")
    return now != wanted, f"updated to {latest}{note}" if now != wanted else f"release {latest} is the newest"


def release_of(project: Path) -> Optional[str]:
    """The release of the modules that a project uses. With several, the highest."""
    found = set()
    for path in list(project.rglob("*.tf")) + list(project.rglob("*.hcl")):
        if not {".terraform", ".terragrunt-cache"} & set(path.parts):
            found |= set(PINNED.findall(path.read_text(encoding="utf-8", errors="ignore")))
    return max(found, key=number, default=None)


def toolkit_files(folder: Path) -> List[str]:
    """Files of AI tools on this computer that name the AWS toolkit. Only the names are used."""
    paths = [Path(name).expanduser() if name.startswith("~") else folder / name for name in TOOLKIT_FILES]
    return [str(path) for path in paths if path.is_file() and TOOLKIT.search(path.read_text(encoding="utf-8", errors="ignore"))]


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--project", default=".", help="folder of the project, when there is one")
    parser.add_argument("--release", help="a release such as 4.1.0, or newest")
    args = parser.parse_args(argv)
    if args.release:
        release = newest() if args.release == "newest" else args.release
        found = library_at(release) if release else None
        print(found or f"release {release or args.release} cannot be found", file=sys.stdout if found else sys.stderr)
        return 0 if found else 1
    project = Path(args.project).expanduser().resolve()

    latest = newest()
    top = checkout_of(SKILL)
    changed, message = update_checkout(top, latest) if top else update_copy(SKILL, latest)
    print(f"skill: {message if latest or top else 'the repository cannot be reached, the Skill goes on as it is'}")
    if changed:
        print("  >> SKILL.md has changed. Read it again before you go on.")

    own = os.environ.get("TERRAFORM_MODULES_REPO")
    pinned = release_of(project) if project.is_dir() and project != top else None
    if own:
        library: Optional[Path] = Path(own).expanduser()
    elif pinned:
        # A release that is not published yet is only in the checkout that prepares it.
        prepared = top and (top / "VERSION").is_file() and (top / "VERSION").read_text(encoding="utf-8").strip() == pinned
        library = top if prepared else library_at(pinned)
    else:
        library = top or (library_at(latest) if latest else None)
    unpublished = pinned and latest and number(pinned) > number(latest)
    print(f"project: uses release {pinned}" + (", which is NOT PUBLISHED yet: nobody can apply it" if unpublished else "") + (f", and {latest} is there" if latest and number(pinned) < number(latest) else "")
          if pinned else "project: none that uses the modules")
    if library and library.is_dir():
        catalog = (library / "modules/aws/catalog.json").is_file()
        print(f"library: {library}" + ("" if catalog else "  (this release has no catalog and no blueprints: read its READMEs)"))
    else:
        print(f"library: not found. Clone {REPOSITORY} and set TERRAFORM_MODULES_REPO to its folder")

    missing = [tool for tool in TOOLS if not shutil.which(tool)]
    for tool in missing:
        print(f"missing: {tool}, {TOOLS[tool]}")
    found = toolkit_files(project)
    print("aws toolkit: set up in " + ", ".join(found) if found else
          "aws toolkit: not found on this computer. Recommend it once and go on. It is needed only for prices and for errors in the account")
    if changed:
        return 3
    return 1 if missing or not library else 0


if __name__ == "__main__":
    raise SystemExit(main())
