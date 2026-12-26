#!/usr/bin/env python3
"""Validate the patterns: every layer of every environment, wired by Terragrunt, without AWS.

patterns/new.py makes a project from the pattern, as a developer does. For each environment, Terragrunt
renders the inputs of a layer with its mock outputs. Terraform then applies the stack with these inputs
and the mock answers in tests/mocks. Nothing calls AWS.

A pattern with only a main.tf exists once, not for each environment. It is applied as it is.

All environments are in one account, and prod is in two Regions: no two of them may make a resource with the same name.

--project checks a project that patterns/new.py made, after you changed it, with the modules of this checkout. The application gets
another name of the same length, so names that are too long for AWS fail too:

    python3 tests/verify_patterns.py --project ../shop-infra
"""

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import verify_modules as verify

PATTERNS = verify.ROOT / "patterns"
sys.path.insert(0, PATTERNS.as_posix())
import new  # noqa: E402  patterns/new.py


# Security is the same in every environment, so a stack must not offer it as a choice.
SECURITY_SWITCH = re.compile(r"encrypt|tls|ssl|public_access|iam_login|waf|firewall|flow_log|versioning|insecure")


def hcl(value, indent=4):
    """JSON value as HCL."""
    if isinstance(value, dict):
        pad = " " * (indent + 2)
        lines = [f"{pad}{json.dumps(key)} = {hcl(item, indent + 2)}" for key, item in value.items()]
        return "{\n" + "\n".join(lines) + "\n" + " " * indent + "}" if lines else "{}"
    if isinstance(value, list):
        return "[" + ", ".join(hcl(item, indent) for item in value) + "]"
    text = json.dumps(value)
    return text.replace("${", "$${").replace("%{", "%%{") if isinstance(value, str) else text


def environments(pattern):
    return sorted(path.parent.name for path in (pattern / "envs").glob("*/env.hcl"))


def is_project(pattern):
    return (pattern / "project.hcl").is_file()


def static_checks(pattern):
    """What is only true for a pattern of this repository, and then the shape of its project."""
    rel = pattern.relative_to(verify.ROOT)
    errors = []
    if f"]({pattern.name}/README.md)" not in (pattern.parent / "README.md").read_text():
        errors.append(f"{rel.parent}/README.md: does not list {pattern.name}")
    if not (pattern / "README.md").is_file():
        errors.append(f"{rel}: README.md is missing")
    if not is_project(pattern):
        return errors
    # The environments of the pattern account are accounts: one for the lower environments, one for the higher.
    levels = ["dev", "prod"] if pattern.name == "account" else list(new.LEVELS)
    if environments(pattern) != sorted(levels):
        errors.append(f"{rel}/envs: has {environments(pattern)}, and must have {sorted(levels)}")
    return errors + shape_checks(pattern, rel)


def shape_checks(pattern, rel):
    """The environments must have the same shape: only values may differ."""
    errors = []
    keys = {}
    stacks = {path.name for path in (pattern / "stacks").iterdir() if path.is_dir()}
    layers = {path.stem for path in (pattern / "layers").glob("*.hcl")}
    if layers != stacks:
        errors.append(f"{rel}/layers: has {sorted(layers)}, and the stacks are {sorted(stacks)}")
    for name in environments(pattern):
        folder = pattern / "envs" / name
        text = (folder / "env.hcl").read_text()
        keys[name] = re.findall(r"(?m)^\s+(\w+)\s*=", text)
        # The second Region of an environment has its Region in the name of the folder, such as prod-us-east-1.
        region = re.search(r'(?m)^  region\s*=\s*"([^"]+)"', text)
        wanted = name.removesuffix(f"-{region.group(1)}") if region else name
        if not re.search(rf'(?m)^\s+environment\s*=\s*"{wanted}"$', text):
            errors.append(f"{rel}/envs/{name}/env.hcl: environment must be {wanted!r}")
    for name, found in keys.items():
        first = next(iter(keys))
        if found != keys[first]:
            errors.append(f"{rel}/envs/{name}/env.hcl: must have the same settings as {first}, in the same order")
    # Mock outputs hide a renamed output, so compare each wire with the stack that it comes from.
    for path in sorted((pattern / "layers").glob("*.hcl")):
        for layer, output in sorted(set(re.findall(r"dependency\.(\w+)\.outputs\.(\w+)", path.read_text()))):
            outputs = pattern / "stacks" / layer / "outputs.tf"
            if not outputs.is_file() or f'output "{output}"' not in outputs.read_text():
                errors.append(f"{rel}/{path.relative_to(pattern)}: the stack {layer} has no output {output!r}")
    for path in sorted((pattern / "stacks").glob("*/variables.tf")):
        for name in re.findall(r'(?m)^variable "(\w+)"', path.read_text()):
            if SECURITY_SWITCH.search(name):
                errors.append(f"{rel}/{path.relative_to(pattern)}: {name} makes security a choice of an environment")
    return errors


def render(project, environment, layer):
    result = subprocess.run(
        ["terragrunt", "render", "--json", "--no-dependency-outputs", "--log-disable"],
        cwd=project / "envs" / environment / layer, text=True, capture_output=True,
    )
    if result.returncode:
        raise AssertionError(f"terragrunt render failed in envs/{environment}/{layer}\n{result.stderr}")
    return json.loads(result.stdout)


def scan(directory):
    verify.run(["tflint", f"--config={verify.TFLINT_CONFIG}", "--format=compact"], directory)
    verify.run(
        ["trivy", "config", "--quiet", "--exit-code=1", "--skip-check-update", "--skip-dirs=**/.terraform", "."],
        directory,
    )


def single_checks(pattern, scratch):
    directory = scratch / "patterns" / pattern.name
    scan(directory)
    answers = verify.mock_answers(directory, scratch, (directory / "main.tf").read_text())
    extra = directory / "tests/main.auto.hcl"
    if extra.is_file():
        answers.append(extra.read_text())
    (directory / "pattern.tftest.hcl").write_text("\n".join([*answers, 'run "pattern" {\n  command = apply\n}\n']))
    verify.run(["terraform", "init", "-backend=false", "-input=false"], directory)
    verify.run(["terraform", "validate"], directory)
    verify.run(["terraform", "test"], directory)


def second_step(project):
    """Settings that a person turns on after the first apply, such as take_jobs: second_step in project.hcl."""
    match = re.search(r"(?ms)^  second_step = \{\n(.*?)^  \}", (project / "project.hcl").read_text())
    return dict(re.findall(r"(?m)^\s+(\w+)\s*=\s*(\S+)\s*$", match.group(1))) if match else {}


# Attributes that AWS wants to be unique in a Region of an account. Global types share one list for all Regions.
NAMES = ("name", "bucket", "function_name", "cluster_identifier", "identifier", "rule_name", "domain")
GLOBAL_TYPES = re.compile(r"^aws_(iam_|cloudfront_|globalaccelerator_|route53_record$)")
# A security group has its name only in its own VPC, and these repeat the name of their parent.
NOT_UNIQUE = re.compile(r"^aws_(security_group|route53_zone|iam_role_polic\w+|\w+_policy|s3_bucket_\w+|cloudwatch_log_\w+_filter)$")


# The application of the projects that the gate makes. A name with it comes from the code and not from a mock answer.
APPLICATION = "gate"


MOCK_HINT = """
All answers of AWS are invented here, and every lookup of one kind gets the same one. Does an error speak of something that is
right in your code? Then never weaken the project. Give the right answer in tests/<layer>.auto.hcl of the project:

    override_data {
      target = module.<name>.data.<type>.<name>["<key>"]
      values = { <attribute> = "<value>" }
    }"""


def stand_in(application):
    """A name for the check as long as the real one, so that names which are too long for AWS fail here too."""
    return (APPLICATION + "x" * len(application))[: max(len(application), len(APPLICATION))]


def names_in(state, application=APPLICATION):
    """(type, name) of each resource with the application in its name. Others live inside a parent, such as a stage."""
    found = {
        (resource["type"], str(resource["values"][key]))
        for resource in state.get("resources", []) if resource["mode"] == "managed" and not NOT_UNIQUE.match(resource["type"])
        for key in NAMES if application in str(resource["values"].get(key))
    }
    for child in state.get("child_modules", []):
        found |= names_in(child, application)
    return found


def collisions(places):
    """Names that two environments of one account would both take. places: environment to (account, Region, names)."""
    taken, found = {}, []
    for environment, (account, region, names) in places.items():
        for kind, name in sorted(names):
            place = (account, "every Region" if GLOBAL_TYPES.match(kind) else region, kind, name)
            other = taken.setdefault(place, environment)
            if other != environment:
                found.append(f"{other} and {environment} both make {kind} {name!r} in {place[1]} of {account}")
    return found


def hard_case(pattern):
    """Everything at once: all environments in one account, and prod in two Regions. The pattern account has two accounts."""
    home = re.search(r'(?m)^  region\s*=\s*"([^"]+)"', (pattern / "envs/prod/env.hcl").read_text()).group(1)
    envs = [name for name in environments(pattern) if name != "prod"] + [f"prod@{home}", "prod@us-east-1"]
    return envs, {"dev": "444455556666", "prod": "111122223333"} if pattern.name == "account" else {"*": "111122223333"}


def test_states(directory):
    """Run the tests, and return the state after each run by its name."""
    result = subprocess.run(["terraform", "test", "-json", "-verbose"], cwd=directory, text=True, capture_output=True)
    if result.returncode:
        # The same again, for a message that people can read.
        verify.run(["terraform", "test"], directory)
        raise AssertionError(f"terraform test failed in {directory}\n{result.stderr}")
    states = {}
    for line in result.stdout.splitlines():
        event = json.loads(line)
        if event.get("type") == "test_state":
            states[event["@testrun"]] = event["test_state"].get("root_module") or event["test_state"].get("values", {}).get("root_module", {})
    return states


def stack_checks(pattern, scratch, layer):
    project = scratch / "patterns" / pattern.name
    stack = project / "stacks" / layer
    groups, homes, texts = {}, {}, {}
    for name in environments(project):
        config = render(project, name, layer)
        providers = config["generate"]["providers"]["contents"]
        home = tuple(re.search(rf'{key}\s*=\s*\[?"([^"]+)"', providers).group(1) for key in ("allowed_account_ids", "region"))
        homes[name] = home
        # The mock outputs of the layers before are all in one place. Move them to the place of this environment.
        first = next(iter(homes.values()))
        moved = json.dumps(config["inputs"]).replace(first[1], home[1]).replace(verify.MOCKS_ACCOUNT, home[0])
        config["inputs"] = json.loads(moved)
        for key, value in config["inputs"].items():
            if isinstance(value, str):
                texts.setdefault(key, []).append(json.dumps(value))
        values = "\n".join(f"    {key} = {hcl(value)}" for key, value in config["inputs"].items())
        later = {key: value for key, value in second_step(project).items() if key in config["inputs"]}
        steps = {name: values}
        if later:
            kept = {key: hcl(value) for key, value in config["inputs"].items()} | later
            steps[f"{name}_second_step"] = "\n".join(f"    {key} = {value}" for key, value in kept.items())
        groups.setdefault(home, (providers, []))[1].extend(
            f'run "{step}" {{\n  command = apply\n  state_key = "{name}"\n\n  variables {{\n{text}\n  }}\n}}\n'
            for step, text in steps.items()
        )
    # The answers need the values of all environments, such as the names of their certificates.
    known = "\n".join(f'variable "{key}" {{\n  default = {" ".join(found)}\n}}\n' for key, found in texts.items())
    extra = pattern / "tests" / f"{layer}.auto.hcl"
    scan(stack)
    # Each account and Region answers for itself, so it has a test file of its own.
    for (account, region), (providers, runs) in groups.items():
        text = f'{providers}\n{known}\n{(stack / "main.tf").read_text()}'
        answers = verify.mock_answers(stack, scratch, text, account)
        if extra.is_file():
            answers.append(extra.read_text())
        (stack / "providers.tf").write_text(providers)
        (stack / f"{account}-{region}.tftest.hcl").write_text("\n".join([*answers, *runs]))
    verify.run(["terraform", "init", "-backend=false", "-input=false"], stack)
    verify.run(["terraform", "validate"], stack)
    states = test_states(stack)
    return {name: (*home, names_in(states.get(name, {}))) for name, home in homes.items()}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--pattern", action="append", default=[], help="name; repeatable. Default: all")
    parser.add_argument("--project", help="folder of a project that patterns/new.py made")
    parser.add_argument("--static-only", action="store_true", help="no tools")
    args = parser.parse_args()
    # project/ has the files that every project gets from patterns/new.py.
    found = [p for p in sorted(PATTERNS.iterdir()) if p.is_dir() and p.name not in ("project", "__pycache__")]
    patterns = [p for p in found if not args.pattern or p.name in args.pattern]
    failures = [f"no pattern {name!r}" for name in args.pattern if name not in [p.name for p in found]]
    if args.project:
        patterns = [Path(args.project).resolve()]
        if not is_project(patterns[0]) or not environments(patterns[0]):
            print(f"ERROR: {args.project} has no project.hcl and envs/*/env.hcl", file=sys.stderr)
            return 1
    failures += shape_checks(patterns[0], patterns[0].name) if args.project else [error for pattern in patterns for error in static_checks(pattern)]
    if not args.static_only and not failures:
        missing = [tool for tool in ("terraform", "terragrunt", "tflint", "trivy") if not shutil.which(tool)]
        if missing:
            failures.append(f"not installed: {', '.join(missing)}")
        else:
            with tempfile.TemporaryDirectory() as directory:
                scratch = Path(directory).resolve()
                verify.scratch_copy(scratch)
                for pattern in patterns:
                    target = scratch / "patterns" / pattern.name
                    if args.project:
                        shutil.copytree(pattern, target, ignore=shutil.ignore_patterns(".terra*", ".git"))
                        # Mock answers have names of a shop. With its own name the project cannot look like them.
                        text = (target / "project.hcl").read_text()
                        (target / "project.hcl").write_text(
                            re.sub(r'(?m)^(  application\s*=\s*)"([^"]+)"', lambda found: f'{found[1]}"{stand_in(found[2])}"', text)
                        )
                    elif is_project(pattern):
                        envs, accounts = hard_case(pattern)
                        new.create(pattern.name, target, envs, APPLICATION, accounts=accounts)
                    else:
                        shutil.copytree(pattern, target, ignore=shutil.ignore_patterns(".terra*"))
                for tf in (scratch / "patterns").rglob("*.tf"):
                    tf.write_text(verify.localise_sources(tf.read_text(), scratch, tf.parent))
                verify.prepare_tools(scratch)

                def check(job):
                    pattern, layer = job
                    try:
                        if not layer:
                            single_checks(pattern, scratch)
                            return []
                        return [f"{pattern.name}/{layer}: {found}" for found in collisions(stack_checks(pattern, scratch, layer))]
                    except AssertionError as exc:
                        return [f"{pattern.name}/{layer or 'main.tf'}: {exc}"]

                jobs = [(p, None) for p in patterns if not is_project(p)]
                jobs += [
                    (p, layer.name) for p in patterns if is_project(p)
                    for layer in sorted((p / "stacks").iterdir()) if layer.is_dir()
                ]
                for pattern in patterns:
                    try:
                        verify.run(["terraform", "fmt", "-check", "-recursive", "."], scratch / "patterns" / pattern.name)
                        verify.run(["terragrunt", "hcl", "fmt", "--check", "--log-disable"], scratch / "patterns" / pattern.name)
                    except AssertionError as exc:
                        failures.append(str(exc))
                with ThreadPoolExecutor(6) as pool:
                    failures.extend(item for found in pool.map(check, jobs) for item in found)
    if failures:
        print("\n".join(f"ERROR: {item}" for item in failures), file=sys.stderr)
        if args.project:
            print(MOCK_HINT, file=sys.stderr)
        return 1
    print(f"Validated {len(patterns)} {'project' if args.project else 'patterns'}: " + ", ".join(f"{p.name} ({', '.join(environments(p)) or 'once'})" for p in patterns))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
