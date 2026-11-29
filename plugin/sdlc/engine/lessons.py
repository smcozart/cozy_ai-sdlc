"""R5 lessons: count mistakes (findings, CI failures, reverts, corrections); repeats become check proposals."""
from collections import Counter
from common import OFF, REVERT
from gate import valid


def run(fx):
    events = []
    for r in fx.reviews:
        pr = next((p for p in fx.prs if p['number'] == r['pr']), None)
        H = pr and fx.rev(pr['branch'])
        if H and valid(fx, r, H, fx.changed(fx.base, H)):
            events += [(r['pr'], f['kind']) for f in r.get('findings', [])]
    events += [(x['pr'] if x.get('pr') is not None else x['sha'], 'ci:' + x['check'])
               for x in fx.runs if x['status'] == 'fail']
    if 'once_per_pr' not in OFF:
        events = set(events)
    counts = Counter(kind for _, kind in events)
    counts['revert'] = sum(bool(REVERT.search(c['msg'])) for c in fx.log)
    counts['correction'] = sum(bool(i.get('corrects')) for i in fx.issues)
    return {'proposals': sorted(k for k, v in counts.items() if v >= fx.cfg['repeat_threshold'] and k not in ('revert', 'correction')),
            'counts': {k: v for k, v in counts.items() if v}}
