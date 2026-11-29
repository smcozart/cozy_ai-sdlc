"""R6 check acceptance: a candidate check must be stable, cheap, catch its offenders, stay silent, and add signal."""
import os


def run(fx):
    window = [c['sha'] for c in fx.log[:fx.cfg['window_merges']]]
    cands = fx.candidates.items() if isinstance(fx.candidates, dict) else ((c['name'], c) for c in fx.candidates)
    out = {}
    for name, spec in cands:
        script = os.path.join(fx.F, spec.get('script') or f'candidate_checks/{name}.sh')
        bad, fixes = [fx.rev(s) for s in spec['offenders']], [fx.rev(s) for s in spec['fixes']]
        quiet = [s for s in window if s not in bad]
        runs = {s: (fx.check(script, s), fx.check(script, s, fresh=True)) for s in dict.fromkeys(bad + fixes + quiet)}
        ok = lambda s: runs[s][0][0]
        rules = [('STABLE', all(a[0] == b[0] for a, b in runs.values())),
                 ('CHEAP', all(t < fx.cfg['max_check_seconds'] for pair in runs.values() for _, t in pair)),
                 ('FAIL_FIRST', not any(map(ok, bad)) and all(map(ok, fixes))),
                 ('SILENT', all(map(ok, quiet))),
                 ('REDUNDANT', not all(any(not fx.check(fx.existing(c), s)[0] for c in fx.cfg['required_checks'])
                                       for s in bad))]
        rule = next((r for r, passed in rules if not passed), None)
        out[name] = {'decision': 'REJECT' if rule else 'ACCEPT', 'rule': rule}
    return out
