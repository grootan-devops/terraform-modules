#!/usr/bin/env python3
"""Ask the module catalog of terraform-modules, in place of reading every README.

The library writes modules/aws/catalog.json from its READMEs: what each module is for, what it
connects to, what it costs while nobody uses it, and which values fit which environment.

    python3 catalog.py --library <path> find queue worker      modules whose text has a word
    python3 catalog.py --library <path> show compute/ecs       one or more modules in short
    python3 catalog.py --library <path> plan network/vpc compute/ecs database/rds/aurora
                                                               how these fit together, what is missing
    python3 catalog.py --library <path> values qa compute/ecs  values for one environment

Exit 0 found, 1 a module or environment is unknown, 2 the library has no catalog.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path
from typing import Dict, List, Optional

CATALOG = "modules/aws/catalog.json"


def load(library: str) -> Dict:
    path = Path(library).expanduser() / CATALOG
    if not path.is_file():
        raise FileNotFoundError(
            f"{path} does not exist. This release of terraform-modules has no catalog: read its README files."
        )
    return json.loads(path.read_text(encoding="utf-8"))


def top(path: str) -> str:
    """Input of a path such as services[*].image."""
    return re.split(r"[.\[]", path)[0]


def find(catalog: Dict, phrases: List[str], patterns: Optional[Dict[str, str]] = None) -> List[str]:
    """Modules and patterns with most of the words first. A phrase in quotes is several words."""
    words = [word for phrase in phrases for word in re.findall(r"[a-z0-9]+", phrase.lower())]
    texts = {f"pattern {name}": text.lower() for name, text in (patterns or {}).items()}
    for name, module in catalog["modules"].items():
        uses = " ".join(row["for"] for row in module.get("connects_to", []))
        texts[name] = f"{name} {module.get('title', '')} {module.get('summary', '')} {module.get('create', '')} {uses}".lower()
    # "photos" also finds "photo", and "uploads" finds "upload".
    stems = [word[:-1] if len(word) > 3 and word.endswith("s") else word for word in words]
    scores = []
    for name, text in texts.items():
        hits = [min(3, text.count(stem)) + 3 * (stem in name) for stem in stems]
        if any(hits):
            scores.append((-sum(1 for hit in hits if hit), -sum(hits), name))
    return [name for _, _, name in sorted(scores)]


def pattern_texts(library: str) -> Dict[str, str]:
    """Name of each pattern to its title and the first text of its README."""
    folder = Path(library).expanduser() / "patterns"
    texts = {}
    for path in sorted(folder.glob("*/README.md")):
        parts = path.read_text(encoding="utf-8").split("\n\n")
        texts[path.parent.name] = " ".join(" ".join(parts[:2]).split())
    return texts


def level(catalog: Dict, environment: str) -> Optional[str]:
    return next((key for key, names in catalog["environments"].items() if environment in names), None)


def show(catalog: Dict, name: str) -> List[str]:
    module = catalog["modules"][name]
    lines = [
        f"## {name}",
        module.get("summary", ""),
        f"layer: {module.get('layer')} | create: {module.get('create')}",
        f"price while idle: {module.get('price_while_idle')}",
        f"required: {', '.join(module['required'])}",
    ]
    for row in module.get("connects_to", []):
        lines.append(f"  {row['input']} <- {', '.join(row['from'])}  ({row['for']})")
    return lines


def wires(catalog: Dict, chosen: List[str]) -> List[str]:
    """Connections between the chosen modules. Keys and alarm topics go to all of them: one line in plan()."""
    found = []
    for name in chosen:
        for row in catalog["modules"][name].get("connects_to", []):
            for source in row["from"]:
                module, _, output = source.rpartition(".")
                shared = row["input"].endswith(("kms_key_arn", "sns_topic_arn"))
                if module in chosen and module != name and not shared:
                    found.append(f"{module}.{output} -> {name}.{row['input']}")
    return found


def missing(catalog: Dict, chosen: List[str]) -> List[str]:
    """Required inputs that another module can fill, and none of the chosen ones does. The key counts
    as required: a module encrypts with yours unless you say otherwise."""
    found = []
    for name in chosen:
        module = catalog["modules"][name]
        for row in module.get("connects_to", []):
            sources = [source.rpartition(".")[0] for source in row["from"]]
            # A field of one entry, such as routes[*].private.arn, is one choice of several.
            needed = top(row["input"]) in module["required"] and "[*]" not in row["input"]
            needed = needed or row["input"] == "kms_key_arn"
            if needed and not set(sources) & set(chosen):
                found.append(f"{name}.{row['input']}: {', '.join(row['from'])}")
    return found


def rights(catalog: Dict, chosen: List[str]) -> List[str]:
    """Rights that a role can get. They fit every compute module, also where its README does not name them."""
    return [
        f"{name}.{output}"
        for name in chosen for output in catalog["modules"][name]["outputs"]
        if output.endswith(("_policy_json", "_policies_json", "_policy_jsons"))
    ]


def plan(catalog: Dict, chosen: List[str]) -> List[str]:
    lines = []
    for layer in catalog["layers"]:
        members = [name for name in chosen if catalog["modules"][name].get("layer") == layer]
        if members:
            lines.append(f"## layer {layer}")
            for name in members:
                module = catalog["modules"][name]
                lines.append(f"- {name}: idle: {module.get('price_while_idle')} | {module.get('create')}")
    lines.append("## connections")
    lines += [f"- {wire}" for wire in wires(catalog, chosen)] or ["- none"]
    if "security/kms" in chosen:
        lines.append("- security/kms.arn -> kms_key_arn of every module: one key for each layer")
    if "integration/sns" in chosen:
        lines.append("- integration/sns.arn -> alarms.sns_topic_arn and alerts[*].sns_topic_arn of every module")
    lines.append("## rights, for inline_policies of the role that needs them")
    lines += [f"- {right}" for right in rights(catalog, chosen)] or ["- none"]
    lines.append("## required, and no chosen module gives it")
    lines += [f"- {gap}" for gap in missing(catalog, chosen)] or ["- nothing"]
    return lines


def values(catalog: Dict, environment: str, name: str) -> List[str]:
    key = level(catalog, environment)
    rows = catalog["modules"][name].get("values", {})
    lines = [f"## {name} in {environment} (level {key})"]
    lines += [f"{path} = {row[key]}" for path, row in rows.items() if row.get(key) is not None]
    return lines if len(lines) > 1 else [*lines, "no value differs from the default"]


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--library", required=True, help="checkout of terraform-modules at the release you use")
    commands = parser.add_subparsers(dest="command", required=True)
    for command, argument in (("find", "words"), ("show", "modules"), ("plan", "modules")):
        commands.add_parser(command).add_argument(argument, nargs="+")
    of_values = commands.add_parser("values")
    of_values.add_argument("environment")
    of_values.add_argument("modules", nargs="+")
    args = parser.parse_args(argv)

    try:
        catalog = load(args.library)
    except FileNotFoundError as error:
        print(error, file=sys.stderr)
        return 2

    if args.command == "find":
        texts = pattern_texts(args.library)
        names = find(catalog, args.words, texts)
        for name in names[:12]:
            text = texts[name[8:]] if name.startswith("pattern ") else catalog["modules"][name].get("summary", "")
            print(f"{name}: {text[:240]}")
        if not names:
            print("no module or pattern has these words. Try others, such as the name of the AWS service", file=sys.stderr)
        return 0 if names else 1

    unknown = [name for name in args.modules if name not in catalog["modules"]]
    if unknown:
        print(f"unknown module: {', '.join(unknown)}", file=sys.stderr)
        return 1
    if args.command == "values" and level(catalog, args.environment) is None:
        print(f"unknown environment: {args.environment}", file=sys.stderr)
        return 1
    if args.command == "plan":
        print("\n".join(plan(catalog, args.modules)))
    for name in args.modules if args.command in ("show", "values") else ():
        lines = show(catalog, name) if args.command == "show" else values(catalog, args.environment, name)
        print("\n".join([*lines, ""]))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
