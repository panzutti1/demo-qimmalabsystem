-- Demo data for evaluating the dashboards. Run once (as the database owner) from the SQL editor / MCP.
-- Everything is flagged: profiles.is_demo, parties.is_demo, accommodations.is_demo, cash_accounts.is_demo.
-- Demo employees have no password (they cannot sign in). Money only moves through the two demo accounts.
-- Bookings are made through the normal functions as the demo employees, then their creation dates are spread
-- over the last six months so the trends have history.
BEGIN;
SELECT setseed(0.42);

-- ---------------------------------------------------------------- employees
-- token columns must be '' (not NULL) or Supabase Auth can't load the user (password reset fails)
INSERT INTO auth.users(instance_id,id,aud,role,email,raw_user_meta_data,created_at,updated_at,
  confirmation_token,recovery_token,email_change_token_new,email_change)
SELECT '00000000-0000-0000-0000-000000000000', id::uuid, 'authenticated', 'authenticated', email, jsonb_build_object('full_name', name), now(), now(),
  '', '', '', ''
FROM (VALUES
  ('de000000-0000-4000-8000-000000000001','sara@valleyx.demo','سارة محمود'),
  ('de000000-0000-4000-8000-000000000002','karim@valleyx.demo','كريم عادل'),
  ('de000000-0000-4000-8000-000000000003','yasmin@valleyx.demo','ياسمين فتحي'),
  ('de000000-0000-4000-8000-000000000004','omar@valleyx.demo','عمر حسن'),
  ('de000000-0000-4000-8000-000000000005','mahmoud@valleyx.demo','محمود السيد'),
  ('de000000-0000-4000-8000-000000000006','noura@valleyx.demo','نورا إبراهيم'),
  ('de000000-0000-4000-8000-000000000007','heba@valleyx.demo','هبة عبد الله'),
  ('de000000-0000-4000-8000-000000000008','ahmed@valleyx.demo','أحمد سمير'),
  ('de000000-0000-4000-8000-000000000009','menna@valleyx.demo','منة طارق'),
  ('de000000-0000-4000-8000-000000000010','youssef@valleyx.demo','يوسف كمال'),
  ('de000000-0000-4000-8000-000000000011','gm@valleyx.demo','عمرو الشافعي')) v(id, email, name);

UPDATE public.profiles p SET is_demo = true, full_name = v.name, job_title = v.title, avatar_path = 'static:demo/staff/' || v.n || '.svg', is_active = true
FROM (VALUES
  ('de000000-0000-4000-8000-000000000001','سارة محمود','مسؤولة مبيعات أولى','01'),
  ('de000000-0000-4000-8000-000000000002','كريم عادل','مسؤول مبيعات','02'),
  ('de000000-0000-4000-8000-000000000003','ياسمين فتحي','مسؤولة مبيعات الشركات','03'),
  ('de000000-0000-4000-8000-000000000004','عمر حسن','مسؤول مبيعات','04'),
  ('de000000-0000-4000-8000-000000000005','محمود السيد','مشرف الحجوزات','05'),
  ('de000000-0000-4000-8000-000000000006','نورا إبراهيم','موظفة حجوزات','06'),
  ('de000000-0000-4000-8000-000000000007','هبة عبد الله','محاسبة أولى','07'),
  ('de000000-0000-4000-8000-000000000008','أحمد سمير','محاسب','08'),
  ('de000000-0000-4000-8000-000000000009','منة طارق','مسؤولة تعاقدات','09'),
  ('de000000-0000-4000-8000-000000000010','يوسف كمال','مسؤول مشتريات','10'),
  ('de000000-0000-4000-8000-000000000011','عمرو الشافعي','المدير العام','11')) v(id, name, title, n)
WHERE p.id = v.id::uuid;

INSERT INTO public.access_assignments(user_id, role_code) VALUES
  ('de000000-0000-4000-8000-000000000001','sales'), ('de000000-0000-4000-8000-000000000002','sales'),
  ('de000000-0000-4000-8000-000000000003','sales'), ('de000000-0000-4000-8000-000000000004','sales'),
  ('de000000-0000-4000-8000-000000000005','operations'), ('de000000-0000-4000-8000-000000000006','operations'),
  ('de000000-0000-4000-8000-000000000007','finance'), ('de000000-0000-4000-8000-000000000008','finance'),
  ('de000000-0000-4000-8000-000000000009','purchasing'), ('de000000-0000-4000-8000-000000000010','purchasing'),
  ('de000000-0000-4000-8000-000000000011','general_manager'), ('de000000-0000-4000-8000-000000000011','system_administrator');

CREATE TEMP TABLE demo_ids(k text PRIMARY KEY, id uuid) ON COMMIT DROP;
CREATE FUNCTION pg_temp.as_(_n int) RETURNS void LANGUAGE sql AS $$
  SELECT set_config('request.jwt.claim.sub', 'de000000-0000-4000-8000-0000000000' || lpad(_n::text, 2, '0'), true) $$;
CREATE FUNCTION pg_temp.id(_k text) RETURNS uuid LANGUAGE sql AS $$ SELECT id FROM demo_ids WHERE k = _k $$;

-- ---------------------------------------------------------------- accounts, hotels, customers
SELECT pg_temp.as_(7);
WITH a AS (
  INSERT INTO public.cash_accounts(code, name, kind, currency, bank_name, account_number, is_demo) VALUES
    ('DEMO-CB', 'الخزينة الرئيسية', 'cashbox', 'EGP', '', '', true),
    ('DEMO-BK', 'حساب البنك الرئيسي', 'bank', 'EGP', 'بنك تجريبي', '000111222333', true)
  RETURNING code, id)
INSERT INTO demo_ids SELECT code, id FROM a;

DO $$
DECLARE h record; s uuid; sup uuid; acc uuid; i int := 0; t date := ops_private.hb_today();
BEGIN
  FOR h IN SELECT v.*, x.id AS hid, x.name FROM (VALUES
      ('الغردقة', 2600, 3600, 9),
      ('شرم الشيخ', 3400, 4700, 9),
      ('العين السخنة', 2100, 2950, 10),
      ('الإسكندرية', 2300, 3200, 10),
      ('سفاجا', 1700, 2400, 9),
      ('دهب', 1500, 2150, 10)) v(dest, cost, sell, by_user)
      CROSS JOIN LATERAL (SELECT a.id, a.name FROM public.accommodations a JOIN public.destinations d ON d.id = a.destination_id
        WHERE d.name = v.dest AND a.status = 'active' ORDER BY (SELECT count(*) FROM public.accommodation_photos p WHERE p.accommodation_id = a.id) DESC, a.code LIMIT 1) x
  LOOP
    i := i + 1;
    PERFORM pg_temp.as_(h.by_user);
    INSERT INTO public.parties(code, name, category_id, is_supplier, supplier_types, is_demo)
      SELECT '', h.name, id, true, '{hotel}', true FROM public.party_categories WHERE code_prefix = 'HTL' RETURNING id INTO sup;
    acc := h.hid;
    UPDATE public.accommodations SET supplier_party_id = sup, contract_mode = 'contracted', tax_id = 'DEMO-T-' || i, commercial_registration = 'DEMO-CR-' || i WHERE id = acc;
    INSERT INTO demo_ids VALUES ('hotel' || i, acc), ('hsup' || i, sup);
    INSERT INTO storage.objects(bucket_id, name) SELECT 'hotel-documents', acc || '/' || k || '/demo.pdf' FROM unnest(ARRAY['commercial_register','tax_card','contract']) k ON CONFLICT DO NOTHING;
    INSERT INTO public.accommodation_documents(accommodation_id, kind, storage_path, file_name)
      SELECT acc, k, acc || '/' || k || '/demo.pdf', 'demo.pdf' FROM unnest(ARRAY['commercial_register','tax_card','contract']) k;
    INSERT INTO public.stay_rates(kind, accommodation_id, supplier_party_id, currency, valid_from, valid_to, meal_plan)
      VALUES ('cost', acc, sup, 'EGP', t - 200, t + 120, 'BB') RETURNING id INTO s;
    INSERT INTO public.stay_rate_rooms(rate_id, room_type_id, weekday_price)
      SELECT s, id, CASE code WHEN 'SGL' THEN round(h.cost * 0.8) WHEN 'TBL' THEN round(h.cost * 1.3) ELSE h.cost END
      FROM public.room_types WHERE code IN ('DBL','SGL','TBL');
    PERFORM pg_temp.as_(7);
    INSERT INTO public.stay_rates(kind, accommodation_id, currency, valid_from, valid_to, meal_plan, cost_rate_id)
      VALUES ('sell', acc, 'EGP', t - 200, t + 120, 'BB', s) RETURNING id INTO s;
    INSERT INTO public.stay_rate_rooms(rate_id, room_type_id, weekday_price)
      SELECT s, id, CASE code WHEN 'SGL' THEN round(h.sell * 0.8) WHEN 'TBL' THEN round(h.sell * 1.3) ELSE h.sell END
      FROM public.room_types WHERE code IN ('DBL','SGL','TBL');
  END LOOP;

  -- service suppliers (contracting)
  PERFORM pg_temp.as_(9);
  INSERT INTO demo_ids VALUES ('svc_trn', public.service_supplier_save(NULL, 'شركة الطريق السريع للنقل', '01011112222', 'ops@gobus.demo', false,
    '[{"kind":"transport","route_from":"القاهرة","route_to":"الغردقة"},{"kind":"transport","route_from":"القاهرة","route_to":"شرم الشيخ"}]', ''));
  PERFORM pg_temp.as_(10);
  INSERT INTO demo_ids VALUES ('svc_visa', public.service_supplier_save(NULL, 'مكتب التأشيرات المتحدة', '01022223333', '', true,
    '[{"kind":"visa","countries":["السعودية","الإمارات","تركيا"]}]', ''));
  INSERT INTO demo_ids VALUES ('svc_air', public.service_supplier_save(NULL, 'أجنحة السماء للطيران', '01033334444', '', false,
    '[{"kind":"flight","title":"داخلي ودولي"},{"kind":"umrah","title":"برامج عمرة"}]', ''));
  UPDATE public.parties SET is_demo = true WHERE id IN (pg_temp.id('svc_trn'), pg_temp.id('svc_visa'), pg_temp.id('svc_air'));

  -- customers
  PERFORM pg_temp.as_(1);
  i := 0;
  FOR h IN SELECT * FROM (VALUES
      ('أحمد مصطفى','IND'),('منى خالد','IND'),('شركة النيل للسياحة','TA'),('محمد عبد الرحمن','IND'),('رحلات الشروق','TA'),
      ('هالة سامي','IND'),('مجموعة الأفق','CRP'),('خالد فاروق','IND'),('Desert Rose Travel','TA'),('دينا جمال','IND'),
      ('شركة الأمل للمقاولات','CRP'),('طارق نبيل','IND')) v(name, cat)
  LOOP
    i := i + 1;
    INSERT INTO public.parties(code, name, category_id, is_customer, default_currency, is_demo)
      SELECT '', h.name, id, true, 'EGP', true FROM public.party_categories WHERE code_prefix = h.cat RETURNING id INTO acc;
    INSERT INTO public.party_contacts(party_id, department, name, phone, is_primary) VALUES (acc, 'reservations', h.name, '0120000' || lpad(i::text, 4, '0'), true);
    INSERT INTO demo_ids VALUES ('cust' || i, acc);
  END LOOP;
  -- two credit customers (finance)
  PERFORM pg_temp.as_(7);
  PERFORM public.customer_set_credit(pg_temp.id('cust3'), 'credit', 60000);
  PERFORM public.customer_set_credit(pg_temp.id('cust7'), 'credit', 90000);
END $$;

-- ---------------------------------------------------------------- bookings
CREATE TEMP TABLE demo_bk(id uuid, agent int, months_ago int, day_in_month int, paid_kind text, ord int) ON COMMIT DROP;
DO $$
DECLARE ag int; n int; k int; res jsonb; hotel uuid; cust uuid; nights int; qty int; rt text; ci date; mo int; rnd float;
        t date := ops_private.hb_today(); payk text; amt numeric; due numeric; ord int := 0; dd date; acct uuid; meth uuid;
        cash_m uuid := (SELECT id FROM public.payment_methods WHERE code = 'cash');
        bank_m uuid := (SELECT id FROM public.payment_methods WHERE code = 'bank_transfer');
BEGIN
  FOR ag IN 1..6 LOOP
    n := CASE ag WHEN 1 THEN 22 WHEN 2 THEN 15 WHEN 3 THEN 18 WHEN 4 THEN 10 WHEN 5 THEN 14 ELSE 9 END;
    FOR k IN 1..n LOOP
      ord := ord + 1;
      PERFORM pg_temp.as_(ag);
      rnd := random();
      mo := CASE WHEN rnd < 0.3 THEN 0 WHEN rnd < 0.5 THEN 1 WHEN rnd < 0.65 THEN 2 WHEN rnd < 0.8 THEN 3 WHEN rnd < 0.9 THEN 4 ELSE 5 END;
      hotel := pg_temp.id('hotel' || (1 + floor(random() * 6))::int);
      cust := pg_temp.id('cust' || (1 + floor(random() * 12))::int);
      nights := 2 + floor(random() * 4)::int;
      qty := 1 + floor(random() * 3)::int;
      rt := (ARRAY['DBL','DBL','DBL','SGL','TBL'])[1 + floor(random() * 5)::int];
      ci := t + 4 + floor(random() * 70)::int;
      res := public.hotel_booking_book(hotel, ci, ci + nights, 'BB', 'EGP',
        jsonb_build_array(jsonb_build_object('room_type_id', (SELECT id FROM public.room_types WHERE code = rt), 'qty', qty,
          'guest_names', (SELECT jsonb_agg('ضيف ' || g) FROM generate_series(1, qty) g))), cust, NULL, '', NULL);
      rnd := random();
      payk := CASE WHEN (res->>'auto_sent')::boolean THEN 'credit' WHEN rnd < 0.62 THEN 'full' WHEN rnd < 0.84 THEN 'half'
                   WHEN rnd < 0.93 THEN 'none' ELSE 'cancel' END;
      INSERT INTO demo_bk VALUES ((res->>'id')::uuid, ag, mo, 1 + floor(random() * 27)::int, payk, ord);
    END LOOP;
  END LOOP;

  -- payments, sending, confirmation
  FOR res IN SELECT to_jsonb(b) FROM demo_bk b ORDER BY b.ord LOOP
    PERFORM pg_temp.as_((res->>'agent')::int);
    dd := least(t, (date_trunc('month', t) - make_interval(months => (res->>'months_ago')::int))::date + (res->>'day_in_month')::int);
    due := (ops_private.hb_money((res->>'id')::uuid)).due;
    IF res->>'paid_kind' IN ('full','half') THEN
      amt := CASE WHEN res->>'paid_kind' = 'full' THEN due ELSE round(due / 2) END;
      IF random() < 0.6 THEN acct := pg_temp.id('DEMO-CB'); meth := cash_m; ELSE acct := pg_temp.id('DEMO-BK'); meth := bank_m; END IF;
      PERFORM public.hotel_booking_record_payment(gen_random_uuid(), (res->>'id')::uuid, amt, acct, meth,
        CASE WHEN meth = bank_m THEN 'DEMO-TRX-' || (res->>'ord') ELSE '' END,
        CASE WHEN meth = cash_m THEN 'خزينة الفرع' ELSE '' END, dd, '');
      IF ops_private.hb_payment_block((res->>'id')::uuid) IS NULL THEN
        PERFORM public.hotel_booking_send_to_hotel((res->>'id')::uuid);
      END IF;
    ELSIF res->>'paid_kind' = 'cancel' THEN
      PERFORM public.hotel_booking_cancel((res->>'id')::uuid, 'العميل غيّر خطته');
    END IF;
    IF res->>'paid_kind' IN ('full','half','credit') AND random() < 0.8
       AND (SELECT stage FROM public.hotel_bookings WHERE reservation_id = (res->>'id')::uuid) = 'hotel_confirmation' THEN
      PERFORM public.hotel_booking_hotel_confirm((res->>'id')::uuid, 'HC-' || (res->>'ord'));
    END IF;
  END LOOP;
END $$;

-- bookings arriving today → checked in this month
DO $$
DECLARE res jsonb; i int; ag int; t date := ops_private.hb_today(); due numeric;
BEGIN
  FOR i IN 1..6 LOOP
    ag := 1 + (i % 6);
    PERFORM pg_temp.as_(ag);
    res := public.hotel_booking_book(pg_temp.id('hotel' || (1 + (i % 6))), t, t + 2 + (i % 3), 'BB', 'EGP',
      jsonb_build_array(jsonb_build_object('room_type_id', (SELECT id FROM public.room_types WHERE code = 'DBL'), 'qty', 1,
        'guest_names', jsonb_build_array('ضيف وصل اليوم'))), pg_temp.id('cust' || (ARRAY[1,2,4,5,6,8])[i]), NULL, '', NULL);
    due := (ops_private.hb_money((res->>'id')::uuid)).due;
    IF NOT (res->>'auto_sent')::boolean THEN
      PERFORM public.hotel_booking_record_payment(gen_random_uuid(), (res->>'id')::uuid, due, pg_temp.id('DEMO-CB'),
        (SELECT id FROM public.payment_methods WHERE code = 'cash'), '', 'خزينة الفرع', t, '');
      PERFORM public.hotel_booking_send_to_hotel((res->>'id')::uuid);
    END IF;
    PERFORM public.hotel_booking_hotel_confirm((res->>'id')::uuid, 'HC-T' || i);
    IF i <= 4 THEN PERFORM public.hotel_booking_check_in((res->>'id')::uuid, ''); END IF;
    INSERT INTO demo_bk VALUES ((res->>'id')::uuid, ag, 0, extract(day FROM t)::int, 'today', 1000 + i);
  END LOOP;
END $$;

-- service bookings
DO $$
DECLARE i int; t date := ops_private.hb_today(); res jsonb; k text; sup uuid; ttl text; det jsonb; cost numeric; sell numeric;
BEGIN
  FOR i IN 1..10 LOOP
    PERFORM pg_temp.as_(1 + (i % 4));
    k := (ARRAY['transport','visa','flight','transport','umrah'])[1 + (i % 5)];
    sup := CASE k WHEN 'transport' THEN pg_temp.id('svc_trn') WHEN 'visa' THEN pg_temp.id('svc_visa') ELSE pg_temp.id('svc_air') END;
    ttl := CASE k WHEN 'transport' THEN 'نقل القاهرة ← الغردقة' WHEN 'visa' THEN 'تأشيرة السعودية' WHEN 'flight' THEN 'طيران القاهرة ← جدة' ELSE 'عمرة 10 أيام' END;
    det := CASE k WHEN 'transport' THEN '{"from":"القاهرة","to":"الغردقة","time":"07:00"}' WHEN 'visa' THEN '{"country":"السعودية","visa_type":"سياحية"}'
                  WHEN 'flight' THEN '{"from":"القاهرة","to":"جدة","airline":"مصر للطيران"}' ELSE '{"program":"عمرة اقتصادية"}' END;
    cost := CASE k WHEN 'transport' THEN 450 WHEN 'visa' THEN 3800 WHEN 'flight' THEN 9200 ELSE 24000 END * (1 + (i % 3));
    sell := round(cost * (1.12 + random() * 0.18));
    res := public.service_booking_create(sup, k, ttl, t + 6 + i * 3, det, 1 + (i % 3), '["مسافر 1"]', 'EGP', cost, sell,
                                         pg_temp.id('cust' || (1 + (i % 12))), NULL, '');
    IF NOT (res->>'auto_sent')::boolean AND i % 4 <> 0 THEN
      PERFORM public.hotel_booking_record_payment(gen_random_uuid(), (res->>'id')::uuid, sell, pg_temp.id('DEMO-CB'),
        (SELECT id FROM public.payment_methods WHERE code = 'cash'), '', 'خزينة الفرع', t - (i % 20), '');
      IF ops_private.hb_payment_block((res->>'id')::uuid) IS NULL THEN
        PERFORM public.hotel_booking_send_to_hotel((res->>'id')::uuid);
      END IF;
    END IF;
    INSERT INTO demo_bk VALUES ((res->>'id')::uuid, 1 + (i % 4), i % 3, 1 + (i * 2) % 26, 'service', 2000 + i);
  END LOOP;
END $$;

-- finance: deposits for the credit customers, then verifies the bank transfers (a couple did not arrive)
DO $$
DECLARE c record; n int := 0; t date := ops_private.hb_today();
BEGIN
  PERFORM pg_temp.as_(8);
  PERFORM public.customer_deposit(gen_random_uuid(), pg_temp.id('cust3'), 25000, pg_temp.id('DEMO-CB'),
    (SELECT id FROM public.payment_methods WHERE code = 'cash'), '', 'مندوب الشركة', t - 3, 'شحن رصيد');
  PERFORM pg_temp.as_(7);
  PERFORM public.customer_deposit(gen_random_uuid(), pg_temp.id('cust7'), 40000, pg_temp.id('DEMO-CB'),
    (SELECT id FROM public.payment_methods WHERE code = 'cash'), '', 'مندوب الشركة', t - 10, 'شحن رصيد');
  FOR c IN SELECT tc.document_id, d.doc_date FROM public.fin_transfer_checks tc JOIN public.fin_documents d ON d.id = tc.document_id
           WHERE tc.status = 'pending' AND d.transfer_ref LIKE 'DEMO-TRX-%' ORDER BY d.transfer_ref LOOP
    n := n + 1;
    IF n % 7 = 0 THEN CONTINUE; END IF;                         -- a few stay pending for finance
    PERFORM pg_temp.as_(CASE WHEN n % 3 = 0 THEN 8 ELSE 7 END);
    PERFORM public.transfer_verify(c.document_id, n % 11 <> 0, CASE WHEN n % 11 = 0 THEN 'غير موجود في كشف الحساب' ELSE '' END);
    UPDATE public.fin_transfer_checks SET reviewed_at = (c.doc_date::timestamp + make_interval(hours => 2 + (n * 7) % 30)) AT TIME ZONE 'Africa/Cairo'
     WHERE document_id = c.document_id;
  END LOOP;
END $$;

-- transfer requests waiting for the general manager
DO $$
BEGIN
  PERFORM pg_temp.as_(9);
  PERFORM public.transfer_request_create('other', 3500, 'زيارة فنادق الغردقة لتجديد العقود', 'cashbox', pg_temp.id('DEMO-CB'), 'mission', 'التعاقدات والمشتريات', _payee_name => 'منة طارق');
  PERFORM pg_temp.as_(10);
  PERFORM public.transfer_request_create('other', 12800, 'شراء طابعة وأحبار للمكتب', 'bank', NULL, 'purchase', 'التعاقدات والمشتريات',
    _payee_name => 'مكتبة دار المعارف', _payee_bank => 'CIB', _payee_account => '100020003000');
  PERFORM pg_temp.as_(1);
  PERFORM public.transfer_request_create('supplier_deposit', 5000, 'الفندق طالب جدية لتأكيد الحجز', 'bank',
    _reservation => (SELECT b.id FROM demo_bk b JOIN public.hotel_bookings h ON h.reservation_id = b.id WHERE h.stage = 'hotel_confirmation' AND h.kind = 'hotel' ORDER BY b.ord LIMIT 1),
    _payee_bank => 'QNB', _payee_account => 'EG380002000156789012345678901');
END $$;

SET CONSTRAINTS ALL IMMEDIATE;
-- ---------------------------------------------------------------- spread the history over six months
ALTER TABLE public.reservations DISABLE TRIGGER md_stamp;
UPDATE public.reservations r SET created_at =
  ((date_trunc('month', ops_private.hb_today()) - make_interval(months => b.months_ago))::date
    + (CASE WHEN b.months_ago = 0 THEN least(b.day_in_month, extract(day FROM ops_private.hb_today())::int) ELSE b.day_in_month END) - 1
    + make_interval(hours => 9 + (b.ord % 9)))::timestamp AT TIME ZONE 'Africa/Cairo'
FROM demo_bk b WHERE r.id = b.id AND b.paid_kind NOT IN ('today');
ALTER TABLE public.reservations ENABLE TRIGGER md_stamp;

ALTER TABLE public.parties DISABLE TRIGGER md_stamp;
UPDATE public.parties SET created_at = now() - make_interval(days => (abs(hashtext(id::text)) % 170)) WHERE is_demo AND is_supplier;
ALTER TABLE public.parties ENABLE TRIGGER md_stamp;
ALTER TABLE public.accommodations DISABLE TRIGGER md_stamp;
UPDATE public.accommodations SET created_at = now() - make_interval(days => (abs(hashtext(id::text)) % 170)) WHERE is_demo;
ALTER TABLE public.accommodations ENABLE TRIGGER md_stamp;

-- ---------------------------------------------------------------- monthly targets (current and five previous months)
INSERT INTO public.kpi_targets(user_id, month, metric, target)
SELECT p.id, m.mo, c.key,
  greatest(CASE c.unit WHEN 'money' THEN 5000 WHEN 'percent' THEN 80 WHEN 'hours' THEN 12 ELSE 2 END,
           round(coalesce((ops_private.kpi_actuals(p.id, m.mo) ->> c.key)::numeric, 0)
                 * CASE WHEN c.lower_better THEN 0.9 ELSE 0.8 + (abs(hashtext(p.id::text || c.key || m.mo)) % 50) / 100.0 END,
                 CASE c.unit WHEN 'money' THEN -2 ELSE 0 END))
FROM public.profiles p
CROSS JOIN (SELECT (date_trunc('month', ops_private.hb_today()) - make_interval(months => g))::date AS mo FROM generate_series(0, 5) g) m
JOIN ops_private.kpi_catalog() c ON c.grp = ops_private.kpi_group(ops_private.kpi_dept(p.id))
WHERE p.is_demo
ON CONFLICT DO NOTHING;

COMMIT;

-- ---------------------------------------------------------------- adjustments applied after the first run
BEGIN;
-- date transfer checks at their payment so review times make sense
ALTER TABLE public.fin_transfer_checks DISABLE TRIGGER md_stamp;
UPDATE public.fin_transfer_checks tc SET created_at = (d.doc_date::timestamp + interval '9 hours') AT TIME ZONE 'Africa/Cairo'
FROM public.fin_documents d WHERE d.id = tc.document_id AND d.transfer_ref LIKE 'DEMO-TRX-%';
ALTER TABLE public.fin_transfer_checks ENABLE TRIGGER md_stamp;
UPDATE public.fin_transfer_checks tc SET reviewed_at = tc.created_at + make_interval(hours => 2 + (abs(hashtext(tc.document_id::text)) % 30))
FROM public.fin_documents d WHERE d.id = tc.document_id AND d.transfer_ref LIKE 'DEMO-TRX-%' AND tc.reviewed_at IS NOT NULL;
-- spread part of this month's bookings into the previous month
ALTER TABLE public.reservations DISABLE TRIGGER md_stamp;
UPDATE public.reservations r SET created_at = r.created_at - interval '1 month'
FROM public.parties c, public.hotel_bookings b
WHERE c.id = r.customer_party_id AND c.is_demo AND b.reservation_id = r.id AND b.checked_in_at IS NULL
  AND r.created_at >= date_trunc('month', now() AT TIME ZONE 'Africa/Cairo') AT TIME ZONE 'Africa/Cairo'
  AND abs(hashtext(r.id::text)) % 2 = 0;
ALTER TABLE public.reservations ENABLE TRIGGER md_stamp;
-- targets: 80%–125% of what each employee actually did, percent targets capped at 100
UPDATE public.kpi_targets t SET target = x.tg
FROM (
  SELECT p.id AS uid, m.mo, c.key,
    least(CASE WHEN c.unit = 'percent' THEN 100 ELSE 1e12 END,
      greatest(CASE c.unit WHEN 'money' THEN 5000 WHEN 'percent' THEN 80 WHEN 'hours' THEN 12 ELSE 2 END,
           round(coalesce((ops_private.kpi_actuals(p.id, m.mo) ->> c.key)::numeric, 0)
                 * CASE WHEN c.lower_better THEN 1.3 ELSE 0.8 + (abs(hashtext(p.id::text || c.key || m.mo)) % 45) / 100.0 END,
                 CASE c.unit WHEN 'money' THEN -2 ELSE 0 END))) AS tg
  FROM public.profiles p
  CROSS JOIN (SELECT (date_trunc('month', ops_private.hb_today()) - make_interval(months => g))::date AS mo FROM generate_series(0, 5) g) m
  JOIN ops_private.kpi_catalog() c ON c.grp = ops_private.kpi_group(ops_private.kpi_dept(p.id))
  WHERE p.is_demo) x
WHERE t.user_id = x.uid AND t.month = x.mo AND t.metric = x.key;
COMMIT;

-- Demo transport companies with routes and pickup points (is_demo = true), for trying «حجز جديد».
-- Safe to re-run: companies are matched by name.
DO $$
DECLARE cat uuid := (SELECT id FROM public.party_categories WHERE code_prefix = 'TRN' AND is_active ORDER BY sort_order LIMIT 1);
        c record; r record; pid uuid;
BEGIN
  FOR c IN SELECT * FROM (VALUES
    ('النسر للنقل السياحي', '01009990011', 'booking@superjet.demo'),
    ('الخط الأزرق للنقل', '01117776655', 'ops@bluebus.demo'),
    ('دلتا سيناء للنقل', '01228884433', ''),
    ('لؤلؤة البحر للنقل', '01095553311', 'trips@elgouna.demo')) AS t(name, phone, email)
  LOOP
    SELECT id INTO pid FROM public.parties WHERE name = c.name;
    IF pid IS NULL THEN
      INSERT INTO public.parties(code, name, category_id, is_supplier, supplier_types, is_demo, notes)
      VALUES ('', c.name, cat, true, '{transport}', true, 'شركة نقل تجريبية')
      RETURNING id INTO pid;
      INSERT INTO public.party_contacts(party_id, department, name, phone, email, is_primary)
      VALUES (pid, 'reservations', c.name, c.phone, c.email, true);
    END IF;
  END LOOP;

  FOR r IN SELECT * FROM (VALUES
    -- company, from, to, stops
    ('النسر للنقل السياحي', 'القاهرة', 'الغردقة', '[
       {"side":"go","place":"مدينة نصر — ميدان الحجاز","time":"07:30"},
       {"side":"go","place":"رمسيس — موقف الترجمان","time":"08:15"},
       {"side":"go","place":"الهرم — المريوطية","time":"08:45"},
       {"side":"back","place":"الغردقة — موقف الدهار","time":"15:00"},
       {"side":"back","place":"الغردقة — السقالة","time":"15:30"}]'),
    ('النسر للنقل السياحي', 'الإسكندرية', 'الغردقة', '[
       {"side":"go","place":"سيدي جابر — موقف الشركة","time":"21:00"},
       {"side":"go","place":"محطة مصر","time":"21:30"},
       {"side":"back","place":"الغردقة — موقف الدهار","time":"20:00"}]'),
    ('الخط الأزرق للنقل', 'القاهرة', 'الغردقة', '[
       {"side":"go","place":"التحرير — عبد المنعم رياض","time":"06:00"},
       {"side":"go","place":"التجمع — كايرو فستيفال","time":"06:45"},
       {"side":"back","place":"الغردقة — شيراتون رود","time":"14:00"}]'),
    ('الخط الأزرق للنقل', 'القاهرة', 'مرسى علم', '[
       {"side":"go","place":"التحرير — عبد المنعم رياض","time":"22:00"},
       {"side":"back","place":"مرسى علم — بورت غالب","time":"12:00"}]'),
    ('دلتا سيناء للنقل', 'القاهرة', 'شرم الشيخ', '[
       {"side":"go","place":"ألماظة — موقف شرق الدلتا","time":"07:00"},
       {"side":"go","place":"عبود — الموقف الجديد","time":"07:30"},
       {"side":"back","place":"شرم الشيخ — موقف الرويسات","time":"13:00"}]'),
    ('دلتا سيناء للنقل', 'القاهرة', 'دهب', '[
       {"side":"go","place":"ألماظة — موقف شرق الدلتا","time":"23:00"},
       {"side":"back","place":"دهب — موقف المدينة","time":"10:00"}]'),
    ('لؤلؤة البحر للنقل', 'القاهرة', 'الغردقة', '[
       {"side":"go","place":"مدينة نصر — عباس العقاد","time":"08:00"},
       {"side":"go","place":"المهندسين — ميدان لبنان","time":"08:30"},
       {"side":"go","place":"6 أكتوبر — ميدان الحصري","time":"09:00"},
       {"side":"back","place":"الجونة — ماونتن فيو","time":"16:00"},
       {"side":"back","place":"الغردقة — الممشى السياحي","time":"16:45"}]'),
    ('لؤلؤة البحر للنقل', 'القاهرة', 'العين السخنة', '[
       {"side":"go","place":"التجمع — كايرو فستيفال","time":"08:00"},
       {"side":"back","place":"العين السخنة — بورتو السخنة","time":"17:00"}]'),
    ('شركة الطريق السريع للنقل', 'القاهرة', 'الغردقة', '[
       {"side":"go","place":"عبد المنعم رياض — موقف جو باص","time":"07:00"},
       {"side":"go","place":"الدقي — شارع التحرير","time":"07:30"},
       {"side":"go","place":"مدينة نصر — مكرم عبيد","time":"08:00"},
       {"side":"back","place":"الغردقة — الدهار","time":"14:30"}]'),
    ('شركة الطريق السريع للنقل', 'القاهرة', 'شرم الشيخ', '[
       {"side":"go","place":"عبد المنعم رياض — موقف جو باص","time":"09:00"},
       {"side":"back","place":"شرم الشيخ — خليج نعمة","time":"14:00"}]')
  ) AS t(company, rfrom, rto, stops)
  LOOP
    SELECT id INTO pid FROM public.parties WHERE name = r.company;
    IF EXISTS (SELECT 1 FROM public.supplier_services WHERE party_id = pid AND kind = 'transport' AND route_from = r.rfrom AND route_to = r.rto) THEN
      UPDATE public.supplier_services SET stops = ops_private.svc_stops(r.stops::jsonb), is_active = true
       WHERE party_id = pid AND kind = 'transport' AND route_from = r.rfrom AND route_to = r.rto;
    ELSE
      INSERT INTO public.supplier_services(party_id, kind, title, route_from, route_to, stops)
      VALUES (pid, 'transport', '', r.rfrom, r.rto, ops_private.svc_stops(r.stops::jsonb));
    END IF;
  END LOOP;
END $$;

-- Demo ticketing companies (is_demo = true) for trying flights in «حجز جديد». Re-runnable.
DO $$
DECLARE cat uuid := (SELECT id FROM public.party_categories WHERE code_prefix = 'TA' AND is_active ORDER BY sort_order LIMIT 1);
        c record; pid uuid;
BEGIN
  FOR c IN SELECT * FROM (VALUES
    ('مركز التذاكر', '01066554433', 'tickets@airhub.demo', 'داخلي — مصر للطيران وإير كايرو ونسما'),
    ('أجنحة الخليج', '01277889900', 'gulf@wings.demo', 'السعودية والخليج — جدة، الرياض، دبي'),
    ('مكتب أوروبا للسفر', '01155443322', '', 'أوروبا وتركيا — إسطنبول، لندن، باريس')) AS t(name, phone, email, what)
  LOOP
    SELECT id INTO pid FROM public.parties WHERE name = c.name;
    IF pid IS NULL THEN
      INSERT INTO public.parties(code, name, category_id, is_supplier, supplier_types, is_demo, notes)
      VALUES ('', c.name, cat, true, '{flight}', true, 'شركة طيران تجريبية')
      RETURNING id INTO pid;
      INSERT INTO public.party_contacts(party_id, department, name, phone, email, is_primary)
      VALUES (pid, 'reservations', c.name, c.phone, c.email, true);
      INSERT INTO public.supplier_services(party_id, kind, title) VALUES (pid, 'flight', c.what);
    END IF;
  END LOOP;
END $$;

-- Demo flight routes with fixed schedules (is_demo suppliers only). Adds route services next to the
-- general ones; safe to run twice.
WITH r(company, title, rfrom, rto, sched) AS (VALUES
  ('أجنحة الخليج', 'القاهرة ⇄ جدة', 'القاهرة', 'جدة', '[
     {"side":"go","airline":"مصر للطيران","flight_no":"MS 643","time":"07:30","arrival_time":"10:00","days":[]},
     {"side":"go","airline":"الخطوط السعودية","flight_no":"SV 306","time":"15:10","arrival_time":"17:40","days":[6,2,4]},
     {"side":"back","airline":"مصر للطيران","flight_no":"MS 644","time":"11:30","arrival_time":"13:55","days":[]},
     {"side":"back","airline":"الخطوط السعودية","flight_no":"SV 307","time":"19:00","arrival_time":"21:20","days":[6,2,4]}]'::jsonb),
  ('أجنحة الخليج', 'القاهرة ⇄ دبي', 'القاهرة', 'دبي', '[
     {"side":"go","airline":"فلاي دبي","flight_no":"FZ 924","time":"02:45","arrival_time":"08:10","days":[]},
     {"side":"back","airline":"فلاي دبي","flight_no":"FZ 923","time":"23:15","arrival_time":"01:05","days":[]}]'::jsonb),
  ('مركز التذاكر', 'القاهرة ⇄ الغردقة', 'القاهرة', 'الغردقة', '[
     {"side":"go","airline":"مصر للطيران","flight_no":"MS 252","time":"06:00","arrival_time":"07:05","days":[]},
     {"side":"go","airline":"إير كايرو","flight_no":"SM 401","time":"13:20","arrival_time":"14:25","days":[5,7,3]},
     {"side":"back","airline":"مصر للطيران","flight_no":"MS 253","time":"20:00","arrival_time":"21:05","days":[]}]'::jsonb),
  ('مركز التذاكر', 'القاهرة ⇄ شرم الشيخ', 'القاهرة', 'شرم الشيخ', '[
     {"side":"go","airline":"مصر للطيران","flight_no":"MS 151","time":"08:15","arrival_time":"09:20","days":[]},
     {"side":"back","airline":"مصر للطيران","flight_no":"MS 152","time":"18:30","arrival_time":"19:35","days":[]}]'::jsonb),
  ('مكتب أوروبا للسفر', 'القاهرة ⇄ إسطنبول', 'القاهرة', 'إسطنبول', '[
     {"side":"go","airline":"الخطوط التركية","flight_no":"TK 691","time":"05:10","arrival_time":"08:45","days":[]},
     {"side":"back","airline":"الخطوط التركية","flight_no":"TK 690","time":"21:40","arrival_time":"23:15","days":[]}]'::jsonb))
INSERT INTO public.supplier_services(party_id, kind, title, route_from, route_to, schedules)
SELECT p.id, 'flight', r.title, r.rfrom, r.rto, ops_private.svc_schedules(r.sched)
FROM r JOIN public.parties p ON p.name = r.company AND p.is_demo
WHERE NOT EXISTS (SELECT 1 FROM public.supplier_services s WHERE s.party_id = p.id AND s.kind = 'flight'
                    AND s.route_from = r.rfrom AND s.route_to = r.rto);

-- Demo visa companies (is_demo = true) for trying visas in «حجز جديد». Re-runnable.
DO $$
DECLARE cat uuid := (SELECT id FROM public.party_categories WHERE code_prefix = 'TA' AND is_active ORDER BY sort_order LIMIT 1);
        c record; pid uuid;
BEGIN
  FOR c IN SELECT * FROM (VALUES
    ('مكتب شنغن', '01144332211', 'visa@schengen.demo', ARRAY['شنغن','فرنسا','إيطاليا','ألمانيا','إسبانيا','اليونان']),
    ('مركز تأشيرات الخليج', '01022446688', 'gulf@visacenter.demo', ARRAY['السعودية','الإمارات','الكويت','قطر','البحرين','عُمان']),
    ('تأشيرات آسيا', '01266778899', '', ARRAY['ماليزيا','تايلاند','إندونيسيا','الصين','اليابان']),
    ('تأشيرات بريطانيا وأمريكا', '01011223344', 'apply@ukus.demo', ARRAY['بريطانيا','أمريكا','كندا'])) AS t(name, phone, email, countries)
  LOOP
    SELECT id INTO pid FROM public.parties WHERE name = c.name;
    IF pid IS NULL THEN
      INSERT INTO public.parties(code, name, category_id, is_supplier, supplier_types, is_demo, notes)
      VALUES ('', c.name, cat, true, '{visa}', true, 'شركة تأشيرات تجريبية')
      RETURNING id INTO pid;
      INSERT INTO public.party_contacts(party_id, department, name, phone, email, is_primary)
      VALUES (pid, 'reservations', c.name, c.phone, c.email, true);
      INSERT INTO public.supplier_services(party_id, kind, title, countries) VALUES (pid, 'visa', '', c.countries);
    END IF;
  END LOOP;
END $$;

-- Demo umrah programs (from two sample flyers) under a demo partner (is_demo). Re-runnable.
DO $$
DECLARE cat uuid := (SELECT id FROM public.party_categories WHERE code_prefix = 'TA' AND is_active ORDER BY sort_order LIMIT 1);
        sup uuid; oid uuid; prog jsonb; pc jsonb; r record;
BEGIN
  SELECT id INTO sup FROM public.parties WHERE name = 'شريك الحرمين';
  IF sup IS NULL THEN
    INSERT INTO public.parties(code, name, category_id, is_supplier, supplier_types, is_demo, notes)
    VALUES ('', 'شريك الحرمين', cat, true, '{umrah,hajj}', true, 'شريك عمرة وحج تجريبي') RETURNING id INTO sup;
    INSERT INTO public.party_contacts(party_id, department, name, phone, email, is_primary)
    VALUES (sup, 'reservations', 'شريك الحرمين', '01008081851', 'umrah@haramain.demo', true);
    INSERT INTO public.supplier_services(party_id, kind, title) VALUES (sup, 'umrah', 'برامج عمرة اقتصادي ومشي'), (sup, 'hajj', 'حج سياحي');
  END IF;

  FOR r IN SELECT * FROM (VALUES
    ('عرض العمرة المثالي 10 أيام', DATE '2026-12-20',
     '{"days":10,"nights":9,"route":"القاهرة ← جدة ← المدينة ← القاهرة","airline":"","includes":["تذكرة طيران","إقامة فندقية","نقل","مزارات","إشراف","تأشيرة + باركود"],
       "papers":["جواز سفر صالح لمدة لا تقل عن 6 أشهر","صورة خلفية بيضاء"],"notes":"رحلة إيمانية آمنة ومريحة — مقاعد محدودة",
       "options":[{"name":"بدر الماسة + مجموعة الزهراء","stays":[{"city":"مكة المكرمة","nights":7,"hotel":"فندق بدر الماسة"},{"city":"المدينة المنورة","nights":2,"hotel":"فندق مجموعة الزهراء"}],
                   "prices":{"double":46000,"triple":43000,"quad":40000}}]}',
     '{"options":[{"double":42000,"triple":39500,"quad":36800}]}'),
    ('عمرة 3 يناير (15 يوم)', DATE '2027-01-03',
     '{"days":15,"nights":14,"route":"القاهرة ← جدة ← المدينة ← القاهرة","airline":"مصر للطيران","child_age":"2 – 11.9","child_price":31500,"infant_price":19500,
       "includes":["تذكرة طيران","إقامة فندقية","نقل","مزارات","إشراف","تأشيرة + باركود","هدايا"],
       "papers":["جواز سفر صالح لمدة لا تقل عن 6 أشهر من تاريخ السفر","صورة خلفية بيضاء","تصريح السفر لمن هو في سن التجنيد والطلب"],
       "notes":"في حالة تعديل الفندق لظروف طارئة يتم التعديل إلى فندق بنفس المستوى أو أعلى.\nالإقامة للطفل بدون سرير.\nخصم 9000 ج لأصحاب التأشيرات التجارية والعائلية والأوروبية والأمريكية، و6000 ج لأصحاب التأشيرات السياحية وشنغن.",
       "options":[
         {"name":"اقتصادي بالباص","stays":[{"city":"مكة المكرمة","nights":11,"hotel":"منازل العين - أجياد","note":"بالباص"},{"city":"المدينة المنورة","nights":3,"hotel":"وادي السفراء أو ما يماثله","note":"خارج المركزية"}],"prices":{"double":56500,"triple":49200,"quad":45600}},
         {"name":"اقتصادي — المدينة مركزية","stays":[{"city":"مكة المكرمة","nights":11,"hotel":"منازل العين - أجياد","note":"بالباص"},{"city":"المدينة المنورة","nights":3,"hotel":"المختارة الغربي أو ما يماثله"}],"prices":{"double":60800,"triple":52000,"quad":47800}},
         {"name":"مشي بدون باص","stays":[{"city":"مكة المكرمة","nights":11,"hotel":"أنوار الضيافة - منطقة الغزة","note":"مشي بدون باص"},{"city":"المدينة المنورة","nights":3,"hotel":"المختارة الغربي أو ما يماثله"}],"prices":{"double":62000,"triple":53000,"quad":48800}}]}',
     '{"options":[{"double":51000,"triple":44500,"quad":41200},{"double":55000,"triple":47000,"quad":43200},{"double":56000,"triple":48000,"quad":44100}],"child":28000,"infant":17000}')
  ) AS t(title, trip, prog, cost)
  LOOP
    prog := ops_private.program_clean(r.prog::jsonb);
    pc := ops_private.program_cost_clean(r.cost::jsonb, prog);
    SELECT id INTO oid FROM public.service_offers WHERE title = r.title AND supplier_party_id = sup;
    IF oid IS NULL THEN
      INSERT INTO public.service_offers(kind, title, supplier_party_id, currency, pricing, sell_price, valid_from, program, notes)
      VALUES ('umrah', r.title, sup, 'EGP', 'person',
              (SELECT min(v::numeric) FROM jsonb_array_elements(prog->'options') o, jsonb_each_text(o->'prices') p(k, v)),
              r.trip, prog, 'برنامج تجريبي')
      RETURNING id INTO oid;
      INSERT INTO public.service_offer_costs(offer_id, cost, program_cost)
      VALUES (oid, (SELECT min(v::numeric) FROM jsonb_array_elements(pc->'options') o, jsonb_each_text(o) p(k, v)), pc);
    END IF;
  END LOOP;
END $$;

-- Demo day trips («رحلات اليوم», 2026-11-15) — run once as the database owner; safe to run again.
-- Three trip companies (service suppliers with daytrip services = the trip types they run) and four
-- of our own trips in the offers catalog (cleaned by ops_private.trip_clean / trip_cost_clean).
-- Everything is flagged is_demo; names end in «Demo».
DO $$
DECLARE co record; pid uuid; t record; prog jsonb; pc jsonb; oid uuid; sell numeric; cost numeric;
BEGIN
  FOR co IN SELECT * FROM (VALUES
      ('رحلات المرجان', '01055550101', '["رحلات يخت", "غطس وسنوركل", "رحلات بحرية"]'::jsonb),
      ('فرسان السفاري', '01055550202', '["سفاري ومغامرة", "رحلات خاصة"]'::jsonb),
      ('أيام سيناء', '01055550303', '["جولات في المدينة", "داي يوز شاطئ / فندق"]'::jsonb)) v(name, phone, kinds)
  LOOP
    SELECT id INTO pid FROM public.parties WHERE name = co.name;
    IF pid IS NULL THEN
      INSERT INTO public.parties(code, name, category_id, is_supplier, supplier_types, is_demo)
      SELECT '', co.name, id, true, ARRAY['daytrip'], true FROM public.party_categories WHERE code_prefix = 'TA'
      RETURNING id INTO pid;
      INSERT INTO public.party_contacts(party_id, department, name, phone, is_primary)
      VALUES (pid, 'reservations', co.name, co.phone, true);
      INSERT INTO public.supplier_services(party_id, kind, title)
      SELECT pid, 'daytrip', k FROM jsonb_array_elements_text(co.kinds) k;
    END IF;
  END LOOP;

  SELECT id INTO pid FROM public.parties WHERE name = 'رحلات المرجان';
  FOR t IN SELECT * FROM (VALUES
    ('جزيرة الجفتون باليخت', '{
       "category": "رحلات يخت", "destination": "الغردقة — جزيرة الجفتون", "start_time": "08:30", "end_time": "16:00",
       "meeting_point": "مارينا الغردقة", "days": [], "capacity": 40, "child_age": "6 – 11",
       "includes": ["غدا", "مشروبات", "سنوركل", "جاكيت نجاة"], "excludes": ["رسوم المارينا 50 جنيه", "التصوير"],
       "notes": "الحضور قبل المعاد بـ 30 دقيقة. الرحلة ممكن تتأجل لو البحر عالي.",
       "pickups": [{"name": "فندق الشيراتون", "time": "07:45"}, {"name": "ميدان الدهار", "time": "08:00"}],
       "options": [
         {"name": "بدون نقل", "per": "person", "prices": {"adult": 1200, "child": 600, "infant": 0}},
         {"name": "شامل النقل من الفندق", "per": "person", "transport": true, "prices": {"adult": 1450, "child": 750, "infant": 0}},
         {"name": "يخت خاص (لحد 12 فرد)", "per": "booking", "prices": {"group": 18000}}]}'::jsonb,
     '{"options": [{"adult": 850, "child": 400, "infant": 0}, {"adult": 1050, "child": 520, "infant": 0}, {"group": 13500}]}'::jsonb),
    ('سفاري صحراء الغردقة بالبيتش باجي', '{
       "category": "سفاري ومغامرة", "destination": "صحراء الغردقة", "start_time": "14:00", "end_time": "20:00",
       "meeting_point": "", "days": [6, 7, 1, 2, 3, 4], "capacity": 25, "child_age": "8 – 12",
       "includes": ["نقل من الفندق", "عشا بدوي", "مشروبات", "عرض فلكلور"], "excludes": ["تصوير بالدرون"],
       "notes": "الأطفال تحت 8 سنين مش مسموح لهم يسوقوا. مفيش رحلة يوم الجمعة.",
       "pickups": [{"name": "فنادق السهل حشيش", "time": "13:15"}, {"name": "فنادق الممشى السياحي", "time": "13:40"}],
       "options": [
         {"name": "باجي لفردين", "per": "person", "transport": true, "prices": {"adult": 950, "child": 500}},
         {"name": "باجي لفرد واحد", "per": "person", "transport": true, "prices": {"adult": 1300}}]}'::jsonb,
     '{"options": [{"adult": 650, "child": 320}, {"adult": 900}]}'::jsonb),
    ('غطس رأس محمد', '{
       "category": "غطس وسنوركل", "destination": "شرم الشيخ — رأس محمد", "start_time": "08:00", "end_time": "15:30",
       "meeting_point": "ميناء شرم القديم", "days": [6, 1, 3, 5], "capacity": 30, "child_age": "6 – 11",
       "includes": ["غدا", "سنوركل", "مرشد", "تذاكر الدخول"], "excludes": ["معدات الغطس بالأكسجين"],
       "notes": "", "pickups": [],
       "options": [{"name": "سنوركل", "per": "person", "prices": {"adult": 1100, "child": 550, "infant": 0}}]}'::jsonb,
     '{"options": [{"adult": 780, "child": 380, "infant": 0}]}'::jsonb),
    ('داي يوز شاطئ مكادي', '{
       "category": "داي يوز شاطئ / فندق", "destination": "خليج مكادي", "start_time": "10:00", "end_time": "18:00",
       "meeting_point": "استقبال الفندق", "days": [], "capacity": null, "child_age": "4 – 11",
       "includes": ["غدا", "مشروبات", "حمام سباحة", "شاطئ"], "excludes": [],
       "notes": "لبس السباحة المناسب إجباري.", "pickups": [],
       "options": [{"name": "داي يوز", "per": "person", "prices": {"adult": 900, "child": 450, "infant": 0}}]}'::jsonb,
     '{"options": [{"adult": 650, "child": 300, "infant": 0}]}'::jsonb)) v(title, program, cost)
  LOOP
    CONTINUE WHEN EXISTS (SELECT 1 FROM public.service_offers WHERE title = t.title);
    prog := ops_private.trip_clean(t.program);
    pc := ops_private.trip_cost_clean(t.cost, prog);
    SELECT min(coalesce(o->'prices'->>'adult', o->'prices'->>'group')::numeric) INTO sell FROM jsonb_array_elements(prog->'options') o;
    SELECT min(coalesce(o->>'adult', o->>'group')::numeric) INTO cost FROM jsonb_array_elements(pc->'options') o;
    INSERT INTO public.service_offers(kind, title, supplier_party_id, currency, pricing, sell_price, details, notes, is_active, program)
    VALUES ('daytrip', t.title, pid, 'EGP', 'person', sell, '{}', 'بيانات تجربة', true, prog)
    RETURNING id INTO oid;
    INSERT INTO public.service_offer_costs(offer_id, cost, program_cost) VALUES (oid, least(cost, sell), pc);
  END LOOP;
END $$;

-- every other hotel gets its own supplier account and made-up prices, so any hotel can be booked in the demo
DO $$
DECLARE h record; sup uuid; s uuid; base numeric; t date := ops_private.hb_today();
BEGIN
  PERFORM set_config('request.jwt.claim.sub','de000000-0000-4000-8000-000000000009',true);
  FOR h IN SELECT a.* FROM public.accommodations a WHERE a.supplier_party_id IS NULL AND a.status = 'active' LOOP
    base := round((900 + coalesce(h.stars, 3) * 450 + abs(hashtext(h.id::text)) % 700)::numeric, -1);
    INSERT INTO public.parties(code, name, category_id, is_supplier, supplier_types, is_demo)
      SELECT '', h.name, id, true, '{hotel}', true FROM public.party_categories WHERE code_prefix = 'HTL' RETURNING id INTO sup;
    UPDATE public.accommodations SET supplier_party_id = sup WHERE id = h.id;
    INSERT INTO public.stay_rates(kind, accommodation_id, supplier_party_id, currency, valid_from, valid_to, meal_plan)
      VALUES ('cost', h.id, sup, 'EGP', t - 30, t + 365, 'BB') RETURNING id INTO s;
    INSERT INTO public.stay_rate_rooms(rate_id, room_type_id, weekday_price)
      SELECT s, id, round(base * CASE code WHEN 'SGL' THEN 0.8 WHEN 'TBL' THEN 1.3 ELSE 1 END) FROM public.room_types WHERE code IN ('DBL','SGL','TBL');
    INSERT INTO public.stay_rates(kind, accommodation_id, currency, valid_from, valid_to, meal_plan, cost_rate_id)
      VALUES ('sell', h.id, 'EGP', t - 30, t + 365, 'BB', s) RETURNING id INTO s;
    INSERT INTO public.stay_rate_rooms(rate_id, room_type_id, weekday_price)
      SELECT s, id, round(base * 1.35 * CASE code WHEN 'SGL' THEN 0.8 WHEN 'TBL' THEN 1.3 ELSE 1 END) FROM public.room_types WHERE code IN ('DBL','SGL','TBL');
  END LOOP;
END $$;

-- the made-up company shown on documents
INSERT INTO public.company_profile(id, name, name_en, tagline) VALUES (true, 'شركة النموذج للسياحة', 'Namozag Travel', 'نسخة تجريبية')
ON CONFLICT (id) DO UPDATE SET name = excluded.name, name_en = excluded.name_en, tagline = excluded.tagline;
INSERT INTO public.company_settings(id, company_name) VALUES (1, 'شركة النموذج للسياحة') ON CONFLICT (id) DO UPDATE SET company_name = excluded.company_name;
-- in this copy everything is demo data, so nothing is hidden behind the «تجريبي» filter
ALTER TABLE public.parties DISABLE TRIGGER USER; UPDATE public.parties SET is_demo = false WHERE is_demo; ALTER TABLE public.parties ENABLE TRIGGER USER;
ALTER TABLE public.cash_accounts DISABLE TRIGGER USER; UPDATE public.cash_accounts SET is_demo = false WHERE is_demo; ALTER TABLE public.cash_accounts ENABLE TRIGGER USER;
ALTER TABLE public.profiles DISABLE TRIGGER USER; UPDATE public.profiles SET is_demo = false WHERE is_demo; ALTER TABLE public.profiles ENABLE TRIGGER USER;
