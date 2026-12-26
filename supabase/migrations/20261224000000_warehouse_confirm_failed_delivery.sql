-- Xác nhận kiện giao thất bại đã được bàn giao về đúng kho.
CREATE OR REPLACE FUNCTION public.nhan_vien_kho_xac_nhan_kien_hoan(p_ma TEXT)
RETURNS VARCHAR LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_kho_giao BIGINT;
BEGIN
  SELECT nv.* INTO v_nv FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid() AND nv.vai_tro = 'NHAN_VIEN_KHO'
    AND nv.trang_thai_duyet = 'DA_DUYET' AND nv.trang_thai = 'HOAT_DONG';
  IF NOT FOUND OR v_nv.kho_hang_id IS NULL THEN RAISE EXCEPTION 'Nhân viên chưa được gán kho'; END IF;
  SELECT dh.* INTO v_don FROM public.don_hang dh
  WHERE dh.ma_qr::TEXT = BTRIM(p_ma) OR UPPER(dh.ma_van_don) = UPPER(BTRIM(p_ma))
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy kiện hàng'; END IF;
  IF v_don.trang_thai <> 'GIAO_HANG_THAT_BAI' THEN
    RAISE EXCEPTION 'Kiện không ở trạng thái giao thất bại chờ bàn giao';
  END IF;
  SELECT nv.kho_hang_id INTO v_kho_giao FROM public.nhan_vien nv
  WHERE nv.id = v_don.nhan_vien_giao_hang_id AND nv.vai_tro = 'NHAN_VIEN_GIAO_HANG';
  IF v_kho_giao IS NULL OR v_kho_giao IS DISTINCT FROM v_nv.kho_hang_id THEN
    RAISE EXCEPTION 'Kiện không thuộc kho bàn giao của nhân viên giao hàng';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.nhat_ky_don_hang nk
    WHERE nk.don_hang_id = v_don.id AND nk.nhan_vien_id = v_don.nhan_vien_giao_hang_id
      AND nk.trang_thai_moi = 'GIAO_HANG_THAT_BAI'
      AND NULLIF(BTRIM(nk.minh_chung), '') IS NOT NULL) THEN
    RAISE EXCEPTION 'Chưa có minh chứng giao thất bại của nhân viên giao hàng';
  END IF;
  IF EXISTS (SELECT 1 FROM public.nhat_ky_don_hang nk
    WHERE nk.don_hang_id = v_don.id AND nk.hanh_dong = 'Nhân viên kho đã nhận kiện giao thất bại'
      AND nk.thoi_gian >= (SELECT MAX(nk2.thoi_gian) FROM public.nhat_ky_don_hang nk2
        WHERE nk2.don_hang_id = v_don.id AND nk2.trang_thai_moi = 'GIAO_HANG_THAT_BAI'
          AND nk2.nhan_vien_id = v_don.nhan_vien_giao_hang_id)) THEN
    RAISE EXCEPTION 'Kho đã xác nhận nhận lại kiện này';
  END IF;
  UPDATE public.don_hang SET kho_hien_tai_id = v_nv.kho_hang_id,
    nhan_vien_hien_tai_id = v_nv.id, ngay_cap_nhat = NOW() WHERE id = v_don.id;
  INSERT INTO public.nhat_ky_don_hang(nhan_vien_id, don_hang_id, khach_hang_id,
    hanh_dong, trang_thai_cu, trang_thai_moi, kho_id, ghi_chu)
  VALUES (v_nv.id, v_don.id, v_don.khach_hang_id, 'Nhân viên kho đã nhận kiện giao thất bại',
    v_don.trang_thai, v_don.trang_thai, v_nv.kho_hang_id, 'Đã quét xác nhận nhận lại kiện tại kho, chưa xác nhận hoàn cho người gửi');
  RETURN 'DA_NHAN_KHO';
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_xac_nhan_kien_hoan(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_xac_nhan_kien_hoan(TEXT) TO authenticated;
NOTIFY pgrst, 'reload schema';
