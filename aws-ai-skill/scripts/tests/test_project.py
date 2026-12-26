"""Checks for the update, the rights, the plan and the first start."""

import io
import json
import subprocess
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import first_start  # noqa: E402
import plan  # noqa: E402
import rights  # noqa: E402
import start  # noqa: E402


def output_of(function, *arguments):
    out, err = io.StringIO(), io.StringIO()
    with redirect_stdout(out), redirect_stderr(err):
        code = function([str(argument) for argument in arguments])
    return code, out.getvalue() + err.getvalue()


class Folder(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name).resolve()

    def write(self, name, content):
        path = self.base / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content if isinstance(content, str) else json.dumps(content))
        return path


class UpdateTests(Folder):
    def setUp(self):
        super().setUp()
        self.remote, self.cache = self.base / "remote", self.base / "cache"
        self.git("init", "--quiet", "--initial-branch=main", self.remote, cwd=self.base)
        self.release("1.0.0", "one")

    def git(self, *arguments, cwd=None):
        subprocess.run(
            ["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false", "-c", "tag.gpgsign=false", *map(str, arguments)],
            cwd=cwd or self.remote, check=True, capture_output=True,
        )

    def release(self, number, text, tag=True):
        for name, content in {"modules/x/main.tf": "", "aws-ai-skill/SKILL.md": text, "aws-ai-skill/scripts/a.py": text}.items():
            path = self.remote / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content)
        self.git("add", "-A")
        self.git("commit", "--quiet", "-m", text)
        if tag:
            self.git("tag", number)

    def test_only_release_tags_count(self):
        self.release("2.0.0", "two")
        self.release("10.0.0", "ten")
        self.git("tag", "v99")
        self.git("tag", "11.0.0-rc1")
        self.assertEqual(start.newest(str(self.remote)), "10.0.0")
        self.assertIsNone(start.newest(str(self.base / "nothing")))

    def test_a_copied_folder_goes_to_the_newest_release(self):
        skill = self.base / "skills/aws-ai-skill"
        (skill / "scripts").mkdir(parents=True)
        (skill / "SKILL.md").write_text("one")
        (skill / "scripts/old.py").write_text("gone in the new one")
        self.release("2.0.0", "two")
        changed, message = start.update_copy(skill, "2.0.0", str(self.remote), self.cache)
        self.assertTrue(changed)
        self.assertEqual((skill / "SKILL.md").read_text(), "two")
        self.assertFalse((skill / "scripts/old.py").exists())
        self.assertIn("The files before are in", message)
        self.assertEqual(len(list(self.cache.glob("previous/*/scripts/old.py"))), 1)
        self.assertEqual(start.update_copy(skill, "2.0.0", str(self.remote), self.cache), (False, "release 2.0.0 is the newest"))
        # The files of the release itself need no copy.
        self.release("3.0.0", "three")
        self.assertEqual(start.update_copy(skill, "3.0.0", str(self.remote), self.cache), (True, "updated to 3.0.0"))
        self.assertFalse(start.update_copy(skill, "2.0.0", str(self.remote), self.cache)[0], "never back to an older one")

    def test_offline_or_without_the_skill_nothing_changes(self):
        skill = self.base / "skills/aws-ai-skill"
        skill.mkdir(parents=True)
        (skill / "SKILL.md").write_text("one")
        self.assertFalse(start.update_copy(skill, None, str(self.remote), self.cache)[0])
        self.git("rm", "-r", "--quiet", "aws-ai-skill")
        self.git("commit", "--quiet", "-m", "without")
        self.git("tag", "2.0.0")
        self.assertFalse(start.update_copy(skill, "2.0.0", str(self.remote), self.cache)[0])
        self.assertEqual((skill / "SKILL.md").read_text(), "one")

    def test_a_checkout_is_updated_only_when_nobody_works_in_it(self):
        clone = self.base / "clone"
        self.git("clone", "--quiet", self.remote, clone, cwd=self.base)
        self.assertEqual(start.checkout_of(clone / "aws-ai-skill"), clone)
        self.release("2.0.0", "two")
        (clone / "modules/x/main.tf").write_text("my work")
        self.assertFalse(start.update_checkout(clone, "2.0.0")[0])
        self.assertEqual((clone / "modules/x/main.tf").read_text(), "my work")
        self.git("checkout", "--quiet", ".", cwd=clone)
        self.git("checkout", "--quiet", "-b", "feat/mine", cwd=clone)
        self.assertIn("feat/mine", start.update_checkout(clone, "2.0.0")[1])
        self.git("checkout", "--quiet", "main", cwd=clone)
        self.assertTrue(start.update_checkout(clone, "2.0.0")[0])
        self.assertEqual((clone / "aws-ai-skill/SKILL.md").read_text(), "two")
        self.git("checkout", "--quiet", "1.0.0", cwd=clone)
        self.assertEqual(start.update_checkout(clone, "2.0.0"), (True, "updated to 2.0.0"))

    def test_the_project_decides_which_library(self):
        self.write("p/stacks/app/main.tf", 'source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/x?ref=1.0.0"')
        self.write("p/.terragrunt-cache/a.tf", "terraform-modules.git//modules/aws/x?ref=9.0.0")
        self.assertEqual(start.release_of(self.base / "p"), "1.0.0")
        library = start.library_at("1.0.0", str(self.remote), self.cache)
        self.assertTrue((library / "modules").is_dir())
        self.assertIsNone(start.library_at("5.0.0", str(self.remote), self.cache))
        self.assertIsNone(start.library_at("main", str(self.remote), self.cache))
        self.assertEqual([path.name for path in (self.cache / "library").iterdir()], ["1.0.0"])

    def test_the_toolkit_is_found_in_the_settings(self):
        self.assertFalse([path for path in start.toolkit_files(self.base) if path.startswith(str(self.base))])
        self.write(".mcp.json", {"mcpServers": {"aws-mcp": {"command": "uvx"}}})
        self.assertIn(str(self.base / ".mcp.json"), start.toolkit_files(self.base))


ROLE = {
    "name": "shop-dev-app", "module": "module.app", "trust": [{"Principal": {"Service": "lambda.amazonaws.com"}}], "managed_policies": [],
    "statements": [
        {"Effect": "Allow", "Action": ["s3:GetObject*", "kms:Decrypt"], "Resource": "arn:aws:s3:::a/*"},
        {"Effect": "Allow", "Action": "sns:Publish", "Resource": "*"},
        {"Effect": "Allow", "Action": "s3:DeleteObject", "Resource": "*"},
        {"Effect": "Deny", "Action": "s3:DeleteObject", "Resource": "*"},
    ],
}


class RightsTests(Folder):
    def setUp(self):
        super().setUp()
        other = {**ROLE, "name": "shop-dev-other"}
        self.report = self.write("report.json", {"environments": {"dev": {"layers": {"app": {"resources": [], "roles": [ROLE, other]}}}}})

    def ask(self, *arguments):
        return output_of(rights.main, "--report", self.report, "--environment", "dev", *arguments)

    def test_missing_rights_are_named(self):
        needs = self.write("needs.json", {"Policies": [{"Policy": {"Statement": [
            {"Effect": "Allow", "Action": ["s3:GetObject", "s3:PutObjectAcl", "sqs:SendMessage"], "Resource": "*"}]}}]})
        code, text = self.ask("--role", "app", "--needs", needs, "--need", "s3:DeleteObject")
        self.assertEqual(code, 1)
        self.assertIn("MISSING  sqs:SendMessage", text)
        self.assertIn("MISSING  s3:DeleteObject", text, "a Deny wins")
        self.assertIn("ok       s3:GetObject  on arn:aws:s3:::a/*", text)
        self.assertIn("special options (ACL, tags, legal hold, versions): s3:PutObjectAcl", text)
        self.assertIn("not needed by the code that was read: sns:Publish", text)

    def test_what_the_code_must_match(self):
        layers = {"app": {"resources": [], "roles": [], "code": [{"address": "f", "handler": "a.b", "variables": ["TABLE"]}]}}
        self.report = self.write("report.json", {"environments": {"dev": {"layers": layers}}})
        code, text = self.ask("--code")
        self.assertEqual(code, 0)
        self.assertIn('handler: "a.b"', text)

    def test_everything_there_and_wrong_names(self):
        self.assertEqual(self.ask("--role", "app", "--need", "s3:GetObject")[0], 0)
        self.assertEqual(self.ask("--role", "nobody")[0], 2)
        self.assertEqual(self.ask("--role", "shop", "--need", "s3:GetObject")[0], 2)
        self.assertIn("may use: kms, s3, sns", self.ask()[1])


def change(address, kind, actions, before=None, after=None, **more):
    return {"address": address, "type": kind, "mode": "managed", "change": {"actions": actions, "before": before, "after": after, **more}}


class PlanTests(Folder):
    def explain(self, *changes):
        path = self.write("plan.json", {"terraform_version": "1.17.0", "planned_values": {}, "resource_changes": list(changes)})
        return output_of(plan.main, path)

    def test_lost_data_is_said_first(self):
        code, text = self.explain(
            change("module.a.aws_dynamodb_table.this", "aws_dynamodb_table", ["delete", "create"], {}, {}, replace_paths=[["hash_key"]]),
            change("module.b.aws_s3_bucket.this", "aws_s3_bucket", ["delete"], {}),
            change("module.c.aws_cloudwatch_metric_alarm.this", "aws_cloudwatch_metric_alarm", ["delete"], {}),
        )
        self.assertEqual(code, 1)
        self.assertIn("module.a.aws_dynamodb_table.this is deleted and made new (made again because of: hash_key)", text)
        self.assertIn("module.b.aws_s3_bucket.this is deleted", text)
        self.assertIn("0 new, 0 changed, 1 made again, 2 deleted", text)
        self.assertEqual(text.count("module.b.aws_s3_bucket.this"), 1)
        self.assertIn("deleted, without data in it\n  module.c.", text)

    def test_what_becomes_less_safe_and_what_stops(self):
        code, text = self.explain(
            change("aws_lb.a", "aws_lb", ["delete", "create"], {"deletion_protection": True}, {"deletion_protection": False}),
            change("aws_vpc_security_group_ingress_rule.a", "aws_vpc_security_group_ingress_rule", ["create"], None, {"cidr_ipv4": "0.0.0.0/0"}),
            change("aws_iam_role_policy.a", "aws_iam_role_policy", ["update"], {"policy": "{}"}, {"policy": '{"Action": "*"}'}),
        )
        self.assertEqual(code, 1)
        for part in ("deletion_protection becomes false", "everybody on the internet may connect (0.0.0.0/0)", "its policy may do everything",
                     "old one first, so there is a gap"):
            self.assertIn(part, text)

    def test_secrets_stay_out_and_a_quiet_plan_is_fine(self):
        code, text = self.explain(
            change("aws_db_instance.a", "aws_db_instance", ["update"], {"password": "old-secret"}, {"password": "new-secret"}, after_sensitive={"password": True}),
            change("aws_sqs_queue.a", "aws_sqs_queue", ["create"], None, {"name": "x"}),
            change("aws_sqs_queue.b", "aws_sqs_queue", ["no-op"], {}, {}),
        )
        self.assertEqual(code, 0)
        self.assertNotIn("-secret", text)
        self.assertIn("1 new, 1 changed", text)
        self.assertIn("aws_db_instance.a: password", text, "the name of a setting is no secret")
        self.assertIn("the project itself: 1 aws_sqs_queue", text)
        self.assertIn("Nothing in it deletes data", text)

    def test_something_else_is_no_plan(self):
        self.assertEqual(output_of(plan.main, self.write("state.json", {"values": {}}))[0], 2)
        self.assertEqual(output_of(plan.main, self.base / "none.json")[0], 2)


class FirstStartTests(Folder):
    def test_commands_only_read_and_limits_add_up(self):
        self.write("project.hcl", 'locals {\n  architecture = "arm64"\n}\n')
        for name, account in (("dev", "111122223333"), ("prod", "111122223333")):
            self.write(f"envs/{name}/env.hcl", (
                f'locals {{\n  account_id = "{account}"\n  region = "us-east-1"\n  state_bucket = "state"\n'
                f'  image = "{account}.dkr.ecr.us-east-1.amazonaws.com/shop/{name}:1.0"\n'
                '  hosted_zone = {\n    id = "Z1"\n    name = "example.com"\n  }\n  zones = ["us-east-1a"]\n  model = "us.anthropic.claude-x"\n}\n'
            ))
        layer = {"roles": [], "resources": [
            {"address": 'module.a.aws_ecs_task_definition.this["web"]', "type": "aws_ecs_task_definition", "size": {"cpu": ["1024"]}},
            {"address": "module.a.aws_sesv2_email_identity.this", "type": "aws_sesv2_email_identity"},
            {"address": 'module.a.aws_appautoscaling_target.fixed["web"]', "type": "aws_appautoscaling_target", "size": {"max_capacity": [20]}},
            {"address": 'module.a.aws_eks_node_group.this["main"]', "type": "aws_eks_node_group", "size": {"max_size": [6]}},
            {"address": "module.a.aws_lakeformation_permissions.this", "type": "aws_lakeformation_permissions"},
        ]}
        report = self.write("report.json", {"environments": {name: {"layers": {"app": layer}} for name in ("dev", "prod")}})
        code, text = output_of(first_start.main, "--project", self.base, "--report", report)
        self.assertEqual(code, 0)
        self.assertIn("at least 40, and what already runs there", text)
        self.assertIn("repository-name shop/prod --image-ids imageTag=1.0", text)
        self.assertIn("none of them is use1-az3", text)
        self.assertIn("Now there is dev: 111122223333, dev: example.com", text)
        self.assertIn("ProductionAccessEnabled", text)
        self.assertIn("at least 12, and what already runs there", text)
        self.assertIn("--model-id anthropic.claude-x", text)
        self.assertIn("AWSServiceRoleForAutoScaling", text)
        self.assertIn("get-data-lake-settings", text)
        self.assertEqual(text.count("get-hosted-zone"), 1)
        commands = [line.split()[2] for line in text.splitlines() if line.startswith("   aws ")]
        self.assertTrue(commands)
        self.assertTrue(all(command.startswith(("get-", "describe-", "list-", "head-")) for command in commands), commands)
        self.assertEqual(output_of(first_start.main, "--project", self.base / "envs")[0], 1)


if __name__ == "__main__":
    unittest.main()
