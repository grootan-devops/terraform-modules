#!/usr/bin/env python3
"""Offline contract and Terraform validation for every reusable module."""

import argparse
import contextlib
import fcntl
import hashlib
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import arguments
import catalog
import fields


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
    # The contract of a module (file 11): what it connects to and which values fit which environment.
    "## At a glance",
    "## Connects to",
    "## Used by",
    "## Values by environment",
    "## Architecture & Managed Resources",
    "## Security & Compliance Guardrails",
    "## Requirements & Providers",
    "## Usage Example",
    "## Inputs Specification",
    "## Outputs Specification",
)
PUBLIC_SOURCE = re.compile(
    r"git::https://github\.com/grootan-devops/terraform-modules\.git//"
    r"(?P<path>modules/[^?\"]+)\?ref=[^\"&]+(?:&[^\"]*)?"
)


def without_aws(environment):
    """Take every login for AWS out of these variables, and send calls to a closed door on this computer.

    The checks use mock providers only. If one is ever missing, Terraform must not find the login of the person who runs the check.
    """
    for name in [name for name in environment if name.startswith(("AWS_", "TG_IAM_", "TG_AUTH_"))]:
        del environment[name]
    environment.update({
        "AWS_ACCESS_KEY_ID": "none", "AWS_SECRET_ACCESS_KEY": "none", "AWS_CONFIG_FILE": os.devnull, "AWS_SHARED_CREDENTIALS_FILE": os.devnull,
        "AWS_EC2_METADATA_DISABLED": "true", "AWS_MAX_ATTEMPTS": "1", "AWS_ENDPOINT_URL": "http://127.0.0.1:9",
    })


# Terraform, Terragrunt and all other tools get these variables from here.
without_aws(os.environ)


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
    variants = sorted(d for d in base.iterdir() if d.is_dir() and any(d.glob("*.tf")))
    return [base, *variants] if (base / "main.tf").is_file() else variants


@contextlib.contextmanager
def turn(command):
    """Wait until this computer has room for one more `terraform test`. Every gate on it shares the places, also of other terminals."""
    if command[:2] != ["terraform", "test"]:
        yield
        return
    cores = os.cpu_count() or 2
    places = cores if os.environ.get("CI") else max(2, cores * 6 // 10)
    folder = Path(tempfile.gettempdir()) / f"terraform-modules-gate-{os.getuid()}"
    folder.mkdir(exist_ok=True)
    while True:
        for number in range(places):
            with open(folder / str(number), "w") as place:
                try:
                    fcntl.flock(place, fcntl.LOCK_EX | fcntl.LOCK_NB)
                except BlockingIOError:
                    continue
                yield
                return
        time.sleep(0.5)


# Terraform and a provider can wait for each other for ever. The longest test needs a few minutes.
PATIENCE = 20 * 60


def execute(command, cwd):
    """Run a command in its turn, and end it with its providers when it hangs."""
    with turn(command):
        process = subprocess.Popen(command, cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True)
        try:
            output, errors = process.communicate(timeout=PATIENCE)
        except BaseException as reason:
            with contextlib.suppress(ProcessLookupError):
                os.killpg(process.pid, signal.SIGKILL)
            process.communicate()
            if isinstance(reason, subprocess.TimeoutExpired):
                raise AssertionError(f"{' '.join(command)} hangs in {cwd}: no end after {PATIENCE // 60} minutes. Run it again") from None
            raise
    return subprocess.CompletedProcess(command, process.returncode, output, errors)


def run(command, cwd, allowed_errors=()):
    result = execute(command, cwd)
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


# One call of these covers every Region: the service is global, or the module takes the other Regions as input.
ONE_CALL_FOR_ALL_REGIONS = ("network/arc", "network/cloudfront", "security/security-lake")


def global_name_checks(module):
    """A role is global. A module that makes one has the Region in its name, or a second Region collides (file 08)."""
    rel = module.relative_to(ROOT)
    if rel.parts[:2] != ("modules", "aws") or not (module / "examples").is_dir() or "iam" in rel.parts:
        return []
    if "/".join(rel.parts[2:]) in ONE_CALL_FOR_ALL_REGIONS:
        return []
    errors = []
    for body in re.findall(r'(?ms)^module "\w+" \{\n(.*?)^\}', uncommented(source(module))):
        if not re.search(r'(?m)^  source\s*=\s*"[./]*(?:security/)?iam/role"', body):
            continue
        name = re.search(r"(?m)^  (?:name|role_name)\s*=\s*(.*)$", body)
        if name and not re.search(r"region|location|each\.value|local\.", name.group(1)):
            errors.append(f"{rel}: the role {name.group(1)} needs the Region in its name: IAM is global")
    return errors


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
        # The one example shows the call. A module without it shows the call in its README.
        example = module / "examples" / "main.tf"
        if not expected_source.search((example if example.is_file() else readme).read_text()):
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


def code_lines(text):
    return [" ".join(line.split()) for line in text.splitlines() if line.strip()]


def alert_key_errors(text):
    """Topics that EventBridge sends to, with a key that keeps it out: AWS supports no aws:SourceAccount there."""
    calls = dict(re.findall(r'(?ms)^module "([\w-]+)" \{\n(.*?)^\}', text))
    wrong = set()
    for name, body in calls.items():
        # The innermost blocks: one rule each.
        for entry in re.findall(r"(?s)(?:=|=>) \{\n((?:(?!\{\n).)*?)\n *\}", body):
            loop = re.search(rf'for \w+ in \[([^\]]*)\] : \w+ => \{{\n{re.escape(entry)}', body)
            events = "events.amazonaws.com" in entry or loop and '"events"' in loop.group(1)
            events = events or re.search(r'(?s)services\s*=\s*\[[^\]]*"events"', entry)
            if "security/kms" in body and events and ("source_accounts" in entry or "aws:sourceaccount" in entry.lower()):
                wrong.add(name)
    return [
        f"the topic {name!r} gets alerts of EventBridge, and its key {key!r} allows EventBridge only with aws:SourceAccount, which AWS does "
        'not support: no alert arrives. Use the encryption context aws:sns:topicArn with the ARN of the topic'
        for name, body in calls.items() for key in sorted(wrong)
        if "integration/sns" in body and f"module.{key}.arn" in body and "events.amazonaws.com" in body
    ]


def example_checks(module):
    """One complete example in examples/main.tf. The README links to it and never repeats it (file 07)."""
    rel = module.relative_to(ROOT)
    examples = module / "examples"
    if not (examples / "main.tf").is_file():
        return [f"{rel}: examples/main.tf is missing"]
    errors = [
        f"{rel}: examples/{directory.name} is not allowed: the one example is examples/main.tf"
        for directory in example_directories(module)[1:]
    ]
    errors += [f"{rel}/examples/main.tf: {error}" for error in alert_key_errors((examples / "main.tf").read_text())]
    readme = module / "README.md"
    if not readme.exists():
        return errors
    content = readme.read_text()
    if "](examples/main.tf)" not in content:
        errors.append(f"{rel}: README.md must link to examples/main.tf")
    known = {line for path in examples.rglob("*.tf") for line in code_lines(path.read_text())}
    for block in re.findall(r"(?ms)^```(?:hcl|terraform)\n(.*?)^```", content):
        lines = code_lines(block)
        if len(lines) > 12 and sum(line in known for line in lines) >= 0.8 * len(lines):
            errors.append(f"{rel}: README.md repeats the example, starting at {lines[0]!r}. Link to it instead")
    return errors


def environment_checks(module):
    """Every module accepts the same environment names (file 02)."""
    rel = module.relative_to(ROOT)
    if rel.parts[:2] != ("modules", "aws") or "tests" in rel.parts:
        return []
    names = ", ".join(f'"{name}"' for name in catalog.ENVIRONMENTS)
    expected = f"contains([{names}], var.environment)"
    return [
        f"{rel}: variable 'environment' must accept exactly {', '.join(catalog.ENVIRONMENTS)}"
        for body in variable_blocks(uncommented(source(module)), "environment")
        if expected not in body
    ]


def standard_checks(module):
    """Static checks for rebuilt modules; a module without examples/ is an old one."""
    if not (module / "examples").is_dir():
        return []
    rel = module.relative_to(ROOT)
    text = uncommented(source(module))
    errors = []
    errors.extend(example_checks(module))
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
    if re.search(r'(?m)^module "alarms"', text) and not re.search(r'(?m)^output "alarm_arns"', text):
        errors.append(f"{rel}: the output alarm_arns is missing, a composite alarm needs it (file 04)")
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


def module_at(base):
    """Find the directory of a module source: an address of this library, or a path from base."""
    def resolve(source):
        ours = re.search(r"terraform-modules(?:\.git)?//(modules/[\w/-]+)", source)
        return ROOT / ours.group(1) if ours else (base / source).resolve() if source.startswith(".") else None

    return resolve


def field_checks(module):
    """Fields that Terraform would drop without a message, in the example, the README and all tests."""
    if module.relative_to(ROOT).parts[:2] != ("modules", "aws"):
        return []
    errors = []
    for path in sorted(module.rglob("*")):
        text = path.read_text() if path.suffix in (".tf", ".md") or path.name.endswith(".tftest.hcl") else ""
        if path.name.endswith(".tftest.hcl"):
            tests = next(parent for parent in path.parents if parent.name == "tests")
            found = fields.test_file_errors(text, tests.parent)
        elif path.suffix == ".md":
            blocks = re.findall(r"(?ms)^```(?:hcl|terraform)\n(.*?)^```", text)
            found = [error for block in blocks for error in fields.call_errors(block, module_at(path.parent))]
        else:
            found = fields.call_errors(text, module_at(path.parent))
        errors += [f"{path.relative_to(ROOT)}: {error}" for error in found]
    return errors


def argument_checks(module, with_provider):
    """Inputs that the example does not show, and arguments of the provider that nobody explains. Those need its schema."""
    if module.relative_to(ROOT).parts[:2] != ("modules", "aws") or not catalog.has_contract(module):
        return []
    where = module.relative_to(ROOT)
    errors = [f"{where}/examples/main.tf: does not show the input {name}" for name in arguments.unshown(module)]
    if with_provider:
        errors += [f"{where}: {name} is neither used nor explained, see docs/arguments.md" for name in arguments.missing(module)]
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
        # The slash at the end makes ".." a valid source, for the example of the module itself.
        lambda m: Path(os.path.relpath(scratch / m.group("path"), directory)).as_posix() + "/", text
    )


def scratch_copy(scratch, checked=()):
    """Copy modules/ so that no command writes to the working tree. The checked modules get a test for the values of each level."""
    shutil.copytree(
        MODULES,
        scratch / "modules",
        ignore=shutil.ignore_patterns(".terraform", ".terraform.lock.hcl"),
    )
    for tf in (scratch / "modules").rglob("*.tf"):
        if "examples" in tf.parts:
            tf.write_text(localise_sources(tf.read_text(), scratch, tf.parent))
    for module in checked:
        if catalog.has_contract(module):
            level_test(module, scratch)


MOCKS = ROOT / "tests/mocks/aws.tfmock.hcl"
MOCKS_REGION = "eu-west-1"
MOCKS_ACCOUNT = "111122223333"


def literal(body, key, text):
    """Values of an input in a module call: the strings in it, also through one local or the default of a variable."""
    found = re.search(rf"(?m)^  {key}\s*=\s*(\[.*?\]|.*)$", body, re.S if f"{key} = [\n" in body else 0)
    if not found:
        return []
    value = found.group(1)
    kept = re.fullmatch(r"(local|var)\.(\w+)", value.strip())
    if kept and kept.group(1) == "local":
        shared = "\n".join(re.findall(r"(?ms)^locals \{\n(.*?)^\}", text))
        value = "".join(re.findall(rf"(?m)^  {kept.group(2)}\s*=\s*(.*)$", shared))
    elif kept:
        value = "".join(re.findall(
            rf'(?ms)^variable "{kept.group(2)}" \{{\n(?:(?!^\}}).)*?^  default\s*=\s*([^\n]*)', text
        ))
    return [name for found in re.findall(r'"([^"]*)"', value) for name in spelled_out(found, text)]


def spelled_out(value, text):
    """vpn.${var.domain_name} as one name for each default of the variable. Everything else stays as it is."""
    inside = re.search(r"\$\{var\.(\w+)\}", value)
    names = literal(f"  it = var.{inside.group(1)}\n", "it", text) if inside else []
    return [value.replace(inside.group(0), name) for name in names] or [value]


def own_answer(module, name, body, text):
    """Address and attributes of the main resource of a module call, when the general answer does not fit:
    two calls need two IDs, and some ARNs say what kind of thing it is."""
    own = hashlib.md5(name.encode()).hexdigest()
    short, account = own[:17], "eu-west-1:111122223333"
    if module == "network/vpc":
        return "aws_vpc.this", {
            "id": f"vpc-{short}",
            "arn": f"arn:aws:ec2:{account}:vpc/vpc-{short}",
            # No 0 in front: AWS writes addresses without it.
            "ipv6_cidr_block": f"2a05:d018:a{own[1:4]}:b{own[5]}00::/56",
        }
    if module == "network/security-group":
        return "aws_security_group.this", {"id": f"sg-{short}", "arn": f"arn:aws:ec2:{account}:security-group/sg-{short}"}
    if module == "network/transit-gateway/vpc-attachment":
        return "aws_ec2_transit_gateway_vpc_attachment.this", {"id": f"tgw-attach-{short}"}
    if module == "security/iam/role":
        return "aws_iam_role.this", {"arn": f"arn:aws:iam::111122223333:role/{name}"}
    if module == "network/load-balancer":
        kind = {"network": "net", "gateway": "gwy"}.get("".join(literal(body, "type", text)), "app")
        return "aws_lb.this", {
            "arn": f"arn:aws:elasticloadbalancing:{account}:loadbalancer/{kind}/{name.replace('_', '-')}/{own[:16]}"
        }
    if module == "network/waf" and literal(body, "scope", text) == ["cloudfront"]:
        return "aws_wafv2_web_acl.this", {
            "arn": f"arn:aws:wafv2:us-east-1:111122223333:global/webacl/{name}/{own[:8]}"
        }
    if module == "security/acm":
        names = literal(body, "domain_name", text) + literal(body, "other_names", text)
        return "aws_acm_certificate.this", {
            "arn": f"arn:aws:acm:{account}:certificate/{own[:8]}-{own[8:12]}-4{own[13:16]}-8{own[17:20]}-{own[20:]}",
            "domain_validation_options": [
                {
                    "domain_name": domain,
                    "resource_record_name": f"_a.{domain.removeprefix('*.')}",
                    "resource_record_type": "CNAME",
                    "resource_record_value": "_b.acm-validations.aws",
                }
                for domain in names
            ],
        } if names and not any("${" in domain for domain in names) else {}
    return None


# Lookups of subnets with the key <label>:<number>, by module: name of the lookup, and the input that has the labels.
LABELLED_SUBNETS = {"compute/batch": ("this", "compute_environments"), "compute/ecs": ("servers", "managed_servers")}


def second_zones(module, prefix, region, call=""):
    """All subnets have the same mock zone, and many modules want two: the second subnet of each lookup gets another.

    call is the text of the module block, for modules with several groups of subnets.
    """
    general = re.search(r'(?ms)^mock_data "aws_subnet" \{\n  defaults = \{\n(.*?)^  \}', MOCKS.read_text())
    values = re.sub(r"(?m)^\s*availability_zone\s*=.*\n", "", general.group(1)).replace(MOCKS_REGION, region)
    parts = []
    for path in sorted(module.glob("*.tf")):
        for name, body in re.findall(r'(?ms)^data "aws_subnet" "(\w+)" \{\n(.*?)^\}', path.read_text()):
            if re.search(r"(?m)^  count\s*=", body):
                instances = {"[1]": "b", "[2]": "c"}
            else:
                lookup, field = LABELLED_SUBNETS.get("/".join(module.parts[-2:]), (None, None))
                found = re.search(rf"(?ms)^  {field}\s*=\s*\{{\n(.*?)^  \}}", call) if name == lookup else None
                labels = re.findall(r'(?m)^    "?([\w-]+)"?\s*=\s*\{', found.group(1)) if found else []
                if module.as_posix().endswith("compute/ecs") and name == "service":
                    labels = ["/shared"]
                instances = {f'["{label}:1"]': "b" for label in labels}
            parts += [
                f"override_data {{\n  target = {prefix}data.aws_subnet.{name}{instance}\n"
                f'  values = {{\n    availability_zone = "{region}{zone}"\n{values}  }}\n}}\n'
                for instance, zone in instances.items()
            ]
    return parts


def at_home(text, region, account):
    return text.replace(MOCKS_REGION, region).replace(MOCKS_ACCOUNT, account)


def mock_provider(scratch, directory, alias, region, account=MOCKS_ACCOUNT):
    """HCL of a provider that answers with tests/mocks for one Region and account."""
    mocks = scratch / "mocks" / account / region
    mocks.mkdir(parents=True, exist_ok=True)
    answers = mocks / "aws.tfmock.hcl"
    if not answers.is_file():
        # Other modules read this file at the same time, so it must never be half written.
        draft = mocks / f"draft-{threading.get_ident()}"
        draft.write_text(at_home(MOCKS.read_text(), region, account))
        draft.replace(answers)
    lines = [f'  alias  = "{alias}"'] if alias else []
    lines.append(f'  source = "{Path(os.path.relpath(mocks, directory)).as_posix()}"')
    return 'mock_provider "aws" {\n' + "\n".join(lines) + "\n}\n"


def example_test(directory, scratch):
    """Write a test that applies an example with mock answers of AWS, one provider per Region.

    An example with its own *.tftest.hcl keeps it.
    """
    if any(directory.glob("*.tftest.hcl")):
        return
    parts = mock_answers(directory, scratch, (directory / "main.tf").read_text())
    # Answers that only this example needs. They win over the general ones.
    needed = directory.parent / "tests/example.auto.hcl"
    if needed.is_file():
        special = needed.read_text()
        targets = set(re.findall(r"(?m)^  target = .*$", special))
        parts = [part for part in parts if not targets & set(re.findall(r"(?m)^  target = .*$", part))]
        parts.append(special)
    (directory / "example.tftest.hcl").write_text(
        "\n".join(parts) + '\nrun "example" {\n  command = apply\n}\n'
    )


# IDs, ARNs and addresses that another module may make in the same apply.
MADE_ELSEWHERE = re.compile(
    r'"((?:arn:|(?:vpc|subnet|sg|vol|tgw|tgw-rtb|tgw-attach|eipalloc|igw|rtb|vpce|fs|fsap|lt|pl|eni|i|vgw|cgw|ipam-pool|snap|acl)-[0-9a-f]{8}|https://)'
    r'[^"\\]*)"(?!\s*=)'
)
# Text in JSON, a condition or a search is no value of its own.
NO_VALUE = re.compile(r"\b(source|description|values|variable|resources|Resource|pattern|schedule|audiences|subjects)\s*=")


def made_in_the_same_apply(text):
    """The example again, with every ID, ARN and address that the module gets unknown until the apply, as in a new project.

    A count or for_each that asks for such a value stops the plan there, and no example with written values shows it.
    """
    made = []

    def call(block):
        head, body, tail = block.groups()
        # Only the module of this example: it is called through "../", and the others only help.
        if not re.search(r'(?m)^  source\s*=\s*"\.\./?"', body):
            return block.group(0)

        def value(found):
            line = body[body.rfind("\n", 0, found.start()) + 1:found.start()]
            if NO_VALUE.search(line) or "::aws:" in found.group(1) or "*" in found.group(1):
                return found.group(0)
            made.append(found.group(1))
            return f'terraform_data.made["v{len(made) - 1}"].output'

        return head + MADE_ELSEWHERE.sub(value, body) + tail

    text = re.sub(r'(?ms)^(module "\w+" \{\n)(.*?)(^\}\n?)', call, text)
    if not made:
        return None
    values = "".join(f'    v{index} = "{value}"\n' for index, value in enumerate(made))
    return f'{text}\nresource "terraform_data" "made" {{\n  for_each = {{\n{values}  }}\n\n  input = each.value\n}}\n'


def mock_answers(directory, scratch, text, home=MOCKS_ACCOUNT, zones=()):
    """Mock providers for the provider blocks in text, and an own ID for each network, group and role.

    zones are those of a project, where the stack calculates the address ranges and does not name the zones.
    """
    shared = "\n".join(re.findall(r"(?ms)^locals \{\n(.*?)^\}", text))
    parts = []
    homes = {}
    for body in re.findall(r'(?ms)^provider "aws" \{\n(.*?)^\}', text):
        # region = local.region works too: take the value of the local.
        local = re.search(r"(?m)^  region\s*=\s*local\.(\w+)", body)
        region = re.search(
            rf'(?m)^  {local.group(1) if local else "region"}\s*=\s*"([^"]+)"', shared if local else body
        )
        alias = re.search(r'(?m)^  alias\s*=\s*"([^"]+)"', body)
        # Another account is reached through a role in it.
        account = re.search(r'role_arn\s*=\s*"arn:aws[a-z-]*:iam::(\d{12}):', body)
        alias = alias and alias.group(1)
        homes[alias] = (region.group(1) if region else MOCKS_REGION, account.group(1) if account else home)
        parts.append(mock_provider(scratch, directory, alias, *homes[alias]))
    for name, body in re.findall(r'(?ms)^module "(\w+)" \{\n(.*?)^\}', text):
        path = (directory / re.search(r'(?m)^  source\s*=\s*"([^"]+)"', body).group(1)).resolve().as_posix()
        called = path.partition("/modules/aws/")[2]
        alias = re.search(r"aws\s*=\s*aws\.(\w+)", body)
        region, account = homes.get(alias and alias.group(1), (MOCKS_REGION, home))
        # One module that is there or not: its only instance has the number 0.
        instance = f"module.{name}[0]" if re.search(r"(?m)^  count\s*=", body) else f"module.{name}"
        answer = own_answer(called, name, body, text)
        if answer and answer[1]:
            target, values = answer
            lines = "\n".join(
                at_home(f"    {key} = {json.dumps(value)}", region, account) for key, value in values.items()
            )
            parts.append(
                f"override_resource {{\n  target = {instance}.{target}\n  values = {{\n{lines}\n  }}\n}}\n"
            )
        parts += second_zones(Path(path), f"{instance}.", region, body)
        # Each subnet has its own ID: several modules want different ones.
        for tier, ranges in re.findall(r"(?s)([\w-]+)\s*=\s*\{\s*type\s*=.*?cidr_blocks\s*=\s*(\{.*?\}|[^\n}]+)", body):
            for zone in re.findall(r'"?\b([a-z]{2}-[a-z]+-\d[a-z])\b"?\s*=', ranges) or zones:
                own = hashlib.md5(f"{name}/{tier}/{zone}".encode()).hexdigest()[:17]
                parts.append(
                    f'override_resource {{\n  target = {instance}.aws_subnet.this["{tier}/{zone}"]\n'
                    f'  values = {{ id = "subnet-{own}" }}\n}}\n'
                )
    return parts


# What a person passes to a sandbox test with -var, by the name of the variable.
SANDBOX_VALUES = {
    "server_certificate_arn": f"arn:aws:acm:{MOCKS_REGION}:{MOCKS_ACCOUNT}:certificate/0a1b2c3d-0a1b-4c2d-8e3f-0a1b2c3d4e5f",
    "sandbox_account_id": MOCKS_ACCOUNT,
    "sandbox_other_account_id": "444455556666",
    "sandbox_principal_arn": f"arn:aws:iam::{MOCKS_ACCOUNT}:role/sandbox",
    "sandbox_role_arn": f"arn:aws:iam::{MOCKS_ACCOUNT}:role/sandbox",
    "sandbox_source_role_arn": "arn:aws:iam::444455556666:role/sandbox",
    "sandbox_region": MOCKS_REGION,
    "sandbox_other_region": "us-east-1",
    "sandbox_second_region": "us-east-1",
    "sandbox_regions": [MOCKS_REGION, "us-east-1"],
    "sandbox_zone": f"{MOCKS_REGION}a",
    "sandbox_zone_a": f"{MOCKS_REGION}a",
    "sandbox_zone_b": f"{MOCKS_REGION}b",
    "sandbox_second_zone": f"{MOCKS_REGION}b",
    "sandbox_zones": [f"{MOCKS_REGION}a", f"{MOCKS_REGION}b"],
    "sandbox_subnet_id": "subnet-0a1b2c3d4e5f60711",
    "sandbox_subnet_ids": ["subnet-0a1b2c3d4e5f60711", "subnet-0a1b2c3d4e5f60712", "subnet-0a1b2c3d4e5f60713"],
    "sandbox_security_group_id": "sg-0a1b2c3d4e5f60711",
    "sandbox_secret_arn": f"arn:aws:secretsmanager:{MOCKS_REGION}:{MOCKS_ACCOUNT}:secret:sandbox-AbCdEf",
    "sandbox_table_arn": f"arn:aws:dynamodb:{MOCKS_REGION}:{MOCKS_ACCOUNT}:table/sandbox",
    "sandbox_topic_arn": f"arn:aws:sns:{MOCKS_REGION}:{MOCKS_ACCOUNT}:sandbox",
    "sandbox_code_bucket": "sandbox-code",
    "sandbox_code_key": "app.zip",
    "sandbox_domain": "sandbox.example.org",
    "sandbox_zone_id": "Z0123456789ABCDEFGHIJ",
    "sandbox_express_zone_id": "euw1-az1",
    "sandbox_managed_domain_list_id": "rslvr-fdl-0a1b2c3d4e5f6071",
    "sandbox_database": "sandbox",
    "sandbox_table": "orders",
    "sandbox_column": "email",
}


def rehearsal(target, module, scratch):
    """Write each sandbox test again below tests/rehearsal, with mock answers and without its asserts, and return its variables.

    It shows what fails before AWS is asked: a changed input of another module, a value that a rule refuses, a missing variable.
    The real provider must never run here, so every provider block becomes a mock.
    """
    folder = target / "tests/rehearsal"
    names = set()
    special_file = target / "tests/sandbox.auto.hcl"
    special = special_file.read_text() if special_file.is_file() else ""
    for path in sorted((target / "tests/sandbox").glob("*.tftest.hcl")):
        text = re.sub(r"(?ms)^  assert \{\n.*?^  \}\n", "", path.read_text())
        # Only the real AWS makes a check of a resource fail. A rule of an input fails here too.
        text = re.sub(
            r'(?ms)^run "[\w-]+" \{\n.*?^\}\n',
            lambda run: "" if re.search(r"(?m)^  expect_failures = \[(?!var\.)", run.group(0)) else run.group(0),
            text,
        )
        regions = {}

        def mock(block):
            alias = re.search(r'(?m)^  alias\s*=\s*"([^"]+)"', block.group(0))
            region = re.search(r'(?m)^  region\s*=\s*"([^"]+)"', block.group(0))
            # A provider with another Region or role as a variable is the second one.
            other = "us-east-1" if re.search(r"(?m)^  region\s*=\s*var\.", block.group(0)) else MOCKS_REGION
            account = "444455556666" if "assume_role" in block.group(0) else MOCKS_ACCOUNT
            name = alias and alias.group(1)
            regions[name] = region.group(1) if region else other
            return mock_provider(scratch, target, name, regions[name], account)

        text = re.sub(r'(?ms)^provider "aws" \{\}\n|^provider "aws" \{\n.*?^\}\n', mock, text)
        if not regions or re.search(r'(?m)^\s*provider\s+"', text):
            raise AssertionError(f"{module.relative_to(ROOT)}: {path.name} needs provider \"aws\" blocks that the gate can replace with mocks")
        used = set(re.findall(r'(?m)^variable "(\w+)"', text))
        names |= used
        text = re.sub(
            r'(?ms)^run "([\w-]+)" \{\n(.*?)^\}\n',
            lambda run: f'run "{run.group(1)}" {{\n{run.group(2)}{run_answers(run, text, target, regions, special)}}}\n',
            text,
        )
        # What stands outside of the runs in the special answers is for every run.
        everywhere = re.sub(r'(?ms)^run "[\w-]+" \{\n.*?^\}\n', "", special)
        folder.mkdir(exist_ok=True)
        (folder / path.name).write_text(f"{text}\n{everywhere}")
    missing = sorted(names - SANDBOX_VALUES.keys())
    if missing:
        raise AssertionError(f"tests/verify_modules.py: SANDBOX_VALUES has no value for {', '.join(missing)}")
    return sorted(names)


def run_answers(run, text, target, regions, special):
    """Own IDs for the network, groups and roles that one run of a sandbox test makes, and the answers that only this run needs."""
    name, body = run.group(1), run.group(2)
    alias = re.search(r"\baws\s*=\s*aws\.(\w+)", body)
    region = regions.get(alias and alias.group(1)) or next(iter(regions.values()))
    # A zone that the test makes from the Region in an ARN.
    body = re.sub(r'\$\{split\(":", [\w.]+\)\[3\]\}', region, body)
    for variable, value in SANDBOX_VALUES.items():
        for index, item in enumerate(value if isinstance(value, list) else [value]):
            place = rf"var\.{variable}" + (rf"\[{index}\]" if isinstance(value, list) else r"\b")
            body = re.sub(rf"\$\{{{place}\}}", item, re.sub(rf"\({place}\)", f'"{item}"', body))
    source = re.search(r'(?ms)^  module \{\n\s*source\s*=\s*"([^"]+)"', body)
    path = (target / source.group(1)).resolve() if source else target
    # Two runs with one state are the same resources.
    state = re.search(r'(?m)^  state_key\s*=\s*"([^"]+)"', body)
    own = re.sub(r"\W", "-", state.group(1) if state else name if source else "main")
    called = path.as_posix().partition("/modules/aws/")[2]
    # The arguments of a run are two characters further to the right than those of a module.
    body = re.sub(r"(?m)^  ", "", body)
    parts = second_zones(path, "", region, body) if path.is_dir() else []
    answer = own_answer(called, own, body, text)
    if answer and answer[1]:
        values = "\n".join(f"    {key} = {json.dumps(value)}" for key, value in answer[1].items())
        parts.append(f"override_resource {{\n  target = {answer[0]}\n  values = {{\n{values}\n  }}\n}}\n")
    if called == "network/vpc":
        for tier, ranges in re.findall(r"(?s)([\w-]+)\s*=\s*\{\s*type\s*=.*?cidr_blocks\s*=\s*(\{.*?\})", body):
            for zone in re.findall(r'"?\b([a-z]{2}-[a-z]+-\d[a-z])\b"?\s*=', ranges):
                subnet = hashlib.md5(f"{own}/{tier}/{zone}".encode()).hexdigest()[:17]
                parts.append(f'override_resource {{\n  target = aws_subnet.this["{tier}/{zone}"]\n  values = {{ id = "subnet-{subnet}" }}\n}}\n')
    for wanted, block in re.findall(r'(?ms)^run "([\w-]+)" \{\n(.*?)^\}', special):
        if wanted == name:
            targets = set(re.findall(r"(?m)^\s*target\s*=.*$", block))
            parts = [part for part in parts if not {line.strip() for line in targets} & {line.strip() for line in part.splitlines()}]
            parts.append(block)
    return "\n" + "\n".join(parts) if parts else ""


def level_test(module, scratch):
    """Write a test that plans a module with the values of its README for each environment level."""
    tests = scratch / module.relative_to(ROOT) / "tests"
    found = catalog.level_tests(module, ROOT)
    if not found:
        return
    head, runs, region = found
    # The answers of the unit test win over the general ones.
    source = re.search(r"(?m)^  source = .*$", mock_provider(scratch, tests.parent, None, region)).group(0)
    head = re.sub(r'(?m)^mock_provider "aws" \{(?=\n|\}$)', f'mock_provider "aws" {{\n{source}\n', head)
    zones = [part for part in second_zones(module, "", region) if "data.aws_subnet" not in head]
    (tests / "levels.tftest.hcl").write_text("\n".join([head, *zones, runs]))
    run(["terraform", "fmt", "levels.tftest.hcl"], tests)


# The last message: network/route53/zone gets its us-east-1 provider from the caller, and validate checks it alone.
VALIDATE_SKIPS = (
    "Failed to load plugin schemas",
    "Provider configuration not present",
    'missing provider provider["registry.terraform.io/hashicorp/aws"].us_east_1',
)


# A block at the top of a file that `terraform fmt` has formatted.
BLOCK = re.compile(r'(?ms)^(\w+)((?: "[^"]*")*) \{(?:[^\n]*\}|\n.*?^\})\n')


# What an input can only know when Terraform has looked at more than the inputs.
BEYOND_INPUTS = re.compile(r"(?<![\w.])(?:data\.aws_\w+|module\.\w+|aws_\w+\.\w+)\b")


def inputs_only(target, scratch):
    """Move the runs that only expect a refused input to a copy of the module that has nothing but its inputs, and return the copy.

    Terraform refuses such an input before it looks at a resource, so the answer is the same. But each run would plan the whole
    module, and most runs are of this kind. An input whose rule needs a resource keeps its runs in the module.
    """
    inputs, values = {}, {}
    for path in sorted(target.glob("*.tf")):
        for block in BLOCK.finditer(uncommented(path.read_text()) + "\n"):
            if block.group(1) == "variable":
                inputs[block.group(2).strip(' "')] = block.group(0)
            elif block.group(1) == "locals":
                values.update(re.findall(r"(?ms)^  (\w+)(\s*=.*?)(?=^  \w+\s*=|^\})", block.group(0)))

    def locals_of(text):
        found, todo = {}, [text]
        while todo:
            code = re.sub(r"(?m)^\s*(?:description|error_message)\s*=.*$", "", todo.pop())
            for name in set(re.findall(r"\blocal\.(\w+)", code)) & values.keys() - found.keys():
                found[name] = values[name]
                todo.append(values[name])
        return found

    needed = {}
    for name, text in inputs.items():
        found = locals_of(text)
        if BEYOND_INPUTS.search("\n".join(found.values())):
            inputs[name] = re.sub(r"(?ms)^  validation \{\n.*?^  \}\n", "", text)
        else:
            needed |= found
    # An error message may name a local that no rule uses.
    for name in set(re.findall(r"\blocal\.(\w+)", "\n".join(inputs.values()))) & values.keys() - needed.keys():
        needed |= {name: values[name]} | locals_of(values[name])
    if BEYOND_INPUTS.search("\n".join(needed.values())):
        return None
    asked = {name for name, text in inputs.items() if "\n  validation {\n" in text}
    copy = scratch / "inputs" / target.relative_to(scratch)
    for path in sorted((target / "tests").glob("*.tftest.hcl")):
        stay = path.read_text()
        kept, runs = [], []
        for block in BLOCK.finditer(stay):
            kind, body = block.group(1), block.group(0)
            expected = re.search(r"(?ms)^  expect_failures\s*=\s*\[(.*?)\]", body)
            expected = {item.strip() for item in expected.group(1).split(",") if item.strip()} if expected else set()
            if kind in ("variables", "variable"):
                kept.append(body)
            elif (
                kind == "run" and expected and expected <= {f"var.{name}" for name in asked}
                and not re.search(r"(?m)\brun\.|^  (?:module|providers|assert|plan_options)\b", body)
            ):
                runs.append(body)
        if runs:
            (copy / "tests").mkdir(parents=True, exist_ok=True)
            (copy / "tests" / path.name).write_text("\n".join(kept + runs))
            for body in runs:
                stay = stay.replace(body, "", 1)
            path.write_text(stay)
    if not copy.is_dir():
        return None
    (copy / "inputs.tf").write_text("\n".join([*inputs.values(), "locals {", *(f"  {name}{value}" for name, value in needed.items()), "}\n"]))
    # A list of values may be in a file of the module.
    for path in target.iterdir():
        if path.is_file() and path.suffix not in (".tf", ".md") and not path.name.startswith("."):
            shutil.copy(path, copy)
        elif path.is_dir() and path.name not in ("tests", "examples", ".terraform") and not any(path.rglob("*.tf")):
            shutil.copytree(path, copy / path.name)
    return copy


NEW_PROJECT_HINT = (
    "The example does not work when its IDs and ARNs are made in the same apply, as in a new project. A count or for_each must not ask for them: "
    "ask if an object is null, such as role = { arn }, and not if its ARN is. try() and can() do not help: they are unknown as soon as one value inside is."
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
        inputs = inputs_only(target, scratch)
        if inputs:
            terraform(inputs)
            run(["terraform", "test"], inputs)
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

    def example_steps(directory):
        terraform(directory)
        if catalog.has_contract(module):
            example_test(directory, scratch)
            run(["terraform", "test"], directory)
            text = made_in_the_same_apply((directory / "main.tf").read_text())
            if text:
                (directory / "main.tf").write_text(text)
                try:
                    run(["terraform", "test"], directory)
                except AssertionError as error:
                    raise AssertionError(f"{NEW_PROJECT_HINT}\n{error}") from None

    def sandbox_steps():
        names = rehearsal(target, module, scratch)
        values = [f"-var={name}={json.dumps(value) if isinstance(value, list) else value}" for name in names for value in [SANDBOX_VALUES[name]]]
        run(["terraform", "init", "-backend=false", "-input=false", "-test-directory=tests/rehearsal"], target)
        run(["terraform", "test", "-test-directory=tests/rehearsal", *values], target)

    for example in examples:
        yield lambda example=example: example_steps(example)
    # Last: it may leave providers of helper modules in the lock file.
    if any((module / "tests/sandbox").glob("*.tftest.hcl")):
        yield sandbox_steps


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


def provider_versions(name, modules=MODULES):
    """The version constraints that the modules set for a provider, together. The newest release may be too new for them."""
    pattern = re.compile(rf'source\s*=\s*"{re.escape(name)}"\s*version\s*=\s*"([^"]+)"')
    found = {
        part.strip()
        for path in sorted(modules.rglob("*.tf"))
        if ".terraform" not in path.parts
        for text in pattern.findall(path.read_text())
        for part in text.split(",")
    }
    return ", ".join(sorted(found))


def prepare_providers():
    """Download the providers once for this computer, and let every Terraform take them from there."""
    # A file that is gone would make each folder download the providers again.
    if os.path.isfile(os.environ.get("TF_CLI_CONFIG_FILE", "")):
        return
    providers = arguments.CACHE
    providers.mkdir(parents=True, exist_ok=True)
    sources = sorted(provider for provider, _, _ in FAMILIES.values())
    required = "\n".join(
        f'    p{i} = {{\n      source  = "{name}"\n      version = "{provider_versions(name)}"\n    }}' for i, name in enumerate(sources)
    )
    os.environ.pop("TF_CLI_CONFIG_FILE", None)
    with open(providers / "lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        (providers / "versions.tf").write_text(
            f"terraform {{\n  required_providers {{\n{required}\n  }}\n}}\n"
        )
        run(["terraform", "init", "-upgrade", "-backend=false", "-input=false"], providers)
    mirror = (providers / ".terraform/providers").as_posix()
    names = json.dumps([f"registry.terraform.io/{name}" for name in sources])
    config = providers / "terraform.rc"
    config.write_text(
        "provider_installation {\n"
        f'  filesystem_mirror {{\n    path    = "{mirror}"\n    include = {names}\n  }}\n'
        f"  direct {{\n    exclude = {names}\n  }}\n}}\n"
    )
    os.environ["TF_CLI_CONFIG_FILE"] = config.as_posix()


def prepare_tools(scratch):
    """Download the providers, tflint rules and trivy checks once, before modules run in parallel."""
    prepare_providers()
    run(["tflint", "--init", f"--config={TFLINT_CONFIG}"], scratch)
    empty = scratch / "empty"
    empty.mkdir()
    run(["trivy", "config", "--quiet", "."], empty)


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


def changed_files(base):
    """Files that differ from where this work left the base, such as origin/main, also the ones that are not committed."""
    def git(*command):
        done = subprocess.run(["git", *command], cwd=ROOT, text=True, capture_output=True)
        if done.returncode:
            raise SystemExit(f"--changed {base}: git {command[0]} failed\n{done.stderr}")
        return done.stdout.splitlines()

    start = git("merge-base", base, "HEAD")[0]
    return git("diff", "--name-only", start) + git("ls-files", "--others", "--exclude-standard")


def touched(discovered, files):
    """The modules with a changed file, and every module that calls one of them. All of them when the gate itself changed."""
    if any(name.startswith(("tests/", ".tflint.hcl")) for name in files):
        return discovered
    callers = {}
    for module in discovered:
        for path in module.glob("*.tf"):
            for source in re.findall(r'source\s*=\s*"(\.\.?/[^"]+)"', path.read_text()):
                callers.setdefault((module / source).resolve(), set()).add(module)
    # A file belongs to the deepest module above it.
    todo = {
        max(above, key=lambda module: len(module.parts))
        for name in files
        if (above := [module for module in discovered if module in (ROOT / name).parents])
    }
    found = set()
    while todo:
        module = todo.pop()
        found.add(module)
        todo |= callers.get(module.resolve(), set()) - found
    return [module for module in discovered if module in found]


def part_of(discovered, part):
    """Every n-th module, so that the pipeline can check all of them on several machines."""
    if not part:
        return discovered
    match = re.fullmatch(r"([1-9]\d*)/([1-9]\d*)", part)
    if not match or int(match.group(1)) > int(match.group(2)):
        raise SystemExit(f"--part must be like 2/4. Got {part!r}")
    return discovered[int(match.group(1)) - 1 :: int(match.group(2))]


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--static-only", action="store_true", help="contract checks only, no tools")
    parser.add_argument("--module", action="append", default=[], help="module path; repeatable")
    parser.add_argument("--jobs", type=int, default=4, help="modules to check at the same time")
    parser.add_argument("--part", help="only a part of the modules, such as 2/4")
    parser.add_argument("--changed", metavar="BASE", help="only modules that differ from this branch, such as origin/main, and the modules that call them")
    args = parser.parse_args()
    failures = []
    discovered = select(modules(), args.module)
    if args.changed:
        discovered = touched(discovered, changed_files(args.changed))
    discovered = part_of(discovered, args.part)
    if not discovered and not args.changed:
        failures.append("no Terraform modules discovered")
    if discovered and not args.static_only and shutil.which("terraform"):
        # The check of the arguments needs the provider too.
        prepare_providers()
    failures.extend(documentation_checks(discovered if args.module else None))
    for module in discovered:
        failures.extend(contract_checks(module))
        failures.extend(standard_checks(module))
        failures.extend(kms_key_checks(module))
        failures.extend(environment_checks(module))
        failures.extend(global_name_checks(module))
        failures.extend(field_checks(module))
        failures.extend(argument_checks(module, not args.static_only))
    failures.extend(catalog.errors(ROOT))
    if discovered and not args.static_only:
        missing = [tool for tool in TOOLS if not shutil.which(tool)]
        if missing:
            failures.append(f"not installed: {', '.join(missing)}")
        else:
            with tempfile.TemporaryDirectory() as directory:
                scratch = Path(directory).resolve()
                try:
                    scratch_copy(scratch, discovered)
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
