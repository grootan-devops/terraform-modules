"""Find input fields that a module does not have.

Terraform stops for an unknown input, but it drops an unknown field inside an object without a message:
`logs = { retention = 7 }` plans, and the logs keep their default. This reads the types of the inputs and the
values in a module call, and names each field that would be lost.
"""

import re
from functools import lru_cache

META = {"source", "version", "providers", "count", "for_each", "depends_on"}
HEREDOC = re.compile(r"<<-?(\w+)\n")
FOR = re.compile(r"for\b")
KEY = re.compile(r"[\w.\-]+")


class Reader:
    """Reads HCL values and types. What it does not understand is None: nothing is said about it."""

    def __init__(self, text):
        self.text, self.at = text, 0

    def peek(self, word):
        return self.text.startswith(word, self.at)

    def space(self):
        while self.at < len(self.text):
            if self.text[self.at] in " \t\r\n":
                self.at += 1
            elif self.peek("#") or self.peek("//"):
                self.line()
            else:
                return

    def line(self):
        end = self.text.find("\n", self.at)
        self.at = len(self.text) if end < 0 else end

    def string(self):
        start = self.at
        self.at += 1
        while not self.peek('"'):
            if self.peek("\\"):
                self.at += 2
            elif self.peek("${") or self.peek("%{"):
                self.at += 2
                self.skip("}")
                self.at += 1
            else:
                self.at += 1
        self.at += 1
        return self.text[start:self.at]

    def skip(self, stop):
        """Go to the first of the characters in stop that is not inside brackets, a text or a comment."""
        start, depth = self.at, 0
        while self.at < len(self.text):
            char = self.text[self.at]
            heredoc = HEREDOC.match(self.text, self.at) if char == "<" else None
            if char == '"':
                self.string()
                continue
            if heredoc:
                self.at = re.compile(rf"(?m)^\s*{heredoc.group(1)}\b").search(self.text, heredoc.end()).end()
                continue
            if char == "#" or self.peek("//"):
                self.line()
                continue
            if depth == 0 and (char in stop or char in ")]}"):
                break
            depth += (char in "([{") - (char in ")]}")
            self.at += 1
        return self.text[start:self.at]

    def value(self, stop):
        """("object", {name: value}), ("each", value) for a loop, ("list", [value]) or None."""
        self.space()
        found = self.object() if self.peek("{") else self.list() if self.peek("[") else None
        return None if self.skip(stop).strip() else found

    def list(self):
        self.at += 1
        self.space()
        if FOR.match(self.text, self.at):
            self.skip(":")
            self.at += 1
            found = [self.value("]")]
            self.at += 1
            return "list", found
        found = []
        while True:
            self.space()
            if self.peek("]"):
                self.at += 1
                return "list", found
            found.append(self.value(",]"))
            self.at += self.peek(",")

    def object(self):
        self.at += 1
        self.space()
        if FOR.match(self.text, self.at):
            self.skip(":")
            while not self.peek("=>"):
                self.at += 1
                self.skip("=")
            self.at += 2
            found = self.value("}")
            self.at += 1
            return "each", found
        found = {}
        while True:
            self.space()
            if self.peek("}"):
                self.at += 1
                return "object", found
            if self.peek(","):
                self.at += 1
                continue
            if self.peek('"'):
                name = self.string().strip('"')
            elif self.peek("("):
                self.at += 1
                name = f"({self.skip(')')})"
                self.at += 1
            else:
                word = KEY.match(self.text, self.at)
                if not word:
                    raise ValueError(f"not understood: {self.text[self.at:self.at + 60]!r}")
                name, self.at = word.group(0), word.end()
            self.space()
            self.at += 1
            found[name] = self.value(",\n}")

    def type(self):
        """("object", {name: type}), ("map", type), ("list", type) or None for everything without fields."""
        self.space()
        word = KEY.match(self.text, self.at)
        name, self.at = word.group(0), word.end()
        if name in ("string", "number", "bool", "any"):
            return None
        self.skip("(")
        self.at += 1
        if name == "object":
            self.space()
            self.at += 1
            found = "object", self.attributes()
        elif name in ("map", "list", "set"):
            found = "map" if name == "map" else "list", self.type()
        elif name == "optional":
            found = self.type()
        else:
            found = None
        self.skip(")")
        self.at += 1
        return found

    def attributes(self):
        found = {}
        while True:
            self.space()
            if self.peek("}"):
                self.at += 1
                return found
            if self.peek(","):
                self.at += 1
                continue
            word = KEY.match(self.text, self.at)
            self.at = word.end()
            self.skip("=")
            self.at += 1
            found[word.group(0)] = self.type()


@lru_cache(maxsize=None)
def inputs(module):
    """Types of the inputs of a module directory."""
    found = {}
    for path in sorted(module.glob("*.tf")):
        for name, body in re.findall(r'(?ms)^variable "(\w+)" \{\n(.*?)^\}', path.read_text()):
            kind = re.search(r"(?m)^  type\s*=", body)
            found[name] = Reader(body[kind.end():]).type() if kind else None
    return found


def lost(value, kind, path):
    if value is None or kind is None:
        return []
    shape, inside = value
    wanted, allowed = kind
    if wanted == "object" and shape == "object":
        return [
            found for name, item in inside.items()
            for found in (lost(item, allowed[name], f"{path}.{name}") if name in allowed else [f"{path}.{name}"])
        ]
    if wanted == "map" and shape == "object":
        return [found for name, item in inside.items() for found in lost(item, allowed, f"{path}[{name}]")]
    if wanted == "map" and shape == "each":
        return lost(inside, allowed, f"{path}[*]")
    if wanted == "list" and shape == "list":
        return [found for item in inside for found in lost(item, allowed, f"{path}[*]")]
    return []


def unknown(body, module):
    """Inputs and fields in the arguments of one call that the module does not have."""
    # Blocks such as providers { } are no arguments.
    body = re.sub(r"(?ms)^(\s*)\w+ \{\n.*?^\1\}\n", "", body)
    _, arguments = Reader("{\n" + body + "\n}").object()
    known = inputs(module)
    return [
        found for name, value in arguments.items() if name not in META
        for found in (lost(value, known[name], name) if name in known else [name])
    ]


def call_errors(text, resolve):
    """One line for each module call in text that sets something its module does not have.

    resolve gives the directory of a source, or None when it is not one of our modules.
    """
    errors = []
    for name, body in re.findall(r'(?ms)^module "([\w-]+)" \{\n(.*?)^\}', text):
        source = re.search(r'(?m)^  source\s*=\s*"([^"]+)"', body)
        module = source and resolve(source.group(1))
        if module and module.is_dir():
            errors += [f"module {name!r} sets {field}, which {module.name} does not have" for field in unknown(body, module)]
    return errors


def test_file_errors(text, module):
    """The same for the runs of a *.tftest.hcl file, whose paths start at the tested module.

    Also a source that does not exist, and a variable that Terraform would read as an expression and not as text.
    """
    errors = []
    shared = re.search(r"(?ms)^variables \{\n(.*?)^\}", text)
    if shared:
        # A name that is no input is a value which the tests share.
        errors += [f"variables sets {field}, which the module does not have" for field in unknown(shared.group(1), module) if not field.isidentifier()]
    for name, body in re.findall(r'(?ms)^run "([\w-]+)" \{\n(.*?)^\}', text):
        source = re.search(r'(?ms)^  module \{\n\s*source\s*=\s*"([^"]+)"', body)
        target = (module / source.group(1)).resolve() if source else module
        values = re.search(r"(?ms)^  variables \{\n(.*?)^  \}", body)
        if not target.is_dir():
            errors.append(f"run {name!r} uses {source.group(1)}, which does not exist")
        elif values:
            errors += [f"run {name!r} sets {field}, which {target.name} does not have" for field in unknown(values.group(1), target)]
    code = "\n".join(line for line in text.splitlines() if not line.lstrip().startswith("#"))
    declared = set(re.findall(r'(?m)^variable "(\w+)"', code))
    if shared:
        declared |= set(re.findall(r"(?m)^  (\w+)\s*=", shared.group(1)))
    # Inside a run of the module itself its own inputs are known too, but nothing gives them a value from outside.
    for name in sorted(set(re.findall(r"(?<![\w.])var\.(sandbox_\w+)", code)) - declared):
        errors.append(f'var.{name} needs a block variable "{name}" {{ type = string }}, or Terraform cannot read its value')
    return errors
