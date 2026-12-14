# Recipe dependencies from the DEPS lines of ndk/recipes/<name>.sh. Host only; nothing in the build reads this script.
#   python3 -I ndk/scripts/deps.py rdeps NAME...   NAME and every recipe that depends on it, directly or not: the
#                                                  recipes a change of NAME rebuilds (ndk/build.sh hashes each
#                                                  recipe with the hashes of its DEPS)
#   python3 -I ndk/scripts/deps.py deps NAME...    every recipe NAME depends on, directly or not (not NAME itself)
# One recipe per line, in the order ndk/build.sh builds them (ndk/recipes.list, dependencies first).
# Exit status 2 for a usage error or an unknown recipe.
import os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
NDK = os.path.join(HERE, '..')
USAGE = 'usage: python3 -I ndk/scripts/deps.py rdeps|deps NAME...'


def fail(msg):
    print('deps.py: %s' % msg, file=sys.stderr)
    print(USAGE, file=sys.stderr)
    sys.exit(2)


def read_deps():
    deps = {}
    for f in sorted(os.listdir(os.path.join(NDK, 'recipes'))):
        if not f.endswith('.sh'):
            continue
        d = []
        with open(os.path.join(NDK, 'recipes', f), encoding='utf-8') as fh:
            for line in fh:
                m = re.match(r'DEPS=(["\']?)(.*)\1\s*$', line)
                if m:
                    d = m.group(2).split()
                    break
        deps[f[:-3]] = d
    return deps


def all_deps(name, deps):
    # ndk/build.sh all_deps: transitive dependencies, each once, dependencies first
    out = []
    for d in deps.get(name, []):
        for x in all_deps(d, deps) + [d]:
            if x not in out:
                out.append(x)
    return out


def build_order(deps):
    # ndk/build.sh ORDER: every recipe of ndk/recipes.list with its dependencies first, each once; recipes outside the
    # list and its dependencies (never built) last, by name
    order = []
    with open(os.path.join(NDK, 'recipes.list'), encoding='utf-8') as fh:
        listed = [t for line in fh if not line.startswith('#') for t in line.split()]
    for t in listed:
        for x in all_deps(t, deps) + [t]:
            if x not in order:
                order.append(x)
    return order + sorted(set(deps) - set(order))


def main(argv):
    if argv[:1] in (['-h'], ['--help']):
        print(USAGE)
        return 0
    if len(argv) < 2 or argv[0] not in ('rdeps', 'deps'):
        fail('need rdeps or deps and at least one recipe')
    deps = read_deps()
    names = argv[1:]
    unknown = [n for n in names if n not in deps]
    if unknown:
        fail('no recipe ' + ' '.join(unknown))
    if argv[0] == 'deps':
        want = {x for n in names for x in all_deps(n, deps)}
    else:
        want = set(names) | {r for r in deps if set(all_deps(r, deps)) & set(names)}
    for r in build_order(deps):
        if r in want:
            print(r)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
