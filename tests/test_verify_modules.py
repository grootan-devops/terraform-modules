"""Regression tests for the native module documentation contract."""

import re
import shutil
import subprocess
import tempfile
import time
import unittest
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import verify_modules


class PublicSourceContractTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        original_root = verify_modules.ROOT
        verify_modules.ROOT = Path(self.temp.name)
        self.addCleanup(setattr, verify_modules, "ROOT", original_root)
        self.module = verify_modules.ROOT / "modules/aws/network/vpc"
        self.module.mkdir(parents=True)
        (self.module / "versions.tf").write_text(
            'terraform { required_version = ">= 1.17.0" '
            'required_providers { aws = { source = "hashicorp/aws" } } }\n'
        )
        (self.module / "variables.tf").write_text(
            'variable "application" {}\nvariable "environment" {}\n'
        )
        (self.module / "locals.tf").write_text('locals { tags = {} }\n')
        (self.module / "tests").mkdir()
        (self.module / "tests/unit.tftest.hcl").write_text('run "plan" {}\n')

    def findings_for_source(self, source):
        (self.module / "README.md").write_text(
            f'```hcl\nmodule "vpc" {{\n  source = "{source}"\n}}\n```\n'
        )
        return verify_modules.contract_checks(self.module)

    def test_stable_semver_tags_do_not_depend_on_literal_1_0_0(self):
        for tag in ("1.0.0", "1.2.0", "10.3.42", "1.2.0&depth=1", "<version>", "<version>&depth=1"):
            with self.subTest(tag=tag):
                source = (
                    "git::https://github.com/grootan-devops/terraform-modules.git//"
                    f"modules/aws/network/vpc?ref={tag}"
                )
                self.assertEqual(self.findings_for_source(source), [])

    def test_branch_relative_and_wrong_module_sources_fail(self):
        for source in (
            "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=main",
            "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=1.2.0-rc1",
            "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=01.2.0",
            "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/vpc?ref=<tag>",
            "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/network/alb?ref=1.2.0",
            "./",
        ):
            with self.subTest(source=source):
                findings = self.findings_for_source(source)
                self.assertTrue(any("public Git source pinned" in item for item in findings))

    def test_aws_terraform_floor_is_1_17(self):
        source = (
            "git::https://github.com/grootan-devops/terraform-modules.git//"
            "modules/aws/network/vpc?ref=1.5.0"
        )
        for version, ok in ((">= 1.9.0", False), (">= 1.16.5", False), (">= 1.17.0", True), (">= 1.18.0", True)):
            with self.subTest(version=version):
                (self.module / "versions.tf").write_text(
                    f'terraform {{ required_version = "{version}" '
                    'required_providers { aws = { source = "hashicorp/aws" } } }\n'
                )
                findings = self.findings_for_source(source)
                self.assertEqual(
                    "modules/aws/network/vpc: Terraform >= 1.17.0 contract is missing" in findings,
                    not ok,
                )

    def test_unused_data_source_is_found_outside_data_tf(self):
        (self.module / "iam.tf").write_text('data "aws_caller_identity" "current" {}\n')
        source = (
            "git::https://github.com/grootan-devops/terraform-modules.git//"
            "modules/aws/network/vpc?ref=1.0.0"
        )
        findings = self.findings_for_source(source)
        self.assertTrue(any("unused data source data.aws_caller_identity.current" in item
                            for item in findings))

        (self.module / "locals.tf").write_text(
            'locals { tags = { Account = data.aws_caller_identity.current.account_id } }\n'
        )
        self.assertEqual(self.findings_for_source(source), [])


class ProviderFamilyContractTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        original_root = verify_modules.ROOT
        verify_modules.ROOT = Path(self.temp.name)
        self.addCleanup(setattr, verify_modules, "ROOT", original_root)

    def write_module(self, rel, provider="oneuptime/oneuptime", body="", readme=None):
        module = verify_modules.ROOT / rel
        module.mkdir(parents=True)
        (module / "main.tf").write_text(
            'terraform { required_version = ">= 1.9.0" '
            f'required_providers {{ oneuptime = {{ source = "{provider}" }} }} }}\n{body}'
        )
        if readme is None:
            readme = (
                "git::https://github.com/grootan-devops/terraform-modules.git//"
                f"{rel}?ref=1.5.0\""
            )
        (module / "README.md").write_text(readme)
        (module / "tests").mkdir()
        (module / "tests/unit.tftest.hcl").write_text('run "plan" {}\n')
        return module

    def write_parent(self, rel="modules/oneuptime"):
        parent = verify_modules.ROOT / rel
        parent.mkdir(parents=True, exist_ok=True)
        (parent / "main.tf").write_text('module "area" { source = "./area" }\n')

    def test_oneuptime_module_uses_label_governance_without_environment(self):
        module = self.write_module(
            "modules/oneuptime",
            body='variable "application" {}\nlocals {}\nresource "oneuptime_label" "this" {}\n',
        )
        self.assertEqual(verify_modules.contract_checks(module), [])

    def test_oneuptime_module_without_its_provider_or_labels_fails(self):
        module = self.write_module(
            "modules/oneuptime",
            provider="hashicorp/aws",
            body='variable "application" {}\nlocals { tags = {} }\nresource "aws_s3_bucket" "this" {}\n',
        )
        findings = verify_modules.contract_checks(module)
        self.assertIn("modules/oneuptime: oneuptime/oneuptime provider contract is missing", findings)
        self.assertIn(
            "modules/oneuptime: local naming/oneuptime_label governance contract is missing", findings
        )

    def test_aws_module_still_requires_environment_and_tags(self):
        module = self.write_module(
            "modules/aws/network/vpc",
            provider="hashicorp/aws",
            body='variable "application" {}\nresource "aws_vpc" "this" {}\n',
        )
        findings = verify_modules.contract_checks(module)
        self.assertIn(
            "modules/aws/network/vpc: required governance variable 'environment' is missing", findings
        )
        self.assertIn(
            "modules/aws/network/vpc: local naming/tags governance contract is missing", findings
        )

    def test_nested_module_skips_parent_governance_and_published_example(self):
        self.write_parent()
        module = self.write_module(
            "modules/oneuptime/alerts",
            body='resource "oneuptime_alert_owner_rule" "this" {}\n',
            readme="# Alerts\n",
        )
        self.assertEqual(verify_modules.contract_checks(module), [])

        (module / "README.md").unlink()
        self.assertEqual(
            verify_modules.contract_checks(module),
            ["modules/oneuptime/alerts: README.md is missing"],
        )

    def test_module_without_a_parent_module_is_not_nested(self):
        module = self.write_module(
            "modules/oneuptime/alerts",
            body='resource "oneuptime_alert_owner_rule" "this" {}\n',
            readme="# Alerts\n",
        )
        self.assertIn(
            "modules/oneuptime/alerts: required governance variable 'application' is missing",
            verify_modules.contract_checks(module),
        )

    def test_nested_module_with_resources_still_requires_its_provider(self):
        self.write_parent()
        module = self.write_module(
            "modules/oneuptime/monitors",
            provider="hashicorp/aws",
            body='data "oneuptime_monitor_status" "offline" {}\n'
            'output "id" { value = data.oneuptime_monitor_status.offline.id }\n',
            readme="# Monitors\n",
        )
        self.assertEqual(
            verify_modules.contract_checks(module),
            ["modules/oneuptime/monitors: oneuptime/oneuptime provider contract is missing"],
        )

    def test_resource_free_module_needs_no_provider(self):
        self.write_parent()
        module = verify_modules.ROOT / "modules/oneuptime/workflows-templates/teams"
        module.mkdir(parents=True)
        (module / "versions.tf").write_text('terraform { required_version = ">= 1.9.0" }\n')
        (module / "outputs.tf").write_text('output "workflow_configs" { value = {} }\n')
        (module / "README.md").write_text("# Teams\n")
        (module / "tests").mkdir()
        (module / "tests/unit.tftest.hcl").write_text('run "plan" {}\n')
        self.assertEqual(verify_modules.contract_checks(module), [])

    def test_module_without_a_native_test_suite_fails(self):
        module = self.write_module(
            "modules/oneuptime",
            body='variable "application" {}\nlocals {}\nresource "oneuptime_label" "this" {}\n',
        )
        (module / "tests/unit.tftest.hcl").unlink()
        self.assertEqual(
            verify_modules.contract_checks(module),
            ["modules/oneuptime: tests/*.tftest.hcl is missing"],
        )

        # Suites live in tests/; a file in the module root does not count.
        (module / "unit.tftest.hcl").write_text('run "plan" {}\n')
        self.assertEqual(
            verify_modules.contract_checks(module),
            ["modules/oneuptime: tests/*.tftest.hcl is missing"],
        )

    def test_unknown_provider_family_is_reported(self):
        module = self.write_module("modules/azure/storage/account", provider="hashicorp/azurerm")
        self.assertEqual(
            verify_modules.contract_checks(module),
            ["modules/azure/storage/account: provider family 'azure' has no contract in FAMILIES"],
        )


README_SECTIONS = """# AWS Example Module
Provisions an example.

## At a glance
## Connects to
## Used by
## Values by environment
## Architecture & Managed Resources
## Security & Compliance Guardrails
## Requirements & Providers
## Usage Example
[`examples/main.tf`](examples/main.tf)
## Inputs Specification
## Outputs Specification
"""


class ProviderVersionTests(unittest.TestCase):
    def test_providers_are_downloaded_in_a_version_that_the_modules_allow(self):
        with tempfile.TemporaryDirectory() as folder:
            modules = Path(folder)
            for name, limit in {"a": ">= 18.2.1, < 19.0.0", "b": ">= 18.3.0, < 19.0.0"}.items():
                (modules / name).mkdir()
                (modules / name / "main.tf").write_text(
                    f'terraform {{\n  required_providers {{\n    x = {{\n      source  = "o/x"\n      version = "{limit}"\n    }}\n  }}\n}}\n'
                )
            self.assertEqual(verify_modules.provider_versions("o/x", modules), "< 19.0.0, >= 18.2.1, >= 18.3.0")
            self.assertEqual(verify_modules.provider_versions("o/y", modules), "")


class RebuiltModuleStandardTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name).resolve()
        for name in ("ROOT", "MODULES"):
            original = getattr(verify_modules, name)
            self.addCleanup(setattr, verify_modules, name, original)
        verify_modules.ROOT = root
        verify_modules.MODULES = root / "modules"
        self.module = root / "modules/aws/messaging/queue"
        self.module.mkdir(parents=True)
        (self.module / "variables.tf").write_text(
            'variable "application" {}\nvariable "environment" {}\nvariable "name" {}\n'
        )
        (self.module / "README.md").write_text(README_SECTIONS)
        (self.module / "examples").mkdir()
        (self.module / "examples/main.tf").write_text("module \"q\" {}\n")

    def findings(self):
        return verify_modules.standard_checks(self.module)

    def add(self, filename, text):
        (self.module / filename).write_text(text)

    def test_examples_are_not_modules(self):
        (self.module / "main.tf").write_text('resource "aws_sqs_queue" "this" {}\n')
        self.assertEqual(verify_modules.modules(), [self.module])

    def test_example_directory_is_checked_through_its_parent(self):
        self.assertEqual(
            verify_modules.example_directories(self.module),
            [self.module / "examples"],
        )

    def test_compliant_rebuilt_module_has_no_findings(self):
        self.assertEqual(self.findings(), [])

    def test_old_module_without_examples_is_not_checked(self):
        shutil.rmtree(self.module / "examples")
        (self.module / "README.md").write_text("# Old\n")
        self.add("variables.tf", 'variable "region" {}\n')
        self.assertEqual(self.findings(), [])

    def test_standard_rejects_region_variable(self):
        self.add("extra.tf", 'variable "region" {\n  type = string\n}\n')
        self.assertTrue(any("region" in item for item in self.findings()))

    def test_standard_rejects_provider_block(self):
        self.add("extra.tf", 'provider "aws" {\n  region = "us-east-1"\n}\n')
        self.assertTrue(any("provider block" in item for item in self.findings()))

    def test_standard_rejects_moved_and_removed_blocks(self):
        self.add("extra.tf", 'moved {\n  from = a.b\n  to   = a.c\n}\n')
        self.assertTrue(any("moved" in item for item in self.findings()))
        self.add("extra.tf", 'removed {\n  from = a.b\n}\n')
        self.assertTrue(any("removed" in item for item in self.findings()))

    def test_standard_rejects_top_level_create(self):
        self.add("extra.tf", 'variable "create" {\n  type = bool\n}\n')
        self.assertTrue(any("top-level create" in item for item in self.findings()))

    def test_standard_rejects_is_prod(self):
        self.add("extra.tf", "locals {\n  is_prod = var.environment == \"prod\"\n}\n")
        self.assertTrue(any("is_prod" in item for item in self.findings()))

    def test_comments_do_not_trigger_forbidden_patterns(self):
        self.add("extra.tf", '# no provider "aws" {, no variable "region", no is_prod here\n')
        self.assertEqual(self.findings(), [])

    def test_alarms_need_an_output(self):
        self.add("alarms.tf", 'module "alarms" {\n  source = "../../observability/cloudwatch/alarm"\n}\n')
        self.assertTrue(any("alarm_arns" in error for error in self.findings()))

    def test_a_key_must_let_alerts_through(self):
        topic = (
            'module "topic" {\n  source      = "x//modules/aws/integration/sns?ref=1"\n  kms_key_arn = module.key.arn\n'
            '  policy_statements = {\n    a = {\n      service_principals = ["events.amazonaws.com"]\n    }\n  }\n}\n'
        )

        def key(rules):
            return f'module "key" {{\n  source = "x//modules/aws/security/kms?ref=1"\n\n  service_principals = {{\n{rules}  }}\n}}\n'

        alarms = '    alarms = {\n      service         = "cloudwatch.amazonaws.com"\n      source_accounts = [local.account_id]\n    }\n'
        good = '    alerts = {\n      service            = "events.amazonaws.com"\n      encryption_context = { "aws:sns:topicArn" = local.arn }\n    }\n'
        loop = (
            '    for service in ["cloudwatch", "events"] : service => {\n      service         = "${service}.amazonaws.com"\n'
            '      source_accounts = [local.account_id]\n    }\n'
        )
        self.assertEqual(verify_modules.alert_key_errors(key(alarms + good) + topic), [])
        for bad in (loop, good.replace('encryption_context = { "aws:sns:topicArn" = local.arn }', "source_accounts = [local.account_id]")):
            self.assertEqual(len(verify_modules.alert_key_errors(key(alarms + bad if bad is not loop else bad) + topic)), 1)
        self.assertEqual(verify_modules.alert_key_errors(key(loop)), [], "without a topic there is no alert")

        def by_name(conditions):
            return key(alarms).replace("service_principals", "aws_services", 1).replace(alarms, f'    alerts = {{\n      services   = ["sns", "events"]\n{conditions}    }}\n')

        account = '      conditions = [{ test = "StringEquals", variable = "aws:SourceAccount", values = [local.account_id] }]\n'
        self.assertEqual(verify_modules.alert_key_errors(by_name("") + topic), [])
        self.assertEqual(len(verify_modules.alert_key_errors(by_name(account) + topic)), 1)

    def test_standard_requires_name_variable(self):
        self.add("variables.tf", 'variable "application" {}\nvariable "environment" {}\n')
        self.assertTrue(any("'name'" in item for item in self.findings()))

    def test_standard_requires_the_example(self):
        (self.module / "examples/main.tf").unlink()
        self.assertTrue(any("examples/main.tf is missing" in item for item in self.findings()))

    def test_the_readme_links_to_the_example_and_never_repeats_it(self):
        lines = "\n".join(f'  input_{number} = "{number}"' for number in range(20))
        self.add("examples/main.tf", f'module "q" {{\n{lines}\n}}\n')
        self.assertEqual(self.findings(), [])
        copy = f'\n```hcl\nmodule "q" {{\n{lines.replace("  ", "    ")}\n  own = 1\n}}\n```\n'
        self.add("README.md", README_SECTIONS + copy)
        self.assertTrue(any("repeats the example" in item for item in self.findings()))
        self.add("README.md", README_SECTIONS + '\n```hcl\nmodule "q" {\n  input_1 = "1"\n}\n```\n')
        self.assertEqual(self.findings(), [], "a short snippet that explains one feature is fine")
        self.add("README.md", README_SECTIONS.replace("](examples/main.tf)", "]"))
        self.assertTrue(any("must link to examples/main.tf" in item for item in self.findings()))

    def test_a_module_has_only_one_example(self):
        (self.module / "examples/mysql").mkdir()
        self.add("examples/mysql/main.tf", "\n")
        self.assertEqual(len(self.findings()), 1)
        self.assertIn("examples/mysql is not allowed", self.findings()[0])

    def test_every_module_accepts_the_same_environments(self):
        self.add("variables.tf", 'variable "environment" {\n  condition = contains(["dev", "prod"], var.environment)\n}\n')
        self.assertEqual(len(verify_modules.environment_checks(self.module)), 1)
        names = ", ".join(f'"{name}"' for name in verify_modules.catalog.ENVIRONMENTS)
        self.add("variables.tf", f'variable "environment" {{\n  condition = contains([{names}], var.environment)\n}}\n')
        self.assertEqual(verify_modules.environment_checks(self.module), [])

    def test_readme_must_have_every_section_in_order(self):
        for heading in README_SECTIONS.splitlines()[3:]:
            if not heading.startswith("#"):
                continue
            with self.subTest(heading=heading):
                self.add("README.md", README_SECTIONS.replace(heading + "\n", ""))
                self.assertTrue(any(heading in item for item in self.findings()))
        self.add("README.md", README_SECTIONS.replace(
            "## Inputs Specification\n## Outputs Specification\n",
            "## Outputs Specification\n## Inputs Specification\n",
        ))
        self.assertTrue(any("Outputs Specification" in item for item in self.findings()))

    def test_missing_readme_is_left_to_contract_checks(self):
        (self.module / "README.md").unlink()
        self.assertEqual(self.findings(), [])

    def test_example_is_applied_with_an_own_id_for_each_network(self):
        scratch = self.scratch()
        directory = scratch / "modules/aws/messaging/queue/examples"
        (directory / "main.tf").write_text(
            'locals {\n  home = "us-east-1"\n}\n\nprovider "aws" {\n  region = local.home\n}\n\n'
            'provider "aws" {\n  alias  = "spare"\n  region = "eu-central-1"\n\n  assume_role {\n'
            '    role_arn = "arn:aws:iam::444455556666:role/terraform"\n  }\n}\n\n'
            'module "one" {\n  source = "../../../network/vpc/"\n}\n\nmodule "two" {\n  source = "../../../network/vpc/"\n}\n'
        )
        self.patch(verify_modules, "MOCKS", Path(verify_modules.__file__).parent / "mocks/aws.tfmock.hcl")
        verify_modules.example_test(directory, scratch)
        text = (directory / "example.tftest.hcl").read_text()
        self.assertIn("mocks/111122223333/us-east-1", text)
        self.assertIn("mocks/444455556666/eu-central-1", text)
        self.assertIn('alias  = "spare"', text)
        ids = [line for line in text.splitlines() if " id = " in line]
        self.assertEqual(len(set(ids)), 2)
        self.assertNotIn("eu-west-1", (scratch / "mocks/111122223333/us-east-1/aws.tfmock.hcl").read_text())
        self.assertNotIn("111122223333", (scratch / "mocks/444455556666/eu-central-1/aws.tfmock.hcl").read_text())

    def sandbox_test(self, text):
        (self.module / "tests/sandbox").mkdir(parents=True)
        (self.module / "tests/sandbox/integration.tftest.hcl").write_text(text)
        scratch = self.scratch()
        self.patch(verify_modules, "MOCKS", Path(verify_modules.__file__).parent / "mocks/aws.tfmock.hcl")
        target = scratch / self.module.relative_to(verify_modules.ROOT)
        return target, scratch

    def test_a_rehearsal_never_has_a_real_provider(self):
        target, scratch = self.sandbox_test(
            'variable "sandbox_zone" {\n  type = string\n}\n\nprovider "aws" {}\n\n'
            'provider "aws" {\n  alias  = "spare"\n  region = "us-west-2"\n}\n\n'
            'run "main" {\n  variables {\n    zone = var.sandbox_zone\n  }\n\n  assert {\n    condition     = output.id == "real"\n'
            '    error_message = "AWS must answer."\n  }\n}\n\n'
            'run "aws_refuses" {\n  expect_failures = [aws_sqs_queue.this]\n}\n\n'
            'run "module_refuses" {\n  expect_failures = [var.zone]\n}\n'
        )
        self.assertEqual(verify_modules.rehearsal(target, self.module, scratch), ["sandbox_zone"])
        text = (target / "tests/rehearsal/integration.tftest.hcl").read_text()
        self.assertNotRegex(text, r'(?m)^\s*provider "')
        self.assertEqual(text.count('mock_provider "aws"'), 2)
        self.assertIn("mocks/111122223333/us-west-2", text)
        self.assertNotIn("assert {", text)
        self.assertNotIn("aws_refuses", text)
        self.assertIn("module_refuses", text)
        self.assertIn('provider "aws" {}', (target / "tests/sandbox/integration.tftest.hcl").read_text())

    def test_a_sandbox_test_without_a_provider_is_not_run(self):
        target, scratch = self.sandbox_test('run "main" {\n}\n')
        with self.assertRaisesRegex(AssertionError, "needs provider"):
            verify_modules.rehearsal(target, self.module, scratch)

    def test_answers_for_one_run_of_a_rehearsal(self):
        (self.module / "tests").mkdir(exist_ok=True)
        (self.module / "tests/sandbox.auto.hcl").write_text(
            'run "setup" {\n  override_resource {\n    target = aws_kms_key.this\n  }\n}\n\noverride_data {\n  target = data.aws_region.current\n}\n'
        )
        target, scratch = self.sandbox_test('provider "aws" {}\n\nrun "setup" {\n}\n\nrun "main" {\n}\n')
        verify_modules.rehearsal(target, self.module, scratch)
        setup, main = (target / "tests/rehearsal/integration.tftest.hcl").read_text().split('run "main"')
        self.assertIn("aws_kms_key.this", setup)
        self.assertNotIn("aws_kms_key.this", main)
        self.assertIn("data.aws_region.current", main)

    def test_the_second_subnet_of_each_group_has_another_zone(self):
        call = '  compute_environments = {\n    main = {\n      subnet_ids = []\n    }\n    big = {\n      spot = true\n    }\n  }\n'
        with tempfile.TemporaryDirectory() as directory:
            module = Path(directory) / "compute/batch"
            module.mkdir(parents=True)
            (module / "data.tf").write_text('data "aws_subnet" "this" {\n  for_each = local.subnets\n\n  id = each.value\n}\n')
            found = "".join(verify_modules.second_zones(module, "module.jobs.", "eu-west-1", call))
        for label in ("main", "big"):
            self.assertIn(f'module.jobs.data.aws_subnet.this["{label}:1"]', found)
        self.assertIn('availability_zone = "eu-west-1b"', found)
        self.assertNotIn("subnet_ids", found)

    def test_a_role_has_the_region_in_its_name(self):
        role = 'module "role" {\n  source = "../../security/iam/role"\n  name   = %s\n}\n'
        self.add("roles.tf", role % '"${var.name}-worker"')
        self.assertEqual(len(verify_modules.global_name_checks(self.module)), 1)
        self.add("roles.tf", role % '"${var.name}-worker-${terraform_data.region.output}"')
        self.assertEqual(verify_modules.global_name_checks(self.module), [])

    def test_a_change_checks_the_module_and_who_calls_it(self):
        root = verify_modules.ROOT
        alarm, queue, other = (root / "modules/aws" / name for name in ("alarm", "messaging/queue", "other"))
        for module in (alarm, other):
            module.mkdir(parents=True)
        (queue / "alarms.tf").write_text('module "alarms" {\n  source = "../../alarm"\n}\n')
        every = [alarm, queue, other]
        touched = lambda *files: verify_modules.touched(every, list(files))
        self.assertEqual(touched("modules/aws/alarm/variables.tf"), [alarm, queue])
        self.assertEqual(touched("modules/aws/messaging/queue/tests/unit.tftest.hcl"), [queue])
        self.assertEqual(touched("docs/testing.md"), [])
        self.assertEqual(touched("tests/verify_modules.py"), every)

    def test_parts_have_every_module_once(self):
        everything = list(range(10))
        parts = [verify_modules.part_of(everything, f"{number}/3") for number in (1, 2, 3)]
        self.assertEqual(sorted(sum(parts, [])), everything)
        self.assertEqual(verify_modules.part_of(everything, None), everything)
        for wrong in ("4/3", "0/3", "2"):
            with self.subTest(part=wrong), self.assertRaises(SystemExit):
                verify_modules.part_of(everything, wrong)

    def test_answers_say_what_kind_of_thing_it_is(self):
        text = 'locals {\n  site = "www.example.com"\n}\n'
        lb = verify_modules.own_answer("network/load-balancer", "inner_nlb", '  type = "network"\n', text)
        self.assertIn("loadbalancer/net/inner-nlb/", lb[1]["arn"])
        waf = verify_modules.own_answer("network/waf", "edge", '  scope = "cloudfront"\n', text)
        self.assertIn(":global/webacl/", waf[1]["arn"])
        names = verify_modules.own_answer("security/acm", "site", "  domain_name = local.site\n", text)[1]
        self.assertEqual(names["domain_validation_options"][0]["domain_name"], "www.example.com")
        self.assertIsNone(verify_modules.own_answer("network/waf", "web", '  scope = "regional"\n', text))

    def test_no_tool_finds_a_login_for_aws(self):
        environment = {"PATH": "/bin", "AWS_PROFILE": "mine", "AWS_SESSION_TOKEN": "x", "AWS_ACCESS_KEY_ID": "real", "TG_IAM_ASSUME_ROLE": "arn"}
        verify_modules.without_aws(environment)
        self.assertEqual(environment["PATH"], "/bin")
        for name in ("AWS_PROFILE", "AWS_SESSION_TOKEN", "TG_IAM_ASSUME_ROLE"):
            self.assertNotIn(name, environment)
        self.assertEqual((environment["AWS_ACCESS_KEY_ID"], environment["AWS_ENDPOINT_URL"]), ("none", "http://127.0.0.1:9"))
        self.assertEqual(verify_modules.os.environ["AWS_ENDPOINT_URL"], "http://127.0.0.1:9", "importing the check is enough")

    def test_a_certificate_below_the_domain_of_each_environment_gets_an_answer(self):
        text = 'variable "domain_name" {\n  default = "dev.example.com" "example.com"\n}\n'
        answer = verify_modules.own_answer("security/acm", "vpn", '  domain_name = "vpn.${var.domain_name}"\n', text)[1]
        self.assertEqual([item["domain_name"] for item in answer["domain_validation_options"]], ["vpn.dev.example.com", "vpn.example.com"])
        self.assertEqual(verify_modules.own_answer("security/acm", "vpn", '  domain_name = "${local.x}.example.com"\n', text)[1], {})

    def test_ids_of_the_example_can_be_made_in_the_same_apply(self):
        text = verify_modules.made_in_the_same_apply(
            'module "key" {\n  source = "../../kms"\n  arn = "arn:aws:kms:eu-west-1:111122223333:key/1"\n}\n\n'
            'module "own" {\n  source = "../"\n  key_arn = "arn:aws:kms:eu-west-1:111122223333:key/2"\n  policy = "arn:aws:iam::aws:policy/ReadOnlyAccess"\n'
            '  subnet_ids = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]\n  resources = ["arn:aws:s3:::files"]\n  name = "shop"\n}\n'
        )
        self.assertIn('key_arn = terraform_data.made["v0"].output', text)
        self.assertIn('subnet_ids = [terraform_data.made["v1"].output, terraform_data.made["v2"].output]', text)
        self.assertIn('    v0 = "arn:aws:kms:eu-west-1:111122223333:key/2"\n', text)
        for kept in ('"arn:aws:kms:eu-west-1:111122223333:key/1"', '"arn:aws:iam::aws:policy/ReadOnlyAccess"', 'resources = ["arn:aws:s3:::files"]', 'name = "shop"'):
            self.assertIn(kept, text)
        self.assertIsNone(verify_modules.made_in_the_same_apply('module "own" {\n  source = "../"\n  name = "shop"\n}\n'))

    def test_example_sources_are_localised_only_in_the_scratch_copy(self):
        text = (
            'module "q" {\n  source = "git::https://github.com/grootan-devops/terraform-modules.git//'
            'modules/aws/messaging/queue?ref=<version>"\n}\n'
        )
        example = Path("/scratch/modules/aws/messaging/queue/examples")
        localised = verify_modules.localise_sources(text, Path("/scratch"), example)
        self.assertIn('source = "../"', localised)
        self.assertNotIn("git::", localised)

    def scratch(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        scratch = Path(temp.name).resolve()
        (self.module / "examples/main.tf").write_text(
            'module "q" {\n  source = "git::https://github.com/grootan-devops/terraform-modules.git//'
            'modules/aws/messaging/queue?ref=<version>"\n}\n'
        )
        verify_modules.scratch_copy(scratch)
        return scratch

    def patch(self, target, name, value):
        original = getattr(target, name)
        setattr(target, name, value)
        self.addCleanup(setattr, target, name, original)

    def test_every_tool_runs_in_the_scratch_copy(self):
        for folder in ("tests", "tests/sandbox"):
            (self.module / folder).mkdir()
            (self.module / folder / "a.tftest.hcl").write_text('run "plan" {}\n')
        scratch = self.scratch()
        calls = []

        def fake_run(command, cwd, allowed_errors=()):
            self.assertNotIn("sandbox", " ".join(command), "the sandbox test creates real resources")
            calls.append((" ".join(command[:2]), cwd.relative_to(scratch).name))
            return True

        def fake_process(command, cwd, **_):
            calls.append((" ".join(command[:2]), cwd.relative_to(scratch).name))
            return subprocess.CompletedProcess(command, 0, stdout="{}", stderr="")

        self.patch(verify_modules, "run", fake_run)
        self.patch(verify_modules.subprocess, "run", fake_process)
        verify_modules.tool_checks(self.module, scratch)
        for tool in ("terraform fmt", "trivy config", "terraform-docs json"):
            self.assertEqual(calls.count((tool, "queue")), 1, tool)
        for directory in ("queue", "examples"):
            self.assertIn(("terraform validate", directory), calls)
            self.assertEqual(sum(c[0].startswith("tflint") and c[1] == directory for c in calls), 1)
        self.assertEqual(calls.count(("terraform test", "queue")), 1)
        self.assertIn(
            "git::", (self.module / "examples/main.tf").read_text(), "working tree untouched"
        )

    def test_one_failing_tool_does_not_hide_the_next(self):
        def fail(command, cwd, allowed_errors=()):
            raise AssertionError(command[0])

        def fail_docs(command, **_):
            return subprocess.CompletedProcess(command, 1, stdout="", stderr="broken")

        scratch = self.scratch()
        self.patch(verify_modules, "run", fail)
        self.patch(verify_modules.subprocess, "run", fail_docs)
        found = "\n".join(verify_modules.tool_checks(self.module, scratch))
        for tool in verify_modules.TOOLS:
            self.assertIn(tool, found)

    def test_only_the_known_missing_provider_is_skipped(self):
        def validate(alias):
            message = f'Error: missing provider provider["registry.terraform.io/hashicorp/aws"].{alias}'
            self.patch(
                verify_modules, "execute",
                lambda command, cwd: subprocess.CompletedProcess(command, 1, stdout="", stderr=message),
            )
            return verify_modules.run(
                ["terraform", "validate"], self.module, allowed_errors=verify_modules.VALIDATE_SKIPS
            )

        self.assertFalse(validate("us_east_1"))
        with self.assertRaises(AssertionError):
            validate("other")

    def split(self, code, tests):
        """The runs that stay in the module, and the ones that need only its inputs."""
        with tempfile.TemporaryDirectory() as folder:
            scratch = Path(folder)
            target = scratch / "modules/aws/queue"
            (target / "tests").mkdir(parents=True)
            (target / "main.tf").write_text(code)
            path = target / "tests/unit.tftest.hcl"
            path.write_text(tests)
            copy = verify_modules.inputs_only(target, scratch)
            runs = lambda place: re.findall(r'(?m)^run "(\w+)"', place.read_text())
            return runs(path), runs(copy / "tests/unit.tftest.hcl") if copy else [], (copy / "inputs.tf").read_text() if copy else ""

    RULE = 'variable "%s" {\n  type = string\n\n  validation {\n    condition     = %s\n    error_message = "Wrong, see module.x and local.text."\n  }\n}\n'
    REFUSED = 'run "%s" {\n  command = plan\n\n  variables {\n    size = "x"\n  }\n\n  expect_failures = [%s]\n}\n'

    def test_a_refused_input_is_tested_without_the_resources(self):
        code = self.RULE % ("size", "contains(local.sizes, var.size)") + (
            'locals {\n  sizes = ["s"]\n  text  = "sizes"\n  other = aws_sqs_queue.this.arn\n}\n\nresource "aws_sqs_queue" "this" {\n  name = var.size\n}\n'
        )
        stay, moved, inputs = self.split(
            code, self.REFUSED % ("input", "var.size") + 'run "works" {\n  command = plan\n}\n' + self.REFUSED % ("rule_of_a_resource", "aws_sqs_queue.this")
        )
        self.assertEqual((stay, moved), (["works", "rule_of_a_resource"], ["input"]))
        self.assertIn("sizes", inputs)
        self.assertNotIn("aws_sqs_queue", inputs)

    def test_a_rule_that_needs_a_resource_stays_in_the_module(self):
        code = self.RULE % ("size", "var.size == local.known") + self.RULE % ("name", 'var.name != ""') + (
            "locals {\n  known = data.aws_region.current.region\n}\n"
        )
        stay, moved, _ = self.split(code, self.REFUSED % ("needs_region", "var.size") + self.REFUSED % ("needs_nothing", "var.name"))
        self.assertEqual((stay, moved), (["needs_region"], ["needs_nothing"]))

    def test_a_run_that_uses_another_run_stays_in_the_module(self):
        after = self.REFUSED.replace('"x"', "run.first.name") % ("after", "var.size")
        self.assertEqual(self.split(self.RULE % ("size", 'var.size != "x"'), after)[:2], (["after"], []))

    def test_a_test_that_hangs_is_ended(self):
        self.patch(verify_modules, "PATIENCE", 0.2)
        with self.assertRaisesRegex(AssertionError, "hangs"):
            verify_modules.run(["sleep", "30"], self.module)

    def test_every_gate_on_this_computer_shares_the_places(self):
        self.patch(verify_modules.tempfile, "gettempdir", lambda folder=self.scratch(): str(folder))
        self.patch(verify_modules.os, "cpu_count", lambda: 2)
        self.patch(verify_modules.os, "environ", {})
        running, most = [], []

        def test(_):
            with verify_modules.turn(["terraform", "test"]):
                running.append(1)
                most.append(len(running))
                time.sleep(0.05)
                running.pop()

        with ThreadPoolExecutor(5) as pool:
            list(pool.map(test, range(5)))
        self.assertEqual((len(most), max(most)), (5, 2))

    def test_failure_names_the_module_and_not_the_scratch_copy(self):
        with self.assertRaisesRegex(AssertionError, "failed in modules/aws/messaging/queue\n"):
            verify_modules.run(["false"], self.scratch() / "modules/aws/messaging/queue")

    def test_readme_tables_must_match_the_code(self):
        docs = {
            "inputs": [{"name": "name", "required": True}, {"name": "tags", "required": False}],
            "outputs": [{"name": "arn"}],
        }
        good = README_SECTIONS.replace(
            "## Inputs Specification\n",
            "## Inputs Specification\n| Name | Type | Required |\n| --- | --- | --- |\n"
            "| `name` | `a \\| b` | Yes |\n| `tags` | map | No |\n",
        ) + "| Name | Sensitive |\n| --- | --- |\n| `arn` | No |\n"
        self.add("README.md", good)
        self.assertEqual(verify_modules.readme_table_checks(self.module, docs), [])
        for old, new, expected in (
            ("| `tags` | map | No |\n", "", "does not list input 'tags'"),
            ("| `tags` |", "| `labels` |", "lists input 'labels'"),
            ("| map | No |", "| map | Yes |", "whether input 'tags' is required"),
            ("| `arn` | No |\n", "", "does not list output 'arn'"),
        ):
            with self.subTest(expected=expected):
                self.add("README.md", good.replace(old, new))
                found = verify_modules.readme_table_checks(self.module, docs)
                self.assertTrue(any(expected in item for item in found), found)

    def test_documentation_checks_cover_the_repository_or_the_selected_modules(self):
        bad = 'source = "../queue"\n'
        for path in ("docs/a.md", ".claude/skills/x/SKILL.md"):
            document = verify_modules.ROOT / path
            document.parent.mkdir(parents=True)
            document.write_text(bad)
        self.assertEqual(
            verify_modules.documentation_checks(),
            ["docs/a.md: documentation must not use a local source"],
        )
        self.assertEqual(verify_modules.documentation_checks([self.module]), [])
        self.add("README.md", bad)
        self.assertEqual(len(verify_modules.documentation_checks([self.module])), 1)

    def test_module_selection(self):
        other = verify_modules.MODULES / "aws/messaging/queue-extra"
        found = [self.module, other]
        self.assertEqual(verify_modules.select(found, []), found)
        self.assertEqual(verify_modules.select(found, ["modules/aws/messaging/queue/"]), [self.module])
        self.assertEqual(verify_modules.select(found, ["modules/aws"]), found)


class KmsKeyContractTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        root = Path(self.temp.name).resolve()
        for name in ("ROOT", "MODULES"):
            original = getattr(verify_modules, name)
            self.addCleanup(setattr, verify_modules, name, original)
        verify_modules.ROOT = root
        verify_modules.MODULES = root / "modules"
        self.module = root / "modules/aws/integration/sqs"
        self.module.mkdir(parents=True)
        (self.module / "examples").mkdir()
        self.variables = self.module / "variables.tf"

    def findings(self):
        return verify_modules.kms_key_checks(self.module)

    def test_module_without_examples_is_not_checked(self):
        (self.module / "examples").rmdir()
        self.variables.write_text('variable "kms_key_arn" {\n  type = string\n  default = null\n}\n')
        self.assertEqual(self.findings(), [])

    def test_required_key_needs_nullable_false(self):
        for name in ("kms_key_arn", "kms_key_id"):
            with self.subTest(name=name):
                self.variables.write_text(f'variable "{name}" {{\n  type = string\n}}\n')
                self.assertEqual(
                    self.findings(),
                    [f"modules/aws/integration/sqs: required variable '{name}' must set nullable = false"],
                )

    def test_required_non_null_key_passes(self):
        self.variables.write_text(
            'variable "kms_key_arn" {\n  type     = string\n  nullable = false\n}\n'
        )
        self.assertEqual(self.findings(), [])

    def test_optional_key_needs_an_explicit_encryption_choice(self):
        choice = 'variable "encryption" {\n  type    = string\n  default = "%s"\n}\n'
        linked = (
            'variable "kms_key_arn" {\n  type    = string\n  default = %s\n  validation {\n'
            '    condition = (var.encryption == "customer_key") == (var.kms_key_arn != null)\n  }\n}\n'
        )
        unlinked = 'variable "kms_key_arn" {\n  type    = string\n  default = null\n}\n'
        for text, ok in (
            (choice % "customer_key" + linked % "null", True),
            (choice % "aws_key" + linked % "null", False),
            (choice % "off" + linked % "null", False),
            (choice % "customer_key" + linked % '"alias/aws/sqs"', False),
            (choice % "customer_key" + unlinked, False),
            (linked % "null", False),
            (unlinked, False),
        ):
            with self.subTest(text=text):
                self.variables.write_text(text)
                self.assertEqual(self.findings() == [], ok)

    def test_module_without_the_key_variable_is_not_checked(self):
        self.variables.write_text('variable "name" {\n  type = string\n  default = "x"\n}\n')
        self.assertEqual(self.findings(), [])

    def test_commented_out_variable_is_not_checked(self):
        self.variables.write_text(
            '# variable "kms_key_arn" {\n#   default = null\n# }\n'
        )
        self.assertEqual(self.findings(), [])


if __name__ == "__main__":
    unittest.main()
