"""This repo's rules, run by ./check. One check per row of AGENTS.md's rules table; each failure names the fix."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GATES = ["tests/validate.sh", "plugin/templates/new-project/files/tests/validate.sh"]
SAME = ["check", "plugin/templates/new-project/files/check"]


def hold_block(path):
    with open(os.path.join(ROOT, path), "rb") as f:
        text = f.read()
    a, b = text.find(b"# >>> hold"), text.find(b"# <<< hold")
    return text[a:b] if 0 <= a < b else None


def main():
    fails = []
    blocks = [hold_block(p) for p in GATES]
    if None in blocks:
        fails.append(f"R1 {GATES[blocks.index(None)]}: no '# >>> hold' ... '# <<< hold' block. Fix: restore the markers.")
    elif blocks[0] != blocks[1]:
        fails.append(f"R1 the hold block differs between {GATES[0]} and {GATES[1]}. Fix: make them byte-for-byte the same in one commit.")
    texts = [open(os.path.join(ROOT, p), "rb").read() for p in SAME]
    if texts[0] != texts[1]:
        fails.append(f"R2 {SAME[0]} and {SAME[1]} differ. Fix: copy one over the other.")
    for f in fails:
        print("FAIL", f)
    print(f"rules: {len(fails)} failure(s)")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
