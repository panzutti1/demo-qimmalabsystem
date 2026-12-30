-- «إشعار خصم»: the supplier's legal name typed on the notice, beside his tax number (owner 2026-12-30: «أضيف الاسم القانوني بتاعه …
-- اسم تاني يظهر في الإشعار غير اسمه العادي»). Saved in parties.legal_name, which new notices and نموذج 41 already read; his everyday
-- name stays as it is everywhere else. His valid notices issued before take the name too (same number, amounts and dates); void ones
-- keep what was printed. Anyone who may see the notice fills an EMPTY legal name; changing one is for contracts / finance / the GM.
CREATE OR REPLACE FUNCTION ops_private.wht_supplier_legal_name_save(_party uuid, _name text) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE p public.parties; nm text := btrim(regexp_replace(coalesce(_name, ''), '\s+', ' ', 'g')); old text; saved boolean := false; nos jsonb;
BEGIN
  IF NOT ops_private.wht_can_see() THEN RAISE EXCEPTION 'ليس لديك صلاحية' USING ERRCODE = '42501'; END IF;
  IF length(nm) < 3 OR length(nm) > 200 THEN RAISE EXCEPTION 'اكتب الاسم القانوني للمورد صح' USING ERRCODE = '23514'; END IF;
  SELECT * INTO p FROM public.parties WHERE id = _party AND is_supplier FOR UPDATE;
  IF p.id IS NULL THEN RAISE EXCEPTION 'المورد غير موجود' USING ERRCODE = '23503'; END IF;
  old := btrim(coalesce(p.legal_name, ''));
  IF old <> '' AND old <> nm AND NOT (public.access_can('suppliers.edit') OR public.access_can('supplier_payments.create')) THEN
    RAISE EXCEPTION 'المورد ده متسجل له اسم قانوني «%» — تغييره للتعاقدات أو الحسابات أو المدير العام', old USING ERRCODE = '42501';
  END IF;
  IF old <> nm THEN
    UPDATE public.parties SET legal_name = nm WHERE id = _party;
    saved := true;
  END IF;
  SELECT coalesce(jsonb_object_agg(n.no, n.supplier_name), '{}') INTO nos
    FROM public.wht_notices n WHERE n.party_id = _party AND n.status = 'final' AND n.supplier_name <> nm;
  UPDATE public.wht_notices SET supplier_name = nm WHERE party_id = _party AND status = 'final' AND supplier_name <> nm;
  IF saved OR nos <> '{}' THEN
    INSERT INTO public.audit_log(actor_id, action, entity, entity_id, details)
    VALUES (auth.uid(), 'wht_supplier_legal_name', 'parties', _party,
            jsonb_build_object('name', p.name, 'before', old, 'after', nm, 'notices', nos));
  END IF;
  RETURN jsonb_build_object('legal_name', nm, 'saved_on_supplier', saved, 'notices', (SELECT count(*) FROM jsonb_object_keys(nos)));
END $$;

CREATE OR REPLACE FUNCTION public.wht_supplier_legal_name_save(_party uuid, _name text) RETURNS jsonb
LANGUAGE sql SECURITY INVOKER SET search_path TO 'public' AS $$ SELECT ops_private.wht_supplier_legal_name_save(_party, _name) $$;

REVOKE EXECUTE ON FUNCTION ops_private.wht_supplier_legal_name_save(uuid, text), public.wht_supplier_legal_name_save(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION ops_private.wht_supplier_legal_name_save(uuid, text), public.wht_supplier_legal_name_save(uuid, text) TO authenticated;
