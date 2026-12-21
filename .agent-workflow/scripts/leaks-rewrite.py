#!/usr/bin/env python3
"""The leaks workflow's fix (.agent-workflow/workflows/leaks.yml): what its
fix agent decided (.agent-shell/leaks/replace.json in your checkout: each
leak, OLD, and the made-up text replacing it, NEW) put in place of every
OLD: in your files, your commits (their files and messages) and your Beads
issues (every table's text, every version), each change verified before
anything moves.

  leaks-rewrite.py apply    the agent's: the replacements in your checkout's
                            files (none committed), and where each OLD is:
                            your files, your commits, your Beads, pushed or not
  leaks-rewrite.py local    what isn't pushed: your commits not pushed
                            rewritten, every replacement; what they had from
                            pushed commits made up in one commit put first,
                            on your upstream's (FIX, below), so none of
                            yours changes more than it did; Beads: its
                            commits not pushed rewritten the same, the rest
                            changed now (a Dolt commit)
  leaks-rewrite.py pushed   once you said so: Beads' history rewritten,
                            force-pushed; then main rewritten from the first
                            commit holding an OLD (FIX dropped: nothing left
                            to fix), force-pushed with a lease. Run again
                            after it stopped (between a rewrite and its
                            push): what it rewrote pushed, if the remote is
                            still where its backup saw it

After main moves (local, pushed), your other branches holding a commit it
rewrote move with it: one at such a commit to its rewrite; one with commits
of its own on them, those rebased onto the new ones (a conflict: left as it
was); one checked out in a worktree (an agent's) there, unless it has
changes not committed (left as it was). Each said.

replace.json: [{"old": "...", "new": "...", "why": "..."}...], applied in
its order, literally (a multi-line OLD too), case and all; NEW never holding
its OLD.

Before anything is rewritten, what it was is kept: refs/backup/leaks/STAMP/
(git: main, origin-main, heads/BRANCH), .agent-shell/leaks/backup/STAMP/
(Beads' database, a copy).

Exit status: 0 done; 1 the replacements are wrong (none, malformed, a check
failed: its output to the fix agent); 2 it can't now (your checkout changed,
a push refused, Dolt busy): the run asks you; 3 it can't at all.
"""

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

sys.dont_write_bytecode = True          # no __pycache__ beside the scripts
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import leaks_beads  # noqa: E402

TARGET = "refs/leaks/rewritten"


class Wrong(Exception):
    """The replacements are wrong (exit 1)."""


class CantNow(Exception):
    """It can't now (exit 2)."""


def say(text):
    print(f"leaks-rewrite: {text}", flush=True)


# ====== GIT ======

def run(*args, check=True, input=None, cwd=None):
    """ARGS run: its output (text); failing (CHECK), CantNow."""
    done = subprocess.run(list(args), capture_output=True, text=True, errors="replace", input=input, cwd=cwd)
    if check and done.returncode != 0:
        raise CantNow(f"{' '.join(args)[:100]}: {(done.stderr or done.stdout).strip()[:400]}")
    return done.stdout


def git(*args, check=True, cwd=None):
    return run("git", "-c", "core.quotepath=off", *args, check=check, cwd=cwd)


class CatFile:
    """git cat-file --batch, kept open: objects' contents, fast."""

    def __init__(self):
        self.proc = subprocess.Popen(["git", "cat-file", "--batch"], stdin=subprocess.PIPE,
                                     stdout=subprocess.PIPE)

    def get(self, spec):
        """SPEC's content (bytes), or None if there's no such object."""
        assert self.proc.stdin and self.proc.stdout
        self.proc.stdin.write(spec.encode() + b"\n")
        self.proc.stdin.flush()
        header = self.proc.stdout.readline().split()
        if len(header) < 3 or header[1] == b"missing":
            return None
        data = self.proc.stdout.read(int(header[2]))
        self.proc.stdout.read(1)
        return data

    def close(self):
        assert self.proc.stdin
        self.proc.stdin.close()
        self.proc.wait()


def binary(data):
    return b"\0" in data[:8000]


def apply_bytes(data, pairs):
    for old, new in pairs:
        data = data.replace(old.encode(), new.encode())
    return data


def apply_text(text, pairs):
    for old, new in pairs:
        text = text.replace(old, new)
    return text


def upstream():
    """(REMOTE, BRANCH, ITS COMMIT) of your main's upstream: origin, main."""
    main = os.environ.get("MAIN_BRANCH") or "main"
    ref = git("rev-parse", "--abbrev-ref", f"{main}@{{upstream}}", check=False).strip() or f"origin/{main}"
    sha = git("rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}", check=False).strip()
    remote, _, branch = ref.partition("/")
    return remote, branch, sha or None


def in_history(old, tip, base=None):
    """Non-nil if a commit of base..TIP adds or removes OLD, or says it."""
    span = [tip] + ([f"^{base}"] if base else [])
    return bool(git("log", "-1", "--format=%H", "-S", old, *span).strip()
                or git("log", "-1", "--format=%H", "-F", f"--grep={old}", *span).strip())


def first_holding(pairs, tip):
    """The oldest commit of TIP's history adding an OLD of PAIRS or saying
one, or None."""
    found = set()
    for old, _ in pairs:
        found.update(git("log", "--format=%H", "-S", old, tip).split())
        found.update(git("log", "--format=%H", "-F", f"--grep={old}", tip).split())
    if not found:
        return None
    for commit in git("rev-list", "--reverse", "--topo-order", tip).split():
        if commit in found:
            return commit
    return None


FIX = "Leaks: made up what pushed commits published (the leaks workflow)"


def rewrite(pairs, base, tip_ref, reparent=None, drop=None):
    """TIP_REF's commits after BASE (None: all) rewritten with PAIRS, into
TARGET: ({OLD COMMIT: NEW COMMIT}, {DROPPED OLD COMMIT: ITS OLD PARENT}).
REPARENT: {COMMIT: COMMIT}, a parent outside the range taken for another;
DROP: a commit whose message starts with it left out, its children on its
parent (one with a single parent only)."""
    reparent = {k.encode(): v.encode() for k, v in (reparent or {}).items()}
    marks = os.path.join(git("rev-parse", "--absolute-git-dir").strip(), "leaks-marks")
    export = subprocess.Popen(["git", "fast-export", "--reference-excluded-parents", "--show-original-ids",
                               tip_ref] + ([f"^{base}"] if base else []), stdout=subprocess.PIPE)
    load = subprocess.Popen(["git", "fast-import", "--quiet", "--force", f"--export-marks={marks}"],
                            stdin=subprocess.PIPE)
    assert export.stdout and load.stdin
    out, src = load.stdin, export.stdout
    olds, gone, dropped, old_of = {}, {}, {}, {}
    last_gone = None

    def parent(ref):
        ref = ref.strip()
        return gone.get(ref, reparent.get(ref, ref))

    while True:
        line = src.readline()
        if not line:
            break
        if line.startswith(b"commit "):
            mark = old = msg = None
            head, rest = [f"commit {TARGET}\n".encode()], []
            while True:
                part = src.readline()
                if not part or part == b"\n":
                    rest.append(part)
                    break
                if part.startswith(b"data ") and msg is None:
                    msg = src.read(int(part[5:]))
                elif msg is None:
                    if part.startswith(b"mark :"):
                        mark = part[5:].strip()
                    elif part.startswith(b"original-oid "):
                        old = part[13:].strip()
                    head.append(part)
                elif part.startswith((b"from ", b"merge ")):
                    word, _, ref = part.partition(b" ")
                    rest.append(word + b" " + parent(ref) + b"\n")
                else:
                    rest.append(part)
            assert mark and old and msg is not None
            old_of[mark] = old
            froms = [r[5:].strip() for r in rest if r.startswith(b"from ")]
            if drop and msg.startswith(drop.encode()) and len(froms) == 1 \
                    and not any(r.startswith(b"merge ") for r in rest):
                gone[mark] = froms[0]
                dropped[old.decode()] = froms[0]
                last_gone = froms[0]
                continue
            new_msg = apply_bytes(msg, pairs)
            out.write(b"".join(head) + b"data %d\n" % len(new_msg) + new_msg + b"".join(rest))
            olds[mark] = old.decode()
            last_gone = None
        elif line.startswith(b"reset "):
            out.write(f"reset {TARGET}\n".encode())
            following = src.readline()
            if following.startswith(b"from "):
                following = b"from " + parent(following[5:]) + b"\n"
            out.write(following)
        elif line.startswith(b"data "):
            data = src.read(int(line[5:]))
            if not binary(data):
                data = apply_bytes(data, pairs)
            out.write(b"data %d\n" % len(data) + data)
        else:
            out.write(line)
    if last_gone is not None:
        # The last commit left out: the branch on what it was on.
        out.write(f"reset {TARGET}\nfrom ".encode() + last_gone + b"\n\n")
    out.close()
    if export.wait() != 0 or load.wait() != 0:
        raise CantNow("git fast-export or fast-import failed")
    news = {}
    with open(marks) as file:
        for line in file:
            mark, _, sha = line.strip().partition(" ")
            news[mark.encode()] = sha
    os.remove(marks)
    # A dropped commit's parent, as an old commit's id (a mark: the commit it stood for).
    dropped = {d: (old_of[p].decode() if p in old_of else p.decode()) for d, p in dropped.items()}
    return {old: news[mark] for mark, old in olds.items()}, dropped


def fix_commit(pairs, base):
    """A commit on BASE making up what of PAIRS its files have, or None if
none has any: FIX, your identity, now."""
    olds = [arg for old, _ in pairs for arg in ("-e", old)]
    found = git("grep", "-F", "-l", "-z", *olds, base, "--", check=False)
    paths = [p.split(":", 1)[1] for p in found.split("\0") if p]
    if not paths:
        return None
    index = os.path.join(git("rev-parse", "--absolute-git-dir").strip(), "leaks-index")
    env = dict(os.environ, GIT_INDEX_FILE=index)

    def g(*args, input=None):
        done = subprocess.run(["git", *args], capture_output=True, input=input, env=env)
        if done.returncode != 0:
            raise CantNow(f"git {' '.join(args)[:60]}: {done.stderr.decode(errors='replace').strip()[:200]}")
        return done.stdout
    try:
        g("read-tree", base)
        for path in paths:
            mode, _, sha = g("ls-tree", base, "--", path).decode().split("\t")[0].split(" ")
            data = g("cat-file", "blob", sha)
            if binary(data):
                continue
            new = g("hash-object", "-w", "--stdin", input=apply_bytes(data, pairs)).decode().strip()
            g("update-index", "--cacheinfo", f"{mode},{new},{path}")
        tree = g("write-tree").decode().strip()
        return g("commit-tree", tree, "-p", base, "-m", FIX).decode().strip()
    finally:
        if os.path.exists(index):
            os.remove(index)


def verify(pairs, base, old_tip, new_tip, mapping, dropped=None, reparent=None, since=None):
    """The rewrite of base..OLD_TIP into NEW_TIP (MAPPING; DROPPED, REPARENT
as `rewrite' took them) checked: every commit there, as it was (who, when,
its parents, rewritten) but for the replacements, in its files and its
message; no OLD left in NEW_TIP's files, nor in a commit after SINCE (BASE
by default)."""
    dropped, reparent = dropped or {}, reparent or {}
    commits = git("rev-list", old_tip, *([f"^{base}"] if base else [])).split()
    missing = [c for c in commits if c not in mapping and c not in dropped]
    if missing:
        raise CantNow(f"{len(missing)} commit(s) not rewritten, {missing[0][:7]} first")

    def resolve(commit):
        while commit in dropped:
            commit = dropped[commit]
        return mapping.get(commit, reparent.get(commit, commit))
    fields = "%an%x00%ae%x00%ad%x00%cn%x00%ce%x00%cd%x00%P"
    cat = CatFile()
    try:
        for old, new in mapping.items():
            a = git("log", "-1", f"--format={fields}", old).rstrip("\n").split("\x00")
            b = git("log", "-1", f"--format={fields}", new).rstrip("\n").split("\x00")
            if a[:6] != b[:6]:
                raise CantNow(f"{old[:7]}: its author or committer changed")
            if [resolve(p) for p in a[6].split()] != b[6].split():
                raise CantNow(f"{old[:7]}: its parents aren't the rewritten ones")
            if apply_text(git("log", "-1", "--format=%B", old), pairs) != git("log", "-1", "--format=%B", new):
                raise CantNow(f"{old[:7]}: its message changed other than by the replacements")
            for path in git("diff", "--name-only", "-z", old, new).split("\0"):
                if not path:
                    continue
                before, after = cat.get(f"{old}:{path}"), cat.get(f"{new}:{path}")
                if before is None or after is None or apply_bytes(before, pairs) != after:
                    raise CantNow(f"{old[:7]}: {path} changed other than by the replacements")
    finally:
        cat.close()
    since = since or base
    span = [new_tip] + ([f"^{since}"] if since else [])
    for old, _ in pairs:
        if git("grep", "-F", "-q", "-e", old, new_tip, "--", check=False) or \
                git("log", "-1", "--format=%H", "-F", f"--grep={old}", *span).strip() or \
                git("log", "-1", "--format=%H", "-S", old, *span).strip():
            raise Wrong(f"{old!r} is still there after the rewrite (a binary file, or another spelling?)")


def backup_refs(stamp, **refs):
    for name, sha in refs.items():
        if sha:
            git("update-ref", f"refs/backup/leaks/{stamp}/{name}", sha)


def new_stamp(main):
    """This step's backups' name, their own: the time (then -2, -3...)."""
    base = time.strftime("%Y%m%d-%H%M%S")
    stamp, n = base, 1
    while (git("for-each-ref", f"refs/backup/leaks/{stamp}/", check=False).strip()
           or os.path.exists(os.path.join(main, ".agent-shell", "leaks", "backup", stamp))):
        n += 1
        stamp = f"{base}-{n}"
    return stamp


def last_backup(name):
    """The commit of the newest refs/backup/leaks/STAMP/NAME, or None."""
    for line in git("for-each-ref", "--sort=-refname", "--format=%(refname:lstrip=3) %(objectname)",
                    "refs/backup/leaks/", check=False).splitlines():
        ref, _, sha = line.partition(" ")
        if ref.partition("/")[2] == name:       # STAMP/NAME, not a branch's STAMP/heads/NAME
            return sha
    return None


def is_ancestor(commit, tip):
    return subprocess.run(["git", "merge-base", "--is-ancestor", commit, tip]).returncode == 0


def checkout_on(main_branch):
    """Your checkout on MAIN_BRANCH: its HEAD."""
    if git("branch", "--show-current").strip() != main_branch:
        raise CantNow(f"your checkout isn't on {main_branch}: check it out, then go on")
    return git("rev-parse", "HEAD").strip()


def move_main(main_branch, old_tip, new_tip):
    """Your MAIN_BRANCH moved from OLD_TIP to NEW_TIP, your files left as
they are (the index made NEW_TIP's)."""
    git("update-ref", f"refs/heads/{main_branch}", new_tip, old_tip)
    git("reset", "-q")


def dirty_files():
    """Your tracked files changed and not committed."""
    return [p for p in git("diff", "--name-only", "-z", "HEAD").split("\0") if p]


# Your other branches: those holding a commit main's rewrite replaced, moved
# onto the new ones, each in the worktree it's checked out in, if any (an
# agent's). Their moves run no hook (Beads' would sync in a worktree made
# for a rebase). One being rebased or bisected in a worktree (its HEAD
# detached there) git refuses to move: skipped.
QUIET = ("-c", "core.hooksPath=/dev/null")


def checked_out():
    """{BRANCH: THE WORKTREE IT'S CHECKED OUT IN}."""
    found, path = {}, None
    for line in git("worktree", "list", "--porcelain").splitlines():
        if line.startswith("worktree "):
            path = line[9:]
        elif line.startswith("branch refs/heads/"):
            found[line[18:]] = path
    return found


def rebase(where, new, old):
    """The commits of WHERE's HEAD after OLD rebased onto NEW there; a
conflict, the rebase undone (WHERE as it was) and CantNow."""
    done = subprocess.run(["git", *QUIET, "rebase", "-q", "--no-update-refs", "--onto", new, old], cwd=where,
                          capture_output=True, text=True, errors="replace")
    if done.returncode != 0:
        subprocess.run(["git", *QUIET, "rebase", "--abort"], cwd=where, capture_output=True)
        why = [line for line in (done.stdout + done.stderr).splitlines() if line.startswith("CONFLICT")]
        raise CantNow("its rebase onto the rewritten commits stopped"
                      + (f" ({why[0]}{', ...' if len(why) > 1 else ''})" if why else "")
                      + ": left as it was")


def move_branch(name, tip, old, new, where):
    """Branch NAME, at TIP, moved off OLD (its last commit main's rewrite
replaced) onto NEW (OLD's rewrite): in WHERE, the worktree it's checked out
in, if any. What was done; CantNow, the branch as it was."""
    own = int(git("rev-list", "--count", tip, f"^{old}").strip())
    if where:
        if not os.path.isdir(where):
            raise CantNow(f"checked out in {where}, which is gone (git worktree prune)")
        if git("status", "--porcelain", "--untracked-files=no", cwd=where).strip():
            raise CantNow(f"checked out in {where}, with changes not committed")
        if own:
            rebase(where, new, old)
        else:
            git("reset", "-q", "--keep", new, cwd=where)
    elif own:
        # Rebased in a worktree of its own, then the branch moved there.
        folder = tempfile.mkdtemp(prefix="leaks-rebase-")
        tree = os.path.join(folder, "tree")
        try:
            git(*QUIET, "worktree", "add", "-q", "--detach", tree, tip)
            rebase(tree, new, old)
            git("branch", "-f", name, git("rev-parse", "HEAD", cwd=tree).strip())
        finally:
            git("worktree", "remove", "--force", tree, check=False)
            shutil.rmtree(folder, ignore_errors=True)
    else:
        git("branch", "-f", name, new)
    there = f" in {where}" if where else ""
    return f"its {own} commit(s) rebased onto the rewritten ones{there}" if own else f"moved to {new[:7]}{there}"


def move_branches(main_branch, old_tip, stamp, mapping, dropped=None):
    """Your other branches holding a commit of OLD_TIP's that main's rewrite
replaced (MAPPING; DROPPED: left out, as `rewrite' gave them) moved onto the
new ones, each backed up first (refs/backup/leaks/STAMP/heads/BRANCH): one
at such a commit, to its rewrite; one with commits of its own after it,
those rebased. Each said: moved, rebased, or skipped and why."""
    dropped = dropped or {}

    def resolve(commit):
        while commit in dropped:
            commit = dropped[commit]
        return mapping.get(commit, commit)
    where = checked_out()
    for line in git("for-each-ref", "--format=%(objectname) %(refname:lstrip=2)", "refs/heads/").splitlines():
        tip, _, name = line.partition(" ")
        if name == main_branch:
            continue
        # The last commit of the branch main had: any rewritten before it is
        # in main before it too, so rewritten with it.
        old = git("merge-base", tip, old_tip, check=False).strip()
        if not old or resolve(old) == old:
            continue
        backup = f"refs/backup/leaks/{stamp}/heads/{name}"
        try:
            git("update-ref", backup, tip)
            say(f"git: branch {name}: {move_branch(name, tip, old, resolve(old), where.get(name))} "
                f"(before: {backup})")
        except CantNow as err:
            git("update-ref", "-d", backup, check=False)
            say(f"git: branch {name} skipped: {err}")


# ====== THE REPLACEMENTS ======

def load_pairs(main):
    path = os.path.join(main, ".agent-shell", "leaks", "replace.json")
    try:
        with open(path, encoding="utf-8") as file:
            data = json.load(file)
    except FileNotFoundError:
        raise Wrong(f"no {os.path.relpath(path, main)}: write the replacements first")
    except json.JSONDecodeError as err:
        raise Wrong(f"{os.path.relpath(path, main)} isn't JSON: {err}")
    if not isinstance(data, list):
        raise Wrong("replace.json: a list of {\"old\", \"new\"} ([]: nothing to make up)")
    pairs = []
    for i, entry in enumerate(data, 1):
        old, new = (entry.get("old"), entry.get("new")) if isinstance(entry, dict) else (None, None)
        if not isinstance(old, str) or not isinstance(new, str) or not old.strip():
            raise Wrong(f"replace.json, entry {i}: an \"old\" and a \"new\", both text, \"old\" not blank")
        if old in new:
            raise Wrong(f"replace.json, entry {i}: its new holds its old ({old!r})")
        pairs.append((old, new))
    return pairs


def apply_files(pairs):
    """PAIRS applied to your tracked files: those changed."""
    changed = []
    for path in [p for p in git("ls-files", "-z").split("\0") if p]:
        if not os.path.isfile(path) or os.path.islink(path):
            continue
        with open(path, "rb") as file:
            data = file.read()
        if binary(data):
            continue
        new = apply_bytes(data, pairs)
        if new != data:
            with open(path, "wb") as file:
                file.write(new)
            changed.append(path)
    return changed


# ====== BEADS ======

def sql_text(text):
    """TEXT as an SQL string literal (Dolt's, MySQL's)."""
    return "'" + text.replace("\\", "\\\\").replace("'", "''").replace("\n", "\\n").replace("\r", "\\r") + "'"


def beads_statements(db, pairs, every=False, columns=None):
    """The SQL replacing PAIRS in DB's text: every table's (EVERY: those Dolt
ignores too; COLUMNS: only those, (TABLE COLUMN) each), a statement a
column and pair, where it's there."""
    if columns is not None:
        types = {(r["t"], r["c"]): r["d"] for r in leaks_beads.query(
            db, "SELECT table_name t, column_name c, data_type d FROM information_schema.columns "
                "WHERE table_schema = DATABASE()")}
        columns = [(t, c, types.get((t, c), "text")) for t, c in sorted(columns)]
    elif every:
        rows = leaks_beads.query(db, "SELECT c.table_name t, c.column_name c, c.data_type d "
                                     "FROM information_schema.columns c JOIN information_schema.tables t "
                                     "ON t.table_name = c.table_name AND t.table_schema = c.table_schema "
                                     "WHERE c.table_schema = DATABASE() AND t.table_type = 'BASE TABLE' AND "
                                     "c.data_type IN ('varchar', 'char', 'text', 'tinytext', 'mediumtext', "
                                     "'longtext', 'json')")
        columns = [(r["t"], r["c"], r["d"]) for r in rows]
    else:
        types = {(r["t"], r["c"]): r["d"] for r in leaks_beads.query(
            db, "SELECT table_name t, column_name c, data_type d FROM information_schema.columns "
                "WHERE table_schema = DATABASE()")}
        columns = [(t, c, types.get((t, c), "text")) for t, cols in leaks_beads.text_columns(db).items()
                   for c in cols]
    statements = []
    for table, column, kind in columns:
        for old, new in pairs:
            if kind == "json":
                o, n = json.dumps(old)[1:-1], json.dumps(new)[1:-1]
                statements.append(f"UPDATE `{table}` SET `{column}` = CAST(REPLACE(CAST(`{column}` AS CHAR), "
                                  f"{sql_text(o)}, {sql_text(n)}) AS JSON) "
                                  f"WHERE INSTR(CAST(`{column}` AS CHAR), {sql_text(o)}) > 0")
            else:
                statements.append(f"UPDATE `{table}` SET `{column}` = REPLACE(`{column}`, {sql_text(old)}, "
                                  f"{sql_text(new)}) WHERE INSTR(`{column}`, {sql_text(old)}) > 0")
    return statements


def beads_where(db, pairs):
    """Where each OLD of PAIRS is in DB: {OLD: {"pushed": bool, "unpushed":
bool, "now": bool, "tables": set}}."""
    pushed = leaks_beads.pushed_commits(db)
    found = {old: {"pushed": False, "unpushed": False, "now": False, "tables": set(), "columns": set()}
             for old, _ in pairs}
    for table, _, column, text, commits, now in leaks_beads.versions(db):
        for old, _ in pairs:
            if old in text:
                entry = found[old]
                entry["tables"].add(table)
                entry["columns"].add((table, column))
                entry["now"] = entry["now"] or now
                entry["pushed"] = entry["pushed"] or bool(commits & pushed)
                entry["unpushed"] = entry["unpushed"] or bool(commits - pushed)
    return found


def beads_tables_exist_from(db, columns):
    """The first commit of DB's history (oldest first) from which every one
of COLUMNS, (TABLE COLUMN) each, exists: a binary search (a column, once
made, stays)."""
    # Oldest first: dolt_log's own order (newest first, by its parents),
    # reversed; a date can't order commits made in the same second.
    history = [r["commit_hash"] for r in leaks_beads.query(db, "SELECT commit_hash FROM dolt_log('main')")][::-1]

    def has_all(commit):
        try:
            for table, column in columns:
                leaks_beads.query(db, f"SELECT `{column}` FROM `{table}` AS OF '{commit}' LIMIT 1")
            return True
        except leaks_beads.DoltError:
            return False
    lo, hi = 0, len(history) - 1
    if not has_all(history[hi]):
        raise CantNow(f"Beads: {', '.join(f'{t}.{c}' for t, c in sorted(columns))} not all in its last commit")
    while lo < hi:
        mid = (lo + hi) // 2
        if has_all(history[mid]):
            hi = mid
        else:
            lo = mid + 1
    return history[lo], history[:lo + 1]


def beads_backup(main, db, stamp):
    """DB copied whole (a clone where the disk can: instant), before it's changed."""
    dest = os.path.join(main, ".agent-shell", "leaks", "backup", stamp, "beads-" + os.path.basename(db))
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    for cmd in (["cp", "-c", "-R", db, dest], ["cp", "-a", "--reflink=auto", db, dest]):
        if subprocess.run(cmd, capture_output=True).returncode == 0:
            return dest
    shutil.copytree(db, dest, symlinks=True)
    return dest


def beads_filter(db, pairs, base, columns):
    """DB's commits after BASE rewritten with PAIRS (dolt filter-branch),
in COLUMNS only ((TABLE COLUMN) each: those holding them; another may be
missing from an older commit)."""
    statements = beads_statements(db, pairs, columns=columns)
    if statements:
        leaks_beads.dolt(db, "filter-branch", "--apply-to-uncommitted", "-q", "; ".join(statements), base,
                         timeout=7200)


def beads_now(db, pairs):
    """PAIRS replaced in DB's text now (every table's, Dolt's ignored ones
too: kept here only), committed: non-nil if anything changed."""
    statements = beads_statements(db, pairs, every=True)
    for i in range(0, len(statements), 200):
        leaks_beads.dolt(db, "sql", "-q", "; ".join(statements[i:i + 200]))
    # Staged what Dolt versions (its ignored tables can't be: their changes
    # stay listed), committed if anything was.
    head = leaks_beads.query(db, "SELECT commit_hash FROM dolt_log LIMIT 1")[0]["commit_hash"]
    leaks_beads.dolt(db, "add", ".")
    leaks_beads.dolt(db, "commit", "--skip-empty", "-m", "leaks: made up what the leaks workflow found")
    return leaks_beads.query(db, "SELECT commit_hash FROM dolt_log LIMIT 1")[0]["commit_hash"] != head


# ====== THE STEPS ======

def step_apply(main):
    pairs = load_pairs(main)
    changed = apply_files(pairs)
    remote, branch, base = upstream()
    db = leaks_beads.database(main) if leaks_beads.available() else None
    beads = beads_where(db, pairs) if db else {}
    pushed_any = False
    say(f"{len(pairs)} replacement(s); {len(changed)} file(s) changed: {', '.join(changed) or 'none'}")
    for old, new in pairs:
        in_pushed = bool(base) and in_history(old, base)
        git_unpushed = in_history(old, "HEAD", base)
        files = [p for p in git("grep", "-F", "-l", "-e", new, "--", check=False).split("\n") if p]
        b = beads.get(old)
        where = []
        if in_pushed:
            where.append(f"pushed commits ({remote}/{branch})")
        if git_unpushed:
            where.append("commits not pushed")
        if b and b["tables"]:
            where.append("Beads (" + ", ".join(sorted(b["tables"])) + ("; on its remote" if b["pushed"] else "")
                         + ("; now" if b["now"] else "") + ")")
        pushed_any = pushed_any or in_pushed or bool(b and b["pushed"])
        print(f"  {old[:60]!r} -> {new[:60]!r}: {'; '.join(where) or 'nowhere'}; now in {len(files)} file(s)")
    say("some are in what's pushed: end with pushed" if pushed_any else "none is in what's pushed: end with unpushed")


def check_files(pairs):
    """Your files changed only by the replacements (the agent's apply), all
of them applied; else CantNow."""
    cat = CatFile()
    try:
        for path in dirty_files():
            before = cat.get(f"HEAD:{path}")
            with open(path, "rb") as file:
                now = file.read()
            if before is None or apply_bytes(before, pairs) != now:
                raise CantNow(f"{path} has changes other than the replacements: commit or put them "
                              f"back, then go on")
    finally:
        cat.close()
    if apply_files(pairs):
        say("the replacements weren't all applied: applied now")


def git_local(pairs, main_branch, stamp):
    """Your commits not pushed rewritten with PAIRS, on FIX if your
upstream's files have some: main moved, your files as they are."""
    head = checkout_on(main_branch)
    remote, branch, base = upstream()
    span = ["HEAD"] + ([f"^{base}"] if base else [])
    there = [p for p in pairs if (base and git("grep", "-F", "-q", "-e", p[0], base, "--", check=False))
             or in_history(p[0], "HEAD", base) or git("grep", "-F", "-q", "-e", p[0], "HEAD", "--", check=False)]
    if not there:
        say("git: none of them in your files or commits not pushed")
        return
    backup_refs(stamp, main=head)
    fix = fix_commit(pairs, base) if base else None
    reparent = {base: fix} if fix else None
    if git("rev-list", "--count", *span).strip() != "0":
        mapping, _ = rewrite(pairs, base, f"refs/heads/{main_branch}", reparent=reparent)
        new_tip = git("rev-parse", TARGET).strip()
        git("update-ref", "-d", TARGET)
    else:
        mapping, new_tip = {}, fix or head
    verify(pairs, base, head, new_tip, mapping, reparent=reparent, since=fix or base)
    if new_tip == head:
        say("git: nothing to rewrite")
        return
    move_main(main_branch, head, new_tip)
    if dirty_files():
        raise CantNow(f"the rewrite isn't your files as fixed: {', '.join(dirty_files())} "
                      f"(main moved: refs/backup/leaks/{stamp}/main was it)")
    changed = sum(1 for o, n in mapping.items() if o != n)
    say(f"git: {changed} of {len(mapping)} commit(s) not pushed rewritten"
        + (f", on a commit making up what {remote}/{branch} has ({fix[:7]})" if fix else "")
        + f"; verified (before: refs/backup/leaks/{stamp}/main)")
    move_branches(main_branch, head, stamp, mapping)


def beads_local(main, pairs, stamp):
    """Beads' commits not pushed rewritten with PAIRS, then its text now."""
    db = leaks_beads.database(main)
    if not db or not leaks_beads.available():
        say("Beads: " + ("none" if not db else "no dolt command: not changed"))
        return
    found = beads_where(db, pairs)
    if not any(f["tables"] for f in found.values()):
        say("Beads: none of them there")
        return
    copy = beads_backup(main, db, stamp)
    columns = set().union(*(f["columns"] for f in found.values()))
    remote_branch = leaks_beads.remote_branch(db)
    unpushed = leaks_beads.unpushed_commits(db)
    if unpushed and any(f["unpushed"] for f in found.values()):
        base = leaks_beads.remote_tip(db) if remote_branch else None
        if not base:
            base, _ = beads_tables_exist_from(db, columns)
        beads_filter(db, pairs, base, columns)
    committed = beads_now(db, pairs)
    left = [o for o, f in beads_where(db, pairs).items() if f["now"] or f["unpushed"]]
    if left:
        raise Wrong("Beads: still there now or in its commits not pushed: " + ", ".join(repr(o) for o in left))
    pushed = [o for o, f in found.items() if f["pushed"]]
    say(f"Beads: its commits not pushed ({len(unpushed)}) rewritten, "
        f"{'a commit for the rest' if committed else 'nothing left'} now; verified "
        f"(before: {os.path.relpath(copy, main)})"
        + (f"; {len(pushed)} replacement(s) in what its remote has: yours to rewrite" if pushed else ""))


def step_local(main):
    pairs = load_pairs(main)
    stamp = new_stamp(main)
    check_files(pairs)
    git_local(pairs, os.environ.get("MAIN_BRANCH") or "main", stamp)
    beads_local(main, pairs, stamp)


def git_pushed(pairs, main_branch, stamp):
    """main rewritten with PAIRS from the first commit holding one, FIX
dropped, force-pushed with a lease.  main rewritten already, its remote
not (a run stopped before its push): pushed now, if the remote is still
where that rewrite found it."""
    head = checkout_on(main_branch)
    if dirty_files():
        raise CantNow("your checkout has changes not committed: commit them, then go on")
    remote, branch, _ = upstream()
    if remote:
        git("fetch", "-q", remote)              # the remote as it is: the lease's
    remote, branch, upstream_sha = upstream()
    first = first_holding(pairs, head)
    if first:
        if upstream_sha and not is_ancestor(upstream_sha, head):
            raise CantNow(f"{remote}/{branch} has commits main hasn't: pull them, then go on")
        parents = git("rev-list", "--parents", "-1", first).split()[1:]
        base = parents[0] if parents else None
        backup_refs(stamp, main=head, **{"origin-main": upstream_sha})
        mapping, dropped = rewrite(pairs, base, f"refs/heads/{main_branch}", drop=FIX)
        new_tip = git("rev-parse", TARGET).strip()
        git("update-ref", "-d", TARGET)
        verify(pairs, base, head, new_tip, mapping, dropped=dropped)
        if git("rev-parse", f"{new_tip}^{{tree}}") != git("rev-parse", f"{head}^{{tree}}"):
            raise CantNow("the rewritten main's files aren't today's: nothing moved")
        move_main(main_branch, head, new_tip)
        say(f"git: {len(mapping)} commit(s) rewritten from {first[:7]}"
            + (f", {len(dropped)} fix commit(s) dropped (nothing left to fix)" if dropped else "")
            + f"; verified (before: refs/backup/leaks/{stamp}/main, origin-main)")
        move_branches(main_branch, head, stamp, mapping, dropped)
        head = new_tip
    if not upstream_sha or upstream_sha == head:
        if not first:
            say("git: no commit holds one: nothing to rewrite")
        return
    if not first:
        if not first_holding(pairs, upstream_sha):
            say(f"git: no commit holds one, in main nor {remote}/{branch}: nothing to rewrite")
            return
        # Rewritten by a run stopped before its push.
        if upstream_sha != last_backup("origin-main"):
            raise CantNow(f"main has none of them, {remote}/{branch} still has, and it isn't where the last "
                          f"rewrite found it (refs/backup/leaks/STAMP/origin-main): see what it has, then push "
                          f"yourself")
        say(f"git: main rewritten already, {remote}/{branch} not: pushed now")
    git("push", f"--force-with-lease=refs/heads/{branch}:{upstream_sha}", remote, f"{main_branch}:{branch}")
    git("fetch", "-q", remote)
    say(f"git: force-pushed: {remote}/{branch} now {head[:7]}")
    others = [b.strip() for b in git("branch", "-r", "--contains", first or upstream_sha).splitlines()
              if b.strip() and "->" not in b and b.strip() != f"{remote}/{branch}"]
    if others:
        say(f"git: these still have the old history: {', '.join(others)}: rewrite or delete them")


def beads_main_commits(db):
    return {row["commit_hash"] for row in leaks_beads.query(db, "SELECT commit_hash FROM dolt_log('main')")}


def beads_last_backup(main, db):
    """The newest copy of DB the workflow kept (.agent-shell/leaks/backup/
STAMP/beads-NAME), or None."""
    folder = os.path.join(main, ".agent-shell", "leaks", "backup")
    stamps = sorted(os.listdir(folder), reverse=True) if os.path.isdir(folder) else []
    for stamp in stamps:
        copy = os.path.join(folder, stamp, "beads-" + os.path.basename(db))
        if os.path.isdir(os.path.join(copy, ".dolt")):
            return copy
    return None


def beads_pushed(main, pairs, stamp):
    """Beads' whole history rewritten with PAIRS, force-pushed.  Rewritten
already, its remote not (a run stopped before its push): pushed now, if
the remote is where that rewrite found it."""
    db = leaks_beads.database(main)
    if not db or not leaks_beads.available():
        return
    found = beads_where(db, pairs)
    columns = set().union(*(f["columns"] for f in found.values()))
    remote = leaks_beads.remote_branch(db)
    if columns:
        before = leaks_beads.remote_tip(db) if remote else None
        if before and before not in beads_main_commits(db):
            raise CantNow(f"Beads: {remote} has commits main hasn't: pull them (bd dolt pull), then go on")
        copy = beads_backup(main, db, stamp)
        base, _ = beads_tables_exist_from(db, columns)
        beads_filter(db, pairs, base, columns)
        beads_now(db, pairs)
        left = [o for o, f in beads_where(db, pairs).items() if f["tables"]]
        if left:
            raise CantNow("Beads: still in its history: " + ", ".join(repr(o) for o in left)
                          + f" (before {base[:8]}, where its tables were made?)")
        say(f"Beads: its history rewritten after {base[:8]}; verified (before: {os.path.relpath(copy, main)})")
    if not remote:
        return
    tip = leaks_beads.remote_tip(db)
    if not tip or tip in beads_main_commits(db):
        if not columns:
            say("Beads: none of them in its history, nor in what its remote has: nothing to rewrite")
        return
    if not columns:
        # Rewritten by a run stopped before its push.
        copy = beads_last_backup(main, db)
        if not copy or leaks_beads.remote_tip(copy) != tip:
            raise CantNow(f"Beads: main has none of them, {remote} isn't main's, and isn't where the last rewrite "
                          f"found it (.agent-shell/leaks/backup/): see what it has, then push yourself")
        say(f"Beads: its history rewritten already, {remote} not: pushed now")
    run("bd", "dolt", "push", "--force", cwd=main)
    say("Beads: force-pushed")


def step_pushed(main):
    pairs = load_pairs(main)
    stamp = new_stamp(main)
    # Beads first: what stops the run between a rewrite and its push (a
    # watch taking a rewritten main for a reset) stops it after git's, the
    # last: run again, it pushes what it rewrote.
    beads_pushed(main, pairs, stamp)
    git_pushed(pairs, os.environ.get("MAIN_BRANCH") or "main", stamp)


def main():
    main_dir = os.environ.get("MAIN") or git("rev-parse", "--show-toplevel").strip()
    os.chdir(main_dir)
    steps = {"apply": step_apply, "local": step_local, "pushed": step_pushed}
    if len(sys.argv) != 2 or sys.argv[1] not in steps:
        print(__doc__.split("\n\n")[1], file=sys.stderr)
        sys.exit(3)
    try:
        steps[sys.argv[1]](main_dir)
    except Wrong as err:
        say(str(err))
        sys.exit(1)
    except (CantNow, leaks_beads.DoltError) as err:
        say(str(err))
        sys.exit(2)


if __name__ == "__main__":
    main()
