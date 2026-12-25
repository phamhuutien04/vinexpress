-- Validate loading at an intermediate stop before using the existing scanner.
CREATE OR REPLACE FUNCTION public.nhan_vien_kho_quet_kien_chang_tiep(
  p_chuyen_xe_id BIGINT, p_ma TEXT
) RETURNS VARCHAR
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE
  v_kho_id BIGINT;
  v_trang_thai TEXT;
  v_chang public.chuyen_xe_chang%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
BEGIN
  SELECT nv.kho_hang_id INTO v_kho_id FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid() AND nv.vai_tro = 'NHAN_VIEN_KHO'
    AND nv.trang_thai_duyet = 'DA_DUYET' AND nv.trang_thai = 'HOAT_DONG';
  IF v_kho_id IS NULL THEN RAISE EXCEPTION 'Nhân viên chưa được gán kho'; END IF;

  SELECT cx.trang_thai INTO v_trang_thai FROM public.chuyen_xe cx
  WHERE cx.id = p_chuyen_xe_id FOR UPDATE;
  IF v_trang_thai IS NULL OR v_trang_thai NOT IN ('DA_DEN', 'DANG_XEP_HANG') THEN
    RAISE EXCEPTION 'Xe chưa xác nhận đến kho hoặc không thể xếp hàng';
  END IF;
  SELECT c.* INTO v_chang FROM public.chuyen_xe_chang c
  WHERE c.chuyen_xe_id = p_chuyen_xe_id AND c.kho_di_id = v_kho_id
    AND c.trang_thai = 'CHO_KHOI_HANH'
    AND EXISTS (SELECT 1 FROM public.chuyen_xe_chang t
      WHERE t.chuyen_xe_id = c.chuyen_xe_id AND t.kho_den_id = v_kho_id
        AND t.thu_tu_chuyen < c.thu_tu_chuyen AND t.trang_thai = 'DA_DEN')
    AND NOT EXISTS (SELECT 1 FROM public.chuyen_xe_chang t
      WHERE t.chuyen_xe_id = c.chuyen_xe_id AND t.thu_tu_chuyen < c.thu_tu_chuyen
        AND t.trang_thai <> 'DA_DEN')
  ORDER BY c.thu_tu_chuyen LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không có chặng tiếp theo xuất phát từ kho này'; END IF;
  IF EXISTS (SELECT 1 FROM public.niem_phong_xe np
    WHERE np.chuyen_xe_id = p_chuyen_xe_id AND np.trang_thai = 'DA_NIEM_PHONG') THEN
    RAISE EXCEPTION 'Hãy mở niêm phong trước khi xếp thêm kiện';
  END IF;
  IF EXISTS (SELECT 1 FROM public.chuyen_xe_chang t
    JOIN public.chi_tiet_chuyen_xe ct ON ct.chuyen_xe_id = t.chuyen_xe_id AND ct.chuyen_xe_chang_id = t.id
    WHERE t.chuyen_xe_id = p_chuyen_xe_id AND t.kho_den_id = v_kho_id
      AND t.thu_tu_chuyen < v_chang.thu_tu_chuyen
      AND NOT EXISTS (SELECT 1 FROM public.quet_nhap_kho_chang q
        WHERE q.chuyen_xe_chang_id = t.id AND q.don_hang_id = ct.don_hang_id)) THEN
    RAISE EXCEPTION 'Hãy quét dỡ đủ kiện đến kho trước khi xếp thêm';
  END IF;
  SELECT dh.* INTO v_don FROM public.don_hang dh
  WHERE dh.ma_qr::TEXT = BTRIM(p_ma) OR UPPER(dh.ma_van_don) = UPPER(BTRIM(p_ma))
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy kiện hàng'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.chuyen_xe_chang c
    LEFT JOIN public.kho_hang kd ON kd.id = v_don.kho_dich_id
    WHERE c.chuyen_xe_id = p_chuyen_xe_id AND c.thu_tu_chuyen >= v_chang.thu_tu_chuyen
      AND c.trang_thai = 'CHO_KHOI_HANH'
      AND (c.kho_den_id = v_don.kho_dich_id OR c.kho_den_id = v_don.kho_trung_tam_dich_id
        OR (kd.cap_kho = 2 AND kd.kho_trung_tam_id = c.kho_den_id))) THEN
    RAISE EXCEPTION 'Kho đích của kiện không nằm trên các chặng tiếp theo';
  END IF;
  RETURN public.nhan_vien_kho_quet_kien_chuyen(p_chuyen_xe_id, p_ma, 'XEP_LEN_XE');
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_quet_kien_chang_tiep(BIGINT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_quet_kien_chang_tiep(BIGINT, TEXT) TO authenticated;
NOTIFY pgrst, 'reload schema';
