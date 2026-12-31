"""Tests for the static rules of blueprints."""

from pathlib import Path
import shutil
import tempfile
import unittest

import verify_blueprints


class BlueprintBase(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        original = verify_blueprints.verify.ROOT
        root = Path(temp.name).resolve()
        verify_blueprints.verify.ROOT = root
        self.addCleanup(setattr, verify_blueprints.verify, "ROOT", original)
        self.blueprint = root / "blueprints/web"
        (self.blueprint / "stacks/app").mkdir(parents=True)
        (self.blueprint / "stacks/app/variables.tf").write_text('variable "copies" {}\n')
        (self.blueprint / "README.md").write_text("# Web\n")
        (self.blueprint.parent / "README.md").write_text("[`web`](web/README.md)\n")
        (self.blueprint / "project.hcl").write_text('locals {\n  application = "shop"\n}\n')
        (self.blueprint / "layers").mkdir()
        (self.blueprint / "layers/app.hcl").write_text("inputs = {\n" + "".join(
            f"  {name} = local.env.{name}\n" for name in ("copies", "domain_name", "zones", "image", "cidr_block")) + "}\n")
        for name, copies in (("dev", 1), ("uat", 2), ("preprod", 2), ("prod", 3)):
            folder = self.blueprint / "envs" / name
            folder.mkdir(parents=True)
            (folder / "env.hcl").write_text(
                f'locals {{\n  environment = "{name}"\n  copies = {copies}\n  account_id = "111122223333"\n'
                f'  region = "eu-west-1"\n  state_bucket = "shop-state-111122223333"\n  state_region = "eu-west-1"\n'
                f'  domain_name = "{name}-shop.example.com"\n  zones = ["eu-west-1a"]\n'
                f'  image = "111122223333.dkr.ecr.eu-west-1.amazonaws.com/shop:1"\n  cidr_block = "10.{copies}0.0.0/16"\n}}\n'
            )


class BlueprintTests(BlueprintBase):
    def test_a_good_blueprint_has_no_findings(self):
        self.assertEqual(verify_blueprints.static_checks(self.blueprint), [])

    def test_a_blueprint_that_exists_once_needs_a_readme_and_a_place_in_the_list(self):
        single = self.blueprint.parent / "firewall"
        single.mkdir()
        (single / "main.tf").write_text("")
        found = verify_blueprints.static_checks(single)
        self.assertEqual(len(found), 2)
        self.assertTrue(any("does not list firewall" in e for e in found))

    def test_environments_must_have_the_same_shape(self):
        (self.blueprint / "envs/prod/env.hcl").write_text('locals {\n  environment = "prod"\n}\n')
        self.assertTrue(any("must have the same settings as dev" in e for e in verify_blueprints.static_checks(self.blueprint)))

    def test_the_environment_must_have_the_name_of_its_folder(self):
        text = (self.blueprint / "envs/prod/env.hcl").read_text().replace('environment = "prod"', 'environment = "dev"')
        (self.blueprint / "envs/prod/env.hcl").write_text(text)
        self.assertTrue(any("environment must be 'prod'" in e for e in verify_blueprints.static_checks(self.blueprint)))

    def test_every_stack_has_a_layer(self):
        (self.blueprint / "stacks/data").mkdir()
        self.assertEqual(sum("the stacks are" in e for e in verify_blueprints.static_checks(self.blueprint)), 1)

    def test_every_level_has_values(self):
        (self.blueprint / "envs/uat/env.hcl").unlink()
        self.assertTrue(any("must have" in e for e in verify_blueprints.static_checks(self.blueprint)))

    def test_a_wire_needs_a_real_output(self):
        (self.blueprint / "layers/app.hcl").write_text("x = dependency.app.outputs.url\ny = dependency.app.outputs.name\n")
        (self.blueprint / "stacks/app/outputs.tf").write_text('output "url" {}\n')
        found = [item for item in verify_blueprints.static_checks(self.blueprint) if "no layer uses" not in item]
        self.assertEqual(len(found), 1)
        self.assertIn("the stack app has no output 'name'", found[0])

    def test_what_nobody_reads_any_more_is_found(self):
        path = self.blueprint / "project.hcl"
        path.write_text('locals {\n  application = "shop"\n  prompt = "x"\n  base = "a"\n  url = "${local.base}/b"\n}\n')
        for name in ("dev", "uat", "preprod", "prod"):
            env = self.blueprint / "envs" / name / "env.hcl"
            env.write_text(env.read_text().replace("\n}\n", '\n  model = "x"\n}\n'))
        path = self.blueprint / "layers/app.hcl"
        path.write_text(
            'dependency "data" {\n  config_path = "../data"\n  mock_outputs = {\n    a = "1"\n    b = { c = 1 }\n    b = { c = 1 }\n  }\n}\n\n'
            + path.read_text().replace("inputs = {\n", "inputs = {\n  b = dependency.data.outputs.b\n  url = local.project.url\n"))
        found = "\n".join(verify_blueprints.leftovers(self.blueprint, "web"))
        for text in ("no layer uses prompt", "no layer uses model", "has b twice", "has a, and no input takes it"):
            self.assertIn(text, found)
        self.assertEqual(len(found.splitlines()), 4, found)

    def test_security_is_no_choice(self):
        (self.blueprint / "stacks/app/variables.tf").write_text('variable "enable_waf" {}\nvariable "tls_policy" {}\n')
        self.assertEqual(sum("makes security a choice" in e for e in verify_blueprints.static_checks(self.blueprint)), 2)

    def test_two_environments_of_one_account_share_no_name(self):
        role, queue = ("aws_iam_role", "shop-app"), ("aws_sqs_queue", "shop-jobs")
        places = {"dev": ("1", "eu-west-1", {role, queue}), "prod": ("1", "us-east-1", {role, queue}), "uat": ("2", "eu-west-1", {role, queue})}
        found = verify_blueprints.collisions(places)
        self.assertEqual(len(found), 1, "the role is global, the queue is not, and uat has its own account")
        self.assertIn("dev and prod both make aws_iam_role 'shop-app' in every Region", found[0])

    def test_names_come_from_every_module(self):
        state = {"child_modules": [{"resources": [
            {"mode": "managed", "type": "aws_sqs_queue", "values": {"name": "shop-dev-jobs"}},
            {"mode": "managed", "type": "aws_lambda_alias", "values": {"name": "live"}},
            {"mode": "managed", "type": "aws_security_group", "values": {"name": "shop-dev-app"}},
            {"mode": "data", "type": "aws_sqs_queue", "values": {"name": "shop-dev-other"}},
        ]}]}
        self.assertEqual(verify_blueprints.names_in(state, "shop"), {("aws_sqs_queue", "shop-dev-jobs")})

    def test_the_check_uses_a_name_as_long_as_the_real_one(self):
        self.assertEqual(verify_blueprints.stand_in("invoices"), "gatexxxx")
        self.assertEqual(verify_blueprints.stand_in("app"), "gate")

    def test_a_project_has_only_our_modules_of_one_release(self):
        source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/integration/sqs?ref="
        main = self.blueprint / "stacks/app/main.tf"
        main.write_text(f'module "queue" {{\n  source = "{source}4.0.0"\n}}\n')
        self.assertEqual(verify_blueprints.only_modules(self.blueprint, "web"), [])
        main.write_text(
            f'module "queue" {{\n  source = "{source}4.0.0"\n}}\n\nmodule "old" {{\n  source = "{source}3.1.0"\n}}\n\n'
            'module "other" {\n  source = "terraform-aws-modules/sqs/aws"\n}\n\nresource "aws_sqs_queue" "mine" {}\n'
        )
        (self.blueprint / "stacks/app/fix_override.tf").write_text('module "queue" {}\n')
        found = "\n".join(verify_blueprints.only_modules(self.blueprint, "web"))
        for text in ("aws_sqs_queue.mine", "terraform-aws-modules", "3.1.0, 4.0.0", "override file"):
            self.assertIn(text, found)
        self.assertIn("aws_sqs_queue.mine", "\n".join(verify_blueprints.shape_checks(self.blueprint, "web")))

    def test_a_layer_gets_the_real_policy_of_the_layer_before(self):
        text = (
            'dependency "data" {\n  mock_outputs = {\n    connect_policy_json = "{}"\n'
            '    bucket              = { name = "x", writer_policy_json = "{}" }\n    more = {\n      reader_policy_json = "{}"\n    }\n  }\n}\n'
        )
        marked = verify_blueprints.mark_policies(text)
        places = [mark.replace("\\", "") for mark in verify_blueprints.re.findall(r'\{\\"from\\":\\"([\w.]+)', marked)]
        self.assertEqual(places, ["data.connect_policy_json", "data.bucket.writer_policy_json", "data.more.reader_policy_json"])
        states = {"data": {"outputs": {"bucket": {"value": {"writer_policy_json": '{"Statement":[]}'}}}}}
        value = {"a": ['{"from":"data.bucket.writer_policy_json"}'], "b": '{"from":"data.connect_policy_json"}', "c": "x"}
        self.assertEqual(verify_blueprints.real_policies(value, states), {"a": ['{"Statement":[]}'], "b": "{}", "c": "x"})

    def test_a_policy_in_a_mock_does_not_hide_the_real_one(self):
        text = 'dependency "data" {\n  mock_outputs = {\n    table = { name = "main", writer_policy_json = "{\\"Statement\\":[]}" }\n  }\n}\n'
        marked = verify_blueprints.mark_policies(text)
        self.assertIn("data.table.writer_policy_json", marked)
        self.assertNotIn("Statement", marked)
        self.assertIn('name = "main"', marked)

    def test_a_label_with_a_hyphen_keeps_its_policy(self):
        text = 'dependency "data" {\n  mock_outputs = {\n    tables = {\n      best-sellers = { name = "x", reader_policy_json = "{}" }\n    }\n  }\n}\n'
        marked = verify_blueprints.mark_policies(text)
        self.assertIn("data.tables.best-sellers.reader_policy_json", marked)
        states = {"data": {"outputs": {"tables": {"value": {"best-sellers": {"reader_policy_json": "real"}}}}}}
        self.assertEqual(verify_blueprints.real_policies('{"from":"data.tables.best-sellers.reader_policy_json"}', states), "real")

    def test_two_environments_cannot_have_the_same_domain(self):
        def state(kind, **values):
            return {"resources": [{"mode": "managed", "type": kind, "values": values}]}

        mail = verify_blueprints.names_in(state("aws_sesv2_email_identity", email_identity="mail.example.com"))
        places = {"uat": ("1", "eu-west-1", mail), "prod": ("1", "eu-west-1", mail)}
        self.assertEqual(len(verify_blueprints.collisions(places)), 1)
        self.assertEqual(verify_blueprints.collisions({**places, "prod": ("2", "eu-west-1", mail)}), [])
        first = verify_blueprints.names_in(state("aws_route53_record", name="a.example.com", type="A", zone_id="Z1"))
        self.assertEqual(len(verify_blueprints.collisions({"uat": ("1", "eu-west-1", first), "prod": ("1", "us-east-1", first)})), 1)

    def test_the_report_says_what_the_code_must_match(self):
        state = {"resources": [
            {"mode": "managed", "type": "aws_lambda_function", "address": "f",
             "values": {"handler": "a.b", "runtime": "python3.14", "environment": [{"variables": {"TABLE": "secret-value"}}]}},
            {"mode": "managed", "type": "aws_apigatewayv2_route", "address": "r", "values": {"route_key": "GET /x", "authorization_type": "JWT"}},
            {"mode": "managed", "type": "aws_ecs_task_definition", "address": "t", "values": {"container_definitions": verify_blueprints.json.dumps(
                [{"name": "app", "portMappings": [{"containerPort": 8080}], "environment": [{"name": "A", "value": "v"}], "secrets": [{"name": "B"}]}])}},
        ]}
        found = verify_blueprints.expected_of(state)
        self.assertEqual(found[0], {"address": "f", "handler": "a.b", "runtime": "python3.14", "variables": ["TABLE"]})
        self.assertEqual(found[1]["route"], "GET /x")
        self.assertEqual(found[2]["containers"], {"app": {"ports": [8080], "variables": ["A", "B"]}})
        self.assertNotIn("secret-value", str(found))

    def test_layers_come_after_those_that_they_need(self):
        (self.blueprint / "layers/app.hcl").write_text('dependency "data" {}\ndependency "network" {}\n')
        (self.blueprint / "layers/data.hcl").write_text('dependency "network" {}\n')
        (self.blueprint / "layers/network.hcl").write_text("inputs = {}\n")
        self.assertEqual(verify_blueprints.layers_in_order(self.blueprint), [["network"], ["data"], ["app"]])
        (self.blueprint / "layers/app.hcl").write_text('dependency "network" {}\n')
        self.assertEqual(verify_blueprints.layers_in_order(self.blueprint), [["network"], ["app", "data"]])
        (self.blueprint / "layers/network.hcl").write_text('dependency "app" {}\n')
        with self.assertRaises(AssertionError):
            verify_blueprints.layers_in_order(self.blueprint)

    def test_the_report_says_how_big_things_are_and_what_roles_may_do(self):
        policy = '{"Statement": [{"Effect": "Allow", "Action": "s3:GetObject", "Resource": "*"}]}'
        role = {"name": "gate-dev-app", "assume_role_policy": '{"Statement": [{"Principal": {"Service": "lambda.amazonaws.com"}}]}'}
        state = {
            "resources": [{"mode": "managed", "type": "aws_lambda_function", "address": "f", "values": {"memory_size": 512, "role": "x"}}],
            "child_modules": [{"address": "module.role", "resources": [
                {"mode": "managed", "type": "aws_iam_role", "address": "r", "values": role},
                {"mode": "managed", "type": "aws_iam_role_policy", "address": "p", "values": {"policy": policy}},
                {"mode": "managed", "type": "aws_iam_role_policy_attachment", "address": "m",
                 "values": {"policy_arn": "arn:aws:iam::aws:policy/ReadOnlyAccess"}},
            ]}],
        }
        chain = {"dev": {"account": "111122223333", "region": "eu-west-1", "layers": {"app": state}}}
        report = verify_blueprints.json.loads(verify_blueprints.report_of(self.blueprint, chain))
        layer = report["environments"]["dev"]["layers"]["app"]
        self.assertEqual(layer["resources"][0], {"address": "f", "type": "aws_lambda_function", "size": {"memory_size": [512]}})
        self.assertEqual(layer["roles"][0]["name"], "shop-dev-app")
        self.assertEqual(layer["roles"][0]["statements"][0]["Action"], "s3:GetObject")
        self.assertEqual(layer["roles"][0]["managed_policies"], ["arn:aws:iam::aws:policy/ReadOnlyAccess"])

    def test_a_role_that_sends_into_something_encrypted_needs_its_key(self):
        def state(*actions):
            policy = verify_blueprints.json.dumps({"Statement": [{"Effect": "Allow", "Action": list(actions), "Resource": "*"}]})
            return {"child_modules": [{"address": "module.bus", "child_modules": [{"address": "module.bus.module.role[0]", "resources": [
                {"mode": "managed", "type": "aws_iam_role", "address": "r", "values": {"name": "bus", "assume_role_policy": "{}"}},
                {"mode": "managed", "type": "aws_iam_role_policy", "address": "p", "values": {"policy": policy}},
            ]}]}]}

        self.assertIn("the role bus of module.bus may use sqs:SendMessage", verify_blueprints.without_key(state("sqs:SendMessage"), "")[0])
        self.assertTrue(verify_blueprints.without_key(state("s3:Get*"), ""))
        self.assertEqual(verify_blueprints.without_key(state("sqs:SendMessage", "kms:GenerateDataKey"), ""), [])
        self.assertEqual(verify_blueprints.without_key(state("logs:PutLogEvents"), ""), [])
        self.assertEqual(verify_blueprints.without_key(state("sqs:SendMessage"), "# no key needed: bus"), [])
        outside = state("sqs:SendMessage")
        outside["resources"] = outside.pop("child_modules")[0]["child_modules"][0]["resources"]
        self.assertIn("of module.main may use", verify_blueprints.without_key(outside, "")[0])

    def test_the_key_must_allow_each_log_group(self):
        def state(name, *arns):
            condition = {"ArnLike": {"kms:EncryptionContext:aws:logs:arn": list(arns)}} if arns else {}
            policy = {"Statement": [{"Principal": {"Service": "logs.eu-west-1.amazonaws.com"}, "Condition": condition}, {"Principal": "*"}]}
            return {"resources": [
                {"mode": "managed", "type": "aws_kms_key_policy", "address": "k", "values": {"policy": verify_blueprints.json.dumps(policy)}},
                {"mode": "managed", "type": "aws_cloudwatch_log_group", "address": "l", "values": {"name": name, "kms_key_id": "arn"}},
            ]}

        arn = "arn:aws:logs:eu-west-1:111122223333:log-group:/aws/lambda/shop-*"
        self.assertEqual(verify_blueprints.logs_without_key(state("/aws/lambda/shop-pay", arn)), [])
        self.assertIn("/aws/glue/shop", verify_blueprints.logs_without_key(state("/aws/glue/shop", arn))[0])
        self.assertEqual(verify_blueprints.logs_without_key(state("/aws/glue/shop", arn, "arn:aws:logs:eu-west-1:111122223333:*")), [])
        self.assertEqual(verify_blueprints.logs_without_key(state("/aws/glue/shop")), [])
        self.assertEqual(verify_blueprints.logs_without_key({"resources": state("/aws/glue/shop", arn)["resources"][1:]}), [], "the key is of another layer")

    def test_zones_may_be_inside_another_input(self):
        self.assertEqual(verify_blueprints.zones_in({"zones": ["a"], "network": {"zones": ["b"], "size": 1}, "names": ["c"]}), ["a", "b"])

    def test_values_become_hcl(self):
        self.assertEqual(verify_blueprints.hcl({"a": [1, "x"], "b": {}}), '{\n      "a" = [1, "x"]\n      "b" = {}\n    }')
        self.assertEqual(verify_blueprints.hcl("${x}"), '"$${x}"')


class ChangedTests(unittest.TestCase):
    def test_a_change_checks_the_blueprints_that_use_it(self):
        every = [path for path in sorted(verify_blueprints.BLUEPRINTS.iterdir()) if (path / "README.md").is_file() and path.name != "project"]
        touched = lambda *files: [path.name for path in verify_blueprints.touched(every, list(files))]
        self.assertEqual(touched("blueprints/worker/envs/dev/env.hcl"), ["worker"])
        self.assertIn("document-inbox", touched("modules/aws/integration/ses/receiving/variables.tf"))
        self.assertNotIn("worker", touched("modules/aws/integration/ses/receiving/variables.tf"))
        self.assertEqual(touched("docs/testing.md"), [])
        self.assertEqual(len(touched("blueprints/project/root.hcl")), len(every))


class PlacesTests(BlueprintBase):
    """Folders in envs/ that are one account in one Region, each with its own layers."""

    def setUp(self):
        super().setUp()
        original = verify_blueprints.new.BLUEPRINTS
        verify_blueprints.new.BLUEPRINTS = self.blueprint.parent
        self.addCleanup(setattr, verify_blueprints.new, "BLUEPRINTS", original)
        source = Path(__file__).resolve().parents[1] / "blueprints/project"
        verify_blueprints.shutil.copytree(source, self.blueprint.parent / "project")
        base = self.blueprint.with_name("company")
        root = '${dirname(find_in_parent_folders("root.hcl"))}'
        files = {
            "README.md": "# Company\n\n`cd envs/prod/app`\n",
            "project.hcl": 'locals {\n  application   = "shop"\n  home_region   = "eu-west-1"\n  second_region = "us-east-1"\n  hub_account = "222233334444"\n}\n',
            "layers/hub.hcl": "inputs = {\n  size = local.env.size\n}\n",
            "layers/app.hcl": (
                'locals {\n  root = "' + root + '"\n}\n\ndependency "first" {\n  enabled     = local.env.copy\n  config_path = "${local.root}/envs/prod/app"\n\n'
                '  mock_outputs = {\n    policy_json = "{}"\n  }\n}\n\ndependency "way" {\n  config_path = "${local.root}/envs/network/hub"\n\n'
                '  mock_outputs = {\n    id = "eu-west-1 222233334444"\n  }\n}\n\n'
                "inputs = {\n  id     = dependency.way.outputs.id\n  policy = dependency.first.outputs.policy_json\n  hub    = local.project.hub_account\n}\n"
            ),
            "stacks/hub/outputs.tf": 'output "id" {}\n',
            "stacks/app/outputs.tf": 'output "policy_json" {}\n',
            "../../tests/blueprints/company/app.auto.hcl": "# eu-west-1\n",
        }
        for folder, account, region, layers, own in (
            ("network", "222233334444", "eu-west-1", ["hub"], "size = 1"), ("prod", "333344445555", "eu-west-1", ["app"], "copy = false"),
            ("prod-us-east-1", "333344445555", "us-east-1", ["app"], "copy = true"),
        ):
            files[f"envs/{folder}/env.hcl"] = (
                f"locals {{\n  layers = {verify_blueprints.json.dumps(layers)}\n  environment = \"prod\"\n  account_id = \"{account}\"\n  region = \"{region}\"\n"
                f'  state_bucket = "shop-state-{account}"\n  state_region = "eu-west-1"\n  {own}\n}}\n'
            )
        for name, text in files.items():
            (base / name).parent.mkdir(parents=True, exist_ok=True)
            (base / name).write_text(text)
        self.places, self.target = base, self.blueprint.parent.parent / "infra"

    def test_places_have_only_their_own_layers(self):
        self.assertEqual(verify_blueprints.shape_checks(self.places, "company"), [])
        (self.places / "stacks/lost").mkdir()
        (self.places / "layers/lost.hcl").write_text("inputs = {}\n")
        env = self.places / "envs/network/env.hcl"
        env.write_text(env.read_text().replace('["hub"]', '["hub", "nothing"]').replace("size = 1", "size = 1\n  copy = true"))
        found = "\n".join(verify_blueprints.shape_checks(self.places, "company"))
        for text in ("stacks/lost: no place has it", "there is no layer nothing", "envs/network/env.hcl: no layer uses copy"):
            self.assertIn(text, found)

    def test_a_label_may_differ_from_the_layer_that_it_reads(self):
        text = (self.places / "layers/app.hcl").read_text()
        self.assertEqual(verify_blueprints.sources_of(text), {"first": "app", "way": "hub"})
        self.assertIn("app.policy_json", verify_blueprints.mark_policies(text))
        self.assertEqual(verify_blueprints.layers_in_order(self.places), [["hub"], ["app"]], "the same layer of another place is no circle")
        (self.places / "stacks/hub/outputs.tf").write_text("")
        self.assertIn("the stack hub has no output 'id'", "\n".join(verify_blueprints.shape_checks(self.places, "company")))

    def test_a_project_gets_its_accounts_and_regions(self):
        verify_blueprints.new.create(
            "company", self.target, application="acme", region="us-east-1", version="4.0.0",
            accounts={"network": "100000000001", "prod": "100000000002"}, second_region="eu-west-1",
        )
        self.assertEqual(verify_blueprints.environments(self.target), ["network", "prod", "prod-eu-west-1"], "the two Regions changed places")
        text = (self.target / "envs/prod-eu-west-1/env.hcl").read_text()
        for wanted in ('account_id = "100000000002"', 'region = "eu-west-1"', 'state_region = "us-east-1"', '"acme-state-100000000002"'):
            self.assertIn(wanted, text)
        self.assertIn('hub_account = "100000000001"', (self.target / "project.hcl").read_text())
        self.assertIn("us-east-1 100000000001", (self.target / "layers/app.hcl").read_text())
        self.assertIn("us-east-1", (self.target / "tests/app.auto.hcl").read_text())
        self.assertIn("cd envs/prod/app", (self.target / "README.md").read_text())
        self.assertTrue((self.target / "envs/network/hub/terragrunt.hcl").is_file())
        self.assertFalse((self.target / "envs/network/app").exists())
        self.assertEqual(verify_blueprints.shape_checks(self.target, "infra"), [])
        with self.assertRaises(verify_blueprints.new.ProjectError):
            verify_blueprints.new.add(self.target, ["dev"])

    def test_what_does_not_fit_places_is_refused(self):
        for arguments in (
            {"envs": ["dev"]}, {"region": "us-east-1"}, {"accounts": {"dev": "100000000001"}}, {"accounts": {"prod": "12"}},
        ):
            with self.subTest(arguments=arguments), self.assertRaises(verify_blueprints.new.ProjectError):
                verify_blueprints.new.create("company", self.target, **arguments)
        with self.assertRaises(verify_blueprints.new.ProjectError):
            verify_blueprints.new.create("web", self.target, ["dev"], second_region="us-east-1")


class NewProjectTests(BlueprintBase):
    """blueprints/new.py makes a project from a blueprint."""

    def setUp(self):
        super().setUp()
        original = verify_blueprints.new.BLUEPRINTS
        verify_blueprints.new.BLUEPRINTS = self.blueprint.parent
        self.addCleanup(setattr, verify_blueprints.new, "BLUEPRINTS", original)
        shutil.copytree(original / "project", self.blueprint.parent / "project")
        (self.blueprint / "stacks/app/main.tf").write_text('module "a" {\n  source = "git::https://github.com/grootan-devops/terraform-modules.git//modules/aws/x?ref=<version>"\n}\n')
        (self.blueprint / "README.md").write_text("[a](../../modules/aws/network/vpc/README.md#b) [c](envs/dev/env.hcl)\n")
        self.target = self.blueprint.parent.parent / "infra"

    def test_environments_take_the_values_of_their_level(self):
        left = verify_blueprints.new.create("web", self.target, ["dev", "qa", "uat"], "orders", "eu-central-1", "4.0.0")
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

    def test_a_project_is_checked_without_the_rules_for_blueprints(self):
        verify_blueprints.new.create("web", self.target, ["qa", "prod"])
        self.assertEqual(verify_blueprints.shape_checks(self.target, "infra"), [])
        (self.target / "envs/qa/env.hcl").write_text('locals {\n  environment = "qa"\n}\n')
        self.assertTrue(any("same settings" in e for e in verify_blueprints.shape_checks(self.target, "infra")))

    def test_one_account_and_two_regions_of_one_environment(self):
        verify_blueprints.new.create(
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
        self.assertEqual(verify_blueprints.shape_checks(self.target, "infra"), [])

    def test_invented_outputs_move_to_the_region_of_the_project(self):
        path = self.blueprint / "layers/app.hcl"
        old = verify_blueprints.new.value_of((self.blueprint / "envs/dev/env.hcl").read_text(), "region")
        path.write_text(path.read_text() + f"# {old}\n")
        verify_blueprints.new.create("web", self.target, ["dev"], region="ap-south-1")
        self.assertIn("# ap-south-1", (self.target / "layers/app.hcl").read_text())

    def test_a_project_gets_the_answers_for_the_check(self):
        answers = verify_blueprints.verify.ROOT / "tests/blueprints/web/app.auto.hcl"
        answers.parent.mkdir(parents=True)
        answers.write_text("x")
        verify_blueprints.new.create("web", self.target, ["dev"])
        self.assertEqual(verify_blueprints.answers_of(self.target, "app"), self.target / "tests/app.auto.hcl")
        self.assertTrue((self.target / "tests/app.auto.hcl").is_file())

    def test_invented_answers_move_to_the_account_of_the_project(self):
        text = verify_blueprints.at_home("arn:aws:events:eu-central-1:111122223333:x", ("444455556666", "ap-south-1"), "eu-central-1")
        self.assertEqual(text, "arn:aws:events:ap-south-1:444455556666:x")

    def test_the_answers_for_a_blueprint_are_not_in_its_folder(self):
        found = verify_blueprints.answers_of(verify_blueprints.BLUEPRINTS / "web", "app")
        self.assertEqual(found, verify_blueprints.verify.ROOT / "tests/blueprints/web/app.auto.hcl")

    def test_roles_images_and_people_need_a_look(self):
        path = self.blueprint / "envs/dev/env.hcl"
        path.write_text(path.read_text().replace("\n}\n", '\n  team_arns = {}\n  admin_arns = { a = "arn" }\n  job_image = "x:1"\n  model = "eu.x"\n}\n'))
        left = "\n".join(verify_blueprints.new.create("web", self.target, ["dev"])["envs/dev/env.hcl"])
        for name in ("admin_arns", "job_image", "model"):
            self.assertIn(f"{name} = ", left)
        self.assertNotIn("team_arns", left)

    def test_zones_of_us_east_1_need_a_look(self):
        left = verify_blueprints.new.create("web", self.target, ["dev", "prod@us-east-1"], "invoices", "eu-west-1", "4.0.0")
        self.assertFalse([value for value in left["envs/dev/env.hcl"] if value.startswith("zones")])
        self.assertTrue([value for value in left["envs/prod/env.hcl"] if value.startswith("zones")])

    def test_a_project_knows_its_blueprint_and_has_rules_for_ai_tools(self):
        verify_blueprints.new.create("web", self.target, ["dev"], version="4.0.0")
        self.assertIn('made_from   = { blueprint = "web", release = "4.0.0" }', (self.target / "project.hcl").read_text())
        self.assertIn("only reads", (self.target / "AGENTS.md").read_text())
        self.assertIn("\n@AGENTS.md\n", (self.target / "CLAUDE.md").read_text())

    def test_the_name_of_the_blueprint_stays_when_the_application_changes(self):
        application = verify_blueprints.new.value_of((self.blueprint / "project.hcl").read_text(), "application")
        verify_blueprints.shutil.copytree(self.blueprint, self.blueprint.with_name(f"online-{application}"))
        verify_blueprints.new.create(f"online-{application}", self.target, ["dev"], "orders")
        self.assertIn(f'blueprint = "online-{application}"', (self.target / "project.hcl").read_text())
        self.assertIn('application = "orders"', (self.target / "project.hcl").read_text())

    def test_an_environment_that_comes_later(self):
        verify_blueprints.new.create("web", self.target, ["dev", "prod"], "orders", "eu-central-1", "4.0.0", {"*": "444455556666"})
        prod = self.target / "envs/prod/env.hcl"
        prod.write_text(prod.read_text().replace("example.com", "orders.test").replace("}\n", '  own = "mine"\n}\n'))
        dev = self.target / "envs/dev/env.hcl"
        dev.write_text(dev.read_text().replace("}\n", '  own = "mine"\n}\n'))
        layer = self.target / "layers/app.hcl"
        layer.write_text(layer.read_text().replace("inputs = {\n", "inputs = {\n  own = local.env.own\n"))
        left = verify_blueprints.new.add(self.target, ["uat", "prod@us-east-1"])
        self.assertEqual(sorted(left), ["envs/prod-us-east-1/env.hcl", "envs/uat/env.hcl"])
        uat = (self.target / "envs/uat/env.hcl").read_text()
        for text in ('environment = "uat"', "copies = 2", 'account_id = "444455556666"', 'own = "mine"', '"uat-', 'zones = ["eu-central-1a"]'):
            self.assertIn(text, uat)
        second = (self.target / "envs/prod-us-east-1/env.hcl").read_text()
        for text in ("copies = 3", 'region = "us-east-1"', 'state_region = "eu-central-1"', 'environment = "prod"'):
            self.assertIn(text, second)
        self.assertTrue((self.target / "envs/uat/app/terragrunt.hcl").is_file())
        ranges = {verify_blueprints.re.search(r'cidr_block = "([^"]+)"', p.read_text()).group(1) for p in self.target.glob("envs/*/env.hcl")}
        self.assertEqual(len(ranges), 4)
        self.assertEqual(verify_blueprints.shape_checks(self.target, "infra"), [])
        for envs in (["uat"], ["prod@us-east-1"], ["live"]):
            with self.assertRaises(verify_blueprints.new.ProjectError):
                verify_blueprints.new.add(self.target, envs)

    def test_a_new_environment_keeps_what_is_no_size(self):
        for name, text in (("dev", '{ runtime = "nodejs", memory = 1 }'), ("uat", '{ runtime = "nodejs", memory = 2 }'),
                           ("preprod", '{ runtime = "nodejs", memory = 3 }'), ("prod", '{ runtime = "nodejs", memory = 3 }')):
            path = self.blueprint / "envs" / name / "env.hcl"
            path.write_text(path.read_text().replace("}\n", f"  function = {text}\n  ready = false\n}}\n"))
        verify_blueprints.new.create("web", self.target, ["prod"], "orders", "eu-west-1", "4.0.0")
        project = self.target / "project.hcl"
        project.write_text(project.read_text().replace("\n}\n", "\n\n  second_step = {\n    ready = true\n  }\n}\n"))
        prod = self.target / "envs/prod/env.hcl"
        text = prod.read_text().replace('"nodejs"', '"python"').replace("ready = false", "ready = true")
        prod.write_text(text.replace("}\n", '  mail_domain = "mail.example.com"\n}\n') if text.count("}\n") == 1 else text[:-2] + '  mail_domain = "mail.example.com"\n}\n')
        left = verify_blueprints.new.add(self.target, ["uat", "prod@us-east-1"])
        uat = (self.target / "envs/uat/env.hcl").read_text()
        for part in ('{ runtime = "python", memory = 2 }', "ready = false", '"uat-mail.example.com"'):
            self.assertIn(part, uat)
        self.assertIn('mail_domain = "uat-mail.example.com"  (your own setting)', left["envs/uat/env.hcl"])
        second = (self.target / "envs/prod-us-east-1/env.hcl").read_text()
        self.assertIn('"mail-us-east-1.example.com"', second)
        self.assertIn("memory = 3", second)

    def test_an_account_for_each_environment(self):
        verify_blueprints.new.create("web", self.target, ["dev", "prod"], accounts={"dev": "111122223333", "prod": "444455556666"})
        prod = (self.target / "envs/prod/env.hcl").read_text()
        self.assertIn('account_id = "444455556666"', prod)
        self.assertIn('"shop-state-444455556666"', prod)
        self.assertIn("111122223333.dkr.ecr", prod, "the image stays in the registry of the first account")

    def test_links_leave_the_repository(self):
        verify_blueprints.new.create("web", self.target, ["qa", "prod"], version="4.0.0")
        text = (self.target / "README.md").read_text()
        self.assertIn("blob/4.0.0/modules/aws/network/vpc/README.md#b", text)
        self.assertIn("[qa](envs/qa/env.hcl), [prod](envs/prod/env.hcl)", text)
        self.assertNotIn("envs/dev", text)

    def test_what_is_turned_on_later_is_known(self):
        self.assertEqual(verify_blueprints.second_step(self.blueprint), {})
        (self.blueprint / "project.hcl").write_text("locals {\n  second_step = {\n    take_jobs = true\n  }\n}\n")
        self.assertEqual(verify_blueprints.second_step(self.blueprint), {"take_jobs": "true"})

    def test_it_refuses_what_it_does_not_know(self):
        for arguments in (
            ("none", self.target), ("web", self.target, ["production"]), ("web", self.blueprint),
            ("web", self.target, ["dev", "dev"]), ("web", self.target, ["dev"], None, None, "4.0.0", {"prod": "444455556666"}),
            ("web", self.target, ["dev"], None, None, "4.0.0", {"dev": "1"}),
        ):
            with self.subTest(arguments=arguments), self.assertRaises(verify_blueprints.new.ProjectError):
                verify_blueprints.new.create(*arguments)
        self.assertFalse(self.target.exists())


if __name__ == "__main__":
    unittest.main()
