"""Read-only snapshot of a GitHub repo in the shape the engine reads (the same shape as tests/sdlc/fixture).

Reads GitHub with `gh api` (REST only) and git; writes only inside the snapshot dir it is given.
"""
import json, os, re, subprocess
from concurrent.futures import ThreadPoolExecutor

REVIEW_TAG = '<!-- sdlc-review -->'
LINKS = re.compile(r'\b(?:close[sd]?|fix(?:e[sd])?|resolve[sd]?|implements?)\s+#(\d+)', re.I)
BLOCKED = re.compile(r'^\s*blocked[ -]by:?\s*(.*)$', re.I | re.M)
CORRECTS = re.compile(r'^\s*corrects:?\s*#(\d+)', re.I | re.M)


def gh(path):
    r = subprocess.run(['gh', 'api', '-H', 'Accept: application/vnd.github+json', path],
                       capture_output=True, text=True)
    if r.returncode:
        raise RuntimeError(f'gh api {path}: {r.stderr.strip()}')
    return json.loads(r.stdout or 'null')


def gh_pages(path, pages=3):
    out = []
    for n in range(1, pages + 1):
        rows = gh(f"{path}{'&' if '?' in path else '?'}per_page=100&page={n}")
        out += rows
        if len(rows) < 100:
            break
    return out


def parse_review(body, pr, when):
    """The verdict block (CHANGE-PLAN 4.2) in a PR comment, or None. Unknown lines are ignored; the gate validates."""
    if REVIEW_TAG not in (body or ''):
        return None
    rv = {'pr': pr, 'at': when, 'head_sha': None, 'verdict': None, 'read': [], 'findings': []}
    for line in body.split(REVIEW_TAG, 1)[1].splitlines():
        key, _, val = line.strip().strip('`').partition(':')
        key, val = key.strip().lower(), val.strip()
        if key == 'head':
            rv['head_sha'] = val
        elif key == 'verdict':
            rv['verdict'] = val.upper()
        elif key == 'read' and val:
            rv['read'].append(val)
        elif key == 'finding':
            m = re.match(r'(\S+)\s+(\S+)\s+(.+?):(\d+)\s*(.*)', val)
            rv['findings'].append(m and {'kind': m[1], 'severity': m[2].upper(), 'file': m[3],
                                         'line': int(m[4]), 'text': m[5]} or {'kind': None, 'text': val})
    return rv


def pr_issue(pr):
    m = LINKS.search(pr.get('body') or '') or re.search(r'\(#(\d+)\)', pr.get('title') or '')
    return int(m[1]) if m else None


def blocked_by(repo, issue):
    try:
        deps = [d['number'] for d in gh(f'repos/{repo}/issues/{issue["number"]}/dependencies/blocked_by')]
    except RuntimeError:
        deps = []
    for m in BLOCKED.finditer(issue.get('body') or ''):
        deps += [int(n) for n in re.findall(r'#(\d+)', m[1])]
    return sorted(set(deps))


def take(repo, root, cfg, F, recent=30):
    """Write a snapshot of `repo` (owner/name) into F, using the local clone at `root` for objects."""
    os.makedirs(os.path.join(F, 'existing_checks'), exist_ok=True)
    json.dump(cfg, open(os.path.join(F, 'config.json'), 'w'), indent=1)
    for name in cfg['required_checks']:
        with open(os.path.join(F, 'existing_checks', name + '.sh'), 'w') as f:
            f.write('#!/usr/bin/env bash\n' + cfg['check_commands'][name] + '\n')

    pulls = gh_pages(f'repos/{repo}/pulls?state=open&sort=created&direction=asc')
    pulls += gh(f'repos/{repo}/pulls?state=closed&sort=updated&direction=desc&per_page={recent}')
    prs = [{'number': p['number'], 'issue': pr_issue(p), 'branch': f'pr/{p["number"]}',
            'state': ('open' if p['base']['ref'] == cfg['base_branch'] else 'other-base') if p['state'] == 'open'
            else 'merged' if p.get('merged_at') else 'closed',  # a PR into another branch is not this gate's
            'head': p['head']['sha']} for p in pulls]

    def reviews_of(p):
        n = p['number']
        rows = [(c['created_at'], c['body']) for c in gh_pages(f'repos/{repo}/issues/{n}/comments')]
        rows += [(r.get('submitted_at') or '', r['body']) for r in gh_pages(f'repos/{repo}/pulls/{n}/reviews')]
        return [rv for when, body in sorted(rows) if (rv := parse_review(body, n, when))]

    issues = [i for i in gh_pages(f'repos/{repo}/issues?state=all&sort=updated&direction=desc', pages=2)
              if 'pull_request' not in i]
    with ThreadPoolExecutor(8) as ex:
        reviews = [rv for rows in ex.map(reviews_of, prs) for rv in rows]
        deps = list(ex.map(lambda i: blocked_by(repo, i) if i['state'] == 'open' else [], issues))
    issues = [{'number': i['number'], 'title': i['title'], 'state': i['state'], 'blocked_by': d,
               'corrects': (m := CORRECTS.search(i.get('body') or '')) and int(m[1])}
              for i, d in zip(issues, deps)]

    # git: a bare repo sharing the local clone's objects; base and PR heads fetched from GitHub
    R = os.path.join(F, 'repo')
    subprocess.run(['git', 'clone', '-q', '--bare', '--shared', root, R], check=True)
    url = subprocess.run(['git', '-C', root, 'remote', 'get-url', 'origin'], capture_output=True, text=True).stdout.strip()
    base = cfg['base_branch']
    refs = [f'+refs/heads/{base}:refs/heads/{base}'] + [f'+refs/pull/{p["number"]}/head:refs/heads/pr/{p["number"]}' for p in prs]
    deep = ['--unshallow'] if os.path.exists(os.path.join(R, 'shallow')) else []  # merge-base needs full history
    subprocess.run(['git', '-C', R, 'fetch', '-q', *deep, url, *refs], check=True)

    # check history: the repo's own log if it keeps one, plus GitHub check runs on base commits and open PR heads
    runs = []
    log = os.path.join(root, '.sdlc', 'check_runs.jsonl')
    if os.path.exists(log):
        runs += [json.loads(l) for l in open(log) if l.strip()]
    names = cfg.get('ci_names', {})
    shas = subprocess.run(['git', '-C', R, 'rev-list', f'--max-count={cfg["window_merges"]}', base],
                          capture_output=True, text=True).stdout.split()
    targets = [(s, 'base', None) for s in shas] + [(p['head'], 'pr', p['number']) for p in prs if p['state'] == 'open']

    def ci(t):
        sha, where, pr = t
        try:
            rows = gh(f'repos/{repo}/commits/{sha}/check-runs?per_page=100')['check_runs']
        except RuntimeError:
            return []
        return [{'sha': sha, 'check': names.get(c['name'], c['name']), 'status': 'pass' if c['conclusion'] == 'success' else 'fail',
                 'where': where, 'pr': pr} for c in rows if c['conclusion'] in ('success', 'failure')]
    with ThreadPoolExecutor(8) as ex:
        runs += [r for rows in ex.map(ci, targets) for r in rows]

    cands = os.path.join(root, '.sdlc', 'candidates.json')
    cands = json.load(open(cands)) if os.path.exists(cands) else []
    for c in cands:  # scripts are repo paths; the engine reads them relative to F unless absolute
        c['script'] = os.path.join(os.path.abspath(root), c.get('script') or f'.sdlc/candidates/{c["name"]}.sh')
    json.dump(cands, open(os.path.join(F, 'candidate_checks.json'), 'w'), indent=1)
    for name, rows in (('prs.json', prs), ('reviews.json', reviews), ('issues.json', issues)):
        json.dump(rows, open(os.path.join(F, name), 'w'), indent=1)
    with open(os.path.join(F, 'check_runs.jsonl'), 'w') as f:
        f.writelines(json.dumps(r) + '\n' for r in runs)
