-- Choose the operation from the parcel's trip record, not from client input.
CREATE OR REPLACE FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(
  p_chuyen_xe_id BIGINT, p_ma TEXT
) RETURNS VARCHAR LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_kho_id BIGINT;
  v_don_id BIGINT;
  v_is_intermediate BOOLEAN;
BEGIN
  SELECT nv.kho_hang_id INTO v_kho_id FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid() AND nv.vai_tro = 'NHAN_VIEN_KHO'
    AND nv.trang_thai_duyet = 'DA_DUYET' AND nv.trang_thai = 'HOAT_DONG';
  IF v_kho_id IS NULL THEN RAISE EXCEPTION 'Nhân viên chưa được gán kho'; END IF;
  PERFORM 1 FROM public.chuyen_xe cx WHERE cx.id = p_chuyen_xe_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy chuyến xe'; END IF;
  SELECT dh.id INTO v_don_id FROM public.don_hang dh
  WHERE dh.ma_qr::TEXT = BTRIM(p_ma) OR UPPER(dh.ma_van_don) = UPPER(BTRIM(p_ma))
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy kiện hàng'; END IF;
  IF EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe ct
    WHERE ct.chuyen_xe_id = p_chuyen_xe_id AND ct.don_hang_id = v_don_id) THEN
    -- Never silently re-load a parcel just unloaded from the same trip.
    RETURN public.nhan_vien_kho_quet_kien_chuyen(p_chuyen_xe_id, p_ma, 'NHAP_KHO');
  END IF;
  SELECT EXISTS (SELECT 1 FROM public.chuyen_xe_chang c
    WHERE c.chuyen_xe_id = p_chuyen_xe_id AND c.kho_den_id = v_kho_id
      AND c.trang_thai = 'DA_DEN') INTO v_is_intermediate;
  IF v_is_intermediate THEN
    RETURN public.nhan_vien_kho_quet_kien_chang_tiep(p_chuyen_xe_id, p_ma);
  END IF;
  RETURN public.nhan_vien_kho_quet_kien_chuyen(p_chuyen_xe_id, p_ma, 'XEP_LEN_XE');
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(BIGINT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(BIGINT, TEXT) TO authenticated;
NOTIFY pgrst, 'reload schema';
