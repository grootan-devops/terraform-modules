"""Find provider arguments that a module neither uses nor explains, and inputs that its example does not show.

Each argument of each resource is in the code of the module, in its README, or in docs/arguments.md. So nobody has to
guess if an argument was forgotten, and a new version of the provider shows what is new.

    python3 -B tests/arguments.py [module path ...]     needs terraform, never calls AWS
"""

import json
import re
import subprocess
import sys
import tempfile
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODULES = ROOT / "modules/aws"
SHARED = ROOT / "docs/arguments.md"
COMMENT = re.compile(r"(?m)^\s*#.*$")
# The providers and their arguments are large, so a computer keeps them for the next time.
CACHE = Path.home() / ".cache/terraform-modules-gate"


@lru_cache(maxsize=1)
def schema():
    """The resources of the newest provider that the modules allow."""
    with tempfile.TemporaryDirectory() as folder:
        Path(folder, "main.tf").write_text((MODULES / "security/kms/versions.tf").read_text())

        def terraform(*command):
            done = subprocess.run(["terraform", *command], cwd=folder, text=True, capture_output=True)
            if done.returncode:
                raise AssertionError(f"terraform {command[0]} failed\n{done.stderr}")
            return done.stdout

        terraform("init", "-backend=false", "-input=false")
        version = re.search(r'(?m)^  version\s*=\s*"([^"]+)"', Path(folder, ".terraform.lock.hcl").read_text()).group(1)
        known = CACHE / f"aws-{version}.json"
        if known.is_file():
            return json.loads(known.read_text())
        found = json.loads(terraform("providers", "schema", "-json"))["provider_schemas"]["registry.terraform.io/hashicorp/aws"]["resource_schemas"]
    CACHE.mkdir(parents=True, exist_ok=True)
    # Another gate may read at the same time: it sees the whole file or none.
    with tempfile.NamedTemporaryFile("w", dir=CACHE, delete=False) as file:
        json.dump(found, file)
    Path(file.name).replace(known)
    return found


@lru_cache(maxsize=1)
def shared():
    """(arguments left out everywhere, helper resource to the module that has all arguments)"""
    everywhere, _, helpers = SHARED.read_text().partition("## Helpers")
    return (
        set(re.findall(r"(?m)^\| `(\w+)` \|", everywhere)),
        dict(re.findall(r"(?m)^\| `(aws_\w+)` \| `([\w/-]+)` \|", helpers)),
    )


def resources(code):
    """Resource type to the text of all its blocks."""
    found = {}
    for kind, body in re.findall(r'(?ms)^resource "(aws_\w+)" "\w+" \{\n(.*?)^\}', COMMENT.sub("", code)):
        found[kind] = found.get(kind, "") + body
    return found


def named(word, text):
    return re.search(rf"\b{word}\b", text) is not None


def arguments(block, body, above=()):
    """Arguments of a block, and of the blocks in it that the module uses."""
    for name, about in block.get("attributes", {}).items():
        if (about.get("optional") or about.get("required")) and not about.get("deprecated") and name != "id":
            yield name
    for name, about in block.get("block_types", {}).items():
        if about["block"].get("deprecated"):
            continue
        yield name
        # Rules of WAF contain themselves.
        if name not in above and len(above) < 5 and named(name, body):
            yield from arguments(about["block"], body, (*above, name))


def missing(module, resource_schemas=None):
    """Sorted "<resource> <argument>" of one module that nobody explains."""
    path = module.relative_to(MODULES).as_posix()
    everywhere, helpers = shared()
    code = "\n".join(file.read_text() for file in sorted(module.glob("*.tf")))
    readme = (module / "README.md").read_text()
    found = set()
    for kind, body in resources(code).items():
        if helpers.get(kind, path) != path:
            continue
        for name in arguments((resource_schemas or schema())[kind]["block"], body):
            if name not in everywhere and not named(name, body) and not named(name, readme):
                found.add(f"{kind} {name}")
    return sorted(found)


def unshown(module):
    """Inputs of a module that no call in its example has."""
    example = module / "examples/main.tf"
    inputs = set(re.findall(r'(?m)^variable "(\w+)"', "\n".join(file.read_text() for file in module.glob("*.tf"))))
    path, shown = module.relative_to(MODULES).as_posix(), {"application", "environment", "name"}
    for body in re.findall(r'(?ms)^module "[^"]+" \{\n(.*?)^\}', example.read_text()):
        if re.search(rf'(?m)^  source\s*=\s*"[^"]*//modules/aws/{path}[?"]', body):
            shown |= set(re.findall(r"(?m)^  (\w+)\s*=", body))
    return sorted(inputs - shown)


def main():
    paths = [ROOT / path for path in sys.argv[1:]] or sorted(
        file.parent for file in MODULES.rglob("versions.tf") if not {"examples", "tests", ".terraform"} & set(file.parts)
    )
    total = 0
    for module in paths:
        found = missing(module.resolve()) + [f"input {name} is not in examples/main.tf" for name in unshown(module.resolve())]
        total += len(found)
        if found:
            print(f"{module.relative_to(ROOT)}: {len(found)}\n  " + "\n  ".join(found))
    print(f"{total} open points in {len(paths)} modules")
    return 1 if total else 0


if __name__ == "__main__":
    raise SystemExit(main())
