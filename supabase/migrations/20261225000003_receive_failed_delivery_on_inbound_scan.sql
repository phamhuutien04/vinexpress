ALTER FUNCTION public.nhan_vien_kho_nhap_kien(text)
  RENAME TO nhan_vien_kho_nhap_kien_chieu_giao;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_nhap_kien_chieu_giao(text)
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.nhan_vien_kho_nhap_kien(p_ma text)
RETURNS varchar LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_trang_thai public.don_hang.trang_thai%TYPE;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.nhan_vien n
    WHERE n.auth_user_id = auth.uid() AND n.vai_tro = 'NHAN_VIEN_KHO'
      AND n.trang_thai_duyet = 'DA_DUYET' AND n.trang_thai = 'HOAT_DONG'
      AND n.kho_hang_id IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Nhân viên chưa được gán kho';
  END IF;

  SELECT d.trang_thai INTO v_trang_thai FROM public.don_hang d
  WHERE d.ma_qr::text = btrim(p_ma) OR upper(d.ma_van_don) = upper(btrim(p_ma))
  FOR UPDATE;

  IF v_trang_thai = 'GIAO_HANG_THAT_BAI' THEN
    RETURN public.nhan_vien_kho_xac_nhan_kien_hoan(p_ma);
  END IF;

  RETURN public.nhan_vien_kho_nhap_kien_chieu_giao(p_ma);
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_nhap_kien(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_nhap_kien(text) TO authenticated;
NOTIFY pgrst, 'reload schema';
