-- A cancelled booking stayed for ever in «دفعات متأخرة» (GM desk, collection, customer page): its instalments of the new collection
-- schedule were still counted as unpaid although the customer owes nothing (R26-00108, R26-00148 — owner 2026-12-29).
-- When every service of the schedule is cancelled, what is left is never more than what he still owes. Read only: no money row,
-- schedule or receipt changes, and a live booking reads exactly as before.
CREATE OR REPLACE FUNCTION ops_private.collection_state(_anchor uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE r record; rid uuid; cur text; hp numeric; op numeric; b jsonb; target jsonb; targets jsonb; cap numeric; take numeric; got numeric; left_ numeric; frontier numeric; usedh jsonb:='{}'; usedo jsonb:='{}'; outj jsonb:='[]'; nxt jsonb; total numeric:=0; paid numeric:=0; late_n int:=0; late_a numeric:=0; rids uuid[]; dead boolean; room numeric; left_sum numeric:=0;
BEGIN
 SELECT array_agg(DISTINCT x) INTO rids FROM public.customer_installments i CROSS JOIN LATERAL unnest(i.reservation_ids) x WHERE i.anchor_id=_anchor AND i.replaced_at IS NULL;
 IF rids IS NULL THEN RETURN NULL; END IF;
 -- every service cancelled: the schedule is only worth what he still owes (nothing, or an unpaid cancellation fee)
 dead:=NOT EXISTS (SELECT 1 FROM public.reservations x WHERE x.id=ANY(rids) AND x.status<>'cancelled');
 room:=ops_private.inst_outstanding(rids);
 FOR r IN SELECT * FROM public.customer_installments WHERE anchor_id=_anchor AND replaced_at IS NULL ORDER BY due_date,seq LOOP
  got:=0; targets:='[]'; cur:=r.currency;
  IF r.way='hotel' THEN
   FOR target IN SELECT value FROM jsonb_array_elements(r.collection_targets) LOOP
    rid:=(target->>'reservation_id')::uuid; cap:=(target->>'amount')::numeric; b:=r.collection_baseline->rid::text;
    hp:=ops_private.collection_hotel_paid(rid,cur); frontier:=greatest(coalesce((usedh->>rid::text)::numeric,0),coalesce((b->>'hotel')::numeric,0));
    take:=least(cap,greatest(hp-frontier,0)); usedh:=usedh||jsonb_build_object(rid::text,frontier+take); got:=got+take;
    targets:=targets||jsonb_build_array(target||jsonb_build_object('paid',take,'left',cap-take,'supplier_name',(SELECT name FROM public.parties WHERE id=(target->>'supplier_id')::uuid)));
   END LOOP;
  ELSE
   FOREACH rid IN ARRAY r.reservation_ids LOOP
    b:=r.collection_baseline->rid::text; hp:=ops_private.collection_hotel_paid(rid,cur); op:=greatest(fin_private.cust_paid(rid,cur)-hp,0);
    frontier:=greatest(coalesce((usedo->>rid::text)::numeric,0),coalesce((b->>'other')::numeric,0)); take:=least(r.amount-got,greatest(op-frontier,0));
    usedo:=usedo||jsonb_build_object(rid::text,frontier+take); got:=got+take; EXIT WHEN got>=r.amount;
   END LOOP;
  END IF;
  got:=least(got,r.amount); left_:=r.amount-got; IF dead THEN left_:=least(left_,room); room:=room-left_; END IF; left_sum:=left_sum+left_; total:=total+r.amount; paid:=paid+got;
  IF left_>0.005 AND nxt IS NULL THEN nxt:=jsonb_build_object('date',r.due_date,'way',r.way,'left',left_); END IF;
  IF left_>0.005 AND r.due_date<ops_private.hb_today() THEN late_n:=late_n+1; late_a:=late_a+left_; END IF;
  outj:=outj||jsonb_build_array(jsonb_build_object('id',r.id,'seq',r.seq,'date',r.due_date,'amount',r.amount,'currency',cur,'way',r.way,'note',r.note,'paid',got,'left',left_,'targets',targets,'status',CASE WHEN left_<=0.005 AND got<r.amount-0.005 THEN 'due' WHEN left_<=0.005 THEN 'paid' WHEN r.due_date<ops_private.hb_today() THEN 'late' WHEN got>0 THEN 'partial' ELSE 'due' END));
 END LOOP;
 RETURN jsonb_build_object('anchor',_anchor,'currency',cur,'reservations',to_jsonb(rids),'total',total,'paid',paid,'left',left_sum,'owed',ops_private.inst_outstanding(rids),'items',outj,'next',nxt,'late_count',late_n,'late_amount',late_a,'collection_explicit',true);
END $$;
