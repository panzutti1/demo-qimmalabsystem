-- «ستيلا سى كلوب» was registered twice (owner 2026-12-29: move the booking of the duplicate to the original «كأنه هناك من الأول»,
-- then cancel the empty duplicate).
--   keep: party HTL-0102 / hotel H-0081      duplicate: party HTL-0235 / hotel H-0215 (typed as a new outside hotel on 2026-12-27)
-- Only WHO the rows belong to changes: no amount, date, account, reference or status of any money row is touched. A reversal would leave
-- its own documents on the duplicate, so it could never be emptied; the guards are lifted for these exact rows, in this transaction only.
-- Before / after of every document is in audit_log (md_audit), and the ledger lines are listed in the «party_merge» line.
-- Owner, same day: «كأنه فعلا اتعمل من الأول عنده حتى مستندات مالية وإشعار وكله» → the name written inside this booking's documents,
-- entries, transfer request, tax notice (same number) and voucher (same number and link) becomes the original's too. What was written
-- before is kept in the «party_merge» audit line («was»). Nothing is deleted. On a database without the duplicate this does nothing.
DO $merge$
DECLARE
  keep  constant uuid := '573c1052-3830-40d5-915e-31d684c474b8';
  dup   constant uuid := '069b763e-f306-4481-accd-99a2a4838a0f';
  hkeep constant uuid := '1d933ddb-4785-4f6b-abc7-02359d7b49ef';
  hdup  constant uuid := '3998cbc7-1a7a-4015-ae52-2def02232b69';
  res   constant uuid := '71eb65c2-20a9-416b-8bdf-34f8ae2c9f5f';  -- R26-00162
  why   constant text := 'مورد مكرر — اتنقل حجزه وحركاته لـ «ستيلا سى كلوب» HTL-0102 بطلب المدير العام';
  h public.accommodations; lines jsonb; docs jsonb; before_net numeric; after_net numeric; n int; left_over text[];
  old_name constant text := 'استيلا سي كلوب'; was jsonb;
  doc_ids uuid[] := ARRAY['5972670d-8b3e-41fe-8304-afbdfe2eefe2', '257a11ed-31e4-4dd1-a6b7-9b0969edc2ac',  -- PY26-00068, PY26-00069
                          '734cfc0b-4864-467e-acab-ae84ab3993e6']::uuid[];                                   -- OI26-00011 (the tax pair)
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.parties WHERE id = dup) THEN RETURN; END IF;
  PERFORM set_config('lock_timeout', '5s', true);
  PERFORM 1 FROM public.parties WHERE id IN (keep, dup) ORDER BY id FOR UPDATE;
  IF NOT EXISTS (SELECT 1 FROM public.parties WHERE id = keep AND code = 'HTL-0102' AND status = 'active')
     OR NOT EXISTS (SELECT 1 FROM public.parties WHERE id = dup AND code = 'HTL-0235' AND status = 'active') THEN
    RAISE EXCEPTION 'merge: the two suppliers are not as reviewed';
  END IF;
  SELECT * INTO STRICT h FROM public.accommodations WHERE id = hkeep AND supplier_party_id = keep;

  ALTER TABLE public.fin_documents   DISABLE TRIGGER fin_guard;
  ALTER TABLE public.fin_allocations DISABLE TRIGGER fin_guard;
  ALTER TABLE public.ledger_lines    DISABLE TRIGGER ledger_lines_immutable;
  ALTER TABLE public.ledger_entries  DISABLE TRIGGER ledger_entries_immutable;

  -- anything new on the duplicate since the review stops the move
  IF (SELECT count(*) FROM public.reservation_extras WHERE supplier_party_id = dup) <> 1
     OR (SELECT count(*) FROM public.reservation_extras WHERE supplier_party_id = dup AND reservation_id = res) <> 1
     OR (SELECT count(*) FROM public.fin_documents WHERE party_id = dup) <> 2
     OR (SELECT count(*) FROM public.fin_allocations WHERE supplier_party_id = dup) <> 2
     OR (SELECT count(*) FROM public.ledger_lines WHERE party_id = dup) <> 3
     OR (SELECT count(*) FROM public.transfer_requests WHERE party_id = dup) <> 1 THEN
    RAISE EXCEPTION 'merge: the duplicate has new movements since the review';
  END IF;
  SELECT sum(credit - debit) INTO before_net FROM public.ledger_lines WHERE party_id IN (keep, dup);
  SELECT jsonb_agg(id ORDER BY id) INTO lines FROM public.ledger_lines WHERE party_id = dup;
  SELECT jsonb_agg(ref ORDER BY ref) INTO docs FROM public.fin_documents WHERE party_id = dup;

  SELECT jsonb_build_object(
    'entries', (SELECT jsonb_object_agg(ref, memo) FROM public.ledger_entries WHERE document_id = ANY (doc_ids)),
    'notice',  (SELECT jsonb_object_agg(no, supplier_name) FROM public.wht_notices WHERE party_id = dup),
    'event',   (SELECT jsonb_agg(details) FROM public.reservation_events WHERE reservation_id = res AND details->>'description' LIKE '%' || old_name || '%'),
    'vouchers', (SELECT jsonb_object_agg(number || '/' || version, data) FROM public.vouchers WHERE reservation_id = res)) INTO was;

  UPDATE public.reservation_extras
     SET supplier_party_id = keep,
         description = 'فندق ' || h.name || ' — العين السخنة',
         details = details || jsonb_build_object('hotel_id', h.id, 'hotel_name', h.name, 'city', 'العين السخنة', 'address', h.address)
   WHERE supplier_party_id = dup;
  UPDATE public.reservation_payment_plans SET collection_supplier_id = keep WHERE collection_supplier_id = dup;
  UPDATE public.transfer_requests
     SET party_id = keep, payee_name = replace(payee_name, old_name, h.name),
         description = replace(replace(description, old_name || ' — السخنه', h.name || ' — العين السخنة'), old_name, h.name)
   WHERE party_id = dup;
  UPDATE public.fin_documents     SET party_id = keep WHERE party_id = dup;
  UPDATE public.fin_documents
     SET counterparty_name = replace(counterparty_name, old_name, h.name), notes = replace(notes, old_name, h.name),
         reason = replace(replace(reason, old_name || ' — السخنه', h.name || ' — العين السخنة'), old_name, h.name)
   WHERE id = ANY (doc_ids);
  UPDATE public.ledger_entries SET memo = replace(memo, old_name, h.name) WHERE document_id = ANY (doc_ids);
  UPDATE public.fin_allocations   SET supplier_party_id = keep WHERE supplier_party_id = dup;
  UPDATE public.ledger_lines      SET party_id = keep WHERE party_id = dup;
  UPDATE public.wht_entries       SET party_id = keep WHERE party_id = dup;
  UPDATE public.wht_notices       SET party_id = keep, supplier_name = h.name WHERE party_id = dup;
  UPDATE public.party_contacts    SET party_id = keep WHERE party_id = dup;

  ALTER TABLE public.fin_documents   ENABLE TRIGGER fin_guard;
  ALTER TABLE public.fin_allocations ENABLE TRIGGER fin_guard;
  ALTER TABLE public.ledger_lines    ENABLE TRIGGER ledger_lines_immutable;
  ALTER TABLE public.ledger_entries  ENABLE TRIGGER ledger_entries_immutable;

  UPDATE public.reservation_events
     SET details = replace(details::text, old_name || ' — السخنه', h.name || ' — العين السخنة')::jsonb
   WHERE reservation_id = res AND details->>'description' LIKE '%' || old_name || '%';
  -- the voucher is read again from the booking: same number, version and link
  UPDATE public.vouchers v SET data = d.j, data_hash = md5(d.j::text)
    FROM (SELECT ops_private.voucher_data(res) AS j) d
   WHERE v.reservation_id = res AND v.is_current AND v.status <> 'cancelled';

  UPDATE public.accommodations
     SET status = 'archived', supplier_party_id = NULL, notes = left('مكرر من H-0081 «ستيلا سى كلوب» — ' || notes, 2000)
   WHERE id = hdup;
  GET DIAGNOSTICS n = ROW_COUNT;
  IF n <> 1 THEN RAISE EXCEPTION 'merge: duplicate hotel not found'; END IF;

  SELECT sum(credit - debit) INTO after_net FROM public.ledger_lines WHERE party_id = keep;
  IF after_net IS DISTINCT FROM before_net THEN RAISE EXCEPTION 'merge: balance changed % -> %', before_net, after_net; END IF;
  left_over := ops_private.party_archive_blockers(dup);
  IF cardinality(left_over) > 0 THEN RAISE EXCEPTION 'merge: duplicate is not empty: %', array_to_string(left_over, ' · '); END IF;

  UPDATE public.parties SET status = 'archived', archived_at = now(), archive_reason = why WHERE id = dup;
  INSERT INTO public.audit_log(actor_id, action, entity, entity_id, details)
  VALUES (NULL, 'party_merge', 'parties', keep, jsonb_build_object('from', dup, 'from_code', 'HTL-0235', 'to_code', 'HTL-0102',
          'booking', 'R26-00162', 'documents', docs, 'ledger_lines', lines, 'was', was, 'reason', why)),
         (NULL, 'party_archive', 'parties', dup, jsonb_build_object('name', 'استيلا سي كلوب', 'reason', why));
END $merge$;
