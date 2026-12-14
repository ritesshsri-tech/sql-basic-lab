"""safe_insert.py (B7). Two functions that talk to SQLite. Read .lab/README.md, section "safe_insert.py".

Rule: the SQL text is a fixed string with ? placeholders; values go in the second argument of execute.
Never build SQL with f-strings, + or %.
"""


def add_member(conn, name, city):
    """Insert one row into member(name, city) and commit. Returns nothing."""
    raise NotImplementedError("write add_member")


def find_members(conn, city):
    """Return the names of the members in this city as a list of strings, sorted A to Z."""
    raise NotImplementedError("write find_members")
