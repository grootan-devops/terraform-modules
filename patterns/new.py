#!/usr/bin/env python3
"""Make a Terragrunt project from a pattern.

    python3 patterns/new.py web-app ../shop-infra --application shop --region eu-west-1 --envs dev,uat,prod --version 4.0.0

qa takes the values of uat, test those of dev, and so on. All environments may live in one account and one Region: every name has
the environment in it. Give an environment its own Region with @, also the same one twice, and its own account with --accounts:

    --envs dev,prod@eu-west-1,prod@us-east-1    dev in --region, prod in two Regions
    --accounts 111122223333                     one account for all
    --accounts dev=111122223333,prod=444455556666

A pattern has only what is special about it: stacks, layers, and the values of dev, uat, preprod and prod. This tool adds what
every project has: root.hcl, one terragrunt.hcl for each layer of each environment, and a .gitignore. It never calls AWS.
"""

import argparse
import re
import shutil
import sys
from pathlib import Path

PATTERNS = Path(__file__).resolve().parent
REPOSITORY = "https://github.com/grootan-devops/terraform-modules"
# Every environment takes the values of its level (module standard, file 02).
LEVELS = {
    "dev": ("sandbox", "dev", "test"),
    "uat": ("qa", "uat", "staging"),
    "preprod": ("preprod",),
    "prod": ("prod",),
}
LEVEL = {name: level for level, names in LEVELS.items() for name in names}
# These differ in every project, so the tool lists them at the end.
OWN_VALUES = (
    "id", "name", "account_id", "region", "state_bucket", "state_region", "account_alias", "domain_name", "image", "cidr_block",
    "alarm_email", "website_origins", "main_region",
)


class ProjectError(Exception):
    """The project cannot be made. The message says why."""


def names():
    return sorted(path.parent.name for path in PATTERNS.glob("*/project.hcl"))


def environments(pattern):
    return [name for name in LEVELS if (pattern / "envs" / name / "env.hcl").is_file()]


def places(envs, region):
    """Folder to environment and Region. The second Region of an environment gets a folder with the Region in its name."""
    found = {}
    for entry in envs:
        name, _, own = entry.partition("@")
        if name not in LEVEL:
            raise ProjectError(f"unknown environment {name}. Allowed: {', '.join(LEVEL)}")
        folder = f"{name}-{own}" if name in found and own else name
        if folder in found:
            raise ProjectError(f"{entry} is there twice. For two Regions write {name}@<Region> for each")
        found[folder] = (name, own or region)
    return found


def values_of(pattern, name):
    """env.hcl of the level, with the name of the environment in place of the name of the level."""
    level = LEVEL[name]
    source = pattern / "envs" / level / "env.hcl"
    if not source.is_file():
        raise ProjectError(f"{pattern.name} has no values for {level}, the level of {name}")
    text = source.read_text()
    return text if name == level else re.sub(rf"\b{level}\b", name, text)


def in_place(text, second, region, state_region, account, one_account):
    """env.hcl for one place: its Region and account. A second Region shares no name with the first one."""
    old_region = re.search(r'(?m)^  region\s*=\s*"([^"]+)"', text).group(1)
    old_account = re.search(r'(?m)^  account_id\s*=\s*"([^"]+)"', text).group(1)
    if region:
        text = text.replace(old_region, region)
    if state_region:
        text = re.sub(r'(?m)^(  state_region\s*=\s*)".*"', rf'\g<1>"{state_region}"', text)
    if account and one_account:
        text = text.replace(old_account, account)
    elif account:
        text = re.sub(rf'(?m)^(  (?:account_id|state_bucket)\s*=\s*".*?){old_account}', rf"\g<1>{account}", text)
    if second:
        text = re.sub(r'(?m)^(  domain_name\s*=\s*")([\w-]+)', rf"\g<1>\g<2>-{region}", text)
        text = re.sub(r"(?m)^(  main_region\s*=\s*)true", r"\g<1>false", text)
    return text


def own_ranges(values):
    """No two environments may have the same address range, or their networks can never meet."""
    seen = set()
    for name, text in values.items():
        match = re.search(r'(cidr_block\s*=\s*"10\.)(\d+)(\.0\.0/16")', text)
        if not match:
            continue
        number = int(match.group(2))
        while number in seen:
            number += 1
        seen.add(number)
        values[name] = f"{text[:match.start()]}{match.group(1)}{number}{match.group(3)}{text[match.end():]}"
    return values


def readme(pattern, version, folders):
    """README of the pattern, for these environments. Links into this repository become links to GitHub."""
    text = (pattern / "README.md").read_text()
    listed = r"\[\w+\]\(envs/\w+/env\.hcl\)"
    text = re.sub(rf"{listed}(?:,\s+{listed})*", ", ".join(f"[{name}](envs/{name}/env.hcl)" for name in folders), text)
    text = re.sub(r"\bcd envs/\w+/", f"cd envs/{folders[0]}/", text)

    def link(match):
        path, _, anchor = match.group(1).partition("#")
        target = (pattern / path).resolve()
        if target.is_relative_to(pattern):
            return match.group(0)
        kind = "tree" if target.is_dir() else "blob"
        reference = "main" if version == "<version>" else version
        address = f"{REPOSITORY}/{kind}/{reference}/{target.relative_to(PATTERNS.parent)}"
        return f"]({address}{'#' + anchor if anchor else ''})"

    return re.sub(r"\]\((\.\.?/[^)\s]+)\)", link, text)


def create(pattern, target, envs=None, application=None, region=None, version="<version>", accounts=None):
    """Write the project and return the values that somebody must still set, by file.

    accounts is environment to account ID, or "*" to the ID of all.
    """
    pattern, target, accounts = PATTERNS / pattern, Path(target), accounts or {}
    if not (pattern / "project.hcl").is_file():
        raise ProjectError(f"no pattern {pattern.name!r}. There are: {', '.join(names())}")
    if target.exists() and any(target.iterdir()):
        raise ProjectError(f"{target} is not empty")
    # The folders of the pattern account are accounts, and one is the normal case.
    found = places(envs or (["prod"] if pattern.name == "account" else environments(pattern)), region)
    used = {name for name, _ in found.values()}
    wrong = [
        f"{name}={account}" for name, account in accounts.items()
        if name not in used | {"*"} or not re.fullmatch(r"\d{12}", account)
    ]
    if wrong:
        raise ProjectError(f"an account is <12 digits> or <environment of the project>=<12 digits>. Got {', '.join(wrong)}")
    values, state_regions = {}, {}
    for folder, (name, own) in found.items():
        account = accounts.get(name, accounts.get("*"))
        # One bucket for the states of an account, in the Region of its first environment.
        state_region = state_regions.setdefault(account, own)
        values[folder] = in_place(values_of(pattern, name), folder != name, own, state_region, account, "*" in accounts)
    values = own_ranges(values)

    target.mkdir(parents=True, exist_ok=True)
    for folder in ("stacks", "layers"):
        shutil.copytree(pattern / folder, target / folder, ignore=shutil.ignore_patterns(".terra*"))
    shutil.copy(pattern / "project.hcl", target / "project.hcl")
    shutil.copy(PATTERNS / "project/root.hcl", target / "root.hcl")
    shutil.copy(PATTERNS / "project/gitignore", target / ".gitignore")
    (target / "README.md").write_text(readme(pattern, version, list(values)))
    for name, text in values.items():
        folder = target / "envs" / name
        folder.mkdir(parents=True)
        (folder / "env.hcl").write_text(text)
        for layer in sorted((pattern / "layers").glob("*.hcl")):
            (folder / layer.stem).mkdir()
            shutil.copy(PATTERNS / "project/layer.hcl", folder / layer.stem / "terragrunt.hcl")

    project = target / "project.hcl"
    old_application = re.search(r'(?m)^  application\s*=\s*"([^"]+)"', project.read_text()).group(1)
    for path in sorted(target.rglob("*")):
        if path.suffix not in (".hcl", ".tf"):
            continue
        content = path.read_text().replace("?ref=<version>", f"?ref={version}")
        if path.suffix == ".hcl" and application:
            content = re.sub(rf"\b{re.escape(old_application)}\b", application, content)
        path.write_text(content)

    open_values = {}
    for path in [project, *sorted((target / "envs").glob("*/env.hcl"))]:
        for space, name, value in re.findall(r"(?m)^( +)(\w+)\s*=\s*(\S.*)$", path.read_text()):
            # Every value of project.hcl is a decision. In env.hcl most of them are good as they are.
            given = {"application": application, "region": region, "account_id": accounts}.get(name)
            # In us-east-1 one zone has no ARM containers, and its letter differs in every account.
            zones = name == "zones" and "us-east-1" in value
            if (zones or name in OWN_VALUES or path == project and len(space) == 2) and not given:
                open_values.setdefault(path.relative_to(target).as_posix(), []).append(f"{name} = {value}")
    return open_values


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("pattern", help=f"one of: {', '.join(names())}")
    parser.add_argument("target", help="new or empty folder for the project")
    parser.add_argument(
        "--application", help="name of this project, such as shop. No two projects may have the same: names and states start with it"
    )
    parser.add_argument("--region", help="AWS Region of all environments that name none, such as eu-west-1")
    parser.add_argument("--envs", help=f"such as dev,uat,prod or prod@us-east-1. Allowed: {', '.join(LEVEL)}")
    parser.add_argument("--accounts", help="one account ID for all, or dev=<ID>,prod=<ID>")
    parser.add_argument("--version", default="<version>", help="release of terraform-modules, such as 4.0.0")
    args = parser.parse_args()
    envs = [name.strip() for name in args.envs.split(",") if name.strip()] if args.envs else None
    accounts = {}
    for entry in filter(None, (args.accounts or "").split(",")):
        name, _, account = entry.strip().rpartition("=")
        accounts[name or "*"] = account
    try:
        left = create(args.pattern, args.target, envs, args.application, args.region, args.version, accounts)
    except ProjectError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1
    print(f"The project is in {args.target}. Look at these values before you start:")
    for path, values in left.items():
        print(f"\n{path}")
        print("\n".join(f"  {value}" for value in values))
    if args.version == "<version>":
        print("\nIn stacks/**/*.tf, <version> must become a release of terraform-modules, or use --version.")
    print("\nThen follow README.md in the project.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
