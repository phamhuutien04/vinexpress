-- Apply after 000015. A planned empty return leg is not onward cargo.
CREATE OR REPLACE FUNCTION public.nhan_vien_kho_tim_chuyen_theo_xe(p_tu_khoa text)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_kho_id bigint;
  v_result jsonb;
  v_trips jsonb;
BEGIN
  SELECT n.kho_hang_id INTO v_kho_id FROM public.nhan_vien n
  WHERE n.auth_user_id=auth.uid() AND n.vai_tro='NHAN_VIEN_KHO'
    AND n.trang_thai_duyet='DA_DUYET' AND n.trang_thai='HOAT_DONG';
  IF v_kho_id IS NULL THEN RAISE EXCEPTION 'Nhân viên chưa được gán kho'; END IF;
  v_result := public.nhan_vien_kho_tim_chuyen_theo_xe_co_so(p_tu_khoa);
  IF jsonb_typeof(v_result->'chuyen_xe') IS DISTINCT FROM 'array' THEN RETURN v_result; END IF;
  SELECT coalesce(jsonb_agg(
    t.item || jsonb_build_object(
      'tong_so_chang', (SELECT count(*) FROM public.chuyen_xe_chang c
        WHERE c.chuyen_xe_id=(t.item->>'id')::bigint),
      'thu_tu_chang_cuoi', (SELECT max(c.thu_tu_chuyen) FROM public.chuyen_xe_chang c
        WHERE c.chuyen_xe_id=(t.item->>'id')::bigint),
      'so_kien_di_tiep', (SELECT count(*)
        FROM public.chi_tiet_chuyen_xe ct
        JOIN public.chuyen_xe_chang unload_leg ON unload_leg.id=ct.chuyen_xe_chang_id
          AND unload_leg.chuyen_xe_id=ct.chuyen_xe_id
        WHERE ct.chuyen_xe_id=(t.item->>'id')::bigint
          AND ct.trang_thai IN ('DA_XEP_HANG','DANG_VAN_CHUYEN')
          AND NOT coalesce(ct.da_quet_nhap_kho,false)
          AND unload_leg.thu_tu_chuyen>(t.item->>'thu_tu_chuyen')::integer),
      'co_chang_tiep_theo', EXISTS (
        SELECT 1 FROM public.chuyen_xe_chang next_leg
        JOIN public.chuyen_xe cx ON cx.id=next_leg.chuyen_xe_id
        WHERE next_leg.chuyen_xe_id=(t.item->>'id')::bigint
          AND next_leg.kho_di_id=v_kho_id AND next_leg.trang_thai='CHO_KHOI_HANH'
          AND next_leg.thu_tu_chuyen>(t.item->>'thu_tu_chuyen')::integer
          AND cx.trang_thai IN ('CHO_KHOI_HANH','DANG_XEP_HANG','DA_DEN')
          AND NOT EXISTS (SELECT 1 FROM public.chuyen_xe_chang prev
            WHERE prev.chuyen_xe_id=next_leg.chuyen_xe_id
              AND prev.thu_tu_chuyen<next_leg.thu_tu_chuyen
              AND prev.trang_thai IS DISTINCT FROM 'DA_DEN')
      )
    ) ORDER BY t.ordinality), '[]'::jsonb)
  INTO v_trips
  FROM jsonb_array_elements(v_result->'chuyen_xe') WITH ORDINALITY t(item, ordinality);
  RETURN jsonb_set(v_result,'{chuyen_xe}',v_trips);
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_tim_chuyen_theo_xe(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_tim_chuyen_theo_xe(text) TO authenticated;
NOTIFY pgrst,'reload schema';
