-- ============================================================================
-- VINEXPRESS - Xử lý thanh toán & hiển thị số tiền cho Nhân viên lấy hàng
-- (NHAN_VIEN_LAY_HANG) và Nhân viên giao hàng chặng cuối (NHAN_VIEN_GIAO_HANG).
--
-- Nguyên tắc nghiệp vụ:
-- • Hai vai trò này hưởng LƯƠNG THÁNG cố định: KHÔNG dùng ví cá nhân,
--   KHÔNG trừ ví đối soát, KHÔNG chia % hoa hồng, KHÔNG có điểm vi phạm.
-- • Quy tắc tiền tại đầu lấy (NHAN_VIEN_LAY_HANG):
--     - Khách trả bằng Ví (VI) hoặc đơn đã DA_THANH_TOAN -> Thu người gửi: 0đ.
--     - Đơn có COD (> 0)                                 -> Thu người gửi: 0đ
--       (COD sẽ thu người nhận ở đầu giao; ghi rõ phí ship để tránh nhầm).
--     - Đơn không COD, trả TIEN_MAT (CHUA_THANH_TOAN)    -> Thu người gửi:
--       đúng phi_van_chuyen (giá sau khi trừ voucher nếu có).
--       Khi xác nhận lấy hàng, tự động chuyển trang_thai_thanh_toan = 'DA_THANH_TOAN'
--       và ghi rõ số tiền mặt đã thu nộp về kho trong nhat_ky_don_hang.
-- • Quy tắc tiền tại đầu giao (NHAN_VIEN_GIAO_HANG):
--     - Hiển thị đúng COD cần thu người nhận (0đ nếu không COD).
-- Chạy an toàn trong Supabase SQL Editor, không xóa bảng hay dữ liệu cũ.
-- ============================================================================

-- 1. Danh sách công việc trả kèm đầy đủ thông tin cước, COD, voucher & số tiền cần thu
DROP FUNCTION IF EXISTS public.nhan_vien_chang_cuoi_cong_viec_v2();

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
  ngay_cap_nhat TIMESTAMPTZ,
  phi_van_chuyen NUMERIC,
  cod NUMERIC,
  phuong_thuc_thanh_toan VARCHAR,
  trang_thai_thanh_toan VARCHAR,
  ma_voucher VARCHAR,
  tien_giam_voucher NUMERIC,
  can_nang NUMERIC,
  so_tien_can_thu NUMERIC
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
    dh.ngay_cap_nhat,
    COALESCE(dh.phi_van_chuyen, 0)::NUMERIC,
    COALESCE(dh.cod, 0)::NUMERIC,
    COALESCE(dh.phuong_thuc_thanh_toan, 'TIEN_MAT')::VARCHAR,
    COALESCE(dh.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')::VARCHAR,
    dh.ma_voucher::VARCHAR,
    COALESCE(dh.tien_giam_voucher, 0)::NUMERIC,
    COALESCE(dh.can_nang, 0)::NUMERIC,
    CASE
      WHEN v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG' THEN
        CASE
          WHEN UPPER(COALESCE(dh.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'VI'
               OR UPPER(COALESCE(dh.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'DA_THANH_TOAN'
               OR COALESCE(dh.cod, 0) > 0
            THEN 0::NUMERIC
          ELSE GREATEST(COALESCE(dh.phi_van_chuyen, 0), 0)::NUMERIC
        END
      ELSE
        GREATEST(COALESCE(dh.cod, 0), 0)::NUMERIC
    END AS so_tien_can_thu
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

-- 2. Lịch sử lấy hàng trả kèm thông tin tiền mặt đã thu hộ (để đối soát nộp về kho)
DROP FUNCTION IF EXISTS public.nhan_vien_lay_hang_lich_su();

CREATE OR REPLACE FUNCTION public.nhan_vien_lay_hang_lich_su()
RETURNS TABLE (
  id BIGINT,
  ma_van_don VARCHAR,
  dia_chi TEXT,
  trang_thai VARCHAR,
  ngay_lay_hang TIMESTAMPTZ,
  phi_van_chuyen NUMERIC,
  cod NUMERIC,
  phuong_thuc_thanh_toan VARCHAR,
  trang_thai_thanh_toan VARCHAR,
  ma_voucher VARCHAR,
  tien_giam_voucher NUMERIC,
  so_tien_da_thu NUMERIC
)
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_nhan_vien_id BIGINT;
BEGIN
  SELECT nv.id INTO v_nhan_vien_id
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_LAY_HANG';

  IF v_nhan_vien_id IS NULL THEN
    RAISE EXCEPTION 'Chỉ nhân viên lấy hàng mới xem được lịch sử này';
  END IF;

  RETURN QUERY
  SELECT
    dh.id,
    dh.ma_van_don::VARCHAR,
    dh.nguoi_gui_dia_chi,
    dh.trang_thai::VARCHAR,
    dh.ngay_lay_hang,
    COALESCE(dh.phi_van_chuyen, 0)::NUMERIC,
    COALESCE(dh.cod, 0)::NUMERIC,
    COALESCE(dh.phuong_thuc_thanh_toan, 'TIEN_MAT')::VARCHAR,
    COALESCE(dh.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')::VARCHAR,
    dh.ma_voucher::VARCHAR,
    COALESCE(dh.tien_giam_voucher, 0)::NUMERIC,
    CASE
      WHEN UPPER(COALESCE(dh.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'TIEN_MAT'
           AND COALESCE(dh.cod, 0) <= 0
           AND UPPER(COALESCE(dh.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'DA_THANH_TOAN'
        THEN GREATEST(COALESCE(dh.phi_van_chuyen, 0), 0)::NUMERIC
      ELSE 0::NUMERIC
    END AS so_tien_da_thu
  FROM public.don_hang dh
  WHERE dh.nhan_vien_lay_hang_id = v_nhan_vien_id
    AND dh.trang_thai <> 'CHO_LAY_HANG'
  ORDER BY dh.ngay_lay_hang DESC NULLS LAST, dh.ngay_cap_nhat DESC;
END;
$$;

-- 3. Nhận đơn khu vực đi: ghi nhận rõ số tiền cần thu (hoặc không thu) vào nhật ký đơn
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
  v_ten_kho TEXT;
  v_so_tien_can_thu NUMERIC := 0;
  v_ghi_chu_tien TEXT;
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

  SELECT
    kh.ten_kho,
    CASE
      WHEN kh.cap_kho = 1 THEN kh.id
      ELSE COALESCE(kh.kho_trung_tam_id, v_don.kho_trung_tam_gui_id)
    END
  INTO v_ten_kho, v_kho_tt_gui_id
  FROM public.kho_hang kh
  WHERE kh.id = COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id);

  IF UPPER(COALESCE(v_don.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'VI'
     OR UPPER(COALESCE(v_don.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'DA_THANH_TOAN' THEN
    v_ghi_chu_tien := 'Khách đã thanh toán phí ship (không thu tiền tại điểm lấy)';
  ELSIF COALESCE(v_don.cod, 0) > 0 THEN
    v_ghi_chu_tien := 'Đơn có COD ' || ROUND(v_don.cod) || 'đ (không thu tiền tại điểm lấy)';
  ELSE
    v_so_tien_can_thu := GREATEST(COALESCE(v_don.phi_van_chuyen, 0), 0);
    IF v_so_tien_can_thu > 0 THEN
      v_ghi_chu_tien := 'Cần thu tiền mặt phí ship từ người gửi: ' || ROUND(v_so_tien_can_thu) || 'đ';
    ELSE
      v_ghi_chu_tien := 'Phí vận chuyển 0đ sau ưu đãi (không thu tiền mặt)';
    END IF;
  END IF;

  UPDATE public.don_hang
  SET nhan_vien_lay_hang_id = v_nv.id,
      nhan_vien_hien_tai_id = v_nv.id,
      kho_gui_id = COALESCE(v_nv.kho_hang_id, kho_gui_id),
      kho_trung_tam_gui_id = COALESCE(v_kho_tt_gui_id, kho_trung_tam_gui_id),
      ngay_cap_nhat = NOW()
  WHERE id = v_don.id;

  INSERT INTO public.nhat_ky_don_hang(
    nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
    trang_thai_cu, trang_thai_moi, kho_id, ghi_chu, thoi_gian
  ) VALUES (
    v_nv.id,
    v_don.id,
    v_don.khach_hang_id,
    'Nhân viên lấy hàng đã tiếp nhận đơn',
    v_don.trang_thai,
    v_don.trang_thai,
    COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id),
    v_ghi_chu_tien || ' • Tập kết tại ' || COALESCE(v_ten_kho, 'kho phụ trách'),
    NOW()
  );
END;
$$;

-- 4. Xác nhận lấy hàng kèm ảnh minh chứng (<= 500m, KHÔNG trừ ví nhân viên lương tháng,
--    đánh dấu DA_THANH_TOAN và ghi rõ số tiền mặt đã thu hộ công ty nộp về kho)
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
  v_ten_kho TEXT;
  v_thu_tien_mat NUMERIC := 0;
  v_ghi_chu_tien TEXT;
  v_ghi_chu_voucher TEXT := '';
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

  SELECT kh.ten_kho INTO v_ten_kho
  FROM public.kho_hang kh
  WHERE kh.id = COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id);

  IF COALESCE(v_don.tien_giam_voucher, 0) > 0 THEN
    v_ghi_chu_voucher := ' (đã giảm voucher ' || COALESCE(v_don.ma_voucher, '')
      || ': -' || ROUND(v_don.tien_giam_voucher) || 'đ)';
  END IF;

  IF UPPER(COALESCE(v_don.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'VI'
     OR UPPER(COALESCE(v_don.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'DA_THANH_TOAN' THEN
    v_ghi_chu_tien := 'Khách đã thanh toán phí ship trước (không thu tiền mặt)' || v_ghi_chu_voucher;
  ELSIF COALESCE(v_don.cod, 0) > 0 THEN
    v_ghi_chu_tien := 'Đơn có COD ' || ROUND(v_don.cod) || 'đ (thu ở đầu nhận, không thu tại điểm lấy)' || v_ghi_chu_voucher;
  ELSE
    v_thu_tien_mat := GREATEST(COALESCE(v_don.phi_van_chuyen, 0), 0);
    IF v_thu_tien_mat > 0 THEN
      v_ghi_chu_tien := 'Đã thu tiền mặt phí ship từ người gửi: ' || ROUND(v_thu_tien_mat)
        || 'đ' || v_ghi_chu_voucher || ' (nộp về ' || COALESCE(v_ten_kho, 'kho phụ trách') || ')';
    ELSE
      v_ghi_chu_tien := 'Phí vận chuyển 0đ sau ưu đãi (không thu tiền mặt)' || v_ghi_chu_voucher;
    END IF;
  END IF;

  -- Cập nhật trạng thái đã lấy & đánh dấu đã thanh toán cho đơn không COD trả tiền mặt
  -- (TUYỆT ĐỐI KHÔNG trừ ví cá nhân của nhân viên lương tháng).
  UPDATE public.don_hang
  SET trang_thai = 'DA_LAY_HANG',
      kho_hien_tai_id = NULL,
      nhan_vien_hien_tai_id = v_nv.id,
      nguoi_gui_vi_do = COALESCE(nguoi_gui_vi_do, v_diem_lay_vi_do),
      nguoi_gui_kinh_do = COALESCE(nguoi_gui_kinh_do, v_diem_lay_kinh_do),
      trang_thai_thanh_toan = CASE
        WHEN UPPER(COALESCE(phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'TIEN_MAT'
             AND COALESCE(cod, 0) <= 0
             AND UPPER(COALESCE(trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'CHUA_THANH_TOAN'
        THEN 'DA_THANH_TOAN'
        ELSE trang_thai_thanh_toan
      END,
      ngay_lay_hang = NOW(),
      ngay_cap_nhat = NOW()
  WHERE id = p_don_hang_id;

  INSERT INTO public.nhat_ky_don_hang(
    nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
    trang_thai_cu, trang_thai_moi, minh_chung, kho_id,
    ghi_chu, vi_do, kinh_do, thoi_gian
  ) VALUES (
    v_nv.id,
    v_don.id,
    v_don.khach_hang_id,
    'Nhân viên lấy hàng đã nhận kiện và chụp minh chứng',
    v_don.trang_thai,
    'DA_LAY_HANG',
    BTRIM(p_minh_chung),
    COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id),
    'Khoảng cách xác nhận: ' || ROUND(v_khoang_cach_met) || ' m • ' || v_ghi_chu_tien
      || ' • Đang đưa kiện về ' || COALESCE(v_ten_kho, 'kho phụ trách'),
    p_vi_do,
    p_kinh_do,
    NOW()
  );

  RETURN 'DA_LAY_HANG';
END;
$$;

-- 5. Đồng bộ RPC xác nhận dự phòng (nhan_vien_chang_cuoi_xac_nhan) để cũng cập nhật trạng thái thu tiền & nhật ký
CREATE OR REPLACE FUNCTION public.nhan_vien_chang_cuoi_xac_nhan(p_don_hang_id BIGINT)
RETURNS VARCHAR
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_moi VARCHAR;
  v_ten_kho TEXT;
  v_ghi_chu TEXT;
BEGIN
  SELECT nv.* INTO v_nv
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro IN ('NHAN_VIEN_LAY_HANG', 'NHAN_VIEN_GIAO_HANG')
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tài khoản không hợp lệ';
  END IF;

  SELECT * INTO v_don
  FROM public.don_hang
  WHERE id = p_don_hang_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy đơn hàng';
  END IF;

  SELECT kh.ten_kho INTO v_ten_kho
  FROM public.kho_hang kh
  WHERE kh.id = COALESCE(
    v_nv.kho_hang_id,
    CASE WHEN v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG' THEN v_don.kho_gui_id ELSE v_don.kho_dich_id END
  );

  IF v_nv.vai_tro = 'NHAN_VIEN_LAY_HANG' THEN
    IF v_don.nhan_vien_lay_hang_id IS DISTINCT FROM v_nv.id OR v_don.trang_thai <> 'CHO_LAY_HANG' THEN
      RAISE EXCEPTION 'Đơn không thuộc địa bàn lấy hàng của bạn';
    END IF;
    v_moi := 'DA_LAY_HANG';

    UPDATE public.don_hang
    SET trang_thai = v_moi,
        kho_hien_tai_id = NULL,
        nhan_vien_hien_tai_id = v_nv.id,
        trang_thai_thanh_toan = CASE
          WHEN UPPER(COALESCE(phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'TIEN_MAT'
               AND COALESCE(cod, 0) <= 0
               AND UPPER(COALESCE(trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'CHUA_THANH_TOAN'
          THEN 'DA_THANH_TOAN'
          ELSE trang_thai_thanh_toan
        END,
        ngay_lay_hang = NOW(),
        ngay_cap_nhat = NOW()
    WHERE id = p_don_hang_id;

    v_ghi_chu := CASE
      WHEN UPPER(COALESCE(v_don.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'TIEN_MAT'
           AND COALESCE(v_don.cod, 0) <= 0
           AND UPPER(COALESCE(v_don.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'CHUA_THANH_TOAN'
           AND COALESCE(v_don.phi_van_chuyen, 0) > 0
        THEN 'Đã thu tiền mặt phí ship: ' || ROUND(v_don.phi_van_chuyen) || 'đ (nộp về ' || COALESCE(v_ten_kho, 'kho') || ')'
      WHEN UPPER(COALESCE(v_don.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'VI'
        THEN 'Khách đã thanh toán qua Ví (không thu tiền mặt)'
      ELSE 'Đơn có COD ' || ROUND(COALESCE(v_don.cod, 0)) || 'đ (thu tại đầu nhận)'
    END;

    INSERT INTO public.nhat_ky_don_hang(
      nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
      trang_thai_cu, trang_thai_moi, kho_id, ghi_chu, thoi_gian
    ) VALUES (
      v_nv.id, v_don.id, v_don.khach_hang_id,
      'Nhân viên lấy hàng đã nhận kiện',
      v_don.trang_thai, v_moi,
      COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id),
      v_ghi_chu, NOW()
    );
  ELSE
    IF v_don.nhan_vien_giao_hang_id IS DISTINCT FROM v_nv.id
       OR v_don.trang_thai NOT IN ('DEN_KHO_DICH', 'GIAO_CHO_SHIPPER', 'DANG_GIAO_HANG') THEN
      RAISE EXCEPTION 'Đơn không thuộc địa bàn giao hàng của bạn';
    END IF;
    v_moi := CASE WHEN v_don.trang_thai = 'DANG_GIAO_HANG' THEN 'DA_GIAO_HANG' ELSE 'DANG_GIAO_HANG' END;

    UPDATE public.don_hang
    SET trang_thai = v_moi,
        nhan_vien_hien_tai_id = v_nv.id,
        ngay_giao_hang = CASE WHEN v_moi = 'DA_GIAO_HANG' THEN NOW() ELSE ngay_giao_hang END,
        ngay_cap_nhat = NOW()
    WHERE id = p_don_hang_id;

    INSERT INTO public.nhat_ky_don_hang(
      nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
      trang_thai_cu, trang_thai_moi, kho_id, ghi_chu, thoi_gian
    ) VALUES (
      v_nv.id, v_don.id, v_don.khach_hang_id,
      CASE WHEN v_moi = 'DA_GIAO_HANG'
        THEN 'Nhân viên giao hàng đã giao thành công'
        ELSE 'Nhân viên giao hàng đang giao' END,
      v_don.trang_thai, v_moi,
      COALESCE(v_nv.kho_hang_id, v_don.kho_dich_id),
      CASE WHEN v_moi = 'DA_GIAO_HANG' AND COALESCE(v_don.cod, 0) > 0
        THEN 'Đã thu hộ COD từ người nhận: ' || ROUND(v_don.cod) || 'đ (nộp về ' || COALESCE(v_ten_kho, 'kho') || ')'
        ELSE NULL END,
      NOW()
    );
  END IF;

  RETURN v_moi;
END;
$$;

REVOKE ALL ON FUNCTION public.nhan_vien_chang_cuoi_cong_viec_v2() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_chang_cuoi_cong_viec_v2() TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_lay_hang_lich_su() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_lay_hang_lich_su() TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_lay_hang_nhan_don(BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_lay_hang_nhan_don(BIGINT) TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_lay_hang_xac_nhan_minh_chung(
  BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_lay_hang_xac_nhan_minh_chung(
  BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_chang_cuoi_xac_nhan(BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_chang_cuoi_xac_nhan(BIGINT) TO authenticated;

NOTIFY pgrst, 'reload schema';
