project = "Pyrlang"
author = "Grant Jenks"
copyright = "2026, Grant Jenks"

extensions = [
    "myst_parser",
    "sphinx.ext.doctest",
]

source_suffix = {
    ".md": "markdown",
}

master_doc = "index"
exclude_patterns = ["_build", "Thumbs.db", ".DS_Store"]

myst_enable_extensions = [
    "colon_fence",
    "deflist",
    "fieldlist",
]

html_theme = "alabaster"
