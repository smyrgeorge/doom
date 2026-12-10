#!/usr/bin/env python3
"""Your last commits scanned for what a public repository mustn't have: the
leaks workflow's first step (.agent-workflow/workflows/leaks.yml), its audit
agent reading the report next (.agent-workflow/agents/leaks.md).

Which commits: those not pushed yet (your main's upstream, else origin's
main, ..HEAD; nothing pushed: every commit), then the last LEAKS_PUSHED (the
run's input pushed, INPUT_PUSHED; 5 by default) pushed before them. In each:
its author and committer, its message, the files it adds or changes (their
names), and every line it adds.

What it looks for:

- credentials: private keys, tokens and API keys of the services that have
  a shape of their own (GitHub, Google, Anthropic, OpenAI, Slack, Telegram's
  bots, AWS...), a password, secret or token given a value, a URL with a
  password in it, a long string of high entropy; a file that holds them
  (.authinfo, .netrc, .env, lieer's credentials, a key);
- personal data: an email address not yours (yours: config.el's
  user-mail-address, git's user.email), your other addresses (notmuch's
  user.primary_email and user.other_email) and their domain, the full name
  of someone you've mailed or who mailed you (notmuch's addresses), a phone
  number, an IBAN, a card number, an author not you; mail itself (.eml,
  .mbox, a maildir's file);
- an image added or changed: what it shows only an agent can tell.

What you watch and allow, kept out of git in your checkout ($MAIN):
.agent-shell/leaks-watch, a regexp a line (# a comment), each found
anywhere a finding (a colleague's name, a client's, an internal host);
.agent-shell/leaks-allow, a regexp a line, a finding whose value it matches
dropped (one you've looked at).

Its report: printed, and written to .agent-shell/leaks/scan.txt where it
runs (the job's snapshot of your checkout), for the agent to read. A
secret's value is never printed whole: its first characters, then its
length.

Exit status: 0 scanned, no credential found (the agent judges the rest);
3 a credential found (its findings critical), or it can't scan (not in a
git repository): the run fails at once, saying why, before any agent.
With --check (after the fix): 1 if a finding is left in a commit not
pushed, or in Beads now or in its commits not pushed.

Beads: every text of its issues' database (.beads/, read with dolt): now
and every version it had (Dolt's history), pushed to its Dolt remote or
not; not the tables Dolt ignores (never pushed). LEAKS_BEADS=0: not read.
"""

import json
import math
import os
import re
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True          # no __pycache__ beside the scripts
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import leaks_beads  # noqa: E402

SEVERITIES = ["critical", "high", "medium", "low", "look"]


def git_maybe(*args):
    """git's output, ARGS its arguments; None if it failed."""
    done = subprocess.run(["git", "-c", "core.quotepath=off", *args],
                          capture_output=True, text=True, errors="replace")
    return done.stdout if done.returncode == 0 else None


def git(*args):
    """git's output, ARGS its arguments; failing, the scan can't go on (exit 3)."""
    out = git_maybe(*args)
    if out is None:
        print(f"leaks-scan: git {' '.join(args)} failed", file=sys.stderr)
        sys.exit(3)
    return out


def mask(value):
    """VALUE, a secret, as its first characters and its length."""
    if len(value) <= 8:
        return value[:2] + "…"
    return f"{value[:4]}…({len(value)} chars)"


def entropy(value):
    """VALUE's Shannon entropy, in bits a character."""
    counts = {}
    for char in value:
        counts[char] = counts.get(char, 0) + 1
    return -sum(n / len(value) * math.log2(n / len(value)) for n in counts.values())


# ====== CREDENTIALS ======

# (severity, what, regexp): its value the match (group 1 if it has one),
# masked.
SECRET_SHAPES = [
    ("critical", "a private key", r"-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY(?: BLOCK)?-----"),
    ("critical", "an AWS access key", r"\b((?:AKIA|ASIA)[0-9A-Z]{16})\b"),
    ("critical", "an AWS secret key", r"(?i)aws_?secret_?access_?key\W{0,4}([A-Za-z0-9/+=]{40})"),
    ("critical", "a GitHub token", r"\b(gh[pousr]_[A-Za-z0-9]{36,})"),
    ("critical", "a GitHub token", r"\b(github_pat_[A-Za-z0-9_]{50,})"),
    ("critical", "a GitLab token", r"\b(glpat-[A-Za-z0-9_-]{20,})"),
    ("critical", "a Slack token", r"\b(xox[abposr]-[A-Za-z0-9-]{10,})"),
    ("critical", "a Slack webhook", r"(hooks\.slack\.com/services/[A-Za-z0-9/]+)"),
    ("critical", "a Google API key", r"\b(AIza[0-9A-Za-z_-]{35})"),
    ("critical", "a Google OAuth client secret", r"\b(GOCSPX-[A-Za-z0-9_-]{20,})"),
    ("critical", "a Google OAuth token", r"\b(ya29\.[0-9A-Za-z_-]{20,})"),
    ("critical", "a Google refresh token", r"(?<![\w/])(1//0[0-9A-Za-z_-]{30,})"),
    ("critical", "an Anthropic API key", r"\b(sk-ant-[A-Za-z0-9_-]{20,})"),
    ("critical", "an OpenAI API key", r"\b(sk-(?:proj-|svcacct-)?[A-Za-z0-9_-]{32,})"),
    ("critical", "a Telegram bot token", r"(?<![\w:])(\d{8,10}:[A-Za-z0-9_-]{35})(?![\w-])"),
    ("critical", "a Stripe key", r"\b((?:sk|rk)_live_[A-Za-z0-9]{20,})"),
    ("critical", "a SendGrid key", r"\b(SG\.[A-Za-z0-9_-]{22}\.[A-Za-z0-9_-]{43})"),
    ("critical", "an npm token", r"\b(npm_[A-Za-z0-9]{36})"),
    ("critical", "a PyPI token", r"\b(pypi-AgE[A-Za-z0-9_-]{50,})"),
    ("high", "a JSON web token", r"\b(eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,})"),
    ("high", "a password in a URL", r"\b[a-z][a-z0-9+.-]*://[^\s/:@'\"]+:([^\s/@'\"]+)@[\w.-]+"),
]
SECRETS = [(severity, what, re.compile(regexp)) for severity, what, regexp in SECRET_SHAPES]

# A password, secret, token or key given a value: (setq x-token "..."),
# password = '...', "api_key": "...".
ASSIGNED = re.compile(
    r"(?i)\b(pass(?:word|wd|phrase)?|secret|token|api[_-]?key|apikey|access[_-]?key|private[_-]?key"
    r"|client[_-]?secret|auth[_-]?token|bearer)\b[\"']?\s*(?:[:=]|=>)?\s*[\"']([^\"'\s]{8,})[\"']")
PLACEHOLDER = re.compile(
    # Any case only here: GITHUB_TOKEN's rule below is upper case's.
    r"^(?i:x+|\*+|\.+|<.*>|\[.*\]|\$.*|%.*|\{.*\}|your[-_].*|change[-_]?me|example.*|dummy.*|fake.*|test.*"
    r"|placeholder.*|redacted.*|secret|password|token|none|null|nil|undefined|todo)$"
    # A name, not a value: kebab-case (auth-source), an environment
    # variable (GITHUB_TOKEN), a function's (+my/token-of); a file's path
    # (~/Mail/client_secret.json: where it's read from).
    r"|^\+?[a-z]+(?:[/-][a-z]+)+$|^[A-Z][A-Z0-9_]+$|^(?:~|\.{0,2})/")

# A long quoted string of letters (both cases) and digits, with high entropy.
QUOTED = re.compile(r"[\"'`]([A-Za-z0-9+/_=-]{32,})[\"'`]")

# ====== PERSONAL DATA ======

EMAIL = re.compile(r"(?<![\w.%+-])([A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,})")
# Addresses no one owns, and those of no one.
NOBODY_DOMAIN = re.compile(r"(?i)(?:^|\.)(?:example\.(?:com|org|net)|example|test|invalid|localhost|local"
                           r"|users\.noreply\.github\.com|noreply\.github\.com)$")
NOBODY_USER = re.compile(r"(?i)^(?:no-?reply|do-?not-?reply|git|user|name|you|someone|me)$")
PUBLIC_MAIL = {"gmail.com", "googlemail.com", "outlook.com", "hotmail.com", "live.com", "yahoo.com",
               "icloud.com", "me.com", "mac.com", "proton.me", "protonmail.com", "pm.me", "gmx.com",
               "aol.com", "yandex.com", "zoho.com", "fastmail.com", "hey.com"}

PHONE = [re.compile(r"(?<![\w+.])(\+\d{1,3}[ -]?\(?\d{2,4}\)?[ -]?\d{3,4}[ -]?\d{3,4})(?![\w.])"),
         # A Greek mobile, as written at home.
         re.compile(r"(?<![\w.])(69\d{8})(?![\w.])")]
IBAN = re.compile(r"\b([A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){3,7}(?: ?[A-Z0-9]{1,3})?)\b")
CARD = re.compile(r"(?<![\w.-])((?:\d[ -]?){12,18}\d)(?![\w.-])")


def iban_valid(value):
    """Non-nil if VALUE is an IBAN: its check digits right (ISO 13616)."""
    value = value.replace(" ", "")
    if not 15 <= len(value) <= 34:
        return False
    digits = "".join(str(int(char, 36)) for char in value[4:] + value[:4])
    return int(digits) % 97 == 1


# A card's number by its network: (its first digits, its lengths): Visa,
# Mastercard, American Express, Discover. Any other number passes Luhn's
# check one time in ten (a timestamp, an id).
CARD_NETWORKS = [(r"4", (13, 16)), (r"5[1-5]|2(?:2[2-9]|[3-6]\d|7[01]|720)", (16,)),
                 (r"3[47]", (15,)), (r"6011|65", (16,))]


def luhn_valid(value):
    """Non-nil if VALUE is a card's number: a network's first digits and
length, its Luhn check right."""
    number = re.sub(r"\D", "", value)
    if len(set(number)) < 3 or not any(re.match(prefix, number) and len(number) in lengths
                                       for prefix, lengths in CARD_NETWORKS):
        return False
    digits = [int(d) for d in number]
    total = 0
    for i, d in enumerate(reversed(digits)):
        if i % 2:
            d = d * 2 - 9 if d > 4 else d * 2
        total += d
    return total % 10 == 0


# A file that holds credentials or mail, by its name: (severity, what, regexp).
FILE_NAMES = [
    ("critical", "a private key's file", r"(?:^|/)id_(?:rsa|dsa|ecdsa|ed25519)$|\.(?:pem|key|p12|pfx|jks|keystore|ppk)$"),
    ("critical", "a file of credentials",
     r"(?:^|/)\.?(?:authinfo|netrc|pgpass|git-credentials|npmrc|pypirc|msmtprc|mbsyncrc|s3cfg)(?:\.gpg)?$"
     r"|(?:^|/)\.credentials\.gmailieer\.json$|(?:^|/)(?:client_secrets?|credentials?|tokens?|service[-_]account)[^/]*\.json$"
     r"|(?:^|/)\.env(?:\.(?!example$|sample$|template$)[^/]+)?$|(?:^|/)secrets?\.(?:el|json|ya?ml|env|txt|gpg)$"),
    ("critical", "a password database", r"\.(?:kdbx?|agilekeychain|1pif)$"),
    ("high", "mail", r"\.(?:eml|mbox|msg)$|(?:^|/)(?:cur|new)/\d+\.[^/]+$"),
    ("high", "notmuch's or lieer's settings", r"(?:^|/)\.notmuch-config$|(?:^|/)\.gmailieer\.json$"),
    ("medium", "a database", r"\.(?:sqlite3?|db)$"),
    ("medium", "a key ring", r"(?:^|/)(?:pubring|secring|trustdb)\.(?:gpg|kbx)$|\.asc$"),
    ("low", "a public key", r"(?:^|/)id_(?:rsa|dsa|ecdsa|ed25519)\.pub$"),
]
FILES = [(severity, what, re.compile(regexp)) for severity, what, regexp in FILE_NAMES]
IMAGE = re.compile(r"(?i)\.(?:png|jpe?g|gif|webp|bmp|tiff?|heic|pdf|mp4|mov)$")

# A sender's name that's a service's, not a person's.
NOT_A_PERSON = re.compile(
    r"(?i)\b(?:team|notifications?|support|service|calendar|google|github|gitlab|linkedin|newsletter|news"
    r"|info|admin|billing|security|alerts?|digest|bot|via|no-?reply|account|accounts|updates?|community"
    r"|store|shop|bank|the|and|of|for|from|mail|drive|docs|meet|jira|confluence|slack|zoom|apple|amazon"
    r"|microsoft|anthropic|claude|datadog|stripe|paypal|airbnb|booking|uber|spotify|netflix)\b")


# ====== WHO YOU ARE, WHAT YOU WATCH ======

def read_lines(path):
    """PATH's lines, its comments (#) and blanks left out; none if it isn't there."""
    try:
        with open(path, encoding="utf-8", errors="replace") as file:
            return [line.strip() for line in file if line.strip() and not line.lstrip().startswith("#")]
    except OSError:
        return []


def regexps(lines, where):
    """LINES, regexps, compiled (any case); a wrong one said, left out."""
    compiled = []
    for line in lines:
        try:
            compiled.append(re.compile(line, re.IGNORECASE))
        except re.error as err:
            print(f"leaks-scan: {where}: {line!r} isn't a regexp ({err}): left out", file=sys.stderr)
    return compiled


def you(root):
    """Your addresses and names: (EMAILS, NAMES), lowercase.
config.el's user-mail-address and user-full-name, git's user.email and
user.name, LEAKS_ALLOW_EMAILS; your names, those of the commits you wrote."""
    emails, names = set(), set()
    try:
        with open(os.path.join(root, "config.el"), encoding="utf-8", errors="replace") as file:
            text = file.read()
        emails.update(re.findall(r'user-mail-address\s+"([^"]+)"', text))
        names.update(re.findall(r'user-full-name\s+"([^"]+)"', text))
    except OSError:
        pass
    for key, into in (("user.email", emails), ("user.name", names)):
        value = git_maybe("config", key)
        if value and value.strip():
            into.add(value.strip())
    emails.update(os.environ.get("LEAKS_ALLOW_EMAILS", "").split())
    emails = {email.lower() for email in emails}
    for line in (git_maybe("log", "--format=%an%x09%ae%n%cn%x09%ce", "HEAD") or "").splitlines():
        name, _, email = line.partition("\t")
        if email.lower() in emails:
            names.add(name)
    return emails, {name.lower() for name in names}


def notmuch(*args):
    """notmuch's output, ARGS its arguments; none if there's no notmuch, or
LEAKS_NOTMUCH is 0."""
    if os.environ.get("LEAKS_NOTMUCH") == "0" or not shutil.which("notmuch"):
        return ""
    try:
        done = subprocess.run(["notmuch", *args], capture_output=True, text=True, errors="replace", timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return done.stdout if done.returncode == 0 else ""


def watched(emails, names):
    """What notmuch knows you'd rather not publish: (OTHERS, DOMAINS,
PEOPLE): your other addresses, their domains (not a public mail
service's), the full names of those you've mailed or who mailed you (two
words or more, a person's), each lowercase."""
    others = set()
    for key in ("user.primary_email", "user.other_email"):
        others.update(email.strip().lower() for email in re.split(r"[;\n]", notmuch("config", "get", key)))
    others = {email for email in others if "@" in email and email not in emails}
    domains = {email.split("@", 1)[1] for email in others} - PUBLIC_MAIL
    people = set()
    try:
        addresses = json.loads(notmuch("address", "--format=json", "--output=sender", "--output=recipients",
                                       "--deduplicate=address", "*") or "[]")
    except json.JSONDecodeError:
        addresses = []
    for entry in addresses:
        name = re.sub(r"\(.*?\)|\[.*?\]", "", entry.get("name") or "").strip(" '\"")
        address = (entry.get("address") or "").lower()
        words = name.split()
        if (len(words) < 2 or "@" in name or address in emails or name.lower() in names
                or NOT_A_PERSON.search(name) or any(len(word.strip(".,")) < 2 for word in words)
                or not all(word[0].isupper() for word in words)):
            continue
        people.add(name.lower())
    return others, domains, people


# ====== THE COMMITS ======

def commits(pushed):
    """The commits to scan, oldest first: (NOT-PUSHED, PUSHED, BASE), lists
of their ids; BASE, what's pushed (origin/main), or None."""
    main = os.environ.get("MAIN_BRANCH") or "main"
    base = None
    for ref in (f"{main}@{{upstream}}", f"origin/{main}"):
        if git_maybe("rev-parse", "--verify", "--quiet", f"{ref}^{{commit}}"):
            base = (git_maybe("rev-parse", "--abbrev-ref", ref) or ref).strip()
            break
    if base:
        ahead = git("rev-list", "--reverse", f"{base}..HEAD").split()
        behind = git("rev-list", f"--max-count={pushed}", base).split()[::-1] if pushed > 0 else []
    else:
        ahead, behind = git("rev-list", "--reverse", "HEAD").split(), []
    return ahead, behind, base


HUNK = re.compile(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,\d+)? @@")


def added_lines(commit):
    """The lines COMMIT adds: (PATH, LINE, TEXT) each; a merge's against
its first parent."""
    path, line = None, 0
    for text in git("show", "--format=", "--patch", "-U0", "-M", "--no-color", "--no-ext-diff",
                    "--diff-merges=first-parent", commit).splitlines():
        if text.startswith("+++ "):
            path = None if text == "+++ /dev/null" else text[6:] if text.startswith("+++ b/") else text[4:]
        elif text.startswith("@@"):
            match = HUNK.match(text)
            line = int(match.group(1)) if match else 0
        elif text.startswith("+") and path is not None:
            yield path, line, text[1:]
            line += 1


def changed_files(commit):
    """The files COMMIT adds or changes: (PATH, BINARY) each."""
    for text in git("show", "--format=", "--numstat", "-M", "--diff-merges=first-parent", commit).splitlines():
        parts = text.split("\t")
        if len(parts) < 3:
            continue
        added, path = parts[0], parts[-1]
        # A rename: old => new, or dir/{old => new}/file.
        if " => " in path:
            path = re.sub(r"\{[^{}]* => ([^{}]*)\}", r"\1", path)
            path = path.split(" => ")[-1].replace("//", "/")
        if added == "0" and parts[1] != "0":
            continue                    # only lines taken away
        yield path, added == "-"


# ====== THE SCAN ======

class Scan:
    def __init__(self, root):
        self.emails, self.names = you(root)
        self.others, self.domains, self.people = watched(self.emails, self.names)
        main = os.environ.get("MAIN") or root
        self.watch = regexps(read_lines(os.path.join(main, ".agent-shell", "leaks-watch")), "leaks-watch")
        self.allow = regexps(read_lines(os.path.join(main, ".agent-shell", "leaks-allow")), "leaks-allow")
        self.people_re = (re.compile(r"(?<!\w)(" + "|".join(re.escape(p) for p in sorted(self.people, key=len,
                                                                                            reverse=True))
                                     + r")(?!\w)", re.IGNORECASE) if self.people else None)
        self.domains_re = (re.compile(r"(?<![\w-])(" + "|".join(re.escape(d) for d in sorted(self.domains))
                                      + r")(?![\w-])", re.IGNORECASE) if self.domains else None)
        self.findings = []
        self.seen = set()

    def add(self, severity, commit, where, what, value):
        if any(allow.search(value) for allow in self.allow):
            return
        key = (commit, where, what, value)
        if key not in self.seen:
            self.seen.add(key)
            self.findings.append((severity, commit, where, what, value))

    def email(self, address):
        """ADDRESS's finding, (SEVERITY WHAT VALUE); None if it's yours, or no one's."""
        lower = address.lower()
        user, _, domain = lower.partition("@")
        if lower in self.emails or NOBODY_DOMAIN.search(domain) or NOBODY_USER.match(user):
            return None
        if lower in self.others:
            return ("high", "your other address", address)
        return ("medium", "an address not yours", address)

    def matches(self, text):
        """TEXT's findings, wherever it is: (SEVERITY WHAT VALUE) each."""
        found = []
        for severity, what, regexp in SECRETS:
            for match in regexp.finditer(text):
                found.append((severity, what, mask(match.group(match.lastindex or 0))))
        for match in ASSIGNED.finditer(text):
            value = match.group(2)
            if not PLACEHOLDER.match(value) and not EMAIL.fullmatch(value):
                found.append(("high", f"a {match.group(1).lower()} given a value", mask(value)))
        for match in QUOTED.finditer(text):
            value = match.group(1)
            if (re.search(r"[a-z]", value) and re.search(r"[A-Z]", value) and re.search(r"\d", value)
                    and entropy(value) >= 4.2):
                found.append(("low", "a string of high entropy", mask(value)))
        for match in EMAIL.finditer(text):
            finding = self.email(match.group(1))
            if finding:
                found.append(finding)
        for regexp in PHONE:
            for match in regexp.finditer(text):
                found.append(("medium", "a phone number", match.group(1)))
        for match in IBAN.finditer(text):
            if iban_valid(match.group(1)):
                found.append(("high", "an IBAN", match.group(1)))
        for match in CARD.finditer(text):
            if luhn_valid(match.group(1)):
                found.append(("high", "a card's number", mask(re.sub(r"\D", "", match.group(1)))))
        if self.domains_re:
            for match in self.domains_re.finditer(text):
                if not EMAIL.search(text[max(0, match.start() - 64):match.end()]):
                    found.append(("high", "your other address's domain", match.group(1)))
        if self.people_re:
            for match in self.people_re.finditer(text):
                found.append(("medium", "the name of someone you mail", match.group(1)))
        for regexp in self.watch:
            for match in regexp.finditer(text):
                found.append(("high", "a word you watch (leaks-watch)", match.group(0)))
        return found

    def text(self, commit, where, text):
        """TEXT, a line COMMIT adds at WHERE (or its message's), scanned."""
        for severity, what, value in self.matches(text):
            self.add(severity, commit, where, what, value)

    def commit(self, commit):
        """COMMIT scanned: who made it, its message, its files, its lines."""
        who = git("show", "-s", "--format=%an%x09%ae%x09%cn%x09%ce", commit).strip().split("\t")
        for name, address, role in ((who[0], who[1], "author"), (who[2], who[3], "committer")):
            lower = address.lower()
            if lower not in self.emails and not NOBODY_DOMAIN.search(lower.partition("@")[2]) \
                    and not lower.endswith("@localhost"):
                self.add("high" if lower in self.others else "medium", commit, f"its {role}",
                         "your other address" if lower in self.others else "an address not yours",
                         f"{name} <{address}>")
        for number, line in enumerate(git("show", "-s", "--format=%B", commit).splitlines(), 1):
            self.text(commit, f"message:{number}", line)
        for path, binary in changed_files(commit):
            for severity, what, regexp in FILES:
                if regexp.search(path):
                    self.add(severity, commit, path, what, os.path.basename(path))
            if binary and IMAGE.search(path):
                self.add("look", commit, path, "an image or document, to look at",
                         os.path.basename(path))
            self.text(commit, path, path)
        for path, line, text in added_lines(commit):
            self.text(commit, f"{path}:{line}", text)

    def beads(self, db):
        """DB's every text, now and in its history, scanned: its findings,
each once (SEVERITY STATE PLACES WHAT VALUE), STATE pushed if a commit its
remote has wrote it, PLACES where (TABLE KEY COLUMN, now or history).
And what was read: (ROWS VERSIONS UNPUSHED)."""
        pushed = leaks_beads.pushed_commits(db)
        unpushed = leaks_beads.unpushed_commits(db)
        cache = {}
        found = {}
        rows, texts = set(), 0
        for table, key, column, text, commits, now in leaks_beads.versions(db):
            texts += 1
            rows.add((table, key))
            if text not in cache:
                cache[text] = [f for f in self.matches(text) if not any(a.search(f[2]) for a in self.allow)]
            for severity, what, value in cache[text]:
                entry = found.setdefault((severity, what, value), {"pushed": False, "places": {}})
                entry["pushed"] = entry["pushed"] or bool(commits & pushed)
                place = f"{table} {key} {column}".replace("  ", " ")
                entry["places"][place] = entry["places"].get(place) or ("now" if now else "history")
        return ([(severity, "pushed" if entry["pushed"] else "not pushed", entry["places"], what, value)
                 for (severity, what, value), entry in found.items()],
                (len(rows), texts, len(unpushed)))


def beads_scan(scan, main):
    """MAIN's Beads issues scanned: (FINDINGS, HEADER), HEADER the report's
line on what was read (or why nothing was)."""
    if os.environ.get("LEAKS_BEADS") == "0":
        return [], "beads: not read (LEAKS_BEADS=0)"
    db = leaks_beads.database(main)
    if not db:
        return [], "beads: none (no .beads database)"
    if not leaks_beads.available():
        return [], "beads: not read: no dolt command (brew install dolt)"
    try:
        findings, (rows, texts, unpushed) = scan.beads(db)
        remote = leaks_beads.remote_branch(db)
    except (leaks_beads.DoltError, OSError, ValueError) as err:
        return [], f"beads: not read: {err}"
    return findings, (f"beads: {rows} row(s), {texts} text(s) they have had, every version "
                      f"({os.path.relpath(db, main)}); {unpushed} Dolt commit(s) not pushed"
                      + (f" ({remote}..main)" if remote else " (no remote)"))


def places_line(places):
    """Beads PLACES, a finding's, as a line: the first few, now first."""
    ordered = sorted(places.items(), key=lambda p: (p[1] != "now", p[0]))
    shown = ", ".join(f"{place} ({when})" for place, when in ordered[:3])
    return shown + (f", {len(ordered) - 3} more" if len(ordered) > 3 else "")


def main():
    root = git("rev-parse", "--show-toplevel").strip()
    os.chdir(root)
    try:
        pushed = int(os.environ.get("INPUT_PUSHED") or os.environ.get("LEAKS_PUSHED") or 5)
    except ValueError:
        pushed = 5
    ahead, behind, base = commits(pushed)
    scan = Scan(root)
    for commit in ahead + behind:
        scan.commit(commit)
    beads, beads_header = beads_scan(scan, os.environ.get("MAIN") or root)

    short = {c: git("rev-parse", "--short", c).strip() for c in ahead + behind}
    state = {c: "not pushed" for c in ahead} | {c: "pushed" for c in behind}
    lines = []
    if base:
        lines.append(f"leaks-scan: {len(ahead)} commit(s) not pushed ({base}..HEAD), "
                     f"{len(behind)} pushed before them")
    else:
        lines.append(f"leaks-scan: nothing pushed (no upstream, no origin/main): every commit, {len(ahead)}")
    lines.append(f"  {beads_header}")
    lines.append(f"  yours: {', '.join(sorted(scan.emails)) or 'none known'}; watched: "
                 f"{len(scan.others)} other address(es) of yours, {len(scan.domains)} domain(s), "
                 f"{len(scan.people)} name(s) of people you mail, {len(scan.watch)} word(s) of leaks-watch, "
                 f"{len(scan.allow)} allowed (leaks-allow)")
    lines.append("")
    lines.append("commits, oldest first:")
    for commit in behind + ahead:
        subject = git("show", "-s", "--format=%s", commit).strip()
        lines.append(f"  {state[commit]:<10}  {short[commit]}  {subject[:90]}")
    lines.append("")
    # (SEVERITY LABEL STATE WHERE WHAT VALUE): a commit's, then Beads'.
    rank = {severity: i for i, severity in enumerate(SEVERITIES)}
    findings = [(severity, short[commit], state[commit], where, what, value)
                for severity, commit, where, what, value in scan.findings]
    findings += [(severity, "beads", state_, places_line(places), what, value)
                 for severity, state_, places, what, value in beads]
    # What's still to fix: in a commit not pushed, in Beads now or in its
    # commits not pushed (an image is the agent's to look at).
    left = [f for f in scan.findings if f[0] != "look" and state[f[1]] == "not pushed"]
    left += [f for f in beads if f[0] != "look" and (f[1] == "not pushed" or "now" in f[2].values())]
    findings.sort(key=lambda f: (rank[f[0]], f[2] == "pushed", f[1] == "beads"))
    counts = {severity: sum(1 for f in findings if f[0] == severity) for severity in SEVERITIES}
    if findings:
        lines.append(f"findings, {len(findings)} ("
                     + ", ".join(f"{n} {severity}" for severity, n in counts.items() if n) + "):")
        for severity, label, state_, where, what, value in findings:
            lines.append(f"  {severity:<8}  {label} {state_:<10}  {where}  {what}: {value}")
    else:
        lines.append("findings: none")

    report = "\n".join(lines) + "\n"
    out = os.path.join(root, ".agent-shell", "leaks", "scan.txt")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8") as file:
        file.write(report)
    sys.stdout.write(report)
    print(f"leaks-scan: {len(findings)} finding(s), written to .agent-shell/leaks/scan.txt")
    # A credential: the run stops here, before any agent reads it.
    if counts["critical"]:
        print(f"leaks-scan: {counts['critical']} credential(s) found: revoke each where it's issued, then "
              f"take it out (leaks-allow, if one isn't); the run stops")
        sys.exit(3)
    # --check (after the fix): what's not pushed has none left.
    if "--check" in sys.argv[1:] and left:
        print(f"leaks-scan: {len(left)} finding(s) left in what isn't pushed (commits, Beads now): make "
              f"each up (replace.json), or allow it (.agent-shell/leaks-allow) if it isn't one")
        sys.exit(1)


if __name__ == "__main__":
    main()
