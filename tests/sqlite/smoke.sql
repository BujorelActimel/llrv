-- SQLite smoke test for the shell: deterministic output only.
.mode list
.headers off
CREATE TABLE emp(id INTEGER PRIMARY KEY, name TEXT NOT NULL, dept TEXT, salary REAL, hired TEXT);
INSERT INTO emp(name, dept, salary, hired) VALUES
  ('ada', 'eng', 120000.5, '2019-03-01'), ('bob', 'eng', 95000, '2020-07-15'),
  ('cy', 'ops', 70000, '2018-01-31'), ('dee', 'ops', 72000.25, '2021-11-30'),
  ('eve', 'sales', 65000, '2017-05-05'), ('fay', NULL, 50000, '2022-02-28');
SELECT dept, count(*), sum(salary), round(avg(salary), 3), min(name), max(hired) FROM emp GROUP BY dept ORDER BY dept;
SELECT name, salary, rank() OVER (PARTITION BY dept ORDER BY salary DESC), sum(salary) OVER (ORDER BY id) FROM emp ORDER BY id;
WITH RECURSIVE fib(n, a, b) AS (SELECT 1, 0, 1 UNION ALL SELECT n + 1, b, a + b FROM fib WHERE n < 60) SELECT n, a FROM fib WHERE n % 10 = 0;
SELECT printf('%08.3f|%-6s|%x|%e', 3.14159, 'ab', 255, 12345.678), upper('mixed Case'), substr('abcdef', 2, 3), replace('a-b-c', '-', '+'), length('héllo');
SELECT date('2024-02-28', '+1 day'), date('2023-02-28', '+1 day'), julianday('2000-01-01'), strftime('%Y-%m-%d %H:%M', '2024-12-31 23:59:59', '+1 minute');
SELECT json_object('a', 1, 'b', json_array(1, 2.5, 'x')), json_extract('{"k":[10,20,30]}', '$.k[1]');
CREATE INDEX emp_dept ON emp(dept, salary);
SELECT name FROM emp WHERE dept = 'eng' AND salary > 100000;
CREATE TABLE kv(k TEXT PRIMARY KEY, v INTEGER);
INSERT INTO kv VALUES ('a', 1), ('b', 2);
INSERT INTO kv VALUES ('a', 10) ON CONFLICT(k) DO UPDATE SET v = v + excluded.v;
CREATE TRIGGER kv_log AFTER UPDATE ON kv BEGIN INSERT INTO kv VALUES (new.k || '_old', old.v); END;
UPDATE kv SET v = v * 3 WHERE k = 'b';
SELECT k, v FROM kv ORDER BY k;
CREATE VIEW rich AS SELECT name, salary FROM emp WHERE salary >= 72000;
SELECT group_concat(name, ',') FROM (SELECT name FROM rich ORDER BY salary);
BEGIN; DELETE FROM emp WHERE dept = 'ops'; SELECT count(*) FROM emp; ROLLBACK;
SELECT count(*), total(salary) FROM emp;
SELECT e1.name, e2.name FROM emp e1 JOIN emp e2 ON e1.dept = e2.dept AND e1.id < e2.id ORDER BY 1, 2;
SELECT 1e308 * 10, -0.0, 9223372036854775807 + 1, 7 / 2, 7 % 3, 7.0 / 2, cast('12abc' AS INTEGER), typeof(1.0), abs(-9223372036854775807);
SELECT name LIKE 'a%', name GLOB '*e*', coalesce(dept, 'none'), iif(salary > 80000, 'high', 'low') FROM emp ORDER BY id;
PRAGMA integrity_check;
