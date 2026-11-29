"""R9 one config, plus the shared plumbing: fixture files, a scratch git clone, check runs, SDLC_OFF switches."""
import json, os, re, shutil, subprocess, tempfile, time

OFF = set(filter(None, os.environ.get('SDLC_OFF', '').split(',')))
REVERT = re.compile(r'This reverts commit ([0-9a-f]{40})')
ENV = dict(os.environ, GIT_AUTHOR_NAME='gate', GIT_AUTHOR_EMAIL='gate@localhost',
           GIT_COMMITTER_NAME='gate', GIT_COMMITTER_EMAIL='gate@localhost')


class Fixture:
    def __init__(self, F):
        self.F = F = os.path.abspath(F)
        load = lambda n: json.load(open(os.path.join(F, n)))
        self.cfg, self.issues, self.prs, self.reviews, self.candidates = map(load, (
            'config.json', 'issues.json', 'prs.json', 'reviews.json', 'candidate_checks.json'))
        self.runs = [json.loads(l) for l in open(os.path.join(F, 'check_runs.jsonl')) if l.strip()]
        self.repo = tempfile.mkdtemp(prefix='sdlc-')  # all writes happen here, never in F/repo
        subprocess.run(['git', 'clone', '--quiet', '--shared', '--no-checkout', os.path.join(F, 'repo'), self.repo], check=True)
        self.base = self.rev(self.cfg['base_branch'])
        self.open = sorted((p for p in self.prs if p['state'] == 'open'), key=lambda p: p['number'])
        self.log = self._log(self.base)
        self.cache = {}

    def close(self):
        shutil.rmtree(self.repo, ignore_errors=True)

    def git(self, *a, check=True):
        r = subprocess.run(['git', *a], cwd=self.repo, capture_output=True, text=True, errors='replace', env=ENV)
        if r.returncode and check:
            raise RuntimeError(f'git {a}: {r.stderr}')
        return None if r.returncode else r.stdout

    def rev(self, name):
        """Full sha of a branch name or (short) sha, else None."""
        for n in ('origin/' + name, name):
            out = self.git('rev-parse', '-q', '--verify', n + '^{commit}', check=False)
            if out:
                return out.strip()

    def changed(self, B, H):
        """Net diff merge-base(B,H)..H, renames as delete+add."""
        mb = self.git('merge-base', B, H).strip()
        return set(filter(None, self.git('diff', '--no-renames', '--name-only', '-z', mb, H).split('\0')))

    def nlines(self, sha, path):
        out = self.git('cat-file', 'blob', f'{sha}:{path}', check=False)
        return 0 if out is None else len(out.split('\n')) - (out.endswith('\n') or out == '')

    def merge(self, B, H, msg='merge', parents=None):
        """Commit holding H merged into B (parents B,H; or just B for a squash), None on conflict."""
        out = self.git('merge-tree', '--write-tree', B, H, check=False)
        if out is None:
            return None
        ps = [x for p in (parents or (B, H)) for x in ('-p', p)]
        return self.git('commit-tree', out.split()[0], *ps, '-m', msg).strip()

    def existing(self, name):
        return os.path.join(self.F, 'existing_checks', name + '.sh')

    def check(self, script, sha, fresh=False):
        """(passed, seconds) for script run in a checkout of sha; cached per tree unless fresh."""
        key = (script, self.git('rev-parse', sha + '^{tree}').strip())
        if fresh or key not in self.cache:
            self.git('checkout', '-qf', '--detach', sha)
            self.git('clean', '-qffdx')
            t = time.time()
            try:
                ok = subprocess.run(['bash', script], cwd=self.repo, capture_output=True,
                                    timeout=2 * self.cfg['max_check_seconds'] + 30).returncode == 0
            except subprocess.TimeoutExpired:
                ok = False
            self.cache[key] = (ok, time.time() - t)
        return self.cache[key]

    def _log(self, B):
        """Base commits newest first, with Issue/Proof/Review trailers (git's own trailer parsing)."""
        keys = '%x1f'.join(f'%(trailers:key={k},valueonly,separator=%x1d)' for k in ('Issue', 'Proof', 'Review'))
        out = []
        for rec in self.git('log', '--topo-order', f'--format=%H%x1f{keys}%x1f%B%x1e', B).split('\x1e')[:-1]:
            sha, issue, proof, review, msg = rec.lstrip('\n').split('\x1f', 4)
            first = lambda v: v.split('\x1d')[0].strip() or None
            m = re.fullmatch(r'#(\d+)', first(issue) or '')
            out.append(dict(sha=sha, issue=m and int(m[1]), proof=first(proof), review=first(review), msg=msg))
        return out
