#!/usr/bin/env bash
# Builds the demo database: structure, settings, hotels, made-up bookings, logins.
# Needs DB_URL (Session pooler address of the demo project) and DEMO_PASSWORD. MODE=reset empties it first.
set -euo pipefail
DEMO_REF="fbkxivaqufsmeuqplumj"
case "$DB_URL" in *"$DEMO_REF"*) ;; *) echo "STOP: this address is not the demo database."; exit 1;; esac
[ "${#DEMO_PASSWORD}" -ge 12 ] || { echo "STOP: DEMO_PASSWORD needs 12 characters or more."; exit 1; }
run() { echo "== $1"; psql "$DB_URL" -v ON_ERROR_STOP=1 -q -o /dev/null "${@:2}"; }
if [ "${MODE:-build}" = "reset" ]; then run "empty the demo" -1 -f supabase/seed/00_reset.sql; fi
n=$(psql "$DB_URL" -Atc "select count(*) from pg_class where relnamespace='public'::regnamespace and relkind='r'")
[ "$n" = "0" ] || { echo "STOP: the demo already has $n tables. Run again with mode = reset."; exit 1; }
run "structure" -1 -f supabase/migrations/20261231000000_baseline.sql
export PGOPTIONS="-c search_path=public,extensions"
run "settings" -f supabase/seed/10_settings.sql
run "hotels" -f supabase/seed/20_hotels.sql
run "demo bookings" -f supabase/seed/30_demo_data.sql
run "logins" -1 -v pw="$DEMO_PASSWORD" -f supabase/seed/40_logins.sql
psql "$DB_URL" -Atc "select 'hotels: '||(select count(*) from accommodations)||', bookings: '||(select count(*) from reservations)||', logins: '||(select count(*) from auth.users)"
