"""R4 why: issue, proof and review of the last window_merges base commits, from trailers only."""


def run(fx):
    return {c['sha']: {k: c[k] for k in ('issue', 'proof', 'review')} for c in fx.log[:fx.cfg['window_merges']]}
