"""The project's Beads issues, as the leaks workflow reads and rewrites them
(leaks-scan.py, leaks-rewrite.py): its Dolt database, read and written with
the dolt command (bd sql isn't there in Beads' embedded mode).

Beads keeps its issues in a Dolt database (.beads/embeddeddolt/NAME, or
.beads/dolt/NAME with a server), pushed to its Dolt remote (bd dolt push:
DoltHub's, here) with every version it ever had: an issue's text, its
comments, the events recording each change (old and new values), its
config. What's pushed is what the remote's branch has (remotes/origin/main).
"""

import json
import os
import re
import shutil
import subprocess
import time

# The column naming a row, the first a table has.
KEYS = ("id", "issue_id", "key", "name")


class DoltError(Exception):
    pass


def as_text(value):
    """VALUE, a column's, as text: a JSON column's as JSON."""
    return value if isinstance(value, str) else json.dumps(value, ensure_ascii=False)


def database(main):
    """The folder of MAIN's Beads database (with its .dolt), or None."""
    for kind in ("embeddeddolt", "dolt"):
        folder = os.path.join(main, ".beads", kind)
        if os.path.isdir(folder):
            for name in sorted(os.listdir(folder)):
                if os.path.isdir(os.path.join(folder, name, ".dolt")):
                    return os.path.join(folder, name)
    return None


def available():
    """Non-nil if there's a dolt command."""
    return shutil.which("dolt") is not None


# What dolt says while another process (bd, run by Emacs) holds the
# database: tried again, a minute at most.
BUSY = re.compile(r"read only|locked|lock file|another process", re.I)


def dolt(db, *args, timeout=600):
    """dolt's output in DB, ARGS its arguments; failing, DoltError (the
database held by another process: tried again first)."""
    for wait in (1, 2, 4, 8, 15, 30, None):
        done = subprocess.run(["dolt", *args], cwd=db, capture_output=True, text=True, errors="replace",
                              timeout=timeout)
        if done.returncode == 0:
            return done.stdout
        said = (done.stderr or done.stdout).strip()
        if wait is None or not BUSY.search(said):
            raise DoltError(f"dolt {' '.join(args)[:80]}: {said[:300]}")
        time.sleep(wait)
    return ""


def query(db, sql):
    """SQL's rows in DB, each a dict."""
    out = dolt(db, "sql", "-r", "json", "-q", sql)
    return json.loads(out).get("rows", []) if out.strip() else []


def ignored(db):
    """DB's dolt_ignore patterns, as regexps: tables Dolt never versions,
so never pushes (Beads' events, wisps, local metadata)."""
    try:
        rows = query(db, "SELECT pattern FROM dolt_ignore WHERE ignored")
    except DoltError:
        return []
    return [re.compile("^" + re.escape(row["pattern"]).replace("%", ".*").replace("\\?", ".") + "$")
            for row in rows]


def text_columns(db):
    """DB's tables (not views, nor those Dolt ignores: never pushed) and
their columns that hold text: {TABLE: [COLUMN...]}."""
    rows = query(db, "SELECT c.table_name t, c.column_name c FROM information_schema.columns c "
                     "JOIN information_schema.tables t ON t.table_name = c.table_name "
                     "AND t.table_schema = c.table_schema "
                     "WHERE c.table_schema = DATABASE() AND t.table_type = 'BASE TABLE' "
                     "AND c.data_type IN ('varchar', 'char', 'text', 'tinytext', 'mediumtext', 'longtext', 'json') "
                     "ORDER BY c.table_name, c.ordinal_position")
    skip = ignored(db)
    tables = {}
    for row in rows:
        if not any(pattern.match(row["t"]) for pattern in skip):
            tables.setdefault(row["t"], []).append(row["c"])
    return tables


def key_of(columns):
    """The column naming a row of a table with COLUMNS, or None."""
    return next((key for key in KEYS if key in columns), None)


def remote_branch(db):
    """DB's remote branch (remotes/origin/main), or None."""
    for line in dolt(db, "branch", "-r").splitlines():
        name = line.strip().lstrip("* ").strip()
        if name.endswith("/main") or name.endswith("/master"):
            return name
    return None


def remote_tip(db):
    """The commit DB's remote branch is at, or None."""
    remote = remote_branch(db)
    rows = query(db, f"SELECT commit_hash FROM dolt_log('{remote}') LIMIT 1") if remote else []
    return rows[0]["commit_hash"] if rows else None


def pushed_commits(db):
    """The commits DB's remote has: a set of hashes (none without a remote)."""
    remote = remote_branch(db)
    if not remote:
        return set()
    return {row["commit_hash"] for row in query(db, f"SELECT commit_hash FROM dolt_log('{remote}')")}


def unpushed_commits(db):
    """DB's commits its remote hasn't, newest first."""
    pushed = pushed_commits(db)
    return [row["commit_hash"] for row in query(db, "SELECT commit_hash FROM dolt_log('main')")
            if row["commit_hash"] not in pushed]


def versions(db):
    """Every text DB's rows have had, each once: (TABLE, KEY, COLUMN, TEXT,
COMMITS, NOW), COMMITS the hashes of the commits that wrote it (WORKING
for one not committed), NOW non-nil if the row has it now."""
    seen = {}
    for table, columns in text_columns(db).items():
        key = key_of(columns)
        cols = [c for c in columns if c != key] or columns
        # Now.
        select = ", ".join(f"`{c}`" for c in ([key] if key else []) + cols)
        for row in query(db, f"SELECT {select} FROM `{table}`"):
            for c in cols:
                if row.get(c):
                    entry = seen.setdefault((table, str(row.get(key, "")), c, as_text(row[c])), [set(), False])
                    entry[1] = True
        # Every version: what each commit wrote.
        select = ", ".join(["to_commit"] + [f"`to_{c}`" for c in ([key] if key else []) + cols])
        try:
            rows = query(db, f"SELECT {select} FROM `dolt_diff_{table}` WHERE diff_type != 'removed'")
        except DoltError:
            rows = []                   # a table with no history (new, empty)
        for row in rows:
            for c in cols:
                value = row.get(f"to_{c}")
                if value:
                    entry = seen.setdefault((table, str(row.get(f"to_{key}", "")), c, as_text(value)),
                                            [set(), False])
                    entry[0].add(row["to_commit"])
    for (table, key, column, text), (commits, now) in seen.items():
        yield table, key, column, text, commits, now
