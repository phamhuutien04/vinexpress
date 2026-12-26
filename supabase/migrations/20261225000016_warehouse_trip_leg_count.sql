-- Also support databases that already applied migration 000015.
-- Do not trust a next-leg flag alone for a one-leg trip.
DO $migration$
DECLARE
  v_definition text;
  v_new text;
BEGIN
  v_definition := pg_get_functiondef(
    'public.nhan_vien_kho_tim_chuyen_theo_xe(text)'::regprocedure);
  IF strpos(v_definition, '''tong_so_chang''') > 0 THEN RETURN; END IF;
  v_new := replace(v_definition,
    $old$t.item || jsonb_build_object('co_chang_tiep_theo', EXISTS ($old$,
    $new$t.item || jsonb_build_object(
      'tong_so_chang', (SELECT count(*) FROM public.chuyen_xe_chang c
        WHERE c.chuyen_xe_id=(t.item->>'id')::bigint),
      'co_chang_tiep_theo', EXISTS ($new$);
  IF v_new=v_definition THEN
    RAISE EXCEPTION 'Cần chạy migration 20261225000015 trước khi bổ sung số chặng';
  END IF;
  EXECUTE v_new;
END;
$migration$;
NOTIFY pgrst,'reload schema';
