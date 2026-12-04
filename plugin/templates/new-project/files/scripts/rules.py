"""Project rules, run by ./check. One check per row of AGENTS.md's rules table; each failure names the fix.

When old code already breaks a new rule, put today's count in RATCHET: more fails, the same or fewer
passes. Lower the count as the old cases are fixed; never raise it.
"""
import sys

RATCHET = {}  # "R<n>": {"path": allowed count}


def main():
    fails = []
    # Add a rule as a function that appends lines like:
    #   fails.append("R1 path:line: what is wrong. Fix: what to change.")
    for f in fails:
        print("FAIL", f)
    print(f"rules: {len(fails)} failure(s)")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
