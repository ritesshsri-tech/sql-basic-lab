"""Probe for safe_insert.py (SQL Basic lab, B7). Prints one PASS or FAIL line per requirement.
Usage: python3 .lab/probe_safe_insert.py <repository folder>. Uses only the standard library and temporary files."""
import ast
import importlib.util
import os
import sqlite3
import sys
import tempfile

repo = sys.argv[1]
path = os.path.join(repo, "safe_insert.py")
fails = 0


def ok(msg):
    print(f"PASS  {msg}")


def bad(msg, fix):
    global fails
    fails += 1
    print(f"FAIL  {msg}\n      How to fix: {fix}")


if not os.path.isfile(path):
    bad("safe_insert.py is missing", "copy .lab/starter/safe_insert.py to the repository root and write the two functions")
    sys.exit(1)

source = open(path, encoding="utf-8").read()
try:
    tree = ast.parse(source)
except SyntaxError as e:
    bad(f"safe_insert.py has a syntax error: {e.msg} (line {e.lineno})", "fix that line, then run the check again")
    sys.exit(1)

# 1. Reading the code: every execute() call gets a fixed string and a separate values argument.
calls = [n for n in ast.walk(tree) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr == "execute"]
# Names bound once to a plain string anywhere in the file (for example INSERT_SQL = "... (?, ?)") count as fixed strings.
fixed_names = {t.id for n in ast.walk(tree) if isinstance(n, ast.Assign) and isinstance(n.value, ast.Constant) and isinstance(n.value.value, str)
               for t in n.targets if isinstance(t, ast.Name)}


def is_fixed(first):
    return (isinstance(first, ast.Constant) and isinstance(first.value, str)) or (isinstance(first, ast.Name) and first.id in fixed_names)


if not calls:
    bad("safe_insert.py never calls execute()", "use conn.execute(\"...?...\", (values,)) in both functions")
else:
    def has_values(c):  # the values come as a second positional argument or as parameters=
        return len(c.args) >= 2 or any(k.arg == "parameters" for k in c.keywords)

    unsafe = [c.lineno for c in calls if not (c.args and is_fixed(c.args[0]) and has_values(c))]
    if unsafe:
        bad(f"execute() on line {unsafe[0]} does not get a fixed SQL string plus a separate values argument",
            "write the SQL as a plain string (or a constant holding a plain string) with ? and pass the values as the second argument; no f-strings, no + and no % in the SQL")
    else:
        ok("every execute() call gets a fixed SQL string and its values as a second argument (read from the code)")

spec = importlib.util.spec_from_file_location("safe_insert_under_test", path)
mod = importlib.util.module_from_spec(spec)
try:
    spec.loader.exec_module(mod)
    add_member, find_members = mod.add_member, mod.find_members
except Exception as e:  # noqa: BLE001 - report any import problem to the student
    bad(f"safe_insert.py could not be loaded: {type(e).__name__}: {e}", "define both add_member(conn, name, city) and find_members(conn, city) at the top level")
    sys.exit(1)

DDL = "CREATE TABLE member (id integer PRIMARY KEY, name text NOT NULL, city text)"
tmp = tempfile.mkdtemp(prefix="sql-basic-probe.")
db = os.path.join(tmp, "probe.db")
try:
    setup = sqlite3.connect(db)
    setup.execute(DDL)
    setup.commit()
    setup.close()

    writer = sqlite3.connect(db)
    evil = "Robert'); DROP TABLE member;--"
    try:
        add_member(writer, "Lena", "Berlin")
        add_member(writer, "Omar", "Hamburg")
        add_member(writer, "Anna", "Berlin")
        add_member(writer, evil, "Berlin")
        add_member(writer, "O'Brien", "Hamburg")
    except NotImplementedError:
        bad("add_member is not written yet", "replace the raise line in safe_insert.py")
        sys.exit(1)
    except Exception as e:  # noqa: BLE001
        if isinstance(e, (sqlite3.OperationalError, sqlite3.ProgrammingError)) and any(w in str(e).lower() for w in ("syntax", "bindings", "binding", "unrecognized token", "incomplete input")):
            fix = "a name with a quote must be stored as plain text; pass it as a ? parameter"
        else:
            fix = "read the error above, find the line in add_member that raised it and fix that line"
        bad(f"add_member raised {type(e).__name__}: {e}", fix)
        sys.exit(1)

    # 2. Committed: a second connection sees the rows.
    reader = sqlite3.connect(db)
    try:
        count = reader.execute("SELECT count(*) FROM member").fetchone()[0]
    except sqlite3.Error as e:
        bad(f"the member table is gone or broken after add_member ({e})", "never join values into the SQL text; use ? placeholders")
        sys.exit(1)
    if count == 5:
        ok("add_member stored 5 rows and committed them (a second connection sees them)")
    else:
        bad(f"a second connection sees {count} rows after 5 calls of add_member, expected 5", "call conn.commit() inside add_member after the insert")

    # 3. Injection attempt stored as plain text.
    names = [r[0] for r in reader.execute("SELECT name FROM member")]
    if evil in names and "O'Brien" in names:
        ok("a name like  Robert'); DROP TABLE member;--  and a name with an apostrophe are stored as plain text")
    else:
        bad("the injection test name or O'Brien was not stored unchanged", "pass name and city as ? parameters: conn.execute(\"INSERT INTO member (name, city) VALUES (?, ?)\", (name, city))")

    # 4. find_members: normal use and an injection attempt.
    try:
        berlin = find_members(reader, "Berlin")
        attack = find_members(reader, "x' OR '1'='1")
        none = find_members(reader, "Paris")
    except NotImplementedError:
        bad("find_members is not written yet", "replace the raise line in safe_insert.py")
        sys.exit(1)
    except Exception as e:  # noqa: BLE001
        bad(f"find_members raised {type(e).__name__}: {e}", "use SELECT name FROM member WHERE city = ? ORDER BY name with the city as a parameter")
        sys.exit(1)
    if list(berlin) == sorted(["Lena", "Anna", evil]) and list(none) == []:
        ok("find_members returns the names of one city as a sorted list, and an empty list for an unknown city")
    else:
        bad(f"find_members(conn, 'Berlin') returned {list(berlin)!r}", "return a list of plain strings (not tuples), sorted A to Z: [row[0] for row in cursor.fetchall()] with ORDER BY name")
    # A second city the student cannot know in advance: a function that returns hard-coded answers fails here.
    try:
        add_member(writer, "Zed", "K\u00f6ln")
        add_member(writer, "Mia", "K\u00f6ln")
        koeln = find_members(reader, "K\u00f6ln")
    except Exception as e:  # noqa: BLE001
        bad(f"a second round of add_member / find_members raised {type(e).__name__}: {e}", "both functions must work for any city and any name, not only the first test data")
    else:
        if list(koeln) == ["Mia", "Zed"]:
            ok("find_members also works for rows added later (Mia, Zed in K\u00f6ln), so it really reads the database")
        else:
            bad(f"after adding Zed and Mia in K\u00f6ln, find_members(conn, 'K\u00f6ln') returned {list(koeln)!r}, expected ['Mia', 'Zed']",
                "read the rows from the database with SELECT ... WHERE city = ?; do not return fixed lists")
    if list(attack) == []:
        ok("find_members treats  x' OR '1'='1  as a city name, not as SQL (it returns nothing)")
    else:
        bad("find_members(conn, \"x' OR '1'='1\") returned rows: the injection worked", "put the city in a ? placeholder and never into the SQL string")
    reader.close()
    writer.close()
finally:
    for f in os.listdir(tmp):
        os.remove(os.path.join(tmp, f))
    os.rmdir(tmp)

sys.exit(1 if fails else 0)
