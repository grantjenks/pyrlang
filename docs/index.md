# Pyrlang

Pyrlang is a Python-style language runtime implemented on the Erlang VM. It is
for Python-shaped source code that wants BEAM processes, message passing,
supervision, distribution, and Mnesia without hiding those runtime semantics.

The most important difference from CPython is that Pyrlang programs run inside
BEAM actors. Object identity, mutable state, imports, and failures are local to
the actor that owns them unless a program explicitly communicates by message.

The guide starts with ordinary Pyrlang source code, then introduces
`import erlang` as the bridge to BEAM-native concurrency.

```{toctree}
:maxdepth: 2
:caption: Guide

tutorial
runtime-model
import-erlang
erlang-api
actors
system-messages
genserver
supervisors
distribution
mnesia
pyrunicorn
chat-demo
development
```

## Building These Docs

The docs are Markdown files rendered by Sphinx. Examples use ordinary doctest
prompts in indented Markdown code blocks so they can be run by Pyrlang itself:

    ./bin/pyrlang -m doctest docs/*.md

The Poe task is:

    uv run poe docs-check
