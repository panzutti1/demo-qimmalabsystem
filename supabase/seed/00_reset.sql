-- DEMO ONLY. Empties the demo database so it can be built again from zero.
DO $$ DECLARE r record; BEGIN
  FOR r IN SELECT jobid FROM cron.job LOOP PERFORM cron.unschedule(r.jobid); END LOOP;
  FOR r IN SELECT policyname, tablename FROM pg_policies WHERE schemaname = 'storage' LOOP EXECUTE format('DROP POLICY %I ON storage.%I', r.policyname, r.tablename); END LOOP;
END $$;
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
DROP TRIGGER IF EXISTS site_on_auth_user_created ON auth.users;
DROP SCHEMA IF EXISTS site, ops_private, fin_private, md_private, access_private, strat_private, internal, contract_sync, public CASCADE;
CREATE SCHEMA public;
GRANT USAGE ON SCHEMA public TO postgres, anon, authenticated, service_role;
GRANT ALL ON SCHEMA public TO postgres;
DELETE FROM auth.users;
