#!/usr/bin/env python3
"""Offline contract and Terraform validation for every reusable module."""

import argparse
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MODULES = ROOT / "modules"
TFLINT_CONFIG = ROOT / ".tflint.hcl"
TOOLS = ("terraform", "tflint", "trivy", "terraform-docs")

# Per provider family under modules/: the provider its modules require, the
# governance variables they declare, and the token their governance local
# carries - resource tags on AWS, the label OneUptime attaches to everything.
FAMILIES = {
    "aws": ("hashicorp/aws", ("application", "environment"), "tags"),
    "oneuptime": ("oneuptime/oneuptime", ("application",), "oneuptime_label"),
}

# Lowest Terraform minor a module may declare. AWS modules track the latest
# release (module standard, file 06); 1.9 lets one input validate another.
MINIMUM_TERRAFORM = {"aws": (1, 17), "oneuptime": (1, 9)}


README_HEADINGS = (
    "### Architecture & Managed Resources",
    "### Security & Compliance Guardrails",
    "## Requirements & Providers",
    "## Usage Examples",
    "### Minimal Working Example",
    "### Complete Production Example",
    "## Inputs Specification",
    "## Outputs Specification",
)
REQUIRED_EXAMPLES = ("minimal", "complete")
PUBLIC_SOURCE = re.compile(
    r"git::https://github\.com/grootan-devops/terraform-modules\.git//"
    r"(?P<path>modules/[^?\"]+)\?ref=[^\"&]+(?:&[^\"]*)?"
)


def modules():
    # An examples/ folder is not a module; its parent module owns the checks.
    return sorted(
        {
            p.parent
            for p in MODULES.rglob("*.tf")
            if p.name != ".terraform" and "examples" not in p.relative_to(MODULES).parts
        }
    )


def example_directories(module):
    base = module / "examples"
    if not base.is_dir():
        return []
    return sorted(d for d in base.iterdir() if d.is_dir() and any(d.glob("*.tf")))


def run(command, cwd, allowed_errors=()):
    result = subprocess.run(command, cwd=cwd, text=True, capture_output=True)
    if result.returncode:
        output = result.stdout + result.stderr
        # cwd is in the scratch copy; report the path a developer knows.
        place = cwd.as_posix()
        place = place[place.index("/modules/") + 1:] if "/modules/" in place else place
        if any(message in output for message in allowed_errors):
            print(
                f"SKIP: {' '.join(command)} in {place}: "
                "requires a compatible provider runtime or consumer provider aliases"
            )
            return False
        raise AssertionError(f"{' '.join(command)} failed in {place}\n{output}")
    return True


def source(module):
    return "\n".join(p.read_text() for p in sorted(module.glob("*.tf")))


def contract_checks(module):
    text = source(module)
    rel = module.relative_to(ROOT)
    if rel.parts[1] not in FAMILIES:
        return [f"{rel}: provider family {rel.parts[1]!r} has no contract in FAMILIES"]
    provider, variables, governance = FAMILIES[rel.parts[1]]
    # A module inside another module's directory is wired by that parent,
    # which owns the governance inputs and the published examples.
    nested = any(
        any(ROOT.joinpath(*rel.parts[:depth]).glob("*.tf")) for depth in range(2, len(rel.parts))
    )
    errors = []
    match = re.search(r'required_version\s*=\s*">=\s*([0-9]+)\.([0-9]+)', text)
    major, minor = MINIMUM_TERRAFORM[rel.parts[1]]
    if not match or tuple(map(int, match.groups())) < (major, minor):
        errors.append(f"{rel}: Terraform >= {major}.{minor}.0 contract is missing")
    declares_objects = re.search(r'(?m)^[ \t]*(?:resource|data)[ \t]+"', text)
    if declares_objects and not re.search(rf'source\s*=\s*"{re.escape(provider)}"', text):
        errors.append(f"{rel}: {provider} provider contract is missing")
    if not nested:
        for name in variables:
            if not re.search(rf'variable\s+"{name}"', text):
                errors.append(f"{rel}: required governance variable {name!r} is missing")
        if "locals" not in text or governance not in text:
            errors.append(f"{rel}: local naming/{governance} governance contract is missing")
    for kind, name in re.findall(
        r'(?m)^[ \t]*data[ \t]+"([^"]+)"[ \t]+"([^"]+)"[ \t]*\{', text
    ):
        if not re.search(rf'\bdata\.{re.escape(kind)}\.{re.escape(name)}\b', text):
            errors.append(f"{rel}: unused data source data.{kind}.{name}")
    readme = module / "README.md"
    if not readme.exists():
        errors.append(f"{rel}: README.md is missing")
    elif not nested:
        stable_tag = r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)"
        expected_source = re.compile(
            r"git::https://github\.com/grootan-devops/terraform-modules\.git//"
            rf"{re.escape(rel.as_posix())}\?ref=(?:{stable_tag}|<version>)(?=\"|&)"
        )
        if not expected_source.search(readme.read_text()):
            errors.append(
                f"{rel}: examples must use the public Git source pinned to a stable SemVer tag "
                "or the <version> placeholder"
            )
    if not any((module / "tests").glob("*.tftest.hcl")):
        errors.append(f"{rel}: tests/*.tftest.hcl is missing")
    return errors


def uncommented(text):
    return "\n".join(
        line for line in text.splitlines() if not line.lstrip().startswith(("#", "//"))
    )


def standard_checks(module):
    """Static checks for rebuilt modules; a module without examples/ is an old one."""
    if not (module / "examples").is_dir():
        return []
    rel = module.relative_to(ROOT)
    text = uncommented(source(module))
    errors = []
    for name in REQUIRED_EXAMPLES:
        if not any((module / "examples" / name).glob("*.tf")):
            errors.append(f"{rel}: examples/{name} is missing or has no Terraform files")
    for name in ("application", "environment", "name"):
        if not re.search(rf'variable\s+"{name}"', text):
            errors.append(f"{rel}: required variable {name!r} is missing")
    forbidden = (
        (r'(?m)^[ \t]*variable[ \t]+"region"', 'variable "region" is forbidden'),
        (r'(?m)^[ \t]*variable[ \t]+"create"', 'top-level create variable is forbidden'),
        (r'(?m)^[ \t]*provider[ \t]+"', "provider block is forbidden in a module"),
        (r"(?m)^[ \t]*moved[ \t]*\{", "moved block is forbidden"),
        (r"(?m)^[ \t]*removed[ \t]*\{", "removed block is forbidden"),
        (r"\bis_prod\b", "is_prod is forbidden"),
    )
    for pattern, message in forbidden:
        if re.search(pattern, text):
            errors.append(f"{rel}: {message}")
    readme = module / "README.md"
    if readme.exists():
        content = readme.read_text()
        position = 0
        for heading in README_HEADINGS:
            found = re.compile(rf"(?m)^{re.escape(heading)}[ \t]*$").search(content, position)
            if not found:
                errors.append(
                    f"{rel}: README.md section {heading!r} is missing or out of order (file 11)"
                )
            else:
                position = found.end()
    return errors


KMS_KEY_VARIABLES = ("kms_key_arn", "kms_key_id")


def variable_blocks(text, name):
    """Yield the body of each `variable "<name>"` block in uncommented text."""
    for start in re.finditer(rf'(?m)^[ \t]*variable[ \t]+"{re.escape(name)}"[ \t]*\{{', text):
        depth = 0
        for index in range(start.end() - 1, len(text)):
            if text[index] == "{":
                depth += 1
            elif text[index] == "}":
                depth -= 1
                if depth == 0:
                    yield text[start.end():index]
                    break


def kms_key_checks(module):
    """The KMS key must be required, or optional behind an explicit encryption choice (file 03)."""
    rel = module.relative_to(ROOT)
    # Only rebuilt modules (those with examples/) are held to the rule; old ones wait for rebuild.
    if rel.parts[:2] != ("modules", "aws") or not (module / "examples").is_dir():
        return []
    text = uncommented(source(module))
    choice = any(
        re.search(r'(?m)^[ \t]*default[ \t]*=[ \t]*"customer_key"', body)
        for body in variable_blocks(text, "encryption")
    )
    errors = []
    for name in KMS_KEY_VARIABLES:
        for body in variable_blocks(text, name):
            optional = re.search(r"(?m)^[ \t]*default[ \t]*=[ \t]*(.+)", body)
            if optional:
                if optional.group(1).strip() != "null" or not choice or "var.encryption" not in body:
                    errors.append(
                        f"{rel}: variable {name!r} may default to null only with an encryption variable "
                        'that defaults to "customer_key" and a validation that links the two'
                    )
            elif not re.search(r"\bnullable[ \t]*=[ \t]*false\b", body):
                errors.append(f"{rel}: required variable {name!r} must set nullable = false")
    return errors


def readme_names(readme, heading):
    """Map each name in the table under a README heading to its cells."""
    section = re.search(rf"(?ms)^{re.escape(heading)}[ \t]*$(.*?)(?=^## |\Z)", readme)
    rows = {}
    for line in section.group(1).splitlines() if section else ():
        # A pipe inside a cell is written \\|.
        cells = [cell.strip() for cell in re.split(r"(?<!\\)\|", line.strip())[1:-1]]
        name = re.fullmatch(r"\**`([A-Za-z0-9_-]+)`\**", cells[0]) if cells else None
        if name:
            rows[name.group(1)] = cells
    return rows


def readme_table_checks(module, docs):
    """Compare the README tables with the inputs and outputs terraform-docs reads from the code."""
    rel = module.relative_to(ROOT)
    readme = module / "README.md"
    # As in standard_checks: a module without examples/ is an old one.
    if not readme.exists() or not (module / "examples").is_dir():
        return []
    content = readme.read_text()
    errors = []
    for kind, heading in (("inputs", "## Inputs Specification"), ("outputs", "## Outputs Specification")):
        rows = readme_names(content, heading)
        declared = {item["name"]: item for item in docs.get(kind) or []}
        for name in sorted(declared.keys() - rows.keys()):
            errors.append(f"{rel}: README.md does not list {kind[:-1]} {name!r}")
        for name in sorted(rows.keys() - declared.keys()):
            errors.append(f"{rel}: README.md lists {kind[:-1]} {name!r}, which the module does not have")
        if kind == "inputs":
            for name in sorted(declared.keys() & rows.keys()):
                required = rows[name][-1].strip("*` ").lower() == "yes"
                if required != declared[name]["required"]:
                    errors.append(f"{rel}: README.md is wrong about whether input {name!r} is required")
    return errors


def localise_sources(text, scratch, directory):
    """Point public Git sources at the same module in the scratch copy.

    The path is relative: Terraform copies an absolute one as a package, which breaks modules that
    use a sibling through ../.
    """
    return PUBLIC_SOURCE.sub(
        lambda m: Path(os.path.relpath(scratch / m.group("path"), directory)).as_posix(), text
    )


def scratch_copy(scratch):
    """Copy modules/ so that no command writes to the working tree."""
    shutil.copytree(
        MODULES,
        scratch / "modules",
        ignore=shutil.ignore_patterns(".terraform", ".terraform.lock.hcl"),
    )
    for tf in (scratch / "modules").rglob("examples/*/*.tf"):
        tf.write_text(localise_sources(tf.read_text(), scratch, tf.parent))


# The last message: network/route53/zone gets its us-east-1 provider from the caller, and validate checks it alone.
VALIDATE_SKIPS = (
    "Failed to load plugin schemas",
    "Provider configuration not present",
    'missing provider provider["registry.terraform.io/hashicorp/aws"].us_east_1',
)


def tool_steps(module, scratch):
    """Yield each tool check of one module as a callable that raises or returns findings."""
    target = scratch / module.relative_to(ROOT)
    examples = [scratch / example.relative_to(ROOT) for example in example_directories(module)]

    def docs():
        result = subprocess.run(
            ["terraform-docs", "json", "."], cwd=target, text=True, capture_output=True
        )
        if result.returncode:
            raise AssertionError(f"terraform-docs failed in {module.relative_to(ROOT)}\n{result.stderr}")
        return readme_table_checks(module, json.loads(result.stdout))

    def terraform(directory):
        run(["terraform", "init", "-backend=false", "-input=false"], directory)
        run(["terraform", "validate"], directory, allowed_errors=VALIDATE_SKIPS)

    def unit():
        terraform(target)
        if any((target / "tests").glob("*.tftest.hcl")):
            run(["terraform", "test"], target)

    yield lambda: run(["terraform", "fmt", "-check", "-recursive", "."], target)
    for directory in (target, *examples):
        yield lambda directory=directory: run(
            ["tflint", f"--config={TFLINT_CONFIG}", "--format=compact"], directory
        )
    yield lambda: run(
        ["trivy", "config", "--quiet", "--exit-code=1", "--skip-check-update",
         "--skip-dirs=**/.terraform", "."],
        target,
    )
    yield docs
    yield unit
    for example in examples:
        yield lambda example=example: terraform(example)


def tool_checks(module, scratch):
    """Run every step, so one failure does not hide the next."""
    failures = []
    for step in tool_steps(module, scratch):
        try:
            findings = step()
        except (AssertionError, FileNotFoundError) as exc:
            failures.append(str(exc))
        else:
            if isinstance(findings, list):
                failures.extend(findings)
    return failures


def prepare_tools(scratch):
    """Download the providers, tflint rules and trivy checks once, before modules run in parallel."""
    run(["tflint", "--init", f"--config={TFLINT_CONFIG}"], scratch)
    empty = scratch / "empty"
    empty.mkdir()
    run(["trivy", "config", "--quiet", "."], empty)
    if "TF_CLI_CONFIG_FILE" in os.environ:
        return
    providers = scratch / "providers"
    providers.mkdir()
    sources = sorted(provider for provider, _, _ in FAMILIES.values())
    required = "\n".join(f'    p{i} = {{ source = "{name}" }}' for i, name in enumerate(sources))
    (providers / "versions.tf").write_text(
        f"terraform {{\n  required_providers {{\n{required}\n  }}\n}}\n"
    )
    run(["terraform", "init", "-backend=false", "-input=false"], providers)
    mirror = (providers / ".terraform/providers").as_posix()
    names = json.dumps([f"registry.terraform.io/{name}" for name in sources])
    config = scratch / "terraform.rc"
    config.write_text(
        "provider_installation {\n"
        f'  filesystem_mirror {{\n    path    = "{mirror}"\n    include = {names}\n  }}\n'
        f"  direct {{\n    exclude = {names}\n  }}\n}}\n"
    )
    os.environ["TF_CLI_CONFIG_FILE"] = config.as_posix()


def documentation_checks(directories=None):
    """Check the Markdown below the given directories; the whole repository by default."""
    errors = []
    relative_source = re.compile(r'source\s*=\s*"\.\.?/')
    documents = {d for directory in directories or [ROOT] for d in directory.rglob("*.md")}
    for document in sorted(documents):
        # Agent skills are general guides, not documentation of these modules.
        if document.is_relative_to(ROOT / ".claude/skills"):
            continue
        if relative_source.search(document.read_text()):
            errors.append(
                f"{document.relative_to(ROOT)}: documentation must not use a local source"
            )
    return errors


def select(discovered, paths):
    """Keep the modules at or below the given paths; every module when there are none."""
    if not paths:
        return discovered
    wanted = [(ROOT / path).resolve() for path in paths]
    return [m for m in discovered if any(m == w or w in m.parents for w in wanted)]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--static-only", action="store_true", help="contract checks only, no tools")
    parser.add_argument("--module", action="append", default=[], help="module path; repeatable")
    parser.add_argument("--jobs", type=int, default=4, help="modules to check at the same time")
    args = parser.parse_args()
    failures = []
    discovered = select(modules(), args.module)
    if not discovered:
        failures.append("no Terraform modules discovered")
    failures.extend(documentation_checks(discovered if args.module else None))
    for module in discovered:
        failures.extend(contract_checks(module))
        failures.extend(standard_checks(module))
        failures.extend(kms_key_checks(module))
    if discovered and not args.static_only:
        missing = [tool for tool in TOOLS if not shutil.which(tool)]
        if missing:
            failures.append(f"not installed: {', '.join(missing)}")
        else:
            with tempfile.TemporaryDirectory() as directory:
                scratch = Path(directory).resolve()
                try:
                    scratch_copy(scratch)
                    prepare_tools(scratch)
                    with ThreadPoolExecutor(args.jobs) as pool:
                        for found in pool.map(lambda m: tool_checks(m, scratch), discovered):
                            failures.extend(found)
                except AssertionError as exc:
                    failures.append(str(exc))
    if failures:
        print("\n".join(f"ERROR: {item}" for item in failures), file=sys.stderr)
        return 1
    print(f"Validated {len(discovered)} Terraform modules")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
