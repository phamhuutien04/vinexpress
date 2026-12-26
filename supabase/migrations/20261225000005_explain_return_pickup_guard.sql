-- Keep failed deliveries out of the outbound handoff and COD flow.
ALTER FUNCTION public.nhan_vien_giao_hang_quet_kien(text)
  RENAME TO nhan_vien_giao_hang_quet_kien_chieu_giao;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_quet_kien_chieu_giao(text)
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.nhan_vien_giao_hang_quet_kien(p_ma text)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_status public.don_hang.trang_thai%TYPE;
  v_warehouse bigint;
  v_staff_warehouse bigint;
BEGIN
  SELECT n.kho_hang_id INTO v_staff_warehouse FROM public.nhan_vien n
  WHERE n.auth_user_id = auth.uid() AND n.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND n.trang_thai_duyet = 'DA_DUYET' AND n.trang_thai = 'HOAT_DONG';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tài khoản không phải nhân viên giao hàng đang hoạt động';
  END IF;
  SELECT d.trang_thai, d.kho_hien_tai_id INTO v_status, v_warehouse
  FROM public.don_hang d
  WHERE d.ma_qr::text = btrim(p_ma) OR upper(d.ma_van_don) = upper(btrim(p_ma))
  FOR UPDATE;
  IF v_status = 'GIAO_HANG_THAT_BAI' THEN
    IF v_staff_warehouse IS NULL OR v_warehouse IS DISTINCT FROM v_staff_warehouse THEN
      RAISE EXCEPTION 'Kiện hoàn chưa có tại kho bạn phụ trách';
    END IF;
    RAISE EXCEPTION 'Đây là kiện hoàn về người gửi, không thể nhận bằng luồng giao thường';
  END IF;
  RETURN public.nhan_vien_giao_hang_quet_kien_chieu_giao(p_ma);
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_quet_kien(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hang_quet_kien(text) TO authenticated;
NOTIFY pgrst, 'reload schema';
