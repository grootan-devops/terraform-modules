"""Tests for the search for fields that Terraform would drop without a message."""

from pathlib import Path
import tempfile
import textwrap
import unittest

import fields

VARIABLES = '''
variable "logs" {
  description = "Logs."
  type = object({
    create            = optional(bool, false)
    retention_in_days = optional(number, 3) # days { not a bracket
    copies            = optional(map(object({ region = string, tags = optional(map(string), {}) })), {})
  })
  default = {}
}

variable "rules" {
  type = list(object({ port = number, ranges = set(string) }))
}

variable "anything" {
  type = any
}

variable "sandbox_name" {
  type = string
}
'''


class FieldTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.module = Path(self.temp.name).resolve() / "bucket"
        self.module.mkdir()
        (self.module / "variables.tf").write_text(VARIABLES)

    def errors(self, arguments):
        body = textwrap.indent(textwrap.dedent(arguments).strip("\n"), "  ")
        text = f'module "files" {{\n  source = "../bucket"\n\n{body}\n}}\n'
        return fields.call_errors(text, lambda source: self.module)

    def test_known_fields_are_fine(self):
        self.assertEqual(self.errors('''
            logs = {
              create = true, retention_in_days = 7
              copies = { ireland = { region = "eu-west-1", tags = { "Cost Center" = "a${upper("}")}b" } } }
            }
            rules    = [{ port = 443, ranges = ["10.0.0.0/8"] }]
            anything = { what = { ever = 1 } }
        '''), [])

    def test_unknown_input_and_fields(self):
        self.assertEqual(self.errors('''
            log = {}
            logs = { retention = 7, copies = { ireland = { zone = "a", region = "eu-west-1" } } }
            rules = [{ port = 443, range = [] }]
        '''), [
            "module 'files' sets log, which bucket does not have",
            "module 'files' sets logs.retention, which bucket does not have",
            "module 'files' sets logs.copies[ireland].zone, which bucket does not have",
            "module 'files' sets rules[*].range, which bucket does not have",
        ])

    def test_loops_are_read(self):
        self.assertEqual(self.errors('''
            logs  = { copies = { for region in local.regions : region => { zone = region } } }
            rules = [for port in [80, 443] : { ports = port }]
        '''), [
            "module 'files' sets logs.copies[*].zone, which bucket does not have",
            "module 'files' sets rules[*].ports, which bucket does not have",
        ])

    def test_values_that_are_not_written_out_are_left_alone(self):
        self.assertEqual(self.errors('''
            logs     = merge(local.logs, { retention = 7 })
            rules    = var.rules
            anything = <<-EOT
              { retention = } "
            EOT
        '''), [])

    def test_test_file(self):
        text = '''
variables {
  shared_value = "x"
  logs         = { days = 7 }
}

run "main" {
  variables {
    rules = [{ port = 1, ranges = [var.sandbox_zone, var.sandbox_name] }]
    log   = {}
  }
}

run "setup" {
  module {
    source = "../gone"
  }

  variables {
    name = "x"
  }
}
'''
        self.assertEqual(fields.test_file_errors(text, self.module), [
            "variables sets logs.days, which the module does not have",
            "run 'main' sets log, which bucket does not have",
            "run 'setup' uses ../gone, which does not exist",
            'var.sandbox_name needs a block variable "sandbox_name" { type = string }, or Terraform cannot read its value',
            'var.sandbox_zone needs a block variable "sandbox_zone" { type = string }, or Terraform cannot read its value',
        ])


if __name__ == "__main__":
    unittest.main()
