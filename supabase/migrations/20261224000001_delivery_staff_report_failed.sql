-- Lưu minh chứng do nhân viên cung cấp; không tự xác minh lịch sử cuộc gọi điện thoại.
CREATE OR REPLACE FUNCTION public.nhan_vien_giao_hang_bao_that_bai(
  p_don_hang_id BIGINT, p_minh_chung TEXT, p_vi_do DOUBLE PRECISION, p_kinh_do DOUBLE PRECISION
) RETURNS VARCHAR LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_met DOUBLE PRECISION;
BEGIN
  SELECT nv.* INTO v_nv FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid() AND nv.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET' AND nv.trang_thai = 'HOAT_DONG';
  IF NOT FOUND OR v_nv.kho_hang_id IS NULL THEN RAISE EXCEPTION 'Nhân viên giao hàng chưa được gán kho'; END IF;
  SELECT dh.* INTO v_don FROM public.don_hang dh WHERE dh.id = p_don_hang_id FOR UPDATE;
  IF NOT FOUND OR v_don.nhan_vien_giao_hang_id IS DISTINCT FROM v_nv.id OR v_don.trang_thai <> 'DANG_GIAO_HANG' THEN
    RAISE EXCEPTION 'Đơn không thuộc nhân viên hoặc không ở trạng thái đang giao';
  END IF;
  IF NULLIF(BTRIM(p_minh_chung), '') IS NULL THEN RAISE EXCEPTION 'Cần ảnh lịch sử cuộc gọi'; END IF;
  IF p_vi_do IS NULL OR p_kinh_do IS NULL OR v_don.nguoi_nhan_vi_do IS NULL OR v_don.nguoi_nhan_kinh_do IS NULL THEN
    RAISE EXCEPTION 'Thiếu tọa độ xác nhận giao thất bại';
  END IF;
  v_met := 6371000 * 2 * ASIN(LEAST(1, SQRT(
    POWER(SIN(RADIANS(v_don.nguoi_nhan_vi_do - p_vi_do) / 2), 2) +
    COS(RADIANS(p_vi_do)) * COS(RADIANS(v_don.nguoi_nhan_vi_do)) *
    POWER(SIN(RADIANS(v_don.nguoi_nhan_kinh_do - p_kinh_do) / 2), 2))));
  IF v_met > 500 THEN RAISE EXCEPTION 'Bạn cần đến trong phạm vi 500 m của người nhận'; END IF;
  UPDATE public.don_hang SET trang_thai = 'GIAO_HANG_THAT_BAI', ngay_cap_nhat = NOW()
    WHERE id = v_don.id;
  INSERT INTO public.nhat_ky_don_hang(nhan_vien_id, don_hang_id, khach_hang_id,
    hanh_dong, trang_thai_cu, trang_thai_moi, minh_chung, kho_id, ghi_chu, vi_do, kinh_do, thoi_gian)
  VALUES (v_nv.id, v_don.id, v_don.khach_hang_id,
    'Nhân viên giao hàng báo không liên lạc được', v_don.trang_thai, 'GIAO_HANG_THAT_BAI',
    BTRIM(p_minh_chung), v_nv.kho_hang_id,
    'Nhân viên xác nhận đã gọi ba lần trong 15 phút; ảnh lịch sử cuộc gọi cần kiểm tra. Chờ bàn giao kiện về kho.',
    p_vi_do, p_kinh_do, NOW());
  RETURN 'GIAO_HANG_THAT_BAI';
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_bao_that_bai(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hang_bao_that_bai(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) TO authenticated;
NOTIFY pgrst, 'reload schema';
