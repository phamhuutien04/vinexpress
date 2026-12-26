CREATE FUNCTION public.quan_ly_kho_theo_doi_hoan(p_kho_id bigint)
RETURNS SETOF jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT public.quan_ly_kho_duoc_quan_ly(p_kho_id) THEN
    RAISE EXCEPTION 'Kho không thuộc phạm vi quản lý';
  END IF;
  RETURN QUERY
  SELECT jsonb_build_object('id', d.id, 'tinh_trang_hoan',
    CASE
      WHEN d.trang_thai = 'HOAN_HANG' THEN 'DA_HOAN'
      WHEN EXISTS (SELECT 1 FROM public.giao_hoan_nguoi_gui g
        WHERE g.don_hang_id = d.id AND g.tra_luc IS NULL)
        OR EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe t
          WHERE t.don_hang_id = d.id AND t.la_kien_hoan
            AND t.trang_thai IN ('DA_XEP_HANG','DANG_VAN_CHUYEN'))
        THEN 'DANG_HOAN'
      ELSE 'CHO_HOAN'
    END)
  FROM public.don_hang d
  WHERE d.trang_thai IN ('GIAO_HANG_THAT_BAI','HOAN_HANG')
    AND (d.kho_gui_id=p_kho_id OR d.kho_dich_id=p_kho_id OR d.kho_hien_tai_id=p_kho_id)
  ORDER BY d.ngay_cap_nhat DESC LIMIT 300;
END;
$$;
REVOKE ALL ON FUNCTION public.quan_ly_kho_theo_doi_hoan(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.quan_ly_kho_theo_doi_hoan(bigint) TO authenticated;
NOTIFY pgrst, 'reload schema';
