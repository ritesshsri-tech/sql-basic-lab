-- A second, different data set for the same tables as seed.sql. The check loads it into a separate scratch database and
-- runs your eight queries there too, so a query that only fits the sample rows (fixed names, fixed ids, fixed cities)
-- fails. It has different ids, a member whose loans are all returned, two members with an unknown city, a city that is
-- not in the sample, a book on the 249-page edge, a book without a year, and a book loaned twice.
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
  (10, 'Ana', 'Cologne'), (11, 'Bo', NULL), (12, 'Cem', NULL), (13, 'Dina', 'Berlin'),
  (14, 'Eli', 'Munich'), (15, 'Finn', 'Cologne');
INSERT INTO book (id, title, pages, year) VALUES
  (20, 'Emma', 250, 1995), (21, 'Snow', 249, 1994), (22, 'Sirens of Titan', 320, 1959), (23, 'Ubik', 202, 1965),
  (24, 'Count Zero', 300, 1986), (25, 'Kindred', 264, 1979), (26, 'Contact', 432, 1985), (27, 'Stand', 1153, 1990),
  (28, 'Solaris II', 100, NULL);
INSERT INTO loan (id, member_id, book_id, loaned_on, returned_on) VALUES
  (100, 10, 20, '2027-01-04', '2027-01-20'),
  (101, 10, 21, '2027-01-05', '2027-01-21'),
  (102, 13, 24, '2027-01-10', '2027-01-30'),
  (103, 13, 24, '2027-02-02', NULL),
  (104, 14, 26, '2027-02-03', NULL),
  (105, 14, 27, '2027-02-04', NULL),
  (106, 10, 27, '2027-02-10', '2027-02-25');
