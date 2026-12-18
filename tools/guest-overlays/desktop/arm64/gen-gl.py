# SPDX-License-Identifier: GPL-3.0-or-later
"""Reuse scalar signatures from the pinned Darling GL bridge."""
from pathlib import Path
import re
import sys

source = Path(sys.argv[1]).read_text().split("g_gl_sigs[] = {", 1)[1].split("};", 1)[0]
rows = re.findall(r'\{ "(gl[A-Z]\w+)", "([\w:]+)" \}', source)
if not rows:
    raise SystemExit("Missing GL signatures")
for name, signature in rows:
    # Exclude pointers, host-width longs and arguments spilled to the stack.
    # String results are copied, and output arguments have dedicated handlers.
    if name not in ("glGetIntegerv", "glReadPixels", "glGetString", "glGetStringi"):
        if not re.fullmatch(r"[vuib]:[iubfd]{0,8}", signature):
            continue
    print(f'    {{ {{ .name = "{name}" }}, "{signature}" }},')
