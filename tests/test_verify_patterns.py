"""Tests for the static rules of patterns."""

from pathlib import Path
import shutil
import tempfile
import unittest

import verify_patterns


class PatternBase(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        original = verify_patterns.verify.ROOT
        root = Path(temp.name).resolve()
        verify_patterns.verify.ROOT = root
        self.addCleanup(setattr, verify_patterns.verify, "ROOT", original)
        self.pattern = root / "patterns/web"
        (self.pattern / "stacks/app").mkdir(parents=True)
        (self.pattern / "stacks/app/variables.tf").write_text('variable "copies" {}\n')
        (self.pattern / "README.md").write_text("# Web\n")
        (self.pattern.parent / "README.md").write_text("[`web`](web/README.md)\n")
        (self.pattern / "project.hcl").write_text('locals {\n  application = "shop"\n}\n')
        (self.pattern / "layers").mkdir()
        (self.pattern / "layers/app.hcl").write_text("inputs = {}\n")
        for name, copies in (("dev", 1), ("uat", 2), ("preprod", 2), ("prod", 3)):
            folder = self.pattern / "envs" / name
            folder.mkdir(parents=True)
            (folder / "env.hcl").write_text(
                f'locals {{\n  environment = "{name}"\n  copies = {copies}\n  account_id = "111122223333"\n'
                f'  region = "eu-west-1"\n  state_bucket = "shop-state-111122223333"\n  state_region = "eu-west-1"\n'
                f'  domain_name = "{name}-shop.example.com"\n  zones = ["eu-west-1a"]\n'
                f'  image = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop:1"\n  cidr_block = "10.{copies}0.0.0/16"\n}}\n'
            )


class PatternTests(PatternBase):
    def test_a_good_pattern_has_no_findings(self):
        self.assertEqual(verify_patterns.static_checks(self.pattern), [])

    def test_a_pattern_that_exists_once_needs_a_readme_and_a_place_in_the_list(self):
        single = self.pattern.parent / "firewall"
        single.mkdir()
        (single / "main.tf").write_text("")
        found = verify_patterns.static_checks(single)
        self.assertEqual(len(found), 2)
        self.assertTrue(any("does not list firewall" in e for e in found))

    def test_environments_must_have_the_same_shape(self):
        (self.pattern / "envs/prod/env.hcl").write_text('locals {\n  environment = "prod"\n}\n')
        self.assertTrue(any("must have the same settings as dev" in e for e in verify_patterns.static_checks(self.pattern)))

    def test_the_environment_must_have_the_name_of_its_folder(self):
        text = (self.pattern / "envs/prod/env.hcl").read_text().replace('environment = "prod"', 'environment = "dev"')
        (self.pattern / "envs/prod/env.hcl").write_text(text)
        self.assertTrue(any("environment must be 'prod'" in e for e in verify_patterns.static_checks(self.pattern)))

    def test_every_stack_has_a_layer(self):
        (self.pattern / "stacks/data").mkdir()
        self.assertEqual(sum("the stacks are" in e for e in verify_patterns.static_checks(self.pattern)), 1)

    def test_every_level_has_values(self):
        (self.pattern / "envs/uat/env.hcl").unlink()
        self.assertTrue(any("must have" in e for e in verify_patterns.static_checks(self.pattern)))

    def test_a_wire_needs_a_real_output(self):
        (self.pattern / "layers/app.hcl").write_text("x = dependency.app.outputs.url\ny = dependency.app.outputs.name\n")
        (self.pattern / "stacks/app/outputs.tf").write_text('output "url" {}\n')
        found = verify_patterns.static_checks(self.pattern)
        self.assertEqual(len(found), 1)
        self.assertIn("the stack app has no output 'name'", found[0])

    def test_security_is_no_choice(self):
        (self.pattern / "stacks/app/variables.tf").write_text('variable "enable_waf" {}\nvariable "tls_policy" {}\n')
        self.assertEqual(sum("makes security a choice" in e for e in verify_patterns.static_checks(self.pattern)), 2)

    def test_two_environments_of_one_account_share_no_name(self):
        role, queue = ("aws_iam_role", "shop-app"), ("aws_sqs_queue", "shop-jobs")
        places = {"dev": ("1", "eu-west-1", {role, queue}), "prod": ("1", "us-east-1", {role, queue}), "uat": ("2", "eu-west-1", {role, queue})}
        found = verify_patterns.collisions(places)
        self.assertEqual(len(found), 1, "the role is global, the queue is not, and uat has its own account")
        self.assertIn("dev and prod both make aws_iam_role 'shop-app' in every Region", found[0])

    def test_names_come_from_every_module(self):
        state = {"child_modules": [{"resources": [
            {"mode": "managed", "type": "aws_sqs_queue", "values": {"name": "shop-dev-jobs"}},
            {"mode": "managed", "type": "aws_lambda_alias", "values": {"name": "live"}},
            {"mode": "managed", "type": "aws_security_group", "values": {"name": "shop-dev-app"}},
            {"mode": "data", "type": "aws_sqs_queue", "values": {"name": "shop-dev-other"}},
        ]}]}
        self.assertEqual(verify_patterns.names_in(state, "shop"), {("aws_sqs_queue", "shop-dev-jobs")})

    def test_the_check_uses_a_name_as_long_as_the_real_one(self):
        self.assertEqual(verify_patterns.stand_in("invoices"), "gatexxxx")
        self.assertEqual(verify_patterns.stand_in("app"), "gate")

    def test_values_become_hcl(self):
        self.assertEqual(verify_patterns.hcl({"a": [1, "x"], "b": {}}), '{\n      "a" = [1, "x"]\n      "b" = {}\n    }')
        self.assertEqual(verify_patterns.hcl("${x}"), '"$${x}"')


class NewProjectTests(PatternBase):
    """patterns/new.py makes a project from a pattern."""

    def setUp(self):
        super().setUp()
        original = verify_patterns.new.PATTERNS
        verify_patterns.new.PATTERNS = self.pattern.parent
        self.addCleanup(setattr, verify_patterns.new, "PATTERNS", original)
        shutil.copytree(original / "project", self.pattern.parent / "project")
        (self.pattern / "stacks/app/main.tf").write_text('module "a" {\n  source = "git::x//y?ref=<version>"\n}\n')
        (self.pattern / "README.md").write_text("[a](../../modules/aws/network/vpc/README.md#b) [c](envs/dev/env.hcl)\n")
        self.target = self.pattern.parent.parent / "infra"

    def test_environments_take_the_values_of_their_level(self):
        left = verify_patterns.new.create("web", self.target, ["dev", "qa", "uat"], "orders", "eu-central-1", "4.0.0")
        values = (self.target / "envs/qa/env.hcl").read_text()
        self.assertIn('environment = "qa"', values)
        self.assertIn("copies = 2", values)
        self.assertIn('"orders-state-111122223333"', values)
        self.assertIn('domain_name = "qa-orders.example.com"', values)
        self.assertIn("10.20.0.0/16", values)
        self.assertIn("10.21.0.0/16", (self.target / "envs/uat/env.hcl").read_text())
        self.assertIn('zones = ["eu-central-1a"]', values)
        self.assertIn("?ref=4.0.0", (self.target / "stacks/app/main.tf").read_text())
        self.assertTrue((self.target / "envs/qa/app/terragrunt.hcl").is_file())
        self.assertIn("${local.project.application}/${path_relative_to_include()}", (self.target / "root.hcl").read_text())
        self.assertIn('state_bucket = "orders-state-111122223333"', left["envs/qa/env.hcl"])
        self.assertNotIn("project.hcl", left, "application and region are given")

    def test_a_project_is_checked_without_the_rules_for_patterns(self):
        verify_patterns.new.create("web", self.target, ["qa", "prod"])
        self.assertEqual(verify_patterns.shape_checks(self.target, "infra"), [])
        (self.target / "envs/qa/env.hcl").write_text('locals {\n  environment = "qa"\n}\n')
        self.assertTrue(any("same settings" in e for e in verify_patterns.shape_checks(self.target, "infra")))

    def test_one_account_and_two_regions_of_one_environment(self):
        verify_patterns.new.create(
            "web", self.target, ["dev", "prod@eu-west-1", "prod@us-east-1"], region="eu-west-1", accounts={"*": "444455556666"}
        )
        first, second = ((self.target / f"envs/{name}/env.hcl").read_text() for name in ("prod", "prod-us-east-1"))
        for text in (first, second):
            self.assertIn('environment = "prod"', text)
            self.assertIn('state_bucket = "shop-state-444455556666"', text)
            self.assertIn('state_region = "eu-west-1"', text)
            self.assertNotIn("111122223333", text)
        self.assertIn('  region = "us-east-1"', second)
        self.assertIn("prod-shop-us-east-1.example.com", second)
        self.assertIn("10.31.0.0/16", second)
        self.assertEqual(verify_patterns.shape_checks(self.target, "infra"), [])

    def test_zones_of_us_east_1_need_a_look(self):
        left = verify_patterns.new.create("web", self.target, ["dev", "prod@us-east-1"], "invoices", "eu-west-1", "4.0.0")
        self.assertFalse([value for value in left["envs/dev/env.hcl"] if value.startswith("zones")])
        self.assertTrue([value for value in left["envs/prod/env.hcl"] if value.startswith("zones")])

    def test_an_account_for_each_environment(self):
        verify_patterns.new.create("web", self.target, ["dev", "prod"], accounts={"dev": "111122223333", "prod": "444455556666"})
        prod = (self.target / "envs/prod/env.hcl").read_text()
        self.assertIn('account_id = "444455556666"', prod)
        self.assertIn('"shop-state-444455556666"', prod)
        self.assertIn("111122223333.dkr.ecr", prod, "the image stays in the registry of the first account")

    def test_links_leave_the_repository(self):
        verify_patterns.new.create("web", self.target, ["qa", "prod"], version="4.0.0")
        text = (self.target / "README.md").read_text()
        self.assertIn("blob/4.0.0/modules/aws/network/vpc/README.md#b", text)
        self.assertIn("[qa](envs/qa/env.hcl), [prod](envs/prod/env.hcl)", text)
        self.assertNotIn("envs/dev", text)

    def test_what_is_turned_on_later_is_known(self):
        self.assertEqual(verify_patterns.second_step(self.pattern), {})
        (self.pattern / "project.hcl").write_text("locals {\n  second_step = {\n    take_jobs = true\n  }\n}\n")
        self.assertEqual(verify_patterns.second_step(self.pattern), {"take_jobs": "true"})

    def test_it_refuses_what_it_does_not_know(self):
        for arguments in (
            ("none", self.target), ("web", self.target, ["production"]), ("web", self.pattern),
            ("web", self.target, ["dev", "dev"]), ("web", self.target, ["dev"], None, None, "4.0.0", {"prod": "444455556666"}),
            ("web", self.target, ["dev"], None, None, "4.0.0", {"dev": "1"}),
        ):
            with self.subTest(arguments=arguments), self.assertRaises(verify_patterns.new.ProjectError):
                verify_patterns.new.create(*arguments)
        self.assertFalse(self.target.exists())


if __name__ == "__main__":
    unittest.main()
