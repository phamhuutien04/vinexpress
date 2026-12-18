-- VINEXPRESS - Fix lỗi Kho cấp 1 (kho tổng) quét nhập kiện hàng thuộc Kho cấp 2 bị báo
-- "Kiện hàng không thuộc tuyến của kho này".
-- Chạy an toàn trong Supabase SQL Editor, không xóa dữ liệu hiện có.

CREATE OR REPLACE FUNCTION public.nhan_vien_kho_nhap_kien(p_ma TEXT)
RETURNS VARCHAR
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_kho_tt_gui_id BIGINT;
  v_kho_tt_dich_id BIGINT;
  v_thuoc_tuyen BOOLEAN := FALSE;
  v_trang_thai_moi VARCHAR;
BEGIN
  SELECT nv.* INTO v_nv
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_KHO'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';
  IF NOT FOUND OR v_nv.kho_hang_id IS NULL THEN
    RAISE EXCEPTION 'Nhân viên chưa được gán kho';
  END IF;

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.ma_qr::TEXT = BTRIM(p_ma)
     OR UPPER(dh.ma_van_don) = UPPER(BTRIM(p_ma))
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy kiện hàng';
  END IF;

  -- Xác định kho trung tâm (cấp 1) của kho gửi và kho đích
  SELECT COALESCE(v_don.kho_trung_tam_gui_id, kh.kho_trung_tam_id)
  INTO v_kho_tt_gui_id
  FROM public.kho_hang kh
  WHERE kh.id = v_don.kho_gui_id;

  SELECT COALESCE(v_don.kho_trung_tam_dich_id, kh.kho_trung_tam_id)
  INTO v_kho_tt_dich_id
  FROM public.kho_hang kh
  WHERE kh.id = v_don.kho_dich_id;

  v_thuoc_tuyen :=
    v_nv.kho_hang_id IN (
      v_don.kho_gui_id,
      v_don.kho_dich_id,
      COALESCE(v_don.kho_trung_tam_gui_id, v_kho_tt_gui_id),
      COALESCE(v_don.kho_trung_tam_dich_id, v_kho_tt_dich_id)
    )
    OR EXISTS (
      SELECT 1
      FROM public.chi_tiet_chuyen_xe ct
      JOIN public.chuyen_xe_chang c ON c.chuyen_xe_id = ct.chuyen_xe_id
      WHERE ct.don_hang_id = v_don.id
        AND (c.kho_den_id = v_nv.kho_hang_id OR c.kho_di_id = v_nv.kho_hang_id)
    );

  IF NOT v_thuoc_tuyen THEN
    RAISE EXCEPTION 'Kiện hàng không thuộc tuyến của kho này';
  END IF;

  IF v_don.kho_hien_tai_id = v_nv.kho_hang_id
     AND v_don.trang_thai IN ('DEN_KHO_TRUNG_CHUYEN', 'DEN_KHO_DICH') THEN
    RAISE EXCEPTION 'Kiện hàng đã được quét nhập tại kho này';
  END IF;

  IF v_don.trang_thai NOT IN ('DA_LAY_HANG', 'DANG_VAN_CHUYEN', 'DEN_KHO_TRUNG_CHUYEN') THEN
    RAISE EXCEPTION 'Trạng thái kiện hàng không cho phép nhập kho';
  END IF;

  v_trang_thai_moi := CASE
    WHEN v_don.kho_dich_id = v_nv.kho_hang_id THEN 'DEN_KHO_DICH'
    ELSE 'DEN_KHO_TRUNG_CHUYEN'
  END;

  UPDATE public.don_hang SET
    kho_hien_tai_id = v_nv.kho_hang_id,
    nhan_vien_hien_tai_id = v_nv.id,
    trang_thai = v_trang_thai_moi,
    ngay_cap_nhat = NOW()
  WHERE id = v_don.id;

  INSERT INTO public.nhat_ky_don_hang (
    nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
    trang_thai_cu, trang_thai_moi, kho_id, ghi_chu
  ) VALUES (
    v_nv.id, v_don.id, v_don.khach_hang_id,
    'Nhân viên kho đã quét nhập kiện',
    v_don.trang_thai, v_trang_thai_moi, v_nv.kho_hang_id,
    'Kiện được tiếp nhận vào kho'
  );

  RETURN 'DA_NHAP_KHO';
END;
$$;

NOTIFY pgrst, 'reload schema';
