"""R7 check report: runs and fails per required check, premerge (local+pr) vs base. Retirement stays human."""


def run(fx):
    report = {}
    for check in fx.cfg['required_checks']:
        for side, wheres in (('premerge', ('local', 'pr')), ('base', ('base',))):
            rows = [x for x in fx.runs if x['check'] == check and x['where'] in wheres]
            report.setdefault(check, {})[side + '_runs'] = len(rows)
            report[check][side + '_fails'] = sum(x['status'] == 'fail' for x in rows)
    return report
