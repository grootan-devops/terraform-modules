#!/usr/bin/env python3
"""The contract of each AWS module: what it connects to, and which values fit which environment.

A module README says where its inputs come from. "Used by" and modules/aws/catalog.json are derived
from that, so both ends of a connection always agree. Run with --write after a change; the gate
fails when the files are not up to date.
"""

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
# The shape of catalog.json. Raise it when a tool that reads the file would break (docs/testing.md).
SCHEMA = 1
ENVIRONMENTS = ("sandbox", "dev", "test", "qa", "uat", "staging", "preprod", "prod")
LEVELS = ("dev", "uat", "preprod", "prod")
LAYERS = ("account", "network", "data", "app", "any")
FACTS = ("Layer", "Create it", "Price while idle")
SOURCES_HEADER = ["Input", "From", "What for"]
USED_BY_HEADER = ["Output", "Goes to"]
VALUES_HEADER = ["Input", *LEVELS]
DEFAULT = "default"
# So many places are named in "Used by". An output such as the ARN of a key goes to more than a hundred.
MANY = 8


def has_contract(module):
    """The README says what the module connects to."""
    readme = module / "README.md"
    return readme.is_file() and section(readme.read_text(), "## At a glance") is not None


def aws_modules(root=None):
    base = (root or ROOT) / "modules/aws"
    return sorted(
        {
            path.parent
            for path in base.rglob("versions.tf")
            if not {"examples", "tests"} & set(path.relative_to(base).parts)
        }
    )


def module_name(module, root=None):
    return module.relative_to((root or ROOT) / "modules/aws").as_posix()


def blocks(module, kind):
    """Name to body of each variable or output block."""
    found = {}
    for path in sorted(module.glob("*.tf")):
        text = path.read_text()
        for match in re.finditer(rf'(?ms)^{kind} "(\w+)" \{{\n(.*?)^\}}', text):
            found[match.group(1)] = match.group(2)
    return found


def section(readme, heading):
    """Text below a heading, up to the next heading of any level."""
    match = re.search(rf"(?ms)^{re.escape(heading)}[ \t]*\n(.*?)(?=^#{{1,6}} |\Z)", readme)
    return match.group(1) if match else None


def table(text):
    """Header and rows of the first Markdown table. A pipe inside a cell is written \\|."""
    rows = [
        [cell.strip() for cell in re.split(r"(?<!\\)\|", line.strip())[1:-1]]
        for line in (text or "").splitlines()
        if line.strip().startswith("|")
    ]
    return (rows[0], rows[2:]) if len(rows) >= 2 else ([], [])


def code(cell):
    match = re.fullmatch(r"`([^`]+)`", cell)
    return match.group(1).replace("\\|", "|") if match else None


def path_exists(declared, path):
    """Check a path such as network.subnet_ids or services[*].count against the variable blocks."""
    parts = re.sub(r"\[\*\]", "", path).split(".")
    body = declared.get(parts[0])
    if body is None:
        return False
    kind = body.split("validation {")[0]
    return all(re.search(rf"\b{re.escape(part)}\s*=", kind) for part in parts[1:])


def links(cell):
    """`module` `output` pairs of a From cell, such as `security/kms` `arn`, `network/vpc` `id`."""
    return re.findall(r"`([a-z0-9/-]+)` `(\w+)`", cell)


def contract(module, root=None):
    """Read the contract of one module from its README and code."""
    readme = (module / "README.md").read_text()
    _, facts = table(section(readme, "## At a glance"))
    sources_header, sources = table(section(readme, "## Connects to"))
    values_header, values = table(section(readme, "## Values by environment"))
    intro = re.search(r"\A# (.+?)\n+(.+?)(?:\n\n|\Z)", readme, re.S)
    return {
        "name": module_name(module, root),
        "title": intro.group(1).strip() if intro else "",
        "summary": " ".join(intro.group(2).split()) if intro else "",
        "facts": {row[0]: row[1] for row in facts if len(row) > 1},
        "sources_header": sources_header,
        "sources": sources,
        "values_header": values_header,
        "values": values,
        "inputs": blocks(module, "variable"),
        "outputs": blocks(module, "output"),
    }


def load(root=None):
    """Contracts of every module that has one, and the inputs and outputs of all modules."""
    modules = aws_modules(root)
    contracts = {module_name(m, root): contract(m, root) for m in modules if has_contract(m)}
    interfaces = {
        module_name(m, root): (blocks(m, "variable"), blocks(m, "output")) for m in modules
    }
    return contracts, interfaces


def used_by(contracts):
    """Output of each module to the inputs that take it."""
    users = {}
    for name, item in contracts.items():
        for row in item["sources"]:
            for source, output in links(row[1]) if len(row) > 1 else ():
                users.setdefault(source, {}).setdefault(output, set()).add((name, code(row[0])))
    return users


def used_by_table(name, users):
    lines = [f"| {' | '.join(USED_BY_HEADER)} |", "| --- | --- |"]
    for output, takers in sorted(users.get(name, {}).items()):
        places = ", ".join(f"`{module}` `{path}`" for module, path in sorted(takers)[:MANY])
        if len(takers) > MANY:
            places = f"{len(takers)} inputs of other modules, such as {places}. All are in `catalog.json`"
        lines.append(f"| `{output}` | {places} |")
    if len(lines) == 2:
        return "No other module takes an output of this one yet.\n"
    return "\n".join(lines) + "\n"


def contract_errors(item, interfaces):
    """Everything that is wrong in the contract of one module."""
    name, errors = item["name"], []
    say = lambda text: errors.append(f"modules/aws/{name}: README.md {text}")
    for fact in FACTS:
        if not item["facts"].get(fact):
            say(f"'At a glance' has no row {fact!r}")
    layer = code(item["facts"].get("Layer", ""))
    if layer not in LAYERS:
        say(f"'At a glance' has the layer {layer!r}. Allowed: {', '.join(LAYERS)}")
    if item["sources"] and item["sources_header"] != SOURCES_HEADER:
        say(f"'Connects to' must have the columns {', '.join(SOURCES_HEADER)}")
    for row in item["sources"]:
        path = code(row[0])
        if not path or not path_exists(item["inputs"], path):
            say(f"'Connects to' names the input {row[0]}, which the module does not have")
        pairs = links(row[1]) if len(row) > 1 else []
        if not pairs:
            say(f"'Connects to' has no `module` `output` pair for {row[0]}")
        for source, output in pairs:
            if source not in interfaces:
                say(f"'Connects to' names the module {source!r}, which does not exist")
            elif output not in interfaces[source][1]:
                say(f"'Connects to' names {output!r}, which is no output of {source}")
    if item["values"] and item["values_header"] != VALUES_HEADER:
        say(f"'Values by environment' must have the columns {', '.join(VALUES_HEADER)}")
    for row in item["values"]:
        path = code(row[0])
        if not path or not path_exists(item["inputs"], path):
            say(f"'Values by environment' names the input {row[0]}, which the module does not have")
        if len(row) != len(VALUES_HEADER) or any(
            cell != DEFAULT and code(cell) is None for cell in row[1:]
        ):
            say(f"'Values by environment' needs a `value` or {DEFAULT} for every level of {row[0]}")
    return errors


def level_inputs(item, level):
    """Input to HCL for one level. Paths into a map or list ([*]) are checked by the blueprints."""
    tree = {}
    for row in item["values"]:
        path, value = code(row[0]), code(row[1 + LEVELS.index(level)])
        if value is None or "[*]" in path:
            continue
        *parents, leaf = path.split(".")
        node = tree
        for part in parents:
            node = node.setdefault(part, {})
        node[leaf] = value

    def render(node):
        if isinstance(node, str):
            return node
        return "{ " + ", ".join(f"{key} = {render(value)}" for key, value in node.items()) + " }"

    return {name: render(value) for name, value in tree.items()}


def level_tests(module, root=None):
    """Parts of a test that plans the module with the values of each level: what stands above the runs
    of the unit test, the runs, and the Region of the ARNs. None without values."""
    item = contract(module, root)
    unit = module / "tests/unit.tftest.hcl"
    if not item["values"] or not unit.is_file():
        return None
    head = re.split(r'(?m)^run "', unit.read_text(), maxsplit=1)[0]
    variables = re.search(r"(?ms)^variables \{\n.*?^\}\n", head)
    zone = re.search(r"\b([a-z]{2}-[a-z]+-\d[a-f])\b", variables.group(0) if variables else "")
    # The Region of the ARNs that the test passes, not of the answers.
    region = re.search(r"\b([a-z]{2}-[a-z]+-\d)", variables.group(0) if variables else "")
    # Inputs that the values of a level need, but that differ in every project, such as a key.
    needed = module / "tests/levels.auto.hcl"
    extra = needed.read_text().strip().splitlines() if needed.is_file() else []
    key = item["inputs"].get("kms_key_arn")
    given = f"{variables.group(0) if variables else ''}{' '.join(extra)}"
    if key and re.search(r"(?m)^\s{2}default\s*=\s*null", key) and not re.search(r'kms_key_arn|"aws_key"', given):
        home = region.group(1) if region else "eu-west-1"
        extra.append(f'kms_key_arn = "arn:aws:kms:{home}:111122223333:key/0d4b3c7e-8f1a-4b2c-9d3e-5f6a7b8c9d0e"')
    runs = []
    for level in LEVELS:
        lines = [f"    {name} = {value}" for name, value in level_inputs(item, level).items()]
        if zone:
            lines = [line.replace("<zone>", zone.group(1)) for line in lines]
        lines += [f"    {line}" for line in extra]
        body = "\n  variables {\n" + "\n".join(lines) + "\n  }\n" if lines else ""
        runs.append(f'run "values_for_{level}" {{\n  command = plan\n{body}}}\n')
    return (
        head,
        "\n".join(runs),
        region.group(1) if region else "eu-west-1",
    )


def plain(description):
    return re.sub(r"\s+", " ", description or "").strip()


def names_of(cell):
    """AWS services of a cell: "A (note), B, C". A comma inside brackets does not split."""
    return [
        re.sub(r"\s*\(.*?\)|\*\*|`", "", part).strip()
        for part in re.split(r",\s+(?![^(]*\))", cell) if part.strip() not in ("", "-")
    ]


def services(root):
    """Module to the AWS service that its group README names."""
    found = {}
    for readme in sorted((root / "modules/aws").glob("*/README.md")):
        for header, rows in tables(readme.read_text()):
            if header[:2] == ["Module", "Service"]:
                for row in rows:
                    path = re.search(r"\]\(([\w/-]+)/README\.md\)", row[0])
                    if path:
                        found[f"{readme.parent.name}/{path.group(1)}"] = row[1]
    return found


def tables(text):
    """Every Markdown table as (header, rows)."""
    found = [table(block) for block in re.findall(r"(?m)(?:^\|.*\n)+", text)]
    return [(header, rows) for header, rows in found if header]


def without_module(root):
    """AWS service to why it has no module, and what to take in its place, from docs/aws-module-guide.md."""
    guide = root / "docs/aws-module-guide.md"
    found = {}
    for header, rows in tables(guide.read_text() if guide.is_file() else ""):
        for row in rows:
            if header == ["Status", "Services"]:
                for entry in re.split(r",\s+(?![^(]*\))", row[1]):
                    use = re.search(r"\(use (.*?)\)", entry)
                    for name in names_of(entry):
                        found[name] = {"status": "never", "why": f"{row[0]} by AWS", "use": use.group(1) if use else "-"}
            elif header == ["Service", "Why", "Use instead"]:
                found |= {name: {"status": "left out", "why": row[1], "use": row[2]} for name in names_of(row[0])}
            elif header == ["Service", "What it is", "Until then"]:
                found |= {name: {"status": "later", "why": row[1], "use": row[2]} for name in names_of(row[0])}
    return found


def described(body):
    match = re.search(r'(?m)^\s*description\s*=\s*"((?:[^"\\]|\\.)*)"', body)
    return plain(match.group(1).replace('\\"', '"')) if match else ""


def catalog(contracts, interfaces, root=None):
    root = root or ROOT
    users = used_by(contracts)
    service = services(root)
    modules = {}
    for name, (inputs, outputs) in interfaces.items():
        entry = {
            "required": sorted(
                key for key, body in inputs.items()
                if not re.search(r"(?m)^\s{2}default\s*=", body)
            ),
            "optional": sorted(
                key for key, body in inputs.items() if re.search(r"(?m)^\s{2}default\s*=", body)
            ),
            "outputs": {key: described(body) for key, body in outputs.items()},
            "resources": sorted({
                kind for path in (root / "modules/aws" / name).glob("*.tf")
                for kind in re.findall(r'(?m)^resource "(aws_\w+)"', path.read_text())
            }),
        }
        item = contracts.get(name)
        if item:
            entry = {
                "title": item["title"],
                "service": service.get(name, ""),
                "summary": item["summary"],
                "layer": code(item["facts"].get("Layer", "")),
                "create": item["facts"].get("Create it", ""),
                "price_while_idle": item["facts"].get("Price while idle", ""),
                **entry,
                "connects_to": [
                    {"input": code(row[0]), "from": [f"{m}.{o}" for m, o in links(row[1])], "for": row[2]}
                    for row in item["sources"]
                ],
                "used_by": {
                    output: [f"{module}.{path}" for module, path in sorted(takers)]
                    for output, takers in sorted(users.get(name, {}).items())
                },
                "values": {
                    code(row[0]): {
                        level: None if cell == DEFAULT else code(cell)
                        for level, cell in zip(LEVELS, row[1:])
                    }
                    for row in item["values"]
                },
            }
        modules[name] = entry
    return {
        "schema": SCHEMA,
        "source": "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/<module>?ref=<version>",
        "rules": [
            "An output that ends with _policy_json fits inline_policies of every compute module and of security/iam/role.",
            "kms_key_arn of every module takes arn of security/kms. Its policy must allow the AWS service: see the README.",
            "alarms.sns_topic_arn and alerts[*].sns_topic_arn take arn of integration/sns.",
            "values has the inputs that differ between environments. Everything else is the same everywhere, above all security.",
        ],
        "environments": {
            "dev": ["sandbox", "dev", "test"],
            "uat": ["qa", "uat", "staging"],
            "preprod": ["preprod"],
            "prod": ["prod"],
        },
        "layers": list(LAYERS),
        "modules": modules,
        "without_module": without_module(root),
    }


def render(root=None):
    """Path to the text it must have: the catalog, and each README with its 'Used by'."""
    root = root or ROOT
    contracts, interfaces = load(root)
    users = used_by(contracts)
    files = {
        root / "modules/aws/catalog.json":
            json.dumps(catalog(contracts, interfaces, root), indent=1, ensure_ascii=False) + "\n"
    }
    for name in contracts:
        path = root / "modules/aws" / name / "README.md"
        text = path.read_text()
        old = section(text, "## Used by")
        if old is not None:
            files[path] = text.replace(
                f"## Used by\n{old}", f"## Used by\n\n{used_by_table(name, users)}\n", 1
            )
    return files


def group_errors(names, root):
    """Each module is described once, in the README of its group, and listed in the overview."""
    base = root / "modules/aws"
    found = []
    overview = (base / "README.md").read_text() if (base / "README.md").is_file() else ""
    for name in names:
        group, _, path = name.partition("/")
        readme = base / group / "README.md"
        if f"({name})" not in overview:
            found.append(f"modules/aws/README.md: does not list {name}")
        if path and not (readme.is_file() and f"({path}/README.md)" in readme.read_text()):
            found.append(f"modules/aws/{group}/README.md: does not say what {path} does")
    return found


def all_errors(contracts, interfaces, root):
    return [
        *group_errors(interfaces, root),
        *(f"modules/aws/{name}: README.md has no '## At a glance'" for name in interfaces if name not in contracts),
        *(error for item in contracts.values() for error in contract_errors(item, interfaces)),
    ]


def errors(root=None):
    root = root or ROOT
    contracts, interfaces = load(root)
    found = all_errors(contracts, interfaces, root)
    if found:
        return found
    return [
        f"{path.relative_to(root)}: not up to date. Run python3 tests/catalog.py --write"
        for path, text in render(root).items()
        if not path.is_file() or path.read_text() != text
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true", help="update catalog.json and 'Used by'")
    args = parser.parse_args()
    if args.write:
        contracts, interfaces = load()
        found = all_errors(contracts, interfaces, ROOT)
        if not found:
            for path, text in render().items():
                path.write_text(text)
    else:
        found = errors()
    if found:
        print("\n".join(f"ERROR: {item}" for item in found), file=sys.stderr)
        return 1
    print("The catalog is up to date")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
