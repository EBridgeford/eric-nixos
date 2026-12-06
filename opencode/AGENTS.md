# Global agent rules

## Python scripts with dependencies

When a Python script needs third-party packages (Pillow, numpy, requests, ...), don't
`pip install`, don't rely on `nix shell nixpkgs#python3Packages.*` (the interpreter
from a separate installable can't import them), and don't assume a package is installed.
Use `uv` with PEP 723 inline script metadata instead:

```python
# /// script
# requires-python = ">=3.12"
# dependencies = ["pillow"]
# ///
from PIL import Image
...
```

Run it with `uv run path/to/script.py`. For a quick one-liner, use
`uv run --with pillow python -c '...'`.

- Put scripts in a scratch or project `scripts/` directory, not next to untrusted
  downloaded files.
- Verify commands you hand to someone else must work as written from a fresh shell: run
  them yourself once before reporting them.
- On NixOS, `uv` is configured to use its own managed CPython (it runs through nix-ld), so
  prebuilt wheels work. Don't point uv at the nix `python3`; wheels fail there with errors
  like `libz.so.1: cannot open shared object file`.
