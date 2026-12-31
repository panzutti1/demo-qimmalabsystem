-- Gives the demo employees one shared password (passed in as :pw) so they can sign in.
UPDATE auth.users SET encrypted_password = extensions.crypt(:'pw', extensions.gen_salt('bf')), email_confirmed_at = now(),
  raw_app_meta_data = '{"provider":"email","providers":["email"]}'::jsonb, updated_at = now()
WHERE email LIKE '%@valleyx.demo';
INSERT INTO auth.identities(id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
SELECT gen_random_uuid(), id, id::text, 'email', jsonb_build_object('sub', id::text, 'email', email, 'email_verified', true), now(), now(), now()
FROM auth.users WHERE email LIKE '%@valleyx.demo'
ON CONFLICT (provider_id, provider) DO NOTHING;
