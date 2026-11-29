"""R1 merge gate: a valid review of exactly H, required checks green on H merged into B, hold paths wait for Sean."""
import re
from common import OFF

REFUSE = {'NO_REVIEW', 'REVIEW_FAILED', 'CHECKS_RED'}


def valid(fx, rv, H, files):
    return (rv.get('verdict') in ('PASS', 'FAIL')
            and all(f.get('kind') in fx.cfg['finding_kinds'] and isinstance(f.get('line'), int)
                    and 1 <= f['line'] <= fx.nlines(H, f.get('file')) for f in rv.get('findings', []))
            and ('read_coverage' in OFF or files <= set(rv.get('read', []))))


def gate(fx, pr, B):
    H = fx.rev(pr['branch'])
    files = fx.changed(B, H)
    heads = set(fx.git('rev-list', f'{B}..{H}').split()) if 'head_match' in OFF else {H}
    good = [r for r in fx.reviews if r['pr'] == pr['number'] and fx.rev(r.get('head_sha') or '') in heads
            and valid(fx, r, H, files)]
    reasons = []
    if not good:
        reasons.append('NO_REVIEW')
    elif good[-1]['verdict'] == 'FAIL' or any(str(f.get('severity')).upper() == 'HIGH' for f in good[-1].get('findings', [])):
        reasons.append('REVIEW_FAILED')
    target = H if 'merge_result' in OFF else fx.merge(B, H)
    if not target or not all(fx.check(fx.existing(c), target)[0] for c in fx.cfg['required_checks']):
        reasons.append('CHECKS_RED')
    if 'hold' not in OFF and any(re.search(p, f) for p in fx.cfg['hold_paths'] for f in files):
        reasons.append('HOLD_PATH')
    return {'decision': 'REFUSE' if REFUSE & set(reasons) else 'HOLD' if reasons else 'MERGE', 'reasons': reasons}


def run(fx):
    return {str(p['number']): gate(fx, p, fx.base) for p in fx.open}
