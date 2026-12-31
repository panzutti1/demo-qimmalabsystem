#!/usr/bin/env bash
# Builds the demo database: structure, settings, hotels, made-up bookings, logins.
# Needs DB_URL (Session pooler address of the demo project) and DEMO_PASSWORD. MODE=reset empties it first.
set -euo pipefail
DEMO_REF="fbkxivaqufsmeuqplumj"
# Simplest way: only the password (DB_PASSWORD). The address of the demo is fixed here.
if [ -n "${DB_PASSWORD:-}" ]; then DB_URL="postgresql://postgres.$DEMO_REF:$DB_PASSWORD@aws-1-eu-west-1.pooler.supabase.com:5432/postgres"; fi
export DB_URL="${DB_URL:-}"
case "$DB_URL" in *"$DEMO_REF"*) ;; *) echo "STOP: this address is not the demo database."; exit 1;; esac
# The password may hold characters such as @ that break an address, so the parts go to psql one by one (never printed).
part() { python3 -c '
import os, sys
rest = os.environ["DB_URL"].strip().split("://", 1)[1]
login, server = rest.rsplit("@", 1)
user, _, pw = login.partition(":")
host, _, tail = server.partition(":")
port, _, db = tail.partition("/")
print({"user": user, "pw": pw, "trim": pw.strip("@[] "), "host": host, "port": port or "5432", "db": db.split("?")[0] or "postgres"}[sys.argv[1]])' "$1"; }
export PGUSER="$(part user)" PGHOST="$(part host)" PGPORT="$(part port)" PGDATABASE="$(part db)" PGPASSWORD="$(part pw)"
if ! psql -Atc "select 1" >/dev/null 2>&1; then
  export PGPASSWORD="$(part trim)"
  if ! psql -Atc "select 1" >/dev/null 2>/tmp/login.err; then
    echo "STOP: could not sign in to the database. Check DEMO_DB_PASSWORD. The server said:"; sed 's/^/  /' /tmp/login.err
    case "$PGPASSWORD" in *PASSWORD_HERE*) echo "  (the words PASSWORD_HERE are still in the address)";; esac
    exit 1
  fi
fi
[ "${#DEMO_PASSWORD}" -ge 12 ] || { echo "STOP: DEMO_PASSWORD needs 12 characters or more."; exit 1; }
run() { echo "== $1"; psql -v ON_ERROR_STOP=1 -q -o /dev/null "${@:2}"; }
if [ "${MODE:-build}" = "reset" ]; then run "empty the demo" -1 -f supabase/seed/00_reset.sql; fi
n=$(psql -Atc "select count(*) from pg_class where relnamespace='public'::regnamespace and relkind='r'")
[ "$n" = "0" ] || { echo "STOP: the demo already has $n tables. Run again with mode = reset."; exit 1; }
echo "== structure"; python3 tools/demo/load-structure.py supabase/migrations/20261231000000_baseline.sql
export PGOPTIONS="-c search_path=public,extensions"
run "settings" -f supabase/seed/10_settings.sql
run "hotels" -f supabase/seed/20_hotels.sql
run "demo bookings" -f supabase/seed/30_demo_data.sql
run "cash accounts" -f supabase/seed/35_accounts.sql
run "logins" -1 -v pw="$DEMO_PASSWORD" -f supabase/seed/40_logins.sql
psql -Atc "select 'hotels: '||(select count(*) from accommodations)||', bookings: '||(select count(*) from reservations)||', logins: '||(select count(*) from auth.users)"
