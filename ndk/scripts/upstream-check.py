# Compare the pinned VERSION of each recipe (ndk/recipes/<name>.sh) with the newest release Repology knows
# (https://repology.org/api, at most one request per second). Host only; nothing in the build reads this script.
#   python3 -I ndk/scripts/upstream-check.py [RECIPE...]     (default: every recipe)
# Prints "recipe pinned newest status" per recipe; status is one of
#   current     the pin is the newest release
#   outdated    a newer release exists on the pinned release line
#   newer-line  the newest release is on a later line than the one the recipe follows on purpose (LINE below), e.g.
#               an LTS line; the pin itself may still be current on its line
#   ahead       the pin is newer than any release Repology knows
#   unknown     Repology has no stable release of the project (or the recipe has no Repology project)
#   error       the lookup failed (the message says why)
# Exit status: 1 if a recipe is outdated, else 2 if a lookup failed, else 0. Usage errors exit 2.
# Env: ALT_REPOLOGY_API (API base, default https://repology.org/api/v1), ALT_REPOLOGY_DELAY (seconds between
# requests, default 1).
import json, os, re, sys, time, urllib.error, urllib.parse, urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
RECIPES = os.path.join(HERE, '..', 'recipes')
API = os.environ.get('ALT_REPOLOGY_API', 'https://repology.org/api/v1').rstrip('/')
DELAY = float(os.environ.get('ALT_REPOLOGY_DELAY', '1'))
# Repology asks API clients to identify themselves with a link to their source repository
UA = 'android-linux-tools-upstream-check/1 (+https://git.digtvbg.com/ivangotoy/android-linux-tools)'
# recipe -> Repology project name, where they differ; None: no Repology project (the recipe is reported unknown)
PROJECT = {
    'cacert': None,
    'fd': 'fd-find',
    'gdbserver': 'gdb',
    'libbpf-tools': 'bcc',
    'libnetfilter_conntrack': 'libnetfilter-conntrack',
    'libnetfilter_cthelper': 'libnetfilter-cthelper',
    'libnetfilter_cttimeout': 'libnetfilter-cttimeout',
    'liburcu': 'userspace-rcu',
    'lldb-server': 'llvm',
    'perf': 'linux',
}
# recipes that follow one release line on purpose: number of leading version components that name the line
LINE = {'bind': 2, 'mbedtls': 2, 'ncdu': 1, 'openssl': 2, 'perf': 2, 'protobuf': 2}


def usage(msg=None):
    out = sys.stderr if msg else sys.stdout
    if msg:
        print('upstream-check.py: %s' % msg, file=out)
    print('usage: python3 -I ndk/scripts/upstream-check.py [-h] [RECIPE...]', file=out)
    sys.exit(2 if msg else 0)


def pinned(name):
    with open(os.path.join(RECIPES, name + '.sh'), encoding='utf-8') as f:
        for line in f:
            m = re.match(r'VERSION=["\']?([^"\'\s]+)', line)
            if m:
                return m.group(1)
    return None


# pre-release words sort below a missing component (1.0pre4 < 1.0 = 1.0.0); other letters are a later release of the
# same number (tmux 3.8 < 3.8a < 3.8.1); patch-level words count as a separator (bash 5.3p20 = 5.3.20)
PRE = {'alpha', 'beta', 'dev', 'pre', 'rc', 'test'}
SEP = {'p', 'pl', 'patch'}


def key(v):
    # numbers compare as numbers; - . + and the SEP words alike
    k = []
    for t in re.findall(r'\d+|[a-z]+', v.lower()):
        if t.isdigit():
            k.append((1, int(t), ''))
        elif t in PRE:
            k.append((0, 0, t))
        elif t not in SEP:
            k.append((1, 0.5, t))
    return k


def cmp(a, b):
    # a missing component counts as 0 (26.06 = 26.6.0)
    ka, kb = key(a), key(b)
    n = max(len(ka), len(kb))
    zero = (1, 0, '')
    ka += [zero] * (n - len(ka))
    kb += [zero] * (n - len(kb))
    return (ka > kb) - (ka < kb)


def newest(project):
    req = urllib.request.Request('%s/project/%s' % (API, urllib.parse.quote(project, safe='')),
                                 headers={'User-Agent': UA})
    with urllib.request.urlopen(req, timeout=60) as r:
        pkgs = json.load(r)
    vers = {p['version'] for p in pkgs if p.get('status') in ('newest', 'unique')}
    if not vers:
        return None
    best = None
    for v in vers:
        if best is None or cmp(v, best) > 0:
            best = v
    return best


def main(argv):
    if any(a in ('-h', '--help') for a in argv):
        usage()
    bad = [a for a in argv if a.startswith('-')]
    if bad:
        usage('unknown option ' + bad[0])
    names = argv or sorted(f[:-3] for f in os.listdir(RECIPES) if f.endswith('.sh'))
    missing = [n for n in names if not os.path.isfile(os.path.join(RECIPES, n + '.sh'))]
    if missing:
        usage('no recipe ' + ' '.join(missing))
    outdated = failed = 0
    asked = False
    for n in names:
        pin = pinned(n)
        project = PROJECT.get(n, n)
        if pin is None:
            new, status = '-', 'error: no VERSION= line'
            failed += 1
        elif project is None:
            new, status = '-', 'unknown'
        else:
            if asked:
                time.sleep(DELAY)
            asked = True
            try:
                new = newest(project)
            except (urllib.error.URLError, OSError, ValueError, KeyError, TypeError) as e:
                new, status = None, 'error: %s' % e
                failed += 1
            else:
                if new is None:
                    status = 'unknown'
                elif cmp(pin, new) == 0:
                    status = 'current'
                elif cmp(pin, new) > 0:
                    status = 'ahead'
                elif n in LINE and key(pin)[:LINE[n]] != key(new)[:LINE[n]]:
                    status = 'newer-line'
                else:
                    status = 'outdated'
                    outdated += 1
            new = new or '-'
        print('%-24s %-16s %-16s %s' % (n, pin or '-', new, status), flush=True)
    return 1 if outdated else 2 if failed else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
