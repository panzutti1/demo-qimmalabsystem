# Sends the whole structure file in one request and one transaction (psql sends it line by line, about 30 minutes).
# Connection details come from the PG* variables set by setup-db.sh.
import sys
import psycopg

with psycopg.connect("", autocommit=False, prepare_threshold=None) as conn:
    conn.execute(open(sys.argv[1], encoding="utf8").read().encode())
