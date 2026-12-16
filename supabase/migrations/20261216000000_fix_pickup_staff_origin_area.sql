-- ============================================================================
-- Sửa lỗi toàn diện luồng Nhân viên lấy hàng (NHAN_VIEN_LAY_HANG) ở khu vực đi:
-- 1. Chỉ lọc đơn vận chuyển qua kho (XE_TAI), không lọc nhầm đơn gần (XE_MAY)
--    của Shipper gây lỗi constraint chk_don_hang_kho khi nhận đơn.
-- 2. Khớp đơn khu vực đi linh hoạt theo cả kho cấp 2 được gán (kho_gui_id)
--    lẫn phường/xã + tỉnh/thành (xử lý trường hợp khu_vuc trùng tên khác ID
--    hoặc đơn chưa kịp gán khu_vuc_lay_hang_id).
-- 3. Bỏ kiểm tra và trừ ví đối soát (TRU_PHI_LAY_HANG) vì Nhân viên lấy hàng
--    hưởng lương cố định theo tháng, không sử dụng ví trong ứng dụng.
-- 4. Cho phép xem tọa độ điểm lấy cho đơn trong khu vực đi trước khi nhận
--    và bổ sung RPC cập nhật vị trí trực tiếp lên vi_tri_nhan_vien.
-- ============================================================================

-- 1. Kiểm tra một đơn hàng có thuộc phạm vi khu vực đi của nhân viên lấy hàng không
CREATE OR REPLACE FUNCTION public.don_thuoc_khu_vuc_di_nhan_vien_lay_hang(
  p_don_hang_id BIGINT,
  p_nhan_vien_id BIGINT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_nv_phuong_xa TEXT;
  v_nv_tinh_thanh TEXT;
  v_don_phuong_xa TEXT;
  v_don_tinh_thanh TEXT;
BEGIN
  SELECT * INTO v_nv FROM public.nhan_vien WHERE id = p_nhan_vien_id;
  IF NOT FOUND THEN RETURN FALSE; END IF;

  SELECT * INTO v_don FROM public.don_hang WHERE id = p_don_hang_id;
  IF NOT FOUND THEN RETURN FALSE; END IF;

  -- Chỉ xử lý đơn đường dài qua kho (XE_TAI), tuyệt đối không lấy đơn XE_MAY của Shipper
  IF COALESCE(v_don.phuong_tien, 'XE_TAI') <> 'XE_TAI'
     OR v_don.kho_dich_id IS NULL THEN
    RETURN FALSE;
  END IF;

  -- Nếu đơn đã được chính nhân viên này nhận thì luôn hợp lệ
  IF v_don.nhan_vien_lay_hang_id = v_nv.id THEN
    RETURN TRUE;
  END IF;

  -- Nếu đơn đã trỏ thẳng về kho làm việc của nhân viên
  IF v_nv.kho_hang_id IS NOT NULL AND v_don.kho_gui_id = v_nv.kho_hang_id THEN
    RETURN TRUE;
  END IF;

  -- Lấy phường/xã + tỉnh/thành phụ trách của nhân viên (ưu tiên khu_vuc_id, dự phòng từ kho_hang)
  SELECT kv.phuong_xa, kv.tinh_thanh
  INTO v_nv_phuong_xa, v_nv_tinh_thanh
  FROM public.khu_vuc kv
  WHERE kv.id = COALESCE(
    v_nv.khu_vuc_id,
    (SELECT kh.khu_vuc_id FROM public.kho_hang kh WHERE kh.id = v_nv.kho_hang_id)
  );

  IF v_nv_phuong_xa IS NULL OR v_nv_tinh_thanh IS NULL THEN
    RETURN FALSE;
  END IF;

  -- Lấy phường/xã + tỉnh/thành điểm đi của đơn (ưu tiên khu_vuc_lay_hang_id, dự phòng từ kho_gui_id hoặc địa chỉ người gửi)
  SELECT kv.phuong_xa, kv.tinh_thanh
  INTO v_don_phuong_xa, v_don_tinh_thanh
  FROM public.khu_vuc kv
  WHERE kv.id = COALESCE(
    v_don.khu_vuc_lay_hang_id,
    public.tim_khu_vuc_theo_dia_chi(v_don.nguoi_gui_dia_chi),
    (SELECT kh.khu_vuc_id FROM public.kho_hang kh WHERE kh.id = v_don.kho_gui_id)
  );

  IF v_don_phuong_xa IS NOT NULL AND v_don_tinh_thanh IS NOT NULL THEN
    RETURN public.bo_dau_lower(v_don_phuong_xa) = public.bo_dau_lower(v_nv_phuong_xa)
       AND public.bo_dau_lower(v_don_tinh_thanh) = public.bo_dau_lower(v_nv_tinh_thanh);
  END IF;

  -- Dự phòng cuối: khớp trực tiếp tên phường/xã + tỉnh/thành trong chuỗi địa chỉ người gửi
  RETURN public.bo_dau_lower(v_don.nguoi_gui_dia_chi) LIKE '%' || public.bo_dau_lower(v_nv_phuong_xa) || '%'
     AND public.bo_dau_lower(v_don.nguoi_gui_dia_chi) LIKE '%' || public.bo_dau_lower(v_nv_tinh_thanh) || '%';
END;
$$;

-- 2. Danh sách công việc cho Nhân viên lấy hàng (khu vực đi) & Nhân viên giao hàng (khu vực đến)
CREATE OR REPLACE FUNCTION public.nhan_vien_chang_cuoi_cong_viec_v2()
RETURNS TABLE(
  id BIGINT,
  ma_van_don VARCHAR,
  ma_qr UUID,
  loai_cong_viec TEXT,
  ten_khach TEXT,
  so_dien_thoai TEXT,
  dia_chi TEXT,
  ten_kho TEXT,
  trang_thai VARCHAR,
  da_nhan BOOLEAN,
  ngay_cap_nhat TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
BEGIN
  SELECT nv.* INTO v_nv
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro IN ('NHAN_VIEN_LAY_HANG', 'NHAN_VIEN_GIAO_HANG')
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tài khoản chưa được duyệt hoặc không đúng vai trò';
  END IF;

  RETURN QUERY
  SELECT
    dh.id,
    dh.ma_van_don::VARCHAR,
    dh.ma_qr,
    (CASE WHEN v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
      THEN 'LAY_HANG' ELSE 'GIAO_HANG' END)::TEXT,
    (CASE WHEN v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
      THEN dh.nguoi_gui_ten ELSE dh.nguoi_nhan_ten END)::TEXT,
    (CASE WHEN v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
      THEN dh.nguoi_gui_sdt ELSE dh.nguoi_nhan_sdt END)::TEXT,
    (CASE WHEN v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
      THEN dh.nguoi_gui_dia_chi ELSE dh.nguoi_nhan_dia_chi END)::TEXT,
    COALESCE(kh.ten_kho::TEXT, 'Kho phụ trách'),
    dh.trang_thai::VARCHAR,
    CASE WHEN v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
      THEN COALESCE(dh.nhan_vien_lay_hang_id = v_nv.id, FALSE)
      ELSE COALESCE(dh.nhan_vien_giao_hang_id = v_nv.id, FALSE) END,
    dh.ngay_cap_nhat
  FROM public.don_hang dh
  LEFT JOIN public.kho_hang kh ON kh.id = CASE
    WHEN v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG' THEN COALESCE(v_nv.kho_hang_id, dh.kho_gui_id)
    ELSE dh.kho_dich_id END
  WHERE (
    v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
    AND dh.trang_thai = 'CHO_LAY_HANG'
    AND COALESCE(dh.phuong_tien, 'XE_TAI') = 'XE_TAI'
    AND dh.kho_dich_id IS NOT NULL
    AND (dh.nhan_vien_lay_hang_id IS NULL OR dh.nhan_vien_lay_hang_id = v_nv.id)
    AND public.don_thuoc_khu_vuc_di_nhan_vien_lay_hang(dh.id, v_nv.id)
  ) OR (
    v_nv.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND dh.nhan_vien_giao_hang_id = v_nv.id
    AND dh.trang_thai IN ('DEN_KHO_DICH', 'GIAO_CHO_SHIPPER', 'DANG_GIAO_HANG')
  )
  ORDER BY dh.ngay_cap_nhat DESC;
END;
$$;

-- 3. Nhân viên lấy hàng nhận đơn ở khu vực đi
CREATE OR REPLACE FUNCTION public.nhan_vien_lay_hang_nhan_don(
  p_don_hang_id BIGINT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_kho_tt_gui_id BIGINT;
BEGIN
  SELECT nv.* INTO v_nv
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tài khoản không phải nhân viên lấy hàng đang hoạt động';
  END IF;

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy đơn hàng';
  END IF;

  -- Idempotent nếu nhân viên này đã nhận đơn trước đó
  IF v_don.nhan_vien_lay_hang_id = v_nv.id THEN
    RETURN;
  END IF;

  IF v_don.trang_thai <> 'CHO_LAY_HANG' THEN
    RAISE EXCEPTION 'Đơn hàng không còn ở trạng thái chờ lấy hàng';
  END IF;

  IF COALESCE(v_don.phuong_tien, 'XE_TAI') <> 'XE_TAI' OR v_don.kho_dich_id IS NULL THEN
    RAISE EXCEPTION 'Đơn giao gần thuộc phạm vi của Shipper, không qua nhân viên lấy hàng kho';
  END IF;

  IF v_don.nhan_vien_lay_hang_id IS NOT NULL AND v_don.nhan_vien_lay_hang_id <> v_nv.id THEN
    RAISE EXCEPTION 'Đơn hàng này đã được nhân viên lấy hàng khác nhận';
  END IF;

  IF NOT public.don_thuoc_khu_vuc_di_nhan_vien_lay_hang(v_don.id, v_nv.id) THEN
    RAISE EXCEPTION 'Đơn hàng không thuộc phường/xã và kho khu vực đi của bạn';
  END IF;

  SELECT CASE
    WHEN kh.cap_kho = 1 THEN kh.id
    ELSE COALESCE(kh.kho_trung_tam_id, v_don.kho_trung_tam_gui_id)
  END
  INTO v_kho_tt_gui_id
  FROM public.kho_hang kh
  WHERE kh.id = COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id);

  UPDATE public.don_hang
  SET nhan_vien_lay_hang_id = v_nv.id,
      nhan_vien_hien_tai_id = v_nv.id,
      kho_gui_id = COALESCE(v_nv.kho_hang_id, kho_gui_id),
      kho_trung_tam_gui_id = COALESCE(v_kho_tt_gui_id, kho_trung_tam_gui_id),
      ngay_cap_nhat = NOW()
  WHERE id = v_don.id;

  INSERT INTO public.nhat_ky_don_hang(
    nhan_vien_id,
    don_hang_id,
    khach_hang_id,
    hanh_dong,
    trang_thai_cu,
    trang_thai_moi,
    kho_id,
    ghi_chu,
    thoi_gian
  ) VALUES (
    v_nv.id,
    v_don.id,
    v_don.khach_hang_id,
    'Nhân viên lấy hàng đã tiếp nhận đơn',
    v_don.trang_thai,
    v_don.trang_thai,
    COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id),
    'Nhân viên phụ trách khu vực đi đang di chuyển đến lấy hàng',
    NOW()
  );
END;
$$;

-- 4. Lấy tọa độ điểm lấy & địa chỉ kho cấp 2 (hỗ trợ cả xem bản đồ trước khi nhận đơn)
CREATE OR REPLACE FUNCTION public.toa_do_diem_lay_nhan_vien(
  p_don_hang_id BIGINT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_kho_dia_chi TEXT;
  v_kho_phuong_xa TEXT;
  v_kho_tinh_thanh TEXT;
BEGIN
  SELECT nv.* INTO v_nv
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tài khoản không phải nhân viên lấy hàng đang hoạt động';
  END IF;

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy đơn hàng';
  END IF;

  IF v_don.nhan_vien_lay_hang_id IS DISTINCT FROM v_nv.id
     AND NOT (
       v_don.nhan_vien_lay_hang_id IS NULL
       AND v_don.trang_thai = 'CHO_LAY_HANG'
       AND public.don_thuoc_khu_vuc_di_nhan_vien_lay_hang(v_don.id, v_nv.id)
     ) THEN
    RAISE EXCEPTION 'Đơn hàng không thuộc khu vực phụ trách của bạn';
  END IF;

  SELECT kh.dia_chi, kv.phuong_xa, kv.tinh_thanh
  INTO v_kho_dia_chi, v_kho_phuong_xa, v_kho_tinh_thanh
  FROM public.kho_hang kh
  LEFT JOIN public.khu_vuc kv ON kv.id = kh.khu_vuc_id
  WHERE kh.id = COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id);

  RETURN jsonb_build_object(
    'nguoi_gui_vi_do', v_don.nguoi_gui_vi_do,
    'nguoi_gui_kinh_do', v_don.nguoi_gui_kinh_do,
    'kho_dia_chi', v_kho_dia_chi,
    'kho_phuong_xa', v_kho_phuong_xa,
    'kho_tinh_thanh', v_kho_tinh_thanh
  );
END;
$$;

-- 5. Tương thích ngược RPC kiểm tra ví: Nhân viên lấy hàng hưởng lương tháng nên không cần số dư ví
CREATE OR REPLACE FUNCTION public.kiem_tra_vi_nhan_vien_lay_hang(
  p_don_hang_id BIGINT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_nv_id BIGINT;
  v_so_du NUMERIC := 0;
BEGIN
  SELECT nv.id INTO v_nv_id
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF v_nv_id IS NULL THEN
    RAISE EXCEPTION 'Tài khoản không phải nhân viên lấy hàng đang hoạt động';
  END IF;

  SELECT COALESCE(v.so_du, 0) INTO v_so_du
  FROM public.vi v
  WHERE v.nhan_vien_id = v_nv_id;

  RETURN jsonb_build_object(
    'so_tien_can_doi_soat', 0,
    'so_du', COALESCE(v_so_du, 0),
    'du_tien', TRUE
  );
END;
$$;

-- 6. Xác nhận lấy hàng kèm ảnh minh chứng (bán kính <= 500m, KHÔNG trừ ví nhân viên lương tháng)
CREATE OR REPLACE FUNCTION public.nhan_vien_lay_hang_xac_nhan_minh_chung(
  p_don_hang_id BIGINT,
  p_minh_chung TEXT,
  p_vi_do DOUBLE PRECISION,
  p_kinh_do DOUBLE PRECISION,
  p_diem_lay_vi_do DOUBLE PRECISION,
  p_diem_lay_kinh_do DOUBLE PRECISION
)
RETURNS VARCHAR
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_diem_lay_vi_do DOUBLE PRECISION;
  v_diem_lay_kinh_do DOUBLE PRECISION;
  v_khoang_cach_met DOUBLE PRECISION;
BEGIN
  SELECT nv.* INTO v_nv
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_LAY_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tài khoản không phải nhân viên lấy hàng đang hoạt động';
  END IF;

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_don.nhan_vien_lay_hang_id IS DISTINCT FROM v_nv.id
     OR v_don.trang_thai <> 'CHO_LAY_HANG' THEN
    RAISE EXCEPTION 'Đơn hàng chưa được bạn nhận hoặc không còn ở trạng thái chờ lấy';
  END IF;

  IF p_minh_chung IS NULL OR BTRIM(p_minh_chung) = '' THEN
    RAISE EXCEPTION 'Bắt buộc có ảnh minh chứng lấy hàng';
  END IF;

  v_diem_lay_vi_do := COALESCE(v_don.nguoi_gui_vi_do, p_diem_lay_vi_do);
  v_diem_lay_kinh_do := COALESCE(v_don.nguoi_gui_kinh_do, p_diem_lay_kinh_do);
  IF p_vi_do IS NULL OR p_kinh_do IS NULL
     OR v_diem_lay_vi_do IS NULL OR v_diem_lay_kinh_do IS NULL THEN
    RAISE EXCEPTION 'Thiếu tọa độ để xác minh khoảng cách lấy hàng';
  END IF;

  v_khoang_cach_met := 6371000 * 2 * ASIN(SQRT(
    POWER(SIN(RADIANS(v_diem_lay_vi_do - p_vi_do) / 2), 2)
    + COS(RADIANS(p_vi_do)) * COS(RADIANS(v_diem_lay_vi_do))
    * POWER(SIN(RADIANS(v_diem_lay_kinh_do - p_kinh_do) / 2), 2)
  ));

  IF v_khoang_cach_met > 500 THEN
    RAISE EXCEPTION 'Chỉ được xác nhận trong phạm vi 500 m. Hiện cách % m',
      ROUND(v_khoang_cach_met);
  END IF;

  -- Nhân viên lấy hàng hưởng lương tháng cố định: không trừ ví nhân viên.
  -- Nếu đơn không thu hộ COD và người gửi chọn trả tiền mặt tại điểm gửi thì ghi nhận đã thu cước.
  UPDATE public.don_hang
  SET trang_thai = 'DA_LAY_HANG',
      kho_hien_tai_id = NULL,
      nhan_vien_hien_tai_id = v_nv.id,
      nguoi_gui_vi_do = COALESCE(nguoi_gui_vi_do, v_diem_lay_vi_do),
      nguoi_gui_kinh_do = COALESCE(nguoi_gui_kinh_do, v_diem_lay_kinh_do),
      trang_thai_thanh_toan = CASE
        WHEN phuong_thuc_thanh_toan = 'TIEN_MAT'
             AND COALESCE(cod, 0) <= 0
             AND trang_thai_thanh_toan = 'CHUA_THANH_TOAN'
        THEN 'DA_THANH_TOAN'
        ELSE trang_thai_thanh_toan
      END,
      ngay_lay_hang = NOW(),
      ngay_cap_nhat = NOW()
  WHERE id = p_don_hang_id;

  INSERT INTO public.nhat_ky_don_hang(
    nhan_vien_id,
    don_hang_id,
    khach_hang_id,
    hanh_dong,
    trang_thai_cu,
    trang_thai_moi,
    minh_chung,
    kho_id,
    ghi_chu,
    vi_do,
    kinh_do,
    thoi_gian
  ) VALUES (
    v_nv.id,
    v_don.id,
    v_don.khach_hang_id,
    'Nhân viên lấy hàng đã nhận kiện và chụp minh chứng',
    v_don.trang_thai,
    'DA_LAY_HANG',
    BTRIM(p_minh_chung),
    COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id),
    'Khoảng cách xác nhận: ' || ROUND(v_khoang_cach_met) || ' m • Đang đưa kiện về kho cấp 2',
    p_vi_do,
    p_kinh_do,
    NOW()
  );

  RETURN 'DA_LAY_HANG';
END;
$$;

-- 7. Cập nhật vị trí thời gian thực cho Nhân viên lấy hàng & giao hàng chặng cuối
CREATE OR REPLACE FUNCTION public.cap_nhat_vi_tri_nhan_vien_chang_cuoi(
  p_vi_do DOUBLE PRECISION,
  p_kinh_do DOUBLE PRECISION,
  p_do_chinh_xac_met DOUBLE PRECISION DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv_id BIGINT;
BEGIN
  IF p_vi_do IS NULL OR p_kinh_do IS NULL
     OR p_vi_do NOT BETWEEN -90 AND 90
     OR p_kinh_do NOT BETWEEN -180 AND 180 THEN
    RAISE EXCEPTION 'Tọa độ không hợp lệ';
  END IF;

  SELECT nv.id INTO v_nv_id
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro IN ('NHAN_VIEN_LAY_HANG', 'NHAN_VIEN_GIAO_HANG')
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF v_nv_id IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO public.vi_tri_nhan_vien(
    nhan_vien_id, vi_do, kinh_do, do_chinh_xac_met, dang_truc_tuyen, thoi_gian_cap_nhat
  ) VALUES (
    v_nv_id, p_vi_do, p_kinh_do, p_do_chinh_xac_met, TRUE, NOW()
  )
  ON CONFLICT (nhan_vien_id) DO UPDATE
  SET vi_do = EXCLUDED.vi_do,
      kinh_do = EXCLUDED.kinh_do,
      do_chinh_xac_met = EXCLUDED.do_chinh_xac_met,
      dang_truc_tuyen = TRUE,
      thoi_gian_cap_nhat = NOW();

  UPDATE public.nhan_vien
  SET vi_do = p_vi_do,
      kinh_do = p_kinh_do
  WHERE id = v_nv_id;
END;
$$;

REVOKE ALL ON FUNCTION public.don_thuoc_khu_vuc_di_nhan_vien_lay_hang(BIGINT, BIGINT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nhan_vien_chang_cuoi_cong_viec_v2() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nhan_vien_lay_hang_nhan_don(BIGINT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.toa_do_diem_lay_nhan_vien(BIGINT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.kiem_tra_vi_nhan_vien_lay_hang(BIGINT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nhan_vien_lay_hang_xac_nhan_minh_chung(
  BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.cap_nhat_vi_tri_nhan_vien_chang_cuoi(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.don_thuoc_khu_vuc_di_nhan_vien_lay_hang(BIGINT, BIGINT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nhan_vien_chang_cuoi_cong_viec_v2() TO authenticated;
GRANT EXECUTE ON FUNCTION public.nhan_vien_lay_hang_nhan_don(BIGINT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.toa_do_diem_lay_nhan_vien(BIGINT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.kiem_tra_vi_nhan_vien_lay_hang(BIGINT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nhan_vien_lay_hang_xac_nhan_minh_chung(
  BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cap_nhat_vi_tri_nhan_vien_chang_cuoi(
  DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) TO authenticated;

NOTIFY pgrst, 'reload schema';
