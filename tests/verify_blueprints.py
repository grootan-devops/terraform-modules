#!/usr/bin/env python3
"""Validate the blueprints: every layer of every environment, wired by Terragrunt, without AWS.

blueprints/new.py makes a project from the blueprint, as a developer does. For each environment, Terragrunt
renders the inputs of a layer with its mock outputs. Terraform then applies the stack with these inputs
and the mock answers in tests/mocks. Nothing calls AWS.

A blueprint with only a main.tf exists once, not for each environment. It is applied as it is.

All environments are in one account, and prod is in two Regions: no two of them may make a resource with the same name.

--project checks a project that blueprints/new.py made, after you changed it, with the modules of this checkout. The application gets
another name of the same length, so names that are too long for AWS fail too:

    python3 tests/verify_blueprints.py --project ../shop-infra
"""

import argparse
import fnmatch
import json
import re
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import fields
import verify_modules as verify

BLUEPRINTS = verify.ROOT / "blueprints"
sys.path.insert(0, BLUEPRINTS.as_posix())
import new  # noqa: E402  blueprints/new.py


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


def environments(blueprint):
    return sorted(path.parent.name for path in (blueprint / "envs").glob("*/env.hcl"))


def is_project(blueprint):
    return (blueprint / "project.hcl").is_file()


def static_checks(blueprint):
    """What is only true for a blueprint of this repository, and then the shape of its project."""
    rel = blueprint.relative_to(verify.ROOT)
    errors = []
    if f"]({blueprint.name}/README.md)" not in (blueprint.parent / "README.md").read_text():
        errors.append(f"{rel.parent}/README.md: does not list {blueprint.name}")
    if not (blueprint / "README.md").is_file():
        errors.append(f"{rel}: README.md is missing")
    if not is_project(blueprint):
        return errors
    # The environments of the blueprint account are accounts: one for the lower environments, one for the higher.
    levels = ["dev", "prod"] if blueprint.name == "account" else list(new.LEVELS)
    if not new.has_places(blueprint) and environments(blueprint) != sorted(levels):
        errors.append(f"{rel}/envs: has {environments(blueprint)}, and must have {sorted(levels)}")
    return errors + shape_checks(blueprint, rel)


def sources_of(text):
    """Label of each dependency in a layer file to the layer that it reads: the last folder of its config_path. A place may read the same layer of two places."""
    found = {}
    for label, body in re.findall(r'(?ms)^dependency "(\w+)" \{\n(.*?)^\}', text):
        path = re.search(r'(?m)^  config_path\s*=\s*"([^"\n]*)"', body)
        found[label] = path.group(1).rpartition("/")[2] if path else label
    return found | {label: label for label in re.findall(r'(?m)^dependency "(\w+)"', text) if label not in found}


def shape_checks(blueprint, rel):
    """The environments must have the same shape: only values may differ. Places with the same layers must have it too."""
    errors = []
    keys = {}
    parts = {}
    stacks = {path.name for path in (blueprint / "stacks").iterdir() if path.is_dir()}
    layers = {path.stem for path in (blueprint / "layers").glob("*.hcl")}
    if layers != stacks:
        errors.append(f"{rel}/layers: has {sorted(layers)}, and the stacks are {sorted(stacks)}")
    for name in environments(blueprint):
        folder = blueprint / "envs" / name
        text = (folder / "env.hcl").read_text()
        keys[name] = re.findall(r"(?m)^\s+(\w+)\s*=", text)
        parts[name] = new.layers_of(text)
        if parts[name] is not None:
            errors += [f"{rel}/envs/{name}/env.hcl: there is no layer {layer}" for layer in parts[name] if layer not in stacks]
            continue
        # The second Region of an environment has its Region in the name of the folder, such as prod-us-east-1.
        region = re.search(r'(?m)^  region\s*=\s*"([^"]+)"', text)
        wanted = name.removesuffix(f"-{region.group(1)}") if region else name
        if not re.search(rf'(?m)^\s+environment\s*=\s*"{wanted}"$', text):
            errors.append(f"{rel}/envs/{name}/env.hcl: environment must be {wanted!r}")
    unused = stacks - {layer for part in parts.values() for layer in part or stacks}
    errors += [f"{rel}/stacks/{layer}: no place has it in layers" for layer in sorted(unused)]
    for name, found in keys.items():
        first = next(item for item in keys if parts[item] == parts[name])
        if found != keys[first]:
            errors.append(f"{rel}/envs/{name}/env.hcl: must have the same settings as {first}, in the same order")
    # Mock outputs hide a renamed output, so compare each wire with the stack that it comes from.
    for path in sorted((blueprint / "layers").glob("*.hcl")):
        labels = sources_of(path.read_text())
        for label, output in sorted(set(re.findall(r"dependency\.(\w+)\.outputs\.(\w+)", path.read_text()))):
            layer = labels.get(label, label)
            outputs = blueprint / "stacks" / layer / "outputs.tf"
            if not outputs.is_file() or f'output "{output}"' not in outputs.read_text():
                errors.append(f"{rel}/{path.relative_to(blueprint)}: the stack {layer} has no output {output!r}")
    for path in sorted((blueprint / "stacks").glob("*/variables.tf")):
        for name in re.findall(r'(?m)^variable "(\w+)"', path.read_text()):
            if SECURITY_SWITCH.search(name):
                errors.append(f"{rel}/{path.relative_to(blueprint)}: {name} makes security a choice of an environment")
    for path in sorted((blueprint / "stacks").glob("*/main.tf")):
        errors += [f"{rel}/{path.relative_to(blueprint)}: {error}" for error in verify.alert_key_errors(path.read_text())]
    for path in sorted((blueprint / "stacks").glob("*/*.tf")):
        errors += [f"{rel}/{path.relative_to(blueprint)}: {error}" for error in fields.call_errors(path.read_text(), verify.module_at(path.parent))]
    return errors + leftovers(blueprint, rel) + only_modules(blueprint, rel)


# root.hcl and blueprints/new.py read these, and alarms and log_retention_in_days wait for the first module that needs them.
KNOWN_SETTINGS = {
    "environment", "account_id", "region", "state_bucket", "state_region", "application", "made_from", "second_step", "alarms", "log_retention_in_days",
    "layers", "deploy_role_arn", "home_region", "second_region",
}


def leftovers(project, rel):
    """What nobody reads any more, mostly after a module was taken away: settings, and invented outputs of a layer before."""
    errors, layers = [], {path: path.read_text() for path in sorted((project / "layers").glob("*.hcl"))}
    placed = new.has_places(project)
    envs = sorted((project / "envs").glob("*/env.hcl"))
    for kind, paths in (("project", [project / "project.hcl"]), ("env", envs if placed else envs[:1])):
        for path in paths:
            text = path.read_text()
            own = new.layers_of(text) if kind == "env" else None
            readers = "\n".join(body for layer, body in layers.items() if own is None or layer.stem in own)
            used = set(re.findall(rf"\blocal\.{kind}\.(\w+)", readers))
            for name in re.findall(r"(?m)^  ([\w-]+)\s*=", text):
                # A setting may be made from another one of the same file.
                if name not in used | KNOWN_SETTINGS and not re.search(rf"\blocal\.{name}\b", text):
                    where = path.name if kind == "project" else f"envs/{path.parent.name if placed else '*'}/env.hcl"
                    errors.append(f"{rel}/{where}: no layer uses {name}. Take it out, or give it to a layer")
    for path, text in layers.items():
        for layer, mocks in re.findall(r'(?ms)^dependency "(\w+)" \{\n.*?^  mock_outputs = \{\n(.*?)^  \}', text):
            names = re.findall(r"(?m)^    (\w+)\s*=", mocks)
            errors += [f"{rel}/{path.relative_to(project)}: the mock of {layer} has {name} twice" for name in sorted({n for n in names if names.count(n) > 1})]
            errors += [
                f"{rel}/{path.relative_to(project)}: the mock of {layer} has {name}, and no input takes it"
                for name in names if not re.search(rf"\bdependency\.{layer}\.outputs\.{name}\b", text)
            ]
    return errors


OUR_SOURCE = re.compile(
    r"^git::(https://|ssh://git@)github\.com/grootan-devops/terraform-modules(\.git)?//modules/[\w/-]+\?ref=(\d+\.\d+\.\d+|<version>)$"
)


def only_modules(project, rel):
    """A project is made only of modules of this library, all of one release. A fix belongs into the module."""
    errors, releases = [], set()
    for path in sorted((project / "stacks").rglob("*.tf")):
        if ".terraform" in path.parts:
            continue
        name, text = f"{rel}/{path.relative_to(project)}", verify.uncommented(path.read_text())
        if path.name == "override.tf" or path.name.endswith("_override.tf"):
            errors.append(f"{name}: an override file changes a module from outside")
        for kind, own in re.findall(r'(?m)^resource "(\w+)" "(\w+)"', text):
            errors.append(f"{name}: resource {kind}.{own} is not from a module. Use the module, or ask DevOps for one")
        if re.search(r"(?m)^\s*provisioner\s", text):
            errors.append(f"{name}: a provisioner runs commands outside of Terraform")
        for source in re.findall(r'(?m)^  source\s*=\s*"([^"]+)"', text):
            match = OUR_SOURCE.match(source)
            if match:
                releases.add(match.group(3))
            else:
                errors.append(f"{name}: {source} is not a module of grootan-devops/terraform-modules at a release")
    if len(releases) > 1:
        errors.append(f"{rel}/stacks: the modules are of several releases: {', '.join(sorted(releases))}")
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


def answers_of(blueprint, layer):
    """Answers of AWS that only this layer needs: a project has them in tests/, a blueprint in tests/blueprints/ of this repository."""
    folder = verify.ROOT / "tests/blueprints" / blueprint.name if blueprint.parent == BLUEPRINTS else blueprint / "tests"
    return folder / f"{layer}.auto.hcl"


def single_checks(blueprint, scratch):
    directory = scratch / "blueprints" / blueprint.name
    scan(directory)
    answers = verify.mock_answers(directory, scratch, (directory / "main.tf").read_text())
    extra = answers_of(blueprint, "main")
    if extra.is_file():
        answers.append(extra.read_text())
    (directory / "blueprint.tftest.hcl").write_text("\n".join([*answers, 'run "blueprint" {\n  command = apply\n}\n']))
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


# A domain can be only once in a Region of an account.
DOMAINS = {
    "aws_sesv2_email_identity": "email_identity", "aws_apigatewayv2_domain_name": "domain_name", "aws_api_gateway_domain_name": "domain_name",
    "aws_appsync_domain_name": "domain_name", "aws_cognito_user_pool_domain": "domain",
}

# The application of the projects that the gate makes. A name with it comes from the code and not from a mock answer.
APPLICATION = "gate"


MOCK_HINT = """
All answers of AWS are invented here, and every lookup of one kind gets the same one. Does an error speak of something that is
right in your code? Then never weaken the project. Give the right answer in tests/<layer>.auto.hcl of the project:

    override_data {
      target = module.<name>.data.<type>.<name>["<key>"]
      values = { <attribute> = "<value>" }
    }

The same with override_resource and target = module.<name>.<type>.<name>["<key>"] for what the project makes itself, such as an ID that must not be the
same twice. Is a module made with count? Then write module.<name>[0]."""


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
    # Domains come from env.hcl and not from a mock answer, also without the application in them.
    for resource in state.get("resources", []):
        value = resource["values"].get(DOMAINS.get(resource["type"], "")) if resource["mode"] == "managed" else None
        if value:
            found.add((resource["type"], str(value)))
        if resource["type"] == "aws_route53_record" and resource["values"].get("type") in ("A", "AAAA"):
            found.add((resource["type"], f"{resource['values'].get('name')} {resource['values'].get('type')} in {resource['values'].get('zone_id')}"))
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


def hard_case(blueprint):
    """Everything at once: all environments in one account, and prod in two Regions. The blueprint account has two accounts. Places stay as they are."""
    if new.has_places(blueprint):
        return None, {}
    home = re.search(r'(?m)^  region\s*=\s*"([^"]+)"', (blueprint / "envs/prod/env.hcl").read_text()).group(1)
    envs = [name for name in environments(blueprint) if name != "prod"] + [f"prod@{home}", "prod@us-east-1"]
    return envs, {"dev": "444455556666", "prod": "111122223333"} if blueprint.name == "account" else {"*": "111122223333"}


def test_states(directory):
    """Run the tests, and return the state after each run by its name."""
    result = verify.execute(["terraform", "test", "-json", "-verbose"], directory)
    if result.returncode:
        # The same again, for a message that people can read.
        verify.run(["terraform", "test"], directory)
        raise AssertionError(f"terraform test failed in {directory}\n{result.stderr}")
    states = {}
    for line in result.stdout.splitlines():
        event = json.loads(line)
        if event.get("type") == "test_state":
            found = event["test_state"]
            found = found if "root_module" in found else found.get("values", {})
            states[event["@testrun"]] = {**found.get("root_module", {}), "outputs": found.get("outputs", {})}
    return states


def layers_in_order(project):
    """Layers of a project in groups: each one after those that it needs, and one group side by side."""
    # The same layer of another place comes before too, and one check runs all places of a layer.
    needs = {path.stem: set(sources_of(path.read_text()).values()) - {path.stem} for path in (project / "layers").glob("*.hcl")}
    order, done = [], set()
    while len(done) < len(needs):
        ready = sorted(layer for layer in needs if layer not in done and needs[layer] <= done)
        if not ready:
            raise AssertionError(f"these layers need each other: {', '.join(sorted(set(needs) - done))}")
        order.append(ready)
        done |= set(ready)
    return order


def mark_policies(text):
    """Give each empty policy of the mock outputs a mark with its place, such as data.uploads_bucket.writer_policy_json."""
    lines, layer, path, labels = [], None, [], sources_of(text)
    for line in text.splitlines():
        dependency = re.match(r'dependency "(\w+)"', line)
        layer = labels[dependency.group(1)] if dependency else layer
        indent = len(line) - len(line.lstrip())
        opened = re.match(r'\s*"?([\w-]+)"?\s*=\s*\{', line)
        path = [(depth, name) for depth, name in path if depth < indent] if line.strip() else path
        inside = [name for _, name in path if name != "mock_outputs"] + ([opened.group(1)] if opened and line.rstrip().endswith("}") else [])

        def mark(match):
            return f'{match.group(1) or match.group(3)}"{{\\"{MARK}\\":\\"{".".join([layer or "", *inside, match.group(2) or match.group(4)])}\\"}}"'

        # A policy that somebody wrote into the mock would hide what the role really gets.
        lines.append(re.sub(r'((\w+_polic(?:y|ies)_jsons?)\s*=\s*)"(?:[^"\\]|\\.)*"|((\w+)\s*=\s*)"\{\}"', mark, line))
        if opened and not line.rstrip().endswith("}"):
            path.append((indent, opened.group(1)))
    return "\n".join(lines) + "\n"


def real_policies(value, states):
    """Put the policy that the earlier layer really gives in place of each mark."""
    if isinstance(value, dict):
        return {key: real_policies(item, states) for key, item in value.items()}
    if isinstance(value, list):
        return [real_policies(item, states) for item in value]
    if not isinstance(value, str) or f'"{MARK}"' not in value:
        return value
    layer, output, *path = json.loads(value)[MARK].split(".")
    found = states.get(layer, {}).get("outputs", {}).get(output, {}).get("value")
    for name in path:
        found = found.get(name) if isinstance(found, dict) else None
    return found if isinstance(found, str) else "{}"


# The key of a mark for an empty policy.
MARK = "from"

# Settings that decide the price, or how much of a limit of the account is used.
SIZE = re.compile(
    r"^(instance_class|instance_types?|node_type|cpu|memory|memory_size|desired_count|(min|max)_(capacity|size|ncus|concurrency)|capacity"
    r"|allocated_storage|size_in_gib|volume_size|iops|throughput|storage_class|billing_mode|engine|load_balancer_type|connectivity_type"
    r"|vpc_endpoint_type|multi_az|instance_count|number_of_(nodes|workers)|worker_type|max_vcpus|shard_count|retention_in_days"
    r"|backup_retention_period|architectures?|cpu_architecture|capacity_provider|scalable_dimension|enable_performance_insights"
    r"|performance_insights_enabled)$"
)


def sizes(value, found=None):
    """Settings of a resource that say how big it is."""
    found = {} if found is None else found
    for key, item in value.items() if isinstance(value, dict) else ():
        for entry in item if isinstance(item, list) else [item]:
            if isinstance(entry, dict):
                sizes(entry, found)
            elif SIZE.match(key) and entry not in (None, "", 0, False):
                found.setdefault(key, []).append(entry)
    return found


def in_modules(state, address=""):
    """(address, resources) of each module of a state."""
    yield address, [item for item in state.get("resources", []) if item["mode"] == "managed"]
    for child in state.get("child_modules", []):
        yield from in_modules(child, child["address"])


def roles_in(state):
    """Every role with its rights. A role and its policies are in the same module."""
    found = []
    for address, resources in in_modules(state):
        values = {kind: [item["values"] for item in resources if item["type"] == kind] for kind in {i["type"] for i in resources}}
        for role in values.get("aws_iam_role", []):
            policies = values.get("aws_iam_role_policy", []) + values.get("aws_iam_policy", [])
            attached = {item.get("policy_arn") for item in values.get("aws_iam_role_policy_attachment", [])}
            found.append({
                "name": role.get("name"),
                "module": address,
                "trust": json.loads(role.get("assume_role_policy") or "{}").get("Statement", []),
                "statements": [
                    statement for policy in policies
                    for statement in as_list(json.loads(policy.get("policy") or "{}").get("Statement", []))
                ],
                "managed_policies": sorted(arn for arn in attached if arn and ":iam::aws:policy/" in arn),
            })
    return found


# Whoever does this with encrypted data also needs the key, and every module encrypts with your key by default.
KEYED = (
    "sqs:SendMessage", "sqs:ReceiveMessage", "sns:Publish", "s3:GetObject", "s3:PutObject", "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:GetRecords",
    "kinesis:PutRecord", "kinesis:GetRecords", "secretsmanager:GetSecretValue", "events:PutRawEvents",
)


def without_key(state, text):
    """Roles that send or read data, and may use no key. AWS then refuses the first message, and no mock answer shows it."""
    found = []
    for role in roles_in(state):
        allowed = [str(action).lower() for item in role["statements"] if item.get("Effect") == "Allow" for action in as_list(item.get("Action"))]
        uses = [action for action in KEYED if any(fnmatch.fnmatchcase(action.lower(), pattern) for pattern in allowed)]
        # A role outside of a module has no address of one.
        call = role["module"].partition("module.")[2].partition(".")[0].partition("[")[0] or "main"
        if uses and not any(action.startswith("kms:") or action == "*" for action in allowed) and f"# no key needed: {call}" not in text:
            found.append(
                f"the role {role['name']} of module.{call} may use {', '.join(uses)}, and no key. Give the module the key of the other side, such as"
                f" target_kms_key_arns or kms_key_arn. Has the other side a key of AWS? Then write # no key needed: {call}"
            )
    return found


def logs_without_key(state):
    """Encrypted log groups that no key of this layer allows. AWS refuses to make such a group."""
    items = [item for _, resources in in_modules(state) for item in resources]
    policies = [json.loads(item["values"].get("policy") or "{}") for item in items if item["type"] == "aws_kms_key_policy"]
    places = []
    for statement in [statement for policy in policies for statement in as_list(policy.get("Statement"))]:
        principal = statement.get("Principal")
        services = as_list(principal.get("Service")) if isinstance(principal, dict) else []
        if any(str(service).startswith("logs.") for service in services):
            named = [
                arn for test in (statement.get("Condition") or {}).values() for key, arns in test.items()
                if key.lower() == "kms:encryptioncontext:aws:logs:arn" for arn in as_list(arns)
            ]
            places += [str(arn).partition(":log-group:")[2].removesuffix(":*") or "*" for arn in named] or ["*"]
    if not policies:
        return []
    names = {
        item["values"]["name"] for item in items
        if item["type"] == "aws_cloudwatch_log_group" and item["values"].get("kms_key_id") and item["values"].get("name")
    }
    return [
        f"the key of this layer does not allow CloudWatch the log group {name}: add it to the statement logs in key_policy_statements, as an ARN"
        for name in sorted(names) if not any(fnmatch.fnmatchcase(name, place) for place in places)
    ]


def as_list(value):
    return value if isinstance(value, list) else [value]


def expected_of(state):
    """What the code of the app must match: names of variables, never their values, and how it is started and called."""
    found = []
    for address, resources in in_modules(state):
        for item in resources:
            kind, values, entry = item["type"], item["values"], {}
            if kind == "aws_lambda_function":
                variables = (as_list(values.get("environment") or [{}])[0] or {}).get("variables") or {}
                entry = {key: values.get(key) for key in ("handler", "runtime", "timeout") if values.get(key)} | {"variables": sorted(variables)}
            elif kind == "aws_ecs_task_definition":
                containers = json.loads(values.get("container_definitions") or "[]")
                entry = {"containers": {
                    container["name"]: {
                        "ports": [port.get("containerPort") for port in container.get("portMappings") or []],
                        "variables": sorted(variable["name"] for part in ("environment", "secrets") for variable in container.get(part) or []),
                    } for container in containers
                }}
            elif kind == "aws_batch_job_definition" and values.get("container_properties"):
                container = json.loads(values["container_properties"])
                entry = {"command": container.get("command") or [], "variables": sorted(
                    variable["name"] for part in ("environment", "secrets") for variable in container.get(part) or [])}
            elif kind == "aws_lb_target_group":
                entry = {"port": values.get("port"), "health_path": (as_list(values.get("health_check") or [{}])[0] or {}).get("path")}
            elif kind == "aws_apigatewayv2_route":
                entry = {"route": values.get("route_key"), "login": values.get("authorization_type")}
            if entry:
                found.append({"address": item["address"], **entry})
    return found


def report_of(project, chain):
    """What each environment gets, for estimates of price and limits, and what each role may do. No value of a secret is in it."""
    application = re.search(r'(?m)^  application\s*=\s*"([^"]+)"', (project / "project.hcl").read_text()).group(1)
    text = {}
    for name, place in chain.items():
        text[name] = {key: place[key] for key in ("account", "region")} | {
            "layers": {
                layer: {
                    "resources": [
                        {"address": item["address"], "type": item["type"]} | ({"size": size} if (size := sizes(item["values"])) else {})
                        for _, resources in in_modules(state) for item in resources
                    ],
                    "roles": roles_in(state),
                    "code": expected_of(state),
                }
                for layer, state in place["layers"].items()
            }
        }
    report = json.dumps({"project": application, "environments": text}, indent=1, sort_keys=True)
    # The check gives the application another name.
    return re.sub(rf"\b{stand_in(application)}\b", application, report) + "\n"


def at_home(text, home, first_region):
    """Invented ARNs in the account and Region of one environment. They are in the first Region of the project, or still in the one of the blueprint."""
    account, region = home
    return text.replace(first_region, region).replace(verify.MOCKS_REGION, region).replace(verify.MOCKS_ACCOUNT, account)


def zones_in(value, name=""):
    """Zones of an input named zones, also inside another one, such as network = { zones = [...] }."""
    if isinstance(value, dict):
        return [zone for key, item in value.items() for zone in zones_in(item, key)]
    return value if name == "zones" and isinstance(value, list) else []


def stack_checks(blueprint, scratch, layer, chain=None):
    """Apply one layer of every environment.

    chain keeps the state of each layer, by environment. With it a layer gets the real policies of the layers before.
    """
    project = scratch / "blueprints" / blueprint.name
    stack = project / "stacks" / layer
    groups, homes, texts, zones = {}, {}, {}, {}
    placed = new.has_places(project)
    for name in environments(project):
        if not (project / "envs" / name / layer).is_dir():
            continue
        config = render(project, name, layer)
        providers = "\n".join(block["contents"] for _, block in sorted(config["generate"].items()) if not block.get("disable"))
        home = tuple(re.search(rf'{key}\s*=\s*\[?"([^"]+)"', providers).group(1) for key in ("allowed_account_ids", "region"))
        homes[name] = home
        # The mock outputs of the layers before are all in one place. Move them to the place of this environment.
        moved = json.dumps(config["inputs"])
        if not placed:
            moved = at_home(moved, home, next(iter(homes.values()))[1])
        before = {}
        # A place reads outputs of other places. Its own layers win.
        for place in [*(chain or {}).values(), (chain or {}).get(name, {})] if placed else [(chain or {}).get(name, {})]:
            before |= place.get("layers", {})
        config["inputs"] = real_policies(json.loads(moved), before)
        for zone in zones_in(config["inputs"]):
            zones.setdefault(home, {})[zone] = True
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
    extra = answers_of(blueprint, layer)
    scan(stack)
    # Each account and Region answers for itself, so it has a test file of its own.
    for (account, region), (providers, runs) in groups.items():
        text = f'{providers}\n{known}\n{(stack / "main.tf").read_text()}'
        answers = verify.mock_answers(stack, scratch, text, account, tuple(zones.get((account, region), ())))
        # A provider without a mock would be the real one.
        wanted, made = len(re.findall(r'(?m)^\s*provider "', providers)), "\n".join(answers).count('mock_provider "aws"')
        if wanted != made:
            raise AssertionError(f"root.hcl makes {wanted} providers, and {made} of them have a mock. Terraform does not start like this")
        if extra.is_file():
            text = extra.read_text()
            answers.append(text if placed else at_home(text, (account, region), next(iter(homes.values()))[1]))
        (stack / "providers.tf").write_text(providers)
        (stack / f"{account}-{region}.tftest.hcl").write_text("\n".join([*answers, *runs]))
    verify.run(["terraform", "init", "-backend=false", "-input=false"], stack)
    verify.run(["terraform", "validate"], stack)
    states = test_states(stack)
    if chain is not None:
        for name, (account, region) in homes.items():
            # After the second step everything is there.
            state = states.get(f"{name}_second_step") or states.get(name, {})
            chain.setdefault(name, {"account": account, "region": region, "layers": {}})["layers"][layer] = state
    # Another environment has the same gap.
    text = (stack / "main.tf").read_text()
    found = next(filter(None, (without_key(state, text) + logs_without_key(state) for state in states.values())), [])
    if found:
        raise AssertionError("; ".join(found))
    return {name: (*home, names_in(states.get(name, {}))) for name, home in homes.items()}


def touched(blueprints, files):
    """The blueprints with a changed file or module. All of them when the gate, or what every project gets, changed."""
    shared = [name for name in files if name.startswith("blueprints/") and name.split("/")[1] not in [p.name for p in blueprints] and not name.endswith(".md")]
    if shared or any(name.startswith(("tests/", ".tflint.hcl")) for name in files):
        return blueprints
    modules = {module.relative_to(verify.ROOT).as_posix() for module in verify.touched(verify.modules(), files)}
    return [
        blueprint for blueprint in blueprints
        if any(name.startswith(f"blueprints/{blueprint.name}/") for name in files)
        or modules & {found["path"] for path in blueprint.rglob("*.tf") for found in verify.PUBLIC_SOURCE.finditer(path.read_text())}
    ]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--blueprint", action="append", default=[], help="name; repeatable. Default: all")
    parser.add_argument("--project", help="folder of a project that blueprints/new.py made")
    parser.add_argument("--report", help="with --project: file for what each environment gets and what each role may do")
    parser.add_argument("--static-only", action="store_true", help="no tools")
    parser.add_argument("--changed", metavar="BASE", help="only blueprints that differ from this branch, such as origin/main, or use a module that does")
    args = parser.parse_args()
    if args.report and (not args.project or args.static_only):
        parser.error("--report needs --project, and not --static-only")
    chain = {}
    # project/ has the files that every project gets from blueprints/new.py.
    found = [p for p in sorted(BLUEPRINTS.iterdir()) if p.is_dir() and p.name not in ("project", "__pycache__")]
    blueprints = [p for p in found if not args.blueprint or p.name in args.blueprint]
    failures = [f"no blueprint {name!r}" for name in args.blueprint if name not in [p.name for p in found]]
    if args.changed:
        blueprints = touched(blueprints, verify.changed_files(args.changed))
    if args.project:
        blueprints = [Path(args.project).resolve()]
        if not is_project(blueprints[0]) or not environments(blueprints[0]):
            print(f"ERROR: {args.project} has no project.hcl and envs/*/env.hcl", file=sys.stderr)
            return 1
    failures += shape_checks(blueprints[0], blueprints[0].name) if args.project else [error for blueprint in blueprints for error in static_checks(blueprint)]
    if not args.static_only and not failures:
        missing = [tool for tool in ("terraform", "terragrunt", "tflint", "trivy") if not shutil.which(tool)]
        if missing:
            failures.append(f"not installed: {', '.join(missing)}")
        else:
            with tempfile.TemporaryDirectory() as directory:
                scratch = Path(directory).resolve()
                verify.scratch_copy(scratch)
                for blueprint in blueprints:
                    target = scratch / "blueprints" / blueprint.name
                    if args.project:
                        shutil.copytree(blueprint, target, ignore=shutil.ignore_patterns(".terra*", ".git"))
                        # Mock answers have names of a shop. With its own name the project cannot look like them.
                        text = (target / "project.hcl").read_text()
                        (target / "project.hcl").write_text(
                            re.sub(r'(?m)^(  application\s*=\s*)"([^"]+)"', lambda found: f'{found[1]}"{stand_in(found[2])}"', text)
                        )
                    elif is_project(blueprint):
                        envs, accounts = hard_case(blueprint)
                        new.create(blueprint.name, target, envs, APPLICATION, accounts=accounts)
                    else:
                        shutil.copytree(blueprint, target, ignore=shutil.ignore_patterns(".terra*"))
                for tf in (scratch / "blueprints").rglob("*.tf"):
                    tf.write_text(verify.localise_sources(tf.read_text(), scratch, tf.parent))
                verify.prepare_tools(scratch)

                def check(job):
                    blueprint, layer = job
                    try:
                        if not layer:
                            single_checks(blueprint, scratch)
                            return []
                        found = stack_checks(blueprint, scratch, layer, chain if args.project else None)
                        return [f"{blueprint.name}/{layer}: {item}" for item in collisions(found)]
                    except AssertionError as exc:
                        return [f"{blueprint.name}/{layer or 'main.tf'}: {exc}"]

                def check_project(project):
                    """Each layer needs the policies of the ones before."""
                    copy, found = scratch / "blueprints" / project.name, []
                    for path in (copy / "layers").glob("*.hcl"):
                        path.write_text(mark_policies(path.read_text()))
                    with ThreadPoolExecutor(3) as pool:
                        for layers in layers_in_order(copy):
                            found += [item for items in pool.map(check, [(project, layer) for layer in layers]) for item in items]
                    return found

                jobs = [(p, None) for p in blueprints if not is_project(p)]
                jobs += [
                    (p, layer.name) for p in blueprints if is_project(p)
                    for layer in sorted((p / "stacks").iterdir()) if layer.is_dir()
                ]
                for blueprint in blueprints:
                    try:
                        verify.run(["terraform", "fmt", "-check", "-recursive", "."], scratch / "blueprints" / blueprint.name)
                        verify.run(["terragrunt", "hcl", "fmt", "--check", "--log-disable"], scratch / "blueprints" / blueprint.name)
                    except AssertionError as exc:
                        failures.append(str(exc))
                if args.project:
                    failures.extend(check_project(blueprints[0]))
                else:
                    with ThreadPoolExecutor(6) as pool:
                        failures.extend(item for found in pool.map(check, jobs) for item in found)
    if failures:
        print("\n".join(f"ERROR: {item}" for item in failures), file=sys.stderr)
        if args.project and any("Error: " in item for item in failures):
            print(MOCK_HINT, file=sys.stderr)
        return 1
    if args.report:
        Path(args.report).write_text(report_of(blueprints[0], chain))
        print(f"What each environment gets is in {args.report}")
    print(f"Validated {len(blueprints)} {'project' if args.project else 'blueprints'}: " + ", ".join(f"{p.name} ({', '.join(environments(p)) or 'once'})" for p in blueprints))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
