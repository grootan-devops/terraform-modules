"""Checks for the questions to the module catalog."""

from pathlib import Path
import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import catalog  # noqa: E402

CATALOG = {
    "environments": {"dev": ["sandbox", "dev", "test"], "uat": ["qa", "uat"], "prod": ["prod"]},
    "layers": ["network", "data", "app"],
    "modules": {
        "network/vpc": {
            "title": "VPC", "summary": "A network.", "layer": "network", "create": "Once", "price_while_idle": "NAT",
            "required": ["name"], "outputs": {"arn": ""}, "connects_to": [], "values": {},
        },
        "security/kms": {
            "title": "KMS", "summary": "A key.", "layer": "data", "create": "One", "price_while_idle": "By the month",
            "required": ["name"], "outputs": {"arn": ""}, "connects_to": [], "values": {},
        },
        "integration/sqs": {
            "title": "Queue", "summary": "A queue for work.", "layer": "app", "create": "One", "price_while_idle": "None",
            "required": ["name"], "outputs": {"arn": "", "consumer_policy_json": ""}, "values": {"alarms.create": {"dev": "false", "uat": "true", "prod": None}},
            "connects_to": [{"input": "kms_key_arn", "from": ["security/kms.arn"], "for": "Encrypts"}],
        },
        "compute/app": {
            "title": "App", "summary": "Runs code.", "layer": "app", "create": "One", "price_while_idle": "Each copy",
            "required": ["name", "network"], "outputs": {}, "values": {},
            "connects_to": [
                {"input": "network.subnet_ids", "from": ["network/vpc.subnet_ids"], "for": "Where it runs"},
                {"input": "apps[*].policies", "from": ["integration/sqs.consumer_policy_json"], "for": "Rights"},
            ],
        },
    },
}


class CatalogTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.library = Path(temp.name)
        path = self.library / catalog.CATALOG
        path.parent.mkdir(parents=True)
        path.write_text(json.dumps(CATALOG))

    def ask(self, *arguments):
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = catalog.main(["--library", str(self.library), *arguments])
        return code, out.getvalue() + err.getvalue()

    def test_find_names_the_best_module_first(self):
        code, text = self.ask("find", "queue", "sqs")
        self.assertEqual(code, 0)
        self.assertTrue(text.startswith("integration/sqs"))
        self.assertEqual(self.ask("find", "blockchain")[0], 1)
        self.assertTrue(self.ask("find", "queues for work")[1].startswith("integration/sqs"))

    def test_find_also_knows_the_patterns(self):
        readme = self.library / "patterns/worker/README.md"
        readme.parent.mkdir(parents=True)
        readme.write_text("# Worker pattern\n\nWork in the background.\n")
        self.assertTrue(self.ask("find", "background")[1].startswith("pattern worker: # Worker pattern Work in"))

    def test_plan_shows_connections_and_what_is_missing(self):
        code, text = self.ask("plan", "compute/app", "integration/sqs")
        self.assertEqual(code, 0)
        self.assertIn("integration/sqs.consumer_policy_json -> compute/app.apps[*].policies", text)
        self.assertIn("compute/app.network.subnet_ids: network/vpc.subnet_ids", text)
        self.assertIn("integration/sqs.kms_key_arn: security/kms.arn", text)
        complete = self.ask("plan", "compute/app", "integration/sqs", "network/vpc", "security/kms")[1]
        self.assertIn("- nothing", complete)
        self.assertIn("security/kms.arn -> kms_key_arn of every module", complete)
        self.assertIn("- integration/sqs.consumer_policy_json\n", complete)
        self.assertLess(complete.index("layer network"), complete.index("layer app"))

    def test_values_follow_the_level_of_the_environment(self):
        self.assertIn("alarms.create = true", self.ask("values", "qa", "integration/sqs")[1])
        self.assertIn("alarms.create = false", self.ask("values", "test", "integration/sqs")[1])
        self.assertIn("no value differs", self.ask("values", "prod", "integration/sqs")[1])
        self.assertEqual(self.ask("values", "production", "integration/sqs")[0], 1)

    def test_unknown_module_and_library_without_catalog(self):
        self.assertEqual(self.ask("show", "compute/none")[0], 1)
        (self.library / catalog.CATALOG).unlink()
        code, text = self.ask("show", "compute/app")
        self.assertEqual(code, 2)
        self.assertIn("has no catalog", text)


if __name__ == "__main__":
    unittest.main()
