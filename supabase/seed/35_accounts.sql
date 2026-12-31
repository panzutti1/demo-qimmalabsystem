-- More cash accounts for the demo, with six months of movements: NBE (the demo bank account of 30_demo_data.sql, renamed),
-- CIB, Banque Misr, the Hurghada and Sharm branch safes, Vodafone Cash and InstaPay. Run once, after 30_demo_data.sql.
-- All of it is made up; the money moves only through the system's own functions, so balances, statements and the
-- ledger agree. Needs no parameters.
BEGIN;
SELECT setseed(0.31);

DO $$
DECLARE
  t date := ops_private.hb_today();
  start_ date := (date_trunc('month', t) - interval '5 months')::date;
  acc jsonb := '{}'; k text; aid uuid; r record; d date; n int := 0; i int; amt numeric; bal numeric; res jsonb;
  who text; cust uuid; sup uuid; sup_name text; exp uuid; inc uuid; src text; dst text; tail int; alloc jsonb; left_ numeric; o record;
  m jsonb := (SELECT jsonb_object_agg(code, id) FROM public.payment_methods);
  custs uuid[] := (SELECT array_agg(id ORDER BY code) FROM public.parties WHERE is_customer AND NOT is_supplier AND code !~ '^IND-');
  inds uuid[] := (SELECT array_agg(id ORDER BY code) FROM public.parties WHERE is_customer AND NOT is_supplier AND code ~ '^IND-');
  led jsonb := (SELECT jsonb_object_agg(code, id) FROM public.ledger_accounts);
BEGIN
  IF EXISTS (SELECT 1 FROM public.cash_accounts WHERE code = 'CIB-7730') THEN RAISE EXCEPTION 'the extra accounts are already here'; END IF;
  PERFORM set_config('request.jwt.claim.sub', 'de000000-0000-4000-8000-000000000011', true);

  UPDATE public.cash_accounts SET code = 'NBE-4410', name = 'الحساب الجاري للشركة', bank_name = 'البنك الأهلي المصري', account_number = '000011112224410'
   WHERE code = 'DEMO-BK';
  UPDATE public.cash_accounts SET code = 'CAIRO-CASH' WHERE code = 'DEMO-CB';
  INSERT INTO public.cash_accounts(code, name, kind, currency, bank_name, account_number) VALUES
    ('CIB-7730',  'حساب التشغيل',        'bank',    'EGP', 'البنك التجاري الدولي CIB', '000022223337730'),
    ('MISR-2085', 'حساب الموردين',       'bank',    'EGP', 'بنك مصر',                  '000033334442085'),
    ('HRG-CASH',  'خزينة الغردقة',       'cashbox', 'EGP', '', ''),
    ('SSH-CASH',  'خزينة شرم الشيخ',     'cashbox', 'EGP', '', ''),
    ('VOD-CASH',  'محفظة المبيعات',      'wallet',  'EGP', 'Vodafone Cash', '01000000100'),
    ('INSTA-PAY', 'تحصيل العملاء',       'bank',  'EGP', 'InstaPay', '01000000200');
  SELECT jsonb_object_agg(code, id) INTO acc FROM public.cash_accounts;

  FOR r IN SELECT * FROM (VALUES ('CIB-7730', 420000), ('MISR-2085', 310000), ('HRG-CASH', 65000), ('SSH-CASH', 72000),
                                 ('VOD-CASH', 18500), ('INSTA-PAY', 36000)) v(code, a) LOOP
    PERFORM public.fin_opening_balance(gen_random_uuid(), (acc->>r.code)::uuid, r.a, start_, 'رصيد أول المدة');
  END LOOP;

  FOR d IN SELECT g::date FROM generate_series(start_ + 1, t, interval '1 day') g LOOP
    PERFORM set_config('request.jwt.claim.sub', 'de000000-0000-4000-8000-0000000000' || (CASE WHEN extract(day FROM d)::int % 2 = 0 THEN '07' ELSE '08' END), true);

    -- customers topping up their balance: branches in cash, the rest by wallet and transfer (busier in the last month)
    FOR i IN 1..(CASE WHEN random() < (CASE WHEN d > t - 31 THEN 0.95 ELSE 0.5 END) THEN 1 ELSE 0 END)
             + (CASE WHEN d > t - 31 AND random() < 0.5 THEN 1 ELSE 0 END) LOOP
      n := n + 1;
      k := (ARRAY['HRG-CASH','VOD-CASH','INSTA-PAY','SSH-CASH','INSTA-PAY','VOD-CASH','CIB-7730','HRG-CASH','INSTA-PAY','SSH-CASH'])[1 + n % 10];
      cust := CASE WHEN k IN ('VOD-CASH','INSTA-PAY') AND n % 3 = 0 THEN inds[1 + n % array_length(inds, 1)] ELSE custs[1 + n % array_length(custs, 1)] END;
      amt := CASE k WHEN 'CIB-7730' THEN 12000 + 1000 * floor(random() * 14) WHEN 'VOD-CASH' THEN 800 + 100 * floor(random() * 32)
                    ELSE 2000 + 250 * floor(random() * 26) END;
      res := public.customer_deposit(gen_random_uuid(), cust, amt, (acc->>k)::uuid,
        (m->>(CASE k WHEN 'VOD-CASH' THEN 'vodafone_cash' WHEN 'INSTA-PAY' THEN 'instapay' WHEN 'CIB-7730' THEN 'bank_transfer' ELSE 'cash' END))::uuid,
        CASE WHEN k LIKE '%-CASH' AND k <> 'VOD-CASH' THEN '' ELSE 'TRX-' || to_char(d, 'YYMMDD') || '-' || lpad(n::text, 3, '0') END,
        CASE WHEN k LIKE '%-CASH' AND k <> 'VOD-CASH' THEN 'أمين خزينة الفرع' ELSE '' END, d, 'دفعة تحت حساب الحجوزات');
      -- finance confirms them; those of the last two days are still waiting
      IF d < t - 1 THEN
        PERFORM set_config('request.jwt.claim.sub', 'de000000-0000-4000-8000-000000000011', true);
        IF k IN ('HRG-CASH','SSH-CASH') THEN PERFORM public.cashbox_confirm((res->>'id')::uuid, true, '');
        ELSE PERFORM public.transfer_verify((res->>'id')::uuid, true, ''); END IF;
        PERFORM set_config('request.jwt.claim.sub', 'de000000-0000-4000-8000-000000000007', true);
      END IF;
    END LOOP;

    -- once a week the branch safes and wallets are emptied into the banks
    FOR r IN SELECT * FROM (VALUES
        ('HRG-CASH','NBE-4410',0,30000,'توريد خزينة الغردقة للبنك'), ('SSH-CASH','CIB-7730',1,30000,'توريد خزينة شرم الشيخ للبنك'),
        ('INSTA-PAY','CIB-7730',2,15000,'تحويل رصيد إنستاباي لحساب التشغيل'), ('VOD-CASH','CAIRO-CASH',3,5000,'سحب من محفظة فودافون كاش'),
        ('CIB-7730','MISR-2085',4,520000,'تغذية حساب الموردين')) v(f, g, dow, keep, note)
      WHERE extract(dow FROM d)::int = v.dow LOOP
      SELECT coalesce(sum(direction * amount), 0) INTO bal FROM public.fin_cash_movements mv
       WHERE cash_account_id = (acc->>r.f)::uuid AND NOT EXISTS (SELECT 1 FROM public.fin_transfer_checks c WHERE c.document_id = mv.document_id AND c.status = 'pending');
      amt := floor((bal - r.keep) * 0.6 / 500) * 500;
      IF amt >= 2000 THEN
        PERFORM public.fin_account_transfer(gen_random_uuid(), (acc->>r.f)::uuid, (acc->>r.g)::uuid, amt, d, 'TR-' || to_char(d, 'YYMMDD') || '-' || r.dow, r.note);
      END IF;
    END LOOP;

    -- running costs and side income
    FOR r IN SELECT * FROM (VALUES
        (3,'6200','CIB-7730',14000,'إيجار المكتب الرئيسي','شركة الإدارة العقارية'), (3,'6200','HRG-CASH',5500,'إيجار فرع الغردقة','مالك الوحدة'),
        (4,'6200','SSH-CASH',6000,'إيجار فرع شرم الشيخ','مالك الوحدة'), (6,'6600','CIB-7730',1850,'اشتراكات برامج وإنترنت','مزود الخدمة'),
        (8,'6300','INSTA-PAY',6500,'إعلانات ممولة','إدارة الإعلانات'), (11,'6400','HRG-CASH',950,'انتقالات مندوب المطار','مندوب الغردقة'),
        (12,'6400','SSH-CASH',1100,'انتقالات مندوب المطار','مندوب شرم الشيخ'), (15,'6500','VOD-CASH',700,'أدوات مكتبية وضيافة','مكتبة الفرع'),
        (18,'6200','HRG-CASH',1250,'كهرباء ومياه فرع الغردقة','شركة الكهرباء'), (19,'6200','SSH-CASH',1400,'كهرباء ومياه فرع شرم الشيخ','شركة الكهرباء'),
        (22,'6300','INSTA-PAY',4500,'تصميم ومحتوى سوشيال ميديا','مصمم'), (26,'6400','VOD-CASH',450,'توصيل فاوتشرات ومستندات','شركة شحن'),
        (27,'6700','CIB-7730',320,'مصاريف كشف حساب وتحويلات','CIB'), (27,'6700','MISR-2085',280,'مصاريف كشف حساب وتحويلات','بنك مصر')
        ) v(dd, acct, box, base, note, payee) WHERE extract(day FROM d)::int = v.dd LOOP
      PERFORM public.expense_record(gen_random_uuid(), (acc->>r.box)::uuid, (led->>r.acct)::uuid, NULL,
        CASE WHEN r.acct = '6200' AND r.base >= 5000 THEN r.base ELSE round(r.base * (0.85 + random() * 0.3)::numeric, -1) END, d, r.payee, r.note);
    END LOOP;
    FOR r IN SELECT * FROM (VALUES
        (7,'CIB-7730',24000,'حافز مبيعات من الفنادق','إدارة المبيعات بالفندق'), (14,'INSTA-PAY',7500,'عمولة تذاكر طيران','شركة الطيران'),
        (16,'HRG-CASH',4200,'رسوم خدمة رحلات اليوم','عملاء الفرع'), (17,'SSH-CASH',4800,'رسوم خدمة رحلات اليوم','عملاء الفرع'),
        (24,'MISR-2085',11000,'عمولة تأمين سفر','شركة التأمين')
        ) v(dd, box, base, note, payer) WHERE extract(day FROM d)::int = v.dd LOOP
      PERFORM public.other_income_record(gen_random_uuid(), (acc->>r.box)::uuid, (led->>'4900')::uuid, NULL,
        round(r.base * (0.9 + random() * 0.25)::numeric, -2), d, r.payer, r.note);
    END LOOP;
  END LOOP;

  -- hotels and suppliers paid in the last three weeks, against the bookings really owed to them
  PERFORM set_config('request.jwt.claim.sub', 'de000000-0000-4000-8000-000000000011', true);
  n := 0;
  FOR r IN SELECT p.id, p.name, b.remaining FROM public.fin_balances_list('supplier') b JOIN public.parties p ON p.id = b.party_id
           WHERE b.currency = 'EGP' AND b.remaining > 3000 ORDER BY b.remaining DESC LOOP
    FOR i IN 1..(CASE WHEN r.remaining > 80000 THEN 3 ELSE 1 END) LOOP
      n := n + 1;
      left_ := round(r.remaining * 0.16, -2);
      k := (ARRAY['MISR-2085','CIB-7730','NBE-4410'])[1 + n % 3];
      SELECT coalesce(sum(direction * amount), 0) INTO bal FROM public.fin_cash_movements WHERE cash_account_id = (acc->>k)::uuid;
      CONTINUE WHEN bal < left_ + 60000;
      amt := left_; alloc := '[]';
      FOR o IN SELECT * FROM public.fin_open_items('supplier', r.id, 'EGP') x WHERE x.supplier_outstanding > 0 ORDER BY x.first_date LOOP
        EXIT WHEN left_ <= 0;
        alloc := alloc || jsonb_build_array(jsonb_build_object('reservation', o.reservation_id, 'amount', least(left_, o.supplier_outstanding)));
        left_ := left_ - least(left_, o.supplier_outstanding);
      END LOOP;
      PERFORM public.fin_record_supplier_payment(gen_random_uuid(), r.id, (acc->>k)::uuid, (m->>'bank_transfer')::uuid, amt, t - (n * 5) % 21,
        'PAY-' || to_char(t, 'YYMM') || '-' || lpad(n::text, 3, '0'), r.name, 'دفعة من مستحقات الحجوزات', alloc);
    END LOOP;
  END LOOP;
END $$;

SET CONSTRAINTS ALL IMMEDIATE;
COMMIT;
