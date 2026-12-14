-- Library dataset for the SQL Basic lab. The check loads this file into a fresh database before it runs your files.
-- Run it yourself in an empty database to try your queries by hand:   psql -d mylab -f .lab/seed.sql
CREATE TABLE member (
  id   integer PRIMARY KEY,
  name text NOT NULL,
  city text
);
CREATE TABLE book (
  id    integer PRIMARY KEY,
  title text    NOT NULL,
  pages integer NOT NULL,
  year  integer
);
CREATE TABLE loan (
  id          integer PRIMARY KEY,
  member_id   integer NOT NULL REFERENCES member (id),
  book_id     integer NOT NULL REFERENCES book (id),
  loaned_on   date    NOT NULL,
  returned_on date
);
INSERT INTO member (id, name, city) VALUES
  (1, 'Lena', 'Berlin'), (2, 'Omar', 'Hamburg'), (3, 'Priya', NULL), (4, 'Tom', 'Berlin');
INSERT INTO book (id, title, pages, year) VALUES
  (1, 'Dune', 612, 1965), (2, 'Neuromancer', 271, 1984), (3, 'Snow Crash', 480, 1992),
  (4, 'Solaris', 204, 1961), (5, 'Hyperion', 482, 1989);
INSERT INTO loan (id, member_id, book_id, loaned_on, returned_on) VALUES
  (1, 1, 1, '2026-09-01', '2026-09-20'),
  (2, 1, 2, '2026-10-05', NULL),
  (3, 2, 1, '2026-10-07', '2026-10-30'),
  (4, 2, 3, '2026-10-15', NULL),
  (5, 4, 5, '2026-11-01', NULL),
  (6, 1, 3, '2026-11-03', NULL);
