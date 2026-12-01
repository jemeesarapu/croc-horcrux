from pathlib import Path
import re

# Default operand count for each benchmark.
counts = {
    "rej":         3,
    "bcop":        3,
    "rol":         3,
    "gf":          2,
    "barrett":     1,
    "montgomery":  1,
    "cbd":         1,
    "compress":    1,
    "karats":      2,
}

# Exceptions to the default operand counts.
exceptions = {
    "HORCRUX_MONTG_D":  2,
    "HORCRUX_KARATS_4": 0,
}

for name, default_count in counts.items():

    source = Path(f"bench_{name}.c")
    target = Path(f"bench_fast_{name}.c")

    text = source.read_text()

    def replace_call(match):

        args = [
            arg.strip()
            for arg in match.group(1).split(",")
        ]

        if len(args) != 5:
            raise ValueError(
                f"Unexpected arguments in {source}: {args}"
            )

        opcode, a, b, c, result = args

        count = exceptions.get(
            opcode,
            default_count
        )

        operands = [a, b, c][:count]

        new_args = [opcode] + operands + [result]

        return (
            f"horcrux_fast_{count}("
            + ", ".join(new_args)
            + ")"
        )

    text, replacements = re.subn(
        r"\bhorcrux_execute\s*\(([^()]*)\)",
        replace_call,
        text
    )

    if replacements == 0 or re.search(
        r"\bhorcrux_execute\s*\(", text
    ):
        raise ValueError(
            f"Check unconverted calls in {source}"
        )

    text = '#include "horcrux_fast.h"\n' + text

    target.write_text(text)

    print(
        f"Created {target}: "
        f"{replacements} calls optimized"
    )
