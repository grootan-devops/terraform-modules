"""Tests for the contract between modules: connections, values by environment and the catalog."""

import json
from pathlib import Path
import tempfile
import unittest

import catalog

VPC = """# VPC

A network.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `network` |
| Create it | Once |
| Price while idle | None |

## Connects to

## Used by

## Values by environment

| Input | dev | uat | preprod | prod |
| --- | --- | --- | --- | --- |
| `nat.mode` | `"none"` | `"none"` | default | `"regional"` |

## Architecture
"""

APP = """# App

An app.

## At a glance

| Fact | Value |
| --- | --- |
| Layer | `app` |
| Create it | Once |
| Price while idle | None |

## Connects to

| Input | From | What for |
| --- | --- | --- |
| `network.subnet_ids` | `network/vpc` `subnet_ids` | Where it runs |

## Used by

## Values by environment

The same in every environment.

## Architecture
"""


class ContractTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.vpc = self.module("network/vpc", VPC, {"nat": "object({ mode = optional(string) })"}, ["subnet_ids"])
        self.app = self.module(
            "compute/app", APP, {"network": "object({ subnet_ids = list(string) })"}, ["arn"]
        )

        base = self.root / "modules/aws"
        (base / "README.md").write_text("[a](network/vpc) [b](compute/app)\n")
        (base / "network/README.md").write_text("[`vpc`](vpc/README.md)\n")
        (base / "compute/README.md").write_text("[`app`](app/README.md)\n")

    def module(self, name, readme, inputs, outputs):
        path = self.root / "modules/aws" / name
        (path / "examples").mkdir(parents=True)
        (path / "tests").mkdir()
        (path / "versions.tf").write_text("terraform {}\n")
        (path / "examples/main.tf").write_text('module "x" {}\n')
        (path / "README.md").write_text(readme)
        (path / "variables.tf").write_text(
            "\n".join(f'variable "{k}" {{\n  description = "{k} of it"\n  type = {v}\n}}\n' for k, v in inputs.items())
        )
        (path / "outputs.tf").write_text(
            "\n".join(f'output "{k}" {{\n  description = "The {k}."\n  value = 1\n}}\n' for k in outputs)
        )
        return path

    def write(self):
        for path, text in catalog.render(self.root).items():
            path.write_text(text)

    def replace(self, module, old, new):
        path = module / "README.md"
        self.assertIn(old, path.read_text())
        path.write_text(path.read_text().replace(old, new))

    def test_the_catalog_knows_the_aws_service_and_what_has_no_module(self):
        (self.root / "modules/aws/compute/README.md").write_text(
            "| Module | Service | What it does |\n| --- | --- | --- |\n| [`app`](app/README.md) | ECS | Runs it |\n"
        )
        (self.app / "main.tf").write_text('resource "aws_ecs_service" "this" {\n}\n\nresource "aws_ecs_cluster" "this" {\n}\n')
        (self.root / "docs").mkdir()
        (self.root / "docs/aws-module-guide.md").write_text(
            "| Service | What it is | Until then |\n| --- | --- | --- |\n| Amazon MSK | Kafka | `analytics/kinesis` |\n\n"
            "| Service | Why | Use instead |\n| --- | --- | --- |\n| Lightsail, Outposts (racks, servers) | Niche | - |\n\n"
            "| Status | Services |\n| --- | --- |\n| Closed to new customers | App Runner (use `compute/ecs`), Cloud9 |\n"
        )
        self.write()
        found = json.loads((self.root / "modules/aws/catalog.json").read_text())
        self.assertEqual(found["modules"]["compute/app"]["service"], "ECS")
        self.assertEqual(found["modules"]["compute/app"]["resources"], ["aws_ecs_cluster", "aws_ecs_service"])
        without = found["without_module"]
        self.assertEqual(without["Amazon MSK"], {"status": "later", "why": "Kafka", "use": "`analytics/kinesis`"})
        self.assertEqual(sorted(without), ["Amazon MSK", "App Runner", "Cloud9", "Lightsail", "Outposts"])
        self.assertEqual(without["App Runner"]["status"], "never")
        self.assertEqual(without["App Runner"]["use"], "`compute/ecs`")

    def test_the_catalog_starts_with_its_schema(self):
        self.write()
        found = json.loads((self.root / "modules/aws/catalog.json").read_text())
        self.assertEqual(next(iter(found)), "schema")
        self.assertEqual(found["schema"], 1)

    def test_a_catalog_of_another_schema_is_old(self):
        self.write()
        path = self.root / "modules/aws/catalog.json"
        path.write_text(path.read_text().replace('"schema": 1,', '"schema": 2,'))
        self.assertTrue(any("catalog.json: not up to date" in error for error in catalog.errors(self.root)))

    def test_used_by_and_catalog_follow_from_connects_to(self):
        self.write()
        self.assertEqual(catalog.errors(self.root), [])
        self.assertIn("| `subnet_ids` | `compute/app` `network.subnet_ids` |", (self.vpc / "README.md").read_text())
        self.assertIn("No other module takes an output", (self.app / "README.md").read_text())
        found = json.loads((self.root / "modules/aws/catalog.json").read_text())["modules"]
        self.assertEqual(found["network/vpc"]["used_by"], {"subnet_ids": ["compute/app.network.subnet_ids"]})
        self.assertEqual(found["network/vpc"]["values"]["nat.mode"]["preprod"], None)
        self.assertEqual(found["compute/app"]["connects_to"][0]["from"], ["network/vpc.subnet_ids"])
        self.assertEqual(found["compute/app"]["layer"], "app")

    def test_every_module_is_in_the_overview_and_its_group(self):
        self.write()
        (self.root / "modules/aws/README.md").write_text("[a](network/vpc)\n")
        (self.root / "modules/aws/network/README.md").write_text("# Network\n")
        found = catalog.errors(self.root)
        self.assertTrue(any("does not list compute/app" in error for error in found))
        self.assertTrue(any("network/README.md: does not say what vpc does" in error for error in found))

    def test_every_module_needs_a_contract(self):
        self.write()
        (self.app / "README.md").write_text("# App\n\nAn app.\n")
        self.assertTrue(any("compute/app: README.md has no" in error for error in catalog.errors(self.root)))

    def test_writing_twice_changes_nothing(self):
        self.write()
        before = (self.vpc / "README.md").read_text()
        self.write()
        self.assertEqual(before, (self.vpc / "README.md").read_text())

    def test_old_files_are_reported(self):
        self.write()
        self.replace(self.app, "Where it runs", "Something else")
        self.assertTrue(any("not up to date" in error for error in catalog.errors(self.root)))

    def test_wrong_names_are_reported(self):
        for old, new, message in (
            ("`network.subnet_ids`", "`network.subnets`", "names the input `network.subnets`"),
            ("`network/vpc` `subnet_ids`", "`network/vpc` `subnets`", "is no output of network/vpc"),
            ("`network/vpc` `subnet_ids`", "`network/lan` `subnet_ids`", "does not exist"),
            ("`network/vpc` `subnet_ids`", "the VPC", "has no `module` `output` pair"),
            ("| Layer | `app` |", "| Layer | `web` |", "has the layer 'web'"),
            ("| Price while idle | None |\n", "", "has no row 'Price while idle'"),
        ):
            with self.subTest(new=new):
                text = (self.app / "README.md").read_text()
                self.replace(self.app, old, new)
                self.assertTrue(any(message in error for error in catalog.errors(self.root)))
                (self.app / "README.md").write_text(text)

    def test_every_level_needs_a_value(self):
        self.replace(self.vpc, '| default | `"regional"` |', '|  | `"regional"` |')
        self.assertTrue(any("for every level of `nat.mode`" in error for error in catalog.errors(self.root)))

    def test_levels_are_planned_with_their_values(self):
        (self.vpc / "tests/unit.tftest.hcl").write_text(
            'variables {\n  zone = "eu-west-1a"\n}\n\nmock_provider "aws" {}\n\nrun "x" {}\n'
        )
        (self.vpc / "tests/levels.auto.hcl").write_text("key = 1\n")
        self.replace(self.vpc, "| `nat.mode` |", '| `nat.zone` | `"<zone>"` | default | default | default |\n| `nat.mode` |')
        head, runs, region = catalog.level_tests(self.vpc, self.root)
        self.assertEqual(region, "eu-west-1")
        self.assertNotIn('run "x"', head)
        self.assertIn('nat = { zone = "eu-west-1a", mode = "none" }', runs)
        self.assertIn('nat = { mode = "regional" }', runs)
        self.assertEqual(runs.count("key = 1"), 4)

    def test_paths_into_maps_are_left_to_the_blueprints(self):
        item = catalog.contract(self.vpc, self.root)
        item["values"] = [["`services[*].copies`", "`1`", "`2`", "`2`", "`3`"]]
        self.assertEqual(catalog.level_inputs(item, "prod"), {})


if __name__ == "__main__":
    unittest.main()
