import tempfile
import unittest
from pathlib import Path
from unittest import mock

import arguments

OPTIONAL = {"optional": True}
SCHEMA = {
    "aws_thing": {"block": {
        "attributes": {"id": OPTIONAL, "region": OPTIONAL, "size": OPTIONAL, "colour": OPTIONAL, "arn": {"computed": True}, "old": {"optional": True, "deprecated": True}},
        "block_types": {
            "rule": {"block": {"attributes": {"speed": OPTIONAL}, "block_types": {"rule": {"block": {"attributes": {"deep": OPTIONAL}}}}}},
            "unused": {"block": {"attributes": {"inside": OPTIONAL}}},
        },
    }},
    "aws_cloudwatch_event_target": {"block": {"attributes": {"ecs_target": OPTIONAL}}},
}


class ArgumentTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name).resolve()
        self.module = self.root / "group/thing"
        (self.module / "examples").mkdir(parents=True)
        patch = mock.patch.object(arguments, "MODULES", self.root)
        patch.start()
        self.addCleanup(patch.stop)

    def write(self, code="", readme="", example=""):
        (self.module / "main.tf").write_text(code)
        (self.module / "README.md").write_text(readme)
        (self.module / "examples/main.tf").write_text(example)

    def test_names_what_is_neither_used_nor_explained(self):
        self.write('resource "aws_thing" "this" {\n  size = 1\n  # colour comes later\n}\n')
        self.assertEqual(arguments.missing(self.module, SCHEMA), ["aws_thing colour", "aws_thing rule", "aws_thing unused"])

    def test_the_readme_explains_and_an_unused_block_counts_once(self):
        self.write('resource "aws_thing" "this" {\n  size = 1\n  rule {\n  }\n}\n', "`colour` and `unused` are left out.")
        self.assertEqual(arguments.missing(self.module, SCHEMA), ["aws_thing speed"])

    def test_a_helper_is_explained_by_its_own_module(self):
        self.write('resource "aws_cloudwatch_event_target" "alert" {\n}\n')
        self.assertEqual(arguments.missing(self.module, SCHEMA), [])

    def test_the_module_of_a_helper_has_to_explain_it(self):
        owner = self.root / "integration/eventbridge/rules"
        owner.mkdir(parents=True)
        (owner / "main.tf").write_text('resource "aws_cloudwatch_event_target" "this" {\n}\n')
        (owner / "README.md").write_text("")
        self.assertEqual(arguments.missing(owner, SCHEMA), ["aws_cloudwatch_event_target ecs_target"])

    def test_the_example_shows_every_input_in_one_of_its_calls(self):
        call = 'module "{}" {{\n  source = "git::https://example.com/x.git//modules/aws/{}?ref=1"\n  {} = 1\n}}\n'
        self.write(
            'variable "name" {\n}\nvariable "size" {\n}\nvariable "colour" {\n}\nvariable "speed" {\n}\n',
            example=call.format("a", "group/thing", "size") + call.format("b", "group/thing", "colour") + call.format("c", "group/other", "speed"),
        )
        self.assertEqual(arguments.unshown(self.module), ["speed"])

    def test_every_helper_module_exists(self):
        modules = Path(arguments.__file__).resolve().parents[1] / "modules/aws"
        everywhere, helpers = arguments.shared()
        self.assertIn("name_prefix", everywhere)
        self.assertEqual([path for path in helpers.values() if not (modules / path).is_dir()], [])


if __name__ == "__main__":
    unittest.main()
