#!/usr/bin/env python3
"""Make a Terragrunt project from a blueprint.

    python3 blueprints/new.py web-app ../shop-infra --application shop --region eu-west-1 --envs dev,uat,prod --version 4.0.0

qa takes the values of uat, test those of dev, and so on. All environments may live in one account and one Region: every name has
the environment in it. Give an environment its own Region with @, also the same one twice, and its own account with --accounts:

    --envs dev,prod@eu-west-1,prod@us-east-1    dev in --region, prod in two Regions
    --accounts 111122223333                     one account for all
    --accounts dev=111122223333,prod=444455556666

An environment that comes later, for a project that this tool made:

    python3 blueprints/new.py add ../shop-infra --envs uat,prod@us-east-1

The blueprint many-accounts has places in place of environments: each folder is one account in one Region. It takes all of them:

    python3 blueprints/new.py many-accounts ../company --application shop --region eu-west-1 --second-region us-east-1 \
      --accounts company=111122223333,network=222233334444,security=333344445555,dev=444455556666,prod=555566667777

A blueprint has only what is special about it: stacks, layers, sometimes code, and the values of dev, uat, preprod and prod. This tool adds what
every project has: root.hcl, one terragrunt.hcl for each layer of each environment, rules for AI tools, and a .gitignore. It never
calls AWS.
"""

import argparse
import re
import shutil
import sys
from pathlib import Path

BLUEPRINTS = Path(__file__).resolve().parent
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
    "alarm_email", "website_origins", "main_region", "model",
)
# So do roles, images and addresses of people, when there are any.
OWN_KINDS = re.compile(r"_(arns|image|email)$")


class ProjectError(Exception):
    """The project cannot be made. The message says why."""


def names():
    return sorted(path.parent.name for path in BLUEPRINTS.glob("*/project.hcl"))


def layers_of(text):
    """Layers of a place: a folder that has only some of them, such as the hub of the network account. None for an environment, which has all."""
    match = re.search(r"(?m)^  layers\s*=\s*\[(.*?)\]", text)
    return re.findall(r'"([\w-]+)"', match.group(1)) if match else None


def has_places(project):
    """Each folder in envs/ is one account in one Region with its own layers, and they are connected."""
    return any(layers_of(path.read_text()) is not None for path in (project / "envs").glob("*/env.hcl"))


def swapped(text, pairs):
    """All replacements at once, so that eu-west-1 and us-east-1 can change places."""
    pairs = {old: new for old, new in pairs.items() if new and old != new}
    return re.sub("|".join(map(re.escape, pairs)), lambda match: pairs[match.group(0)], text) if pairs else text


def environments(blueprint):
    return [name for name in LEVELS if (blueprint / "envs" / name / "env.hcl").is_file()]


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


def values_of(blueprint, name):
    """env.hcl of the level, with the name of the environment in place of the name of the level."""
    level = LEVEL[name]
    source = blueprint / "envs" / level / "env.hcl"
    if not source.is_file():
        raise ProjectError(f"{blueprint.name} has no values for {level}, the level of {name}")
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


def readme(blueprint, version, folders):
    """README of the blueprint, for these environments. Links into this repository become links to GitHub."""
    text = (blueprint / "README.md").read_text()
    listed = r"\[\w+\]\(envs/\w+/env\.hcl\)"
    if not has_places(blueprint):
        text = re.sub(rf"{listed}(?:,\s+{listed})*", ", ".join(f"[{name}](envs/{name}/env.hcl)" for name in folders), text)
        text = re.sub(r"\bcd envs/\w+/", f"cd envs/{folders[0]}/", text)

    def link(match):
        path, _, anchor = match.group(1).partition("#")
        target = (blueprint / path).resolve()
        if target.is_relative_to(blueprint):
            return match.group(0)
        kind = "tree" if target.is_dir() else "blob"
        reference = "main" if version == "<version>" else version
        address = f"{REPOSITORY}/{kind}/{reference}/{target.relative_to(BLUEPRINTS.parent)}"
        return f"]({address}{'#' + anchor if anchor else ''})"

    return re.sub(r"\]\((\.\.?/[^)\s]+)\)", link, text)


def places_of(blueprint, region, second_region, accounts):
    """(folder to env.hcl, what to replace everywhere) for a blueprint whose folders are places. accounts is the name of an account to its ID."""
    texts = {path.parent.name: path.read_text() for path in sorted((blueprint / "envs").glob("*/env.hcl"))}
    project = (blueprint / "project.hcl").read_text()
    old_home, old_second = value_of(project, "home_region"), value_of(project, "second_region")
    home, second = region or old_home, second_region or old_second
    if home == second:
        raise ProjectError(f"the second Region must be another one than {home}: give --second-region")
    old = {folder.removesuffix(f"-{old_second}"): value_of(text, "account_id") for folder, text in texts.items()}
    wrong = [f"{name}={account}" for name, account in accounts.items() if name not in old or not re.fullmatch(r"\d{12}", account)]
    if wrong:
        raise ProjectError(f"--accounts takes {', '.join(old)}, each with 12 digits. Got {', '.join(wrong)}")
    pairs = {old_home: home, old_second: second} | {old[name]: account for name, account in accounts.items()}
    return {swapped(folder, pairs): swapped(text, pairs) for folder, text in texts.items()}, pairs


def create(blueprint, target, envs=None, application=None, region=None, version="<version>", accounts=None, second_region=None):
    """Write the project and return the values that somebody must still set, by file.

    accounts is environment to account ID, or "*" to the ID of all.
    """
    blueprint, target, accounts = BLUEPRINTS / blueprint, Path(target), accounts or {}
    if not (blueprint / "project.hcl").is_file():
        raise ProjectError(f"no blueprint {blueprint.name!r}. There are: {', '.join(names())}")
    if target.exists() and any(target.iterdir()):
        raise ProjectError(f"{target} is not empty")
    if has_places(blueprint):
        if envs:
            raise ProjectError(f"{blueprint.name} has places and no environments, so it takes no --envs. Take a folder out of envs/ when you do not need it")
        values, pairs = places_of(blueprint, region, second_region, accounts)
        return write_project(blueprint, target, values, application, region, version, accounts, pairs)
    if second_region:
        raise ProjectError(f"{blueprint.name} has no second Region. For two of them write --envs prod@<Region>,prod@<Region>")
    # The folders of the blueprint account are accounts, and one is the normal case.
    found = places(envs or (["prod"] if blueprint.name == "account" else environments(blueprint)), region)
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
        values[folder] = in_place(values_of(blueprint, name), folder != name, own, state_region, account, "*" in accounts)
    first, home = next(iter(found.values()))
    # The invented outputs in layers/ are in the Region of the blueprint, and the check wants them in the one of the project.
    return write_project(blueprint, target, own_ranges(values), application, region, version, accounts, {value_of(values_of(blueprint, first), "region"): home})


def write_project(blueprint, target, values, application, region, version, accounts, pairs):
    """values is the folder in envs/ to its env.hcl, and pairs are Regions and accounts of the blueprint to those of the project."""
    placed = has_places(blueprint)
    target.mkdir(parents=True, exist_ok=True)
    for folder in ("stacks", "layers"):
        shutil.copytree(blueprint / folder, target / folder, ignore=shutil.ignore_patterns(".terra*"))
    # Code of functions and jobs, and the answers that the check needs for some layers.
    for folder in ("code", "tests"):
        if (blueprint / folder).is_dir():
            shutil.copytree(blueprint / folder, target / folder, ignore=shutil.ignore_patterns("__pycache__"))
    shutil.copy(blueprint / "project.hcl", target / "project.hcl")
    shutil.copy(BLUEPRINTS / "project/root.hcl", target / "root.hcl")
    shutil.copy(BLUEPRINTS / "project/gitignore", target / ".gitignore")
    for name in ("AGENTS.md", "CLAUDE.md"):
        shutil.copy(BLUEPRINTS / "project" / name, target / name)
    (target / "README.md").write_text(readme(blueprint, version, list(values)))
    for name, text in values.items():
        write_environment(target, name, text)

    project = target / "project.hcl"
    old_application = re.search(r'(?m)^  application\s*=\s*"([^"]+)"', project.read_text()).group(1)
    for path in sorted(target.rglob("*")):
        if path.suffix not in (".hcl", ".tf"):
            continue
        content = path.read_text().replace("?ref=<version>", f"?ref={version}")
        if path.parent.name in ("layers", "tests") or placed and path == project:
            content = swapped(content, pairs)
        if path.suffix == ".hcl" and application:
            content = re.sub(rf"\b{re.escape(old_application)}\b", application, content)
        path.write_text(content)
    # At last, because the name of a blueprint may have the old application in it: online-shop.
    project.write_text(re.sub(
        r'(?m)^(  application = .*)$', rf'\1\n  made_from   = {{ blueprint = "{blueprint.name}", release = "{version}" }}', project.read_text(), count=1
    ))

    return values_to_set(target, [project, *sorted((target / "envs").glob("*/env.hcl"))], application, region, accounts)


def write_environment(target, name, text):
    folder = target / "envs" / name
    folder.mkdir(parents=True)
    (folder / "env.hcl").write_text(text)
    layers = layers_of(text)
    for layer in sorted((target / "layers").glob("*.hcl")):
        if layers is not None and layer.stem not in layers:
            continue
        (folder / layer.stem).mkdir()
        shutil.copy(BLUEPRINTS / "project/layer.hcl", folder / layer.stem / "terragrunt.hcl")


def values_to_set(target, paths, application=None, region=None, accounts=None):
    """Values that somebody must look at, by file."""
    project, open_values = target / "project.hcl", {}
    for path in paths:
        for space, name, value in re.findall(r"(?m)^( +)(\w+)\s*=\s*(\S.*)$", path.read_text()):
            if name == "made_from":
                continue
            # Every value of project.hcl is a decision. In env.hcl most of them are good as they are.
            given = {"application": application, "region": region, "account_id": accounts}.get(name)
            # In us-east-1 one zone has no ARM containers, and its letter differs in every account.
            zones = name == "zones" and "us-east-1" in value
            own = name in OWN_VALUES or OWN_KINDS.search(name) and value not in ("{}", "null")
            if (zones or own or path == project and len(space) == 2) and not given:
                open_values.setdefault(path.relative_to(target).as_posix(), []).append(f"{name} = {value}")
    return open_values


def settings(text):
    """Path of each setting on a line of its own, such as database.copies, to (number of the line, value)."""
    found, blocks = {}, []
    for number, line in enumerate(text.splitlines()):
        if re.fullmatch(r"\s*\}", line):
            blocks = blocks[:-1]
        match = re.match(r"\s*(\w+)\s*=\s*(\S.*)$", line)
        if match and match.group(2) == "{":
            blocks.append(match.group(1))
        elif match:
            found[".".join([*blocks, match.group(1)])] = (number, match.group(2))
        elif line.rstrip().endswith("{"):
            blocks.append("")
    return {path.strip("."): value for path, value in found.items()}


def fields(value):
    """{ a = 1, b = "x" } on one line, as a dict. None for everything else."""
    match = re.fullmatch(r"\{\s*(.*?)\s*\}", value)
    parts = re.findall(r'(\w+)\s*=\s*("[^"]*"|\[[^\]]*\]|\{[^}]*\}|[^,{}\[\]"]+)(?:,\s*|$)', match.group(1)) if match else []
    return {key: item.strip() for key, item in parts} or None


def value_for(own, old, new):
    """Value for the new level: that of the blueprint where the blueprint has another one for this level, else that of the project."""
    if old == new:
        return own
    mine, before, after = fields(own), fields(old), fields(new)
    if mine and before and after:
        return "{ " + ", ".join(f"{key} = {after[key] if before.get(key) != after.get(key, before.get(key)) else item}" for key, item in mine.items()) + " }"
    return new


def like(text, source, name, old, new):
    """env.hcl for a new environment: the settings of an existing one, with the sizes of the blueprint for the new level.

    old and new are the settings of the blueprint for both levels. What is the same in both is no size, so the project's own value stays.
    """
    lines = text.splitlines()
    for path, (number, value) in settings(text).items():
        if path in old and path in new and path.rpartition(".")[2] not in OWN_VALUES:
            wanted = value_for(value, old[path][1], new[path][1])
            lines[number] = re.sub(r"(=\s*).*$", lambda match: match.group(1) + wanted, lines[number], count=1)
    return re.sub(rf"\b{source}\b", name, "\n".join(lines) + "\n")


def new_domain(domain, source, name):
    """shop.example.com of prod is uat-shop.example.com in uat, and dev-shop.example.com is shop.example.com in prod."""
    plain_name = domain.removeprefix(f"{source}-")
    return plain_name if name == "prod" else f"{name}-{plain_name}"


def add(target, envs, region=None, accounts=None):
    """Add environments to a project. Returns the values to look at, by file."""
    target, accounts = Path(target), accounts or {}
    project = target / "project.hcl"
    if not project.is_file():
        raise ProjectError(f"{target} has no project.hcl, so blueprints/new.py did not make it")
    if has_places(target):
        raise ProjectError(f"{target} has places. For one more copy a folder in envs/, change its env.hcl, and leave only the layers that it names in layers")
    origin = re.search(r'made_from\s*=\s*\{ blueprint = "([\w-]+)"', project.read_text())
    # What a person turns on after the first apply starts turned off.
    later = re.search(r"(?ms)^  second_step = \{\n(.*?)^  \}", project.read_text())
    switches = re.findall(r"(?m)^\s+(\w+)\s*=\s*true\s*$", later.group(1)) if later else []
    texts = {path.parent.name: path.read_text() for path in sorted((target / "envs").glob("*/env.hcl"))}
    known = {folder: value_of(text, "environment") for folder, text in texts.items()}
    made = {}
    for entry in envs:
        name, _, own = entry.partition("@")
        if name not in LEVEL:
            raise ProjectError(f"unknown environment {name}. Allowed: {', '.join(LEVEL)}")
        same = [folder for folder, there in known.items() if there == name]
        if same and not own:
            raise ProjectError(f"{name} is there already. For a second Region write {name}@<Region>")
        if own and own in [value_of(texts[folder], "region") for folder in same]:
            raise ProjectError(f"{name} is in {own} already")
        folder = f"{name}-{own}" if same else name
        # The nearest one: the same environment, then one of the same level, then the highest.
        order = sorted(texts, key=lambda item: (known[item] != name, LEVEL[known[item]] != LEVEL[name], -list(LEVEL).index(known[item]), item))
        source = order[0]
        text = texts[source]
        old, new = {}, {}
        if LEVEL[known[source]] != LEVEL[name] and origin and (BLUEPRINTS / origin.group(1)).is_dir():
            old, new = (
                settings(level_text.replace(value_of(level_text, "region"), value_of(text, "region")))
                for level_text in (values_of(BLUEPRINTS / origin.group(1), item) for item in (known[source], name))
            )
        account = accounts.get(name, accounts.get("*", value_of(text, "account_id")))
        # One bucket for the states of an account, in the Region of its first environment.
        states = [value_of(item, "state_region") for item in texts.values() if value_of(item, "account_id") == account]
        place = own or region or value_of(text, "region")
        domains = re.findall(r'(?m)^  (\w*domain(?:_name)?)\s*=\s*"([^"]+)"', text)
        text = like(text, known[source], name, old, new)
        for key, domain in domains:
            wanted = domain if same else new_domain(domain, known[source], name)
            # in_place gives a second Region its own domain_name, and the other domains need one too.
            wanted = re.sub(r"^([\w-]+)", rf"\g<1>-{place}", wanted) if same and key != "domain_name" else wanted
            text = re.sub(rf'(?m)^(  {key}\s*=\s*)"[^"]*"', rf'\g<1>"{wanted}"', text)
        for switch in switches:
            text = re.sub(rf"(?m)^(  {switch}\s*=\s*)true$", r"\g<1>false", text)
        text = in_place(text, bool(same), place, states[0] if states else place, account, False)
        texts[folder], known[folder] = text, name
        made[folder] = text
    texts = own_ranges(texts)
    for folder in made:
        write_environment(target, folder, texts[folder])
    readme_file = target / "README.md"
    if readme_file.is_file():
        listed = r"\[[\w-]+\]\(envs/[\w-]+/env\.hcl\)"
        more = "".join(f", [{folder}](envs/{folder}/env.hcl)" for folder in made)
        readme_file.write_text(re.sub(rf"({listed}(?:,\s+{listed})*)", lambda match: match.group(1) + more, readme_file.read_text(), count=1))
    left = values_to_set(target, [target / "envs" / folder / "env.hcl" for folder in made])
    # Settings that the project added itself: only a person knows if they fit.
    listed = settings(values_of(BLUEPRINTS / origin.group(1), "prod")) if origin and (BLUEPRINTS / origin.group(1)).is_dir() else {}
    for folder in made:
        name = f"envs/{folder}/env.hcl"
        shown = {line.partition(" = ")[0] for line in left.get(name, [])}
        for path, (_, value) in settings(texts[folder]).items():
            if listed and path not in listed and path.rpartition(".")[2] not in shown:
                left.setdefault(name, []).append(f"{path} = {value}  (your own setting)")
    return left


def value_of(text, name):
    match = re.search(rf'(?m)^  {name}\s*=\s*"([^"]*)"', text)
    return match.group(1) if match else None


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("blueprint", help=f"one of: {', '.join(names())}. Or add, for more environments of a project")
    parser.add_argument("target", help="new or empty folder for the project, or with add the project")
    parser.add_argument(
        "--application", help="name of this project, such as shop. No two projects may have the same: names and states start with it"
    )
    parser.add_argument("--region", help="AWS Region of all environments that name none, such as eu-west-1")
    parser.add_argument("--second-region", help="only for a blueprint with places: the other Region, such as us-east-1")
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
        if args.blueprint == "add":
            if not envs:
                raise ProjectError("add needs --envs, such as --envs uat")
            left = add(args.target, envs, args.region, accounts)
        else:
            left = create(args.blueprint, args.target, envs, args.application, args.region, args.version, accounts, args.second_region)
    except ProjectError as error:
        print(f"ERROR: {error}", file=sys.stderr)
        return 1
    print(f"The project is in {args.target}. Look at these values before you start:")
    for path, values in left.items():
        print(f"\n{path}")
        print("\n".join(f"  {value}" for value in values))
    if args.version == "<version>" and args.blueprint != "add":
        print("\nIn stacks/**/*.tf, <version> must become a release of terraform-modules, or use --version.")
    print("\nThen follow README.md in the project.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
