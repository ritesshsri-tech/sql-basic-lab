# SQL lab kit (SQL and relational databases, Basic)

Files in this kit (copy them unchanged; the app checks they match the published version):

- `.github/workflows/lab-check.yml`: runs the check on GitHub (an Ubuntu machine with a PostgreSQL 19.0 service container) after every push, and on demand.
- `.lab/check.sh`: the check. It creates scratch databases, loads `seed.sql`, runs your files and prints one `PASS` or `FAIL` line per requirement, each `FAIL` with "How to fix".
- `.lab/seed.sql`: the library dataset (tables `member`, `book`, `loan`). Load it into an empty database of your own to try queries by hand: `createdb mylab && psql -d mylab -f .lab/seed.sql`.
- `.lab/seed-variant.sql`: a second, different data set for the same tables. The check runs every query there too, so a query that only fits the sample rows fails. Load it into a second empty database to compare by hand.
- `.lab/probe_safe_insert.py`: the probe that tests your `safe_insert.py`.
- `.lab/starter/`: your starting files. Copy them into the repository root without overwriting anything:
  `cp -rn .lab/starter/. .`

You write these files (they are not part of the kit): `schema.sql`, `queries/q01.sql` to `queries/q08.sql`, `safe_insert.py`.

What the check proves: your eight queries return the expected rows on the seed data and on a second data set (same columns, same rows; row order only matters where the task asks for `ORDER BY`); your `schema.sql` creates `review` with the asked columns and PostgreSQL refuses the bad rows listed below; your `safe_insert.py` stores and finds values safely when given injection-style input.
What it cannot prove (among other things: a query that only fits these two data sets still passes if it happens to match both): see the end of the check output. Run it yourself with `bash .lab/check.sh` (it needs a local PostgreSQL; the run on GitHub is the official result).

## Rules for the query files

One `SELECT` statement per file, ending with a semicolon. Comment lines start with `--`. The check runs each file read-only, so anything but a query is refused. Use exactly the column names given in the task.

## Tasks (the library dataset is `.lab/seed.sql`)

| File | Objective | Task |
|---|---|---|
| `queries/q01.sql` | B2 | The title and year of books with at least 250 pages published from 1980 to 1995 (both included). Show the two newest, newest first. Columns: `title`, `year`. Order matters. |
| `queries/q02.sql` | B2 | The titles of books whose title starts with S, or that were published in 1961 or 1965 (use `LIKE` and `IN`). Sort by title, A to Z. Column: `title`. Order matters. |
| `queries/q03.sql` | B3 | The names of members who do not live in Berlin, including the member whose city is unknown. Column: `name`. |
| `queries/q04.sql` | B2, B3 | Each different city of the members once, with the text `unknown` instead of a missing city (`DISTINCT`, `COALESCE`). Column: `city`. |
| `queries/q05.sql` | B4 | For every loan that is not returned yet: the member's name and the book's title (`INNER JOIN`). Columns: `member`, `title`. |
| `queries/q06.sql` | B4 | The names of members who never borrowed a book (`LEFT JOIN`, keep the rows without a match). Column: `name`. |
| `queries/q07.sql` | B5 | For every member the name and the number of loans, members with 0 loans included. Columns: `name`, `loans`. |
| `queries/q08.sql` | B5 | The titles of books loaned more than once, with the number of loans (`GROUP BY`, `HAVING`). Columns: `title`, `loans`. |

## schema.sql (B6)

The check loads the seed, then runs `schema.sql` once. It must create the table `review` with these columns in this order:

| Column | Type | Rules |
|---|---|---|
| `id` | `integer` | primary key, filled in automatically (`GENERATED ALWAYS AS IDENTITY`) |
| `book_id` | `integer` | required, must exist in `book` |
| `member_id` | `integer` | required, must exist in `member` |
| `rating` | `integer` | required, only 1 to 5 |
| `comment` | `text` | may be empty |
| `reviewed_on` | `date` | required, default today (`current_date`) |

Also: one member may review one book only once (`UNIQUE`). The check tries one valid row and these bad rows: rating 0, rating 6, no rating, `reviewed_on` set to `NULL`, an unknown book, an unknown member, and the same book by the same member twice. Every bad row must be refused by the right kind of constraint. Do not change `member`, `book` or `loan` in this file.

## safe_insert.py (B7)

Two functions for SQLite (`sqlite3`, in memory or a file). `conn` is an open `sqlite3.Connection` to a database that has the table `member (id integer primary key, name text not null, city text)`.

- `add_member(conn, name, city)`: inserts one row and commits. Returns nothing.
- `find_members(conn, city)`: returns the names of the members in that city as a list of strings, sorted A to Z; an empty list when nobody lives there.

The SQL text of every `execute()` call must be a fixed string (a plain string, or a constant that holds one) with `?` placeholders and the values as the second argument (or `parameters=`). The probe stores a name like `Robert'); DROP TABLE member;--` and searches for the city `x' OR '1'='1`; both must be treated as plain text.
