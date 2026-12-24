"""Regression tests for the native module documentation contract."""

from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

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

### Architecture & Managed Resources
### Security & Compliance Guardrails
## Requirements & Providers
## Usage Examples
### Minimal Working Example
### Complete Production Example
## Inputs Specification
## Outputs Specification
"""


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
        for example in ("minimal", "complete"):
            (self.module / "examples" / example).mkdir(parents=True)
            (self.module / "examples" / example / "main.tf").write_text("module \"q\" {}\n")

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
            [self.module / "examples/complete", self.module / "examples/minimal"],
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

    def test_standard_requires_name_variable(self):
        self.add("variables.tf", 'variable "application" {}\nvariable "environment" {}\n')
        self.assertTrue(any("'name'" in item for item in self.findings()))

    def test_standard_requires_both_examples(self):
        for example in ("minimal", "complete"):
            with self.subTest(example=example):
                shutil.rmtree(self.module / "examples" / example)
                self.assertTrue(any(f"examples/{example}" in item for item in self.findings()))
                (self.module / "examples" / example).mkdir()
                (self.module / "examples" / example / "main.tf").write_text("\n")

    def test_example_directory_without_terraform_files_does_not_count(self):
        (self.module / "examples/minimal/main.tf").unlink()
        self.assertTrue(any("examples/minimal" in item for item in self.findings()))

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

    def test_example_sources_are_localised_only_in_the_scratch_copy(self):
        text = (
            'module "q" {\n  source = "git::https://github.com/grootan-devops/terraform-modules.git//'
            'modules/aws/messaging/queue?ref=<version>"\n}\n'
        )
        example = Path("/scratch/modules/aws/messaging/queue/examples/minimal")
        localised = verify_modules.localise_sources(text, Path("/scratch"), example)
        self.assertIn('source = "../.."', localised)
        self.assertNotIn("git::", localised)

    def scratch(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        scratch = Path(temp.name).resolve()
        for example in ("minimal", "complete"):
            (self.module / "examples" / example / "main.tf").write_text(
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
        for directory in ("queue", "minimal", "complete"):
            self.assertIn(("terraform validate", directory), calls)
            self.assertEqual(sum(c[0].startswith("tflint") and c[1] == directory for c in calls), 1)
        self.assertEqual(calls.count(("terraform test", "queue")), 1)
        self.assertIn(
            "git::", (self.module / "examples/minimal/main.tf").read_text(), "working tree untouched"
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
                verify_modules.subprocess, "run",
                lambda command, **_: subprocess.CompletedProcess(command, 1, stdout="", stderr=message),
            )
            return verify_modules.run(
                ["terraform", "validate"], self.module, allowed_errors=verify_modules.VALIDATE_SKIPS
            )

        self.assertFalse(validate("us_east_1"))
        with self.assertRaises(AssertionError):
            validate("other")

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
