# Development

The docs live in `docs/` as Markdown files rendered by Sphinx with MyST.
Executable examples use standard doctest prompts in indented Markdown blocks.

## Common Commands

Run the Pyrlang test suite:

```bash
make test
```

Run doctests in the docs with Pyrlang:

```bash
uv run poe docs-doctest
```

Build the Sphinx HTML docs:

```bash
uv run poe docs
```

Run doctest and then build HTML:

```bash
uv run poe docs-check
```

Remove generated docs:

```bash
uv run poe docs-clean
```

Build and upload docs:

```bash
uv run poe docs-upload
```

`docs-upload` builds the HTML docs and then rsyncs `docs/_build/html/` to the
configured remote docs path.

## Writing Doctests

Use indented prompt blocks:

    >>> total = 2 + 5
    >>> total
    7

Avoid fenced Markdown blocks for doctest prompts. The standard Python `doctest`
module reads these files directly and treats fenced code fences as literal text.

Prefer assertions or boolean expressions when examples involve pids, refs,
lists, or dictionaries whose display may include runtime-specific references.

    >>> import erlang as erl
    >>> erl.self() == erl.self()
    True

Use fenced blocks for shell commands, literal output, and Sphinx directives.
Use doctest prompt blocks for Pyrlang source:

    >>> from erlang import mnesia
    >>> mnesia.__name__ == "erlang.mnesia"
    True

## Sphinx Setup

The Sphinx config is `docs/conf.py`. It enables MyST and points Sphinx at the
Markdown guide pages through the toctree in `docs/index.md`.

Generated HTML is written to:

```text
docs/_build/html/
```

Keep generated output out of commits.

## Style

Docs should explain BEAM concepts directly instead of hiding them behind Python
metaphors. Use Python style for examples, but name pids, refs, mailboxes,
links, monitors, supervisors, nodes, and Mnesia tables when those are the real
runtime concepts.
