"""R3 board: each issue's state from base trailers (original base), open PRs and the R1 gate."""
from common import OFF, REVERT


def live(fx):
    """Base commits not reverted by a later base commit."""
    seen, reverted = set(), set()
    for c in fx.log:  # newest first
        if c['sha'] in seen and 'revert' not in OFF:
            reverted.add(c['sha'])
        seen.update(REVERT.findall(c['msg']))
    return [c for c in fx.log if c['sha'] not in reverted]


def done(fx):
    """Issues landed or landed-with-gap."""
    return {c['issue'] for c in live(fx) if c['issue'] is not None}


def cycles(fx):
    deps = {i['number']: i.get('blocked_by') or [] for i in fx.issues}
    def reach(n):
        seen, todo = set(), list(deps[n])
        while todo:
            x = todo.pop()
            if x not in seen:
                seen.add(x)
                todo += deps.get(x, [])
        return seen
    R = {n: reach(n) for n in deps}
    return sorted({tuple(sorted(m for m in R[n] if n in R.get(m, ()))) for n in R if n in R[n]})


def run(fx, merge):
    commits, landed = live(fx), done(fx)
    stuck = {n for c in cycles(fx) for n in c}
    board = {}
    for i in fx.issues:
        n = i['number']
        mine = [c for c in commits if c['issue'] == n]
        gates = {merge[str(p['number'])]['decision'] for p in fx.open if p['issue'] == n}
        board[str(n)] = ('landed' if any(c['proof'] and c['review'] for c in mine) else
                         'landed-with-gap' if mine else
                         'needs-sean' if 'HOLD' in gates else
                         'being-fixed' if 'REFUSE' in gates else
                         'ready-to-merge' if 'MERGE' in gates else
                         'closed' if i['state'] == 'closed' else
                         'stuck' if n in stuck else
                         'blocked' if set(i.get('blocked_by') or []) - landed else 'ready')
    return board, [c['sha'] for c in fx.log[:fx.cfg['window_merges']] if c['issue'] is None]
