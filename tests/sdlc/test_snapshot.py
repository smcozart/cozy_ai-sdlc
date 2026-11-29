"""Cases for the GitHub reader in sdlc/snapshot.py: the verdict block, PR-to-issue links, Blocked-by lines.
The gate's own behaviour is graded by run.sh against the held-out key, not here."""
import os, sys
sys.path.insert(0, os.path.join(os.path.dirname(__file__), '..', '..', 'plugin', 'sdlc'))
from snapshot import parse_review, pr_issue, BLOCKED, CORRECTS

body = """Looks fine apart from one thing.

```
<!-- sdlc-review -->
head: 0123456789abcdef0123456789abcdef01234567
verdict: pass
read: README.md
read: docs/new name.md
finding: broken-link LOW README.md:12 the anchor moved
finding: not a finding line
```"""
rv = parse_review(body, 7, '2026-11-01T00:00:00Z')
cases = [
    (parse_review('LGTM', 7, ''), None),
    (rv['head_sha'], '0123456789abcdef0123456789abcdef01234567'),
    (rv['verdict'], 'PASS'),
    (rv['read'], ['README.md', 'docs/new name.md']),  # a path with a space survives
    (rv['findings'][0], {'kind': 'broken-link', 'severity': 'LOW', 'file': 'README.md', 'line': 12, 'text': 'the anchor moved'}),
    (rv['findings'][1]['kind'], None),  # unparseable finding stays, so the gate rejects the whole review
    (pr_issue({'body': 'Implements #193.\n\nAlso see #12', 'title': 'x'}), 193),
    (pr_issue({'body': 'fixes #4', 'title': 'y (#9)'}), 4),
    (pr_issue({'body': '', 'title': 'Cut the review log (#193)'}), 193),
    (pr_issue({'body': None, 'title': 'no link'}), None),
    ([m[1] for m in BLOCKED.finditer('Scope.\nBlocked by: #3, #5\n')], ['#3, #5']),
    (CORRECTS.search('Corrects: #88')[1], '88'),
]
bad = [(i, got, want) for i, (got, want) in enumerate(cases) if got != want]
for b in bad:
    print('FAIL case', *b)
sys.exit(bool(bad))
