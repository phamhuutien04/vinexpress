-- VinExpress: hoàn hàng trực tiếp về người gửi cho nhân viên giao hàng chặng cuối.
-- Dùng trạng thái hiện có, không thay đổi cơ chế lương tháng hoặc đối soát COD.
BEGIN;

CREATE OR REPLACE FUNCTION public.nhan_vien_giao_hang_don_hoan()
RETURNS SETOF jsonb
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_nv_id BIGINT;
BEGIN
  SELECT nv.id INTO v_nv_id
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF v_nv_id IS NULL THEN
    RAISE EXCEPTION 'Tài khoản không phải nhân viên giao hàng đang hoạt động';
  END IF;

  RETURN QUERY
  SELECT jsonb_build_object(
    'id', dh.id,
    'ma_van_don', dh.ma_van_don,
    'ma_qr', dh.ma_qr,
    'loai_cong_viec', 'HOAN_HANG',
    'ten_khach', dh.nguoi_gui_ten,
    'so_dien_thoai', dh.nguoi_gui_sdt,
    'dia_chi', dh.nguoi_gui_dia_chi,
    'nguoi_gui_vi_do', dh.nguoi_gui_vi_do,
    'nguoi_gui_kinh_do', dh.nguoi_gui_kinh_do,
    'nguoi_nhan_vi_do', dh.nguoi_nhan_vi_do,
    'nguoi_nhan_kinh_do', dh.nguoi_nhan_kinh_do,
    'ten_kho', kh.ten_kho,
    'trang_thai', dh.trang_thai,
    'da_nhan', TRUE,
    'ngay_cap_nhat', dh.ngay_cap_nhat,
    'ngay_hoan_hang', CASE WHEN dh.trang_thai = 'HOAN_HANG' THEN nk.thoi_gian ELSE NULL END,
    'ly_do_hoan', ly_do.ghi_chu,
    'minh_chung', nk.minh_chung
  )
  FROM public.don_hang dh
  LEFT JOIN public.kho_hang kh ON kh.id = dh.kho_dich_id
  JOIN LATERAL (
    SELECT n.thoi_gian, n.minh_chung
    FROM public.nhat_ky_don_hang n
    WHERE n.don_hang_id = dh.id
      AND n.nhan_vien_id = v_nv_id
      AND n.trang_thai_moi = dh.trang_thai
    ORDER BY n.thoi_gian DESC
    LIMIT 1
  ) nk ON TRUE
  LEFT JOIN LATERAL (
    SELECT n.ghi_chu
    FROM public.nhat_ky_don_hang n
    WHERE n.don_hang_id = dh.id
      AND n.nhan_vien_id = v_nv_id
      AND n.trang_thai_moi = 'GIAO_HANG_THAT_BAI'
    ORDER BY n.thoi_gian DESC
    LIMIT 1
  ) ly_do ON TRUE
  WHERE (
    dh.trang_thai = 'GIAO_HANG_THAT_BAI'
    AND dh.nhan_vien_giao_hang_id = v_nv_id
    AND dh.nhan_vien_hien_tai_id = v_nv_id
  ) OR (dh.trang_thai = 'HOAN_HANG' AND dh.nhan_vien_giao_hang_id = v_nv_id)
  ORDER BY dh.ngay_cap_nhat DESC, dh.id DESC;
END;
$$;

-- Tọa độ điểm đến chỉ lấy từ vận đơn đã lưu, không nhận điểm đích từ ứng dụng.
CREATE OR REPLACE FUNCTION public.nhan_vien_giao_hang_khoang_cach_hoan(
  p_vi_do DOUBLE PRECISION,
  p_kinh_do DOUBLE PRECISION,
  p_dich_vi_do DOUBLE PRECISION,
  p_dich_kinh_do DOUBLE PRECISION
)
RETURNS DOUBLE PRECISION
LANGUAGE plpgsql
IMMUTABLE
SET search_path = public
AS $$
DECLARE
  v_met DOUBLE PRECISION;
BEGIN
  IF NOT COALESCE(p_vi_do BETWEEN -90 AND 90, FALSE)
     OR NOT COALESCE(p_kinh_do BETWEEN -180 AND 180, FALSE)
     OR NOT COALESCE(p_dich_vi_do BETWEEN -90 AND 90, FALSE)
     OR NOT COALESCE(p_dich_kinh_do BETWEEN -180 AND 180, FALSE) THEN
    RAISE EXCEPTION 'Thiếu tọa độ GPS hợp lệ của nhân viên hoặc điểm bàn giao';
  END IF;
  v_met := 6371000 * 2 * ASIN(SQRT(LEAST(1.0,
    POWER(SIN(RADIANS(p_dich_vi_do - p_vi_do) / 2), 2)
    + COS(RADIANS(p_vi_do)) * COS(RADIANS(p_dich_vi_do))
    * POWER(SIN(RADIANS(p_dich_kinh_do - p_kinh_do) / 2), 2)
  )));
  IF v_met > 500 THEN
    RAISE EXCEPTION 'Chỉ được xác nhận trong phạm vi 500 m. Hiện cách % m',
      ROUND(v_met);
  END IF;
  RETURN v_met;
END;
$$;

CREATE OR REPLACE FUNCTION public.nhan_vien_giao_hang_bao_that_bai(
  p_don_hang_id BIGINT,
  p_ly_do TEXT,
  p_minh_chung TEXT,
  p_vi_do DOUBLE PRECISION,
  p_kinh_do DOUBLE PRECISION
)
RETURNS VARCHAR
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_met DOUBLE PRECISION;
BEGIN
  SELECT nv.* INTO v_nv FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tài khoản không phải nhân viên giao hàng đang hoạt động';
  END IF;

  SELECT dh.* INTO v_don FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id FOR UPDATE;
  IF NOT FOUND OR v_don.nhan_vien_giao_hang_id IS DISTINCT FROM v_nv.id
     OR v_don.nhan_vien_hien_tai_id IS DISTINCT FROM v_nv.id
     OR v_don.trang_thai IS DISTINCT FROM 'DANG_GIAO_HANG' THEN
    RAISE EXCEPTION 'Đơn chưa ở trạng thái đang giao hoặc không thuộc phạm vi của bạn';
  END IF;

  IF NULLIF(BTRIM(p_ly_do), '') IS NULL OR LENGTH(BTRIM(p_ly_do)) > 200 THEN
    RAISE EXCEPTION 'Vui lòng nhập lý do giao thất bại (tối đa 200 ký tự)';
  END IF;
  IF NULLIF(BTRIM(p_minh_chung), '') IS NULL THEN
    RAISE EXCEPTION 'Bắt buộc có ảnh minh chứng giao thất bại';
  END IF;
  IF NOT COALESCE(v_don.nguoi_gui_vi_do BETWEEN -90 AND 90, FALSE)
     OR NOT COALESCE(v_don.nguoi_gui_kinh_do BETWEEN -180 AND 180, FALSE) THEN
    RAISE EXCEPTION 'Đơn chưa có tọa độ người gửi; cần bổ sung trước khi hoàn hàng';
  END IF;
  v_met := public.nhan_vien_giao_hang_khoang_cach_hoan(
    p_vi_do, p_kinh_do, v_don.nguoi_nhan_vi_do, v_don.nguoi_nhan_kinh_do
  );

  UPDATE public.don_hang
  SET trang_thai = 'GIAO_HANG_THAT_BAI',
      nhan_vien_hien_tai_id = v_nv.id,
      kho_hien_tai_id = NULL,
      ngay_cap_nhat = NOW()
  WHERE id = v_don.id;

  INSERT INTO public.nhat_ky_don_hang(
    nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
    trang_thai_cu, trang_thai_moi, minh_chung, ghi_chu, vi_do, kinh_do, thoi_gian
  ) VALUES (
    v_nv.id, v_don.id, v_don.khach_hang_id,
    'Nhân viên giao hàng báo giao thất bại và bắt đầu hoàn về người gửi',
    v_don.trang_thai, 'GIAO_HANG_THAT_BAI', BTRIM(p_minh_chung),
    BTRIM(p_ly_do) || ' • Khoảng cách: ' || ROUND(v_met) || ' m',
    p_vi_do, p_kinh_do, NOW()
  );
  -- Không thu COD, không trừ ví, không cộng lương theo đơn.
  RETURN 'GIAO_HANG_THAT_BAI';
END;
$$;

CREATE OR REPLACE FUNCTION public.nhan_vien_giao_hang_xac_nhan_hoan(
  p_don_hang_id BIGINT,
  p_minh_chung TEXT,
  p_vi_do DOUBLE PRECISION,
  p_kinh_do DOUBLE PRECISION
)
RETURNS VARCHAR
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_met DOUBLE PRECISION;
BEGIN
  SELECT nv.* INTO v_nv FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tài khoản không phải nhân viên giao hàng đang hoạt động';
  END IF;

  SELECT dh.* INTO v_don FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id FOR UPDATE;
  IF NOT FOUND OR v_don.nhan_vien_giao_hang_id IS DISTINCT FROM v_nv.id
     OR v_don.nhan_vien_hien_tai_id IS DISTINCT FROM v_nv.id
     OR v_don.trang_thai IS DISTINCT FROM 'GIAO_HANG_THAT_BAI' THEN
    RAISE EXCEPTION 'Đơn chưa được báo giao thất bại hoặc không thuộc phạm vi của bạn';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.nhat_ky_don_hang nk
    WHERE nk.don_hang_id = v_don.id
      AND nk.nhan_vien_id = v_nv.id
      AND nk.trang_thai_moi = 'GIAO_HANG_THAT_BAI'
      AND NULLIF(BTRIM(nk.minh_chung), '') IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Chưa có minh chứng giao hàng thất bại';
  END IF;
  IF NULLIF(BTRIM(p_minh_chung), '') IS NULL THEN
    RAISE EXCEPTION 'Bắt buộc có ảnh minh chứng người gửi nhận lại kiện hàng';
  END IF;
  v_met := public.nhan_vien_giao_hang_khoang_cach_hoan(
    p_vi_do, p_kinh_do, v_don.nguoi_gui_vi_do, v_don.nguoi_gui_kinh_do
  );

  UPDATE public.don_hang
  SET trang_thai = 'HOAN_HANG',
      nhan_vien_hien_tai_id = NULL,
      kho_hien_tai_id = NULL,
      ngay_cap_nhat = NOW()
  WHERE id = v_don.id;

  INSERT INTO public.nhat_ky_don_hang(
    nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
    trang_thai_cu, trang_thai_moi, minh_chung, ghi_chu, vi_do, kinh_do, thoi_gian
  ) VALUES (
    v_nv.id, v_don.id, v_don.khach_hang_id,
    'Nhân viên giao hàng đã hoàn kiện hàng trực tiếp cho người gửi',
    v_don.trang_thai, 'HOAN_HANG', BTRIM(p_minh_chung),
    'Khoảng cách xác nhận: ' || ROUND(v_met) || ' m',
    p_vi_do, p_kinh_do, NOW()
  );
  RETURN 'HOAN_HANG';
END;
$$;

REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_don_hoan() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_khoang_cach_hoan(DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_bao_that_bai(BIGINT, TEXT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_xac_nhan_hoan(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hang_don_hoan() TO authenticated;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hang_bao_that_bai(BIGINT, TEXT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hang_xac_nhan_hoan(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) TO authenticated;

NOTIFY pgrst, 'reload schema';
COMMIT;
