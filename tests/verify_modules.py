#!/usr/bin/env python3
"""Offline contract and Terraform validation for every reusable module."""

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MODULES = ROOT / "modules"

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
        if any(message in output for message in allowed_errors):
            print(
                f"SKIP: {' '.join(command)} in {cwd.relative_to(ROOT)}: "
                "requires a compatible provider runtime or consumer provider aliases"
            )
            return False
        raise AssertionError(
            f"{' '.join(command)} failed in {cwd.relative_to(ROOT)}\n"
            f"{output}"
        )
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
    """AWS service modules must take their KMS key as a required, non-null input."""
    rel = module.relative_to(ROOT)
    # Only rebuilt modules (those with examples/) are held to the rule; old ones wait for rebuild.
    if rel.parts[:2] != ("modules", "aws") or not (module / "examples").is_dir():
        return []
    errors = []
    for path in sorted(module.glob("*.tf")):
        text = uncommented(path.read_text())
        for name in KMS_KEY_VARIABLES:
            for body in variable_blocks(text, name):
                if re.search(r"(?m)^[ \t]*default[ \t]*=", body):
                    errors.append(
                        f"{path.relative_to(ROOT)}: variable {name!r} must not set a default"
                    )
                if not re.search(r"\bnullable[ \t]*=[ \t]*false\b", body):
                    errors.append(
                        f"{path.relative_to(ROOT)}: variable {name!r} must set nullable = false"
                    )
    return errors


def localise_sources(text, scratch):
    """Point public Git sources at the scratch copy of the same module path."""
    return PUBLIC_SOURCE.sub(lambda m: f"{scratch.as_posix()}/{m.group('path')}", text)


def validate_examples(module):
    """fmt and validate each example in a scratch copy; the working tree is never touched."""
    examples = example_directories(module)
    if not examples:
        return
    with tempfile.TemporaryDirectory() as scratch_dir:
        scratch = Path(scratch_dir)
        shutil.copytree(
            MODULES,
            scratch / "modules",
            ignore=shutil.ignore_patterns(".terraform", ".terraform.lock.hcl"),
        )
        for example in examples:
            target = scratch / example.relative_to(ROOT)
            for tf in target.glob("*.tf"):
                tf.write_text(localise_sources(tf.read_text(), scratch))
            run(["terraform", "fmt", "-check", "-recursive", "."], target)
            run(["terraform", "init", "-backend=false", "-input=false"], target)
            run(
                ["terraform", "validate"],
                target,
                allowed_errors=(
                    "Failed to load plugin schemas",
                    "Provider configuration not present",
                ),
            )


def documentation_checks():
    errors = []
    relative_source = re.compile(r'source\s*=\s*"\.\.?/')
    for document in ROOT.rglob("*.md"):
        if relative_source.search(document.read_text()):
            errors.append(
                f"{document.relative_to(ROOT)}: documentation must not use a local source"
            )
    return errors


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--static-only", action="store_true")
    args = parser.parse_args()
    failures = []
    discovered = modules()
    if not discovered:
        failures.append("no Terraform modules discovered")
    failures.extend(documentation_checks())
    for module in discovered:
        failures.extend(contract_checks(module))
        failures.extend(standard_checks(module))
        failures.extend(kms_key_checks(module))
        if args.static_only:
            continue
        try:
            run(["terraform", "fmt", "-check", "-recursive", "."], module)
            run(["terraform", "init", "-backend=false", "-input=false"], module)
            run(
                ["terraform", "validate"],
                module,
                allowed_errors=(
                    "Failed to load plugin schemas",
                    "Provider configuration not present",
                ),
            )
            if any(module.rglob("*.tftest.hcl")):
                run(["terraform", "test"], module)
            validate_examples(module)
        except (AssertionError, FileNotFoundError) as exc:
            failures.append(str(exc))
    if failures:
        print("\n".join(f"ERROR: {item}" for item in failures), file=sys.stderr)
        return 1
    print(f"Validated {len(discovered)} Terraform modules")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
