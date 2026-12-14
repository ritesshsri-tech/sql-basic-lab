#!/usr/bin/env bash
# SQL Basic lab check (F04 SQL, Basic; repository sql-basic-lab). Runs in GitHub Actions on every push and on demand
# (with a PostgreSQL service container), and locally with:   bash .lab/check.sh
# It creates scratch databases (and removes them at the end), loads .lab/seed.sql, runs your schema.sql, your
# queries/q01.sql .. q08.sql and your safe_insert.py, and prints one PASS or FAIL line per requirement. Each query runs on the sample data and on a second data set (.lab/seed-variant.sql).
# Exits non-zero if anything fails. It never changes your repository.
cd "$(git rev-parse --show-toplevel 2>/dev/null || pwd)" || exit 1
REPO=$(pwd)
export LC_ALL=C
FAILS=0
ANN=${GITHUB_ACTIONS:-}

pass() { printf 'PASS  %s\n' "$1"; }
fail() { # $1 what was wrong, $2 how to fix
  FAILS=$((FAILS + 1))
  printf 'FAIL  %s\n      How to fix: %s\n' "$1" "$2"
  if [ -n "$ANN" ]; then printf '::error title=Lab check::%s How to fix: %s\n' "$1" "$2"; fi
}

# --- 0. PostgreSQL must be reachable --------------------------------------------------------------------------------
ADMIN_DB=${PGDATABASE:-postgres}
if ! command -v psql >/dev/null 2>&1; then
  printf 'FAIL  no psql found on this machine\n      How to fix: brew install postgresql@19 && brew services start postgresql@19 (see section 0 of the course). Homebrew does not put this formula on your PATH: add its bin folder to PATH (section 0, step 2, way A) and open a new Terminal window, or test with  /opt/homebrew/opt/postgresql@19/bin/psql --version . Then run this check again. The run on GitHub is the official result.\n'
  exit 1
fi
if ! psql -X -q -d "$ADMIN_DB" -c 'SELECT 1' >/dev/null 2>&1; then
  printf 'FAIL  cannot connect to a PostgreSQL server (database "%s")\n      How to fix: start the server (brew services start postgresql@19), check with pg_isready, then run this check again. The run on GitHub is the official result.\n' "$ADMIN_DB"
  exit 1
fi

SCN=$(mktemp -d "${TMPDIR:-/tmp}/sql-basic-lab.XXXXXX") || exit 1
SUFFIX="$$_$(date +%s)"
DB_Q="lab_q_$SUFFIX"   # seed only: your queries run here, read-only
DB_S="lab_s_$SUFFIX"   # seed + your schema.sql
DB_V="lab_v_$SUFFIX"   # second data set (.lab/seed-variant.sql): your queries run here too, read-only
cleanup() {
  psql -X -q -d "$ADMIN_DB" -c "DROP DATABASE IF EXISTS $DB_Q" -c "DROP DATABASE IF EXISTS $DB_S" -c "DROP DATABASE IF EXISTS $DB_V" >/dev/null 2>&1
  rm -rf "$SCN"
}
trap cleanup EXIT
for d in "$DB_Q" "$DB_S" "$DB_V"; do
  if ! psql -X -q -v ON_ERROR_STOP=1 -d "$ADMIN_DB" -c "CREATE DATABASE $d" >/dev/null 2>"$SCN/err"; then
    cat "$SCN/err"
    printf 'FAIL  could not create a scratch database\n      How to fix: your PostgreSQL user needs the CREATEDB right; on a Mac installed with Homebrew your own user has it\n'
    exit 1
  fi
  seedfile=seed.sql
  [ "$d" = "$DB_V" ] && seedfile=seed-variant.sql
  if ! psql -X -q -v ON_ERROR_STOP=1 -d "$d" -f "$REPO/.lab/$seedfile" >/dev/null 2>"$SCN/err"; then
    cat "$SCN/err"
    printf 'FAIL  could not load .lab/%s' "$seedfile"
    printf '\n\n      How to fix: do not change files in .lab/; restore them with git checkout -- .lab\n'
    exit 1
  fi
done

# --- 1. The eight queries ---------------------------------------------------------------------------------------------
# name|ordered(1 = ORDER BY is part of the task)|reference query. Column names are part of the task.
read_refs() {
cat <<'REFS'
q01|1|SELECT title, year FROM book WHERE pages >= 250 AND year BETWEEN 1980 AND 1995 ORDER BY year DESC LIMIT 2
q02|1|SELECT title FROM book WHERE title LIKE 'S%' OR year IN (1961, 1965) ORDER BY title
q03|0|SELECT name FROM member WHERE city IS NULL OR city <> 'Berlin'
q04|0|SELECT DISTINCT COALESCE(city, 'unknown') AS city FROM member
q05|0|SELECT m.name AS member, b.title FROM loan l JOIN member m ON m.id = l.member_id JOIN book b ON b.id = l.book_id WHERE l.returned_on IS NULL
q06|0|SELECT m.name FROM member m LEFT JOIN loan l ON l.member_id = m.id WHERE l.id IS NULL
q07|0|SELECT m.name, count(l.id) AS loans FROM member m LEFT JOIN loan l ON l.member_id = m.id GROUP BY m.id, m.name
q08|0|SELECT b.title, count(*) AS loans FROM book b JOIN loan l ON l.book_id = b.id GROUP BY b.id, b.title HAVING count(*) > 1
REFS
}

run_query_file() { # $1 file, $2 output file, $3 database; read-only transaction mode, 10 s limit
  PGOPTIONS='-c default_transaction_read_only=on -c statement_timeout=10000' \
    psql -X -q --csv -v ON_ERROR_STOP=1 -d "$3" -f "$1" >"$2" 2>"$2.err" </dev/null
}

while IFS='|' read -r id ordered ref; do
  f="queries/$id.sql"
  if [ ! -f "$f" ]; then
    fail "$f is missing" "copy the starter files (cp -rn .lab/starter/. .) and write your query in $f"
    continue
  fi
  if ! grep -v '^[[:space:]]*--' "$f" | grep -q '[^[:space:]]'; then
    fail "$f has no query yet (only comments)" "write one SELECT statement below the comment lines, ending with a semicolon"
    continue
  fi
  if ! run_query_file "$f" "$SCN/$id.got" "$DB_Q"; then
    msg=$(grep -m1 -E 'ERROR|FATAL' "$SCN/$id.got.err" | cut -c1-160)
    fail "$f did not run: ${msg:-see the message from psql}" "run it yourself:  psql -d <your database> -f $f  after loading .lab/seed.sql; fix the first error message, and use only SELECT"
    continue
  fi
  psql -X -q --csv -v ON_ERROR_STOP=1 -d "$DB_Q" -c "$ref" >"$SCN/$id.want" 2>/dev/null </dev/null
  got_head=$(head -n 1 "$SCN/$id.got" | tr 'A-Z' 'a-z')
  want_head=$(head -n 1 "$SCN/$id.want" | tr 'A-Z' 'a-z')
  if [ "$got_head" != "$want_head" ]; then
    fail "$f returns the columns \"${got_head:-none}\" but the task asks for \"$want_head\"" "use exactly the columns named in the task, in that order (rename with AS)"
    continue
  fi
  tail -n +2 "$SCN/$id.got" >"$SCN/$id.g"
  tail -n +2 "$SCN/$id.want" >"$SCN/$id.w"
  if [ "$ordered" = 0 ]; then
    sort -o "$SCN/$id.g" "$SCN/$id.g"
    sort -o "$SCN/$id.w" "$SCN/$id.w"
  fi
  if cmp -s "$SCN/$id.g" "$SCN/$id.w"; then
    # Same query on the second data set: a query that only fits the sample rows fails here.
    if ! run_query_file "$f" "$SCN/$id.got2" "$DB_V"; then
      fail "$f ran on the sample data but failed on the second data set (.lab/seed-variant.sql)" "the query must not depend on the sample rows; load .lab/seed-variant.sql into a second empty database and run it there"
      continue
    fi
    psql -X -q --csv -v ON_ERROR_STOP=1 -d "$DB_V" -c "$ref" >"$SCN/$id.want2" 2>/dev/null </dev/null
    tail -n +2 "$SCN/$id.got2" >"$SCN/$id.g2"
    tail -n +2 "$SCN/$id.want2" >"$SCN/$id.w2"
    if [ "$ordered" = 0 ]; then
      sort -o "$SCN/$id.g2" "$SCN/$id.g2"
      sort -o "$SCN/$id.w2" "$SCN/$id.w2"
    fi
    if cmp -s "$SCN/$id.g2" "$SCN/$id.w2"; then
      pass "$f returns the expected rows$([ "$ordered" = 1 ] && echo ' in the asked order') on the sample data and on a second data set"
    else
      fail "$f is right on the sample data but returns other rows than expected on a second data set (.lab/seed-variant.sql)" "your query probably uses fixed names, ids or cities from the sample; describe the rule instead (a condition on columns, NULL handling, a join, HAVING). Load .lab/seed-variant.sql into an empty database and compare by hand"
    fi
  else
    ng=$(wc -l <"$SCN/$id.g" | tr -d ' ')
    nw=$(wc -l <"$SCN/$id.w" | tr -d ' ')
    if [ "$ordered" = 1 ] && [ "$ng" = "$nw" ] && cmp -s <(sort "$SCN/$id.g") <(sort "$SCN/$id.w"); then
      fail "$f has the right rows but in the wrong order" "add or correct ORDER BY as the task says (and LIMIT if the task asks for it)"
    else
      if [ "$ng" = "$nw" ]; then cnt="returns the right number of rows ($ng) but some values differ"; else cnt="returns $ng row(s) but the expected result has $nw"; fi
      fail "$f $cnt" "read the task in .lab/README.md again; run your query by hand and look at the rows: a missing or extra row usually means a wrong WHERE, JOIN type, NULL handling or HAVING"
    fi
  fi
done < <(read_refs)

# --- 2. schema.sql: structure and bad inserts ----------------------------------------------------------------------
if [ ! -f schema.sql ]; then
  fail "schema.sql is missing" "copy the starter (cp -n .lab/starter/schema.sql .) and write CREATE TABLE review"
elif ! grep -v '^[[:space:]]*--' schema.sql | grep -q '[^[:space:]]'; then
  fail "schema.sql has no statements yet (only comments)" "write CREATE TABLE review (...); below the comment lines"
elif ! psql -X -q -v ON_ERROR_STOP=1 -d "$DB_S" -f schema.sql >"$SCN/schema.out" 2>"$SCN/schema.err"; then
  msg=$(grep -m1 -E 'ERROR' "$SCN/schema.err" | cut -c1-160)
  fail "schema.sql did not run: ${msg:-see psql}" "load .lab/seed.sql into an empty database, run  psql -d <db> -f schema.sql  and fix the first error"
else
  cols=$(psql -X -At -d "$DB_S" -c "SELECT string_agg(column_name || ':' || data_type || ':' || is_nullable, ',' ORDER BY ordinal_position) FROM information_schema.columns WHERE table_schema = 'public' AND table_name = 'review'")
  want="id:integer:NO,book_id:integer:NO,member_id:integer:NO,rating:integer:NO,comment:text:YES,reviewed_on:date:NO"
  if [ "$cols" = "$want" ]; then
    pass "schema.sql creates review with the six columns, types and NOT NULL as asked"
  else
    fail "table review has the columns [${cols:-none}], expected [$want] (name:type:nullable, in this order)" "use the names, order and types from the comment in schema.sql; integer, text and date; NOT NULL where the task says required"
  fi
  haspk=$(psql -X -At -d "$DB_S" -c "SELECT count(*) FROM information_schema.table_constraints WHERE table_name = 'review' AND constraint_type = 'PRIMARY KEY'")
  if [ "$haspk" = 1 ]; then pass "review has a primary key"; else fail "review has no primary key" "declare id as PRIMARY KEY (GENERATED ALWAYS AS IDENTITY PRIMARY KEY)"; fi

  probe() { # $1 label, $2 expected SQLSTATE or OK, $3 SQL (run in a transaction that is rolled back)
    printf 'BEGIN;\n%s\nROLLBACK;\n' "$3" | psql -X -q -v ON_ERROR_STOP=1 -v VERBOSITY=sqlstate -d "$DB_S" -f - >"$SCN/p.out" 2>"$SCN/p.err"
    rc=$?
    code=$(grep -m1 -oE 'ERROR:  [0-9A-Z]{5}' "$SCN/p.err" | cut -c9-)
    if [ "$2" = OK ]; then
      if [ "$rc" = 0 ]; then pass "$1"; else fail "$1 was refused (${code:-error})" "a valid row must be accepted: check defaults, constraint conditions and the identity column"; fi
    else
      if [ "$code" = "$2" ]; then pass "$1"
      elif [ "$rc" = 0 ]; then fail "$1 was accepted but must be refused" "$4"
      else fail "$1 was refused with the wrong kind of error ($code, expected $2)" "$4"; fi
    fi
  }
  probe "a valid review is accepted (rating 5, no comment, no date)" OK "INSERT INTO review (book_id, member_id, rating) VALUES (1, 1, 5);"
  probe "rating 0 is refused (CHECK)" 23514 "INSERT INTO review (book_id, member_id, rating) VALUES (1, 1, 0);" "add CHECK (rating BETWEEN 1 AND 5)"
  probe "rating 6 is refused (CHECK)" 23514 "INSERT INTO review (book_id, member_id, rating) VALUES (1, 1, 6);" "add CHECK (rating BETWEEN 1 AND 5)"
  probe "a review without a rating is refused (NOT NULL)" 23502 "INSERT INTO review (book_id, member_id, rating) VALUES (1, 1, NULL);" "declare rating integer NOT NULL"
  probe "a review with reviewed_on set to NULL is refused (NOT NULL)" 23502 "INSERT INTO review (book_id, member_id, rating, reviewed_on) VALUES (1, 1, 3, NULL);" "declare reviewed_on date NOT NULL DEFAULT current_date"
  probe "a review of a book that does not exist is refused (FOREIGN KEY)" 23503 "INSERT INTO review (book_id, member_id, rating) VALUES (99, 1, 3);" "declare book_id ... REFERENCES book (id)"
  probe "a review by a member that does not exist is refused (FOREIGN KEY)" 23503 "INSERT INTO review (book_id, member_id, rating) VALUES (1, 99, 3);" "declare member_id ... REFERENCES member (id)"
  probe "the same member reviewing the same book twice is refused (UNIQUE)" 23505 "INSERT INTO review (book_id, member_id, rating) VALUES (1, 1, 4); INSERT INTO review (book_id, member_id, rating) VALUES (1, 1, 5);" "add UNIQUE (book_id, member_id)"
fi

# --- 3. safe_insert.py ---------------------------------------------------------------------------------------------
PY=""
for candidate in python3 python; do
  if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)' >/dev/null 2>&1; then PY=$candidate; break; fi
done
if [ -z "$PY" ]; then
  fail "no Python 3.9 or newer found" "install Python (brew install python@3.15), open a new Terminal window and run this check again"
else
  export PYTHONDONTWRITEBYTECODE=1
  "$PY" -I "$REPO/.lab/probe_safe_insert.py" "$REPO" >"$SCN/probe.out" 2>"$SCN/probe.err"
  probe_rc=$?
  cat "$SCN/probe.out"
  # stderr from the student's module (a warning, a debug print) is only an error when the probe itself exits non-zero
  if [ "$probe_rc" -ne 0 ] && [ -s "$SCN/probe.err" ]; then head -n 5 "$SCN/probe.err"; fi
  n=$(grep -c '^FAIL' "$SCN/probe.out")
  if [ "$n" -gt 0 ]; then
    FAILS=$((FAILS + n))
    if [ -n "$ANN" ]; then grep '^FAIL' "$SCN/probe.out" | while IFS= read -r line; do printf '::error title=Lab check::%s\n' "${line#FAIL  }"; done; fi
  elif [ "$probe_rc" -ne 0 ]; then
    FAILS=$((FAILS + 1)); printf 'FAIL  the probe of safe_insert.py stopped with an error (see the lines above)\n      How to fix: fix the error in safe_insert.py and run the check again\n'
  fi
fi

# --- Summary ------------------------------------------------------------------------------------------------------
cat <<'NOTE'

What this check did NOT look at:
  - whether you understand your queries or wrote them yourself (an AI tool or a copy passes the same way);
  - a query that only fits the two known data sets (the sample and the second one in .lab/seed-variant.sql), for example one that names fixed ids, still passes if it happens to match both;
  - how readable or fast your SQL is (formatting, aliases, indexes), or other correct ways to ask the same question that return different columns;
  - UPDATE, DELETE and transactions (practise them in the sections and in your own database; the check does not run them);
  - injection tests beyond the two probe inputs, and SQL that safe_insert.py builds in ways other than execute();
  - your local PostgreSQL set-up (the official result is the run on GitHub, with PostgreSQL 19.0), and your own use of psql.
NOTE
if [ "$FAILS" -gt 0 ]; then
  printf '\n%s requirement(s) failed. Fix the FAIL lines above (each says how), commit, and run again.\n' "$FAILS"
  exit 1
fi
printf '\nAll requirements passed.\n'
