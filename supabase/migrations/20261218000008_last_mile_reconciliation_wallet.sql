-- ============================================================================
-- VINEXPRESS - Kích hoạt VÍ ĐỐI SOÁT cho Nhân viên lấy hàng (NHAN_VIEN_LAY_HANG)
-- và Nhân viên giao hàng chặng cuối (NHAN_VIEN_GIAO_HANG).
--
-- Nguyên tắc nghiệp vụ:
-- • Hai vai trò này vẫn hưởng LƯƠNG THÁNG cố định:
--     - KHÔNG tự động cộng % phí vận chuyển (THU_NHAP_GIAO_HANG) vào ví.
--     - KHÔNG có điểm vi phạm.
-- • Ví đối soát dùng để Nạp tiền (QR ngân hàng), Rút tiền (>= 50.000đ, Admin duyệt)
--   và đối soát tự động khoản tiền mặt thu từ khách:
--     1. NHAN_VIEN_LAY_HANG: Đơn không COD trả TIEN_MAT (CHUA_THANH_TOAN)
--        -> Kiểm tra ví đủ phi_van_chuyen -> Trừ ví TRU_PHI_LAY_HANG
--        -> Đánh dấu don_hang.trang_thai_thanh_toan = 'DA_THANH_TOAN'.
--     2. NHAN_VIEN_GIAO_HANG: Đơn có COD (> 0)
--        -> Kiểm tra ví đủ cod -> Gọi tam_giu_cod_vi_shipper()
--        -> Trừ ví TRU_COD của nhân viên & cộng NHAN_COD ngay vào ví người gửi.
--
-- File này tự chứa đầy đủ các hàm (an toàn chạy độc lập hoặc sau 20261218000007).
-- ============================================================================

ALTER TABLE public.giao_dich_vi
  DROP CONSTRAINT IF EXISTS giao_dich_vi_loai_check;
ALTER TABLE public.giao_dich_vi
  DROP CONSTRAINT IF EXISTS chk_giao_dich_vi_loai;
ALTER TABLE public.giao_dich_vi
  ADD CONSTRAINT chk_giao_dich_vi_loai CHECK (loai IN (
    'NAP_TIEN', 'RUT_TIEN', 'YEU_CAU_RUT', 'HOAN_RUT',
    'TRU_COD', 'NHAN_COD', 'TAM_GIU_COD', 'HOAN_COD',
    'THU_NHAP_GIAO_HANG', 'TRU_PHI_LAY_HANG',
    'THANH_TOAN_DON_HANG', 'HOAN_THANH_TOAN_DON_HANG', 'DIEU_CHINH'
  ));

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

-- 2. Lịch sử lấy hàng kèm số tiền mặt đã đối soát trừ ví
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

-- 3. Kiểm tra số dư ví đối soát cho Nhân viên lấy hàng trước khi chụp ảnh lấy hàng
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
  v_don public.don_hang%ROWTYPE;
  v_so_du NUMERIC := 0;
  v_can_doi_soat NUMERIC := 0;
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

  SELECT * INTO v_don
  FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id;

  IF NOT FOUND OR v_don.trang_thai <> 'CHO_LAY_HANG' THEN
    RAISE EXCEPTION 'Đơn hàng không còn ở trạng thái chờ lấy hàng';
  END IF;

  IF v_don.nhan_vien_lay_hang_id IS DISTINCT FROM v_nv_id
     AND NOT (
       v_don.nhan_vien_lay_hang_id IS NULL
       AND public.don_thuoc_khu_vuc_di_nhan_vien_lay_hang(v_don.id, v_nv_id)
     ) THEN
    RAISE EXCEPTION 'Đơn hàng không thuộc khu vực phụ trách của bạn';
  END IF;

  v_can_doi_soat := CASE
    WHEN UPPER(COALESCE(v_don.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'TIEN_MAT'
         AND COALESCE(v_don.cod, 0) <= 0
         AND UPPER(COALESCE(v_don.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'CHUA_THANH_TOAN'
      THEN GREATEST(COALESCE(v_don.phi_van_chuyen, 0), 0)
    ELSE 0
  END;

  SELECT COALESCE(v.so_du, 0) INTO v_so_du
  FROM public.vi v
  WHERE v.nhan_vien_id = v_nv_id;
  v_so_du := COALESCE(v_so_du, 0);

  RETURN jsonb_build_object(
    'so_tien_can_doi_soat', v_can_doi_soat,
    'so_du', v_so_du,
    'du_tien', v_so_du >= v_can_doi_soat
  );
END;
$$;

-- 4. Kiểm tra số dư ví đối soát COD cho Nhân viên giao hàng trước khi hoàn tất giao
CREATE OR REPLACE FUNCTION public.kiem_tra_vi_nhan_vien_giao_hang(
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
  v_don public.don_hang%ROWTYPE;
  v_so_du NUMERIC := 0;
  v_can_doi_soat NUMERIC := 0;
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

  SELECT * INTO v_don
  FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id;

  IF NOT FOUND OR v_don.nhan_vien_giao_hang_id IS DISTINCT FROM v_nv_id THEN
    RAISE EXCEPTION 'Đơn hàng không thuộc phạm vi giao hàng của bạn';
  END IF;

  v_can_doi_soat := GREATEST(COALESCE(v_don.cod, 0), 0);

  SELECT COALESCE(v.so_du, 0) INTO v_so_du
  FROM public.vi v
  WHERE v.nhan_vien_id = v_nv_id;
  v_so_du := COALESCE(v_so_du, 0);

  RETURN jsonb_build_object(
    'so_tien_can_doi_soat', v_can_doi_soat,
    'so_du', v_so_du,
    'du_tien', v_so_du >= v_can_doi_soat
  );
END;
$$;

-- 5. Xác nhận lấy hàng kèm ảnh minh chứng (<= 500m + ĐỐI SOÁT TRỪ VÍ TRU_PHI_LAY_HANG)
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
  v_vi_id BIGINT;
  v_so_du NUMERIC;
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

  -- Đối soát trừ ví nếu đơn không COD trả tiền mặt (KHÔNG cộng % thu nhập)
  IF UPPER(COALESCE(v_don.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'TIEN_MAT'
     AND COALESCE(v_don.cod, 0) <= 0
     AND UPPER(COALESCE(v_don.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'CHUA_THANH_TOAN' THEN
    v_thu_tien_mat := GREATEST(COALESCE(v_don.phi_van_chuyen, 0), 0);

    IF v_thu_tien_mat > 0 THEN
      PERFORM pg_advisory_xact_lock(v_don.id);
      INSERT INTO public.vi(nhan_vien_id)
      VALUES (v_nv.id)
      ON CONFLICT (nhan_vien_id) DO UPDATE
        SET nhan_vien_id = EXCLUDED.nhan_vien_id
      RETURNING id, so_du INTO v_vi_id, v_so_du;

      IF NOT EXISTS (
        SELECT 1 FROM public.giao_dich_vi gd
        WHERE gd.vi_id = v_vi_id
          AND gd.don_hang_id = v_don.id
          AND gd.loai = 'TRU_PHI_LAY_HANG'
      ) THEN
        IF COALESCE(v_so_du, 0) < v_thu_tien_mat THEN
          RAISE EXCEPTION
            'Số dư ví không đủ để đối soát phí vận chuyển. Cần %đ, số dư hiện tại %đ. Vui lòng nạp ví',
            ROUND(v_thu_tien_mat), ROUND(COALESCE(v_so_du, 0));
        END IF;

        UPDATE public.vi
        SET so_du = so_du - v_thu_tien_mat,
            ngay_cap_nhat = NOW()
        WHERE id = v_vi_id
        RETURNING so_du INTO v_so_du;

        INSERT INTO public.giao_dich_vi(
          vi_id, don_hang_id, loai, so_tien, so_du_sau, noi_dung
        ) VALUES (
          v_vi_id, v_don.id, 'TRU_PHI_LAY_HANG', v_thu_tien_mat, v_so_du,
          'Đối soát phí vận chuyển tiền mặt đã thu từ người gửi' || v_ghi_chu_voucher
        );
      END IF;

      v_ghi_chu_tien := 'Đã thu tiền mặt phí ship: ' || ROUND(v_thu_tien_mat)
        || 'đ và trừ ví đối soát' || v_ghi_chu_voucher;
    ELSE
      v_ghi_chu_tien := 'Phí vận chuyển 0đ sau ưu đãi (không thu tiền mặt)' || v_ghi_chu_voucher;
    END IF;
  ELSIF UPPER(COALESCE(v_don.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'VI'
        OR UPPER(COALESCE(v_don.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'DA_THANH_TOAN' THEN
    v_ghi_chu_tien := 'Khách đã thanh toán phí ship trước (không thu tiền mặt)' || v_ghi_chu_voucher;
  ELSE
    v_ghi_chu_tien := 'Đơn có COD ' || ROUND(COALESCE(v_don.cod, 0))
      || 'đ (thu tại đầu nhận, không thu tại điểm lấy)' || v_ghi_chu_voucher;
  END IF;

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
    v_nv.id, v_don.id, v_don.khach_hang_id,
    'Nhân viên lấy hàng đã nhận kiện và chụp minh chứng',
    v_don.trang_thai, 'DA_LAY_HANG', BTRIM(p_minh_chung),
    COALESCE(v_nv.kho_hang_id, v_don.kho_gui_id),
    'Khoảng cách xác nhận: ' || ROUND(v_khoang_cach_met) || ' m • ' || v_ghi_chu_tien
      || ' • Đang đưa kiện về ' || COALESCE(v_ten_kho, 'kho phụ trách'),
    p_vi_do, p_kinh_do, NOW()
  );

  RETURN 'DA_LAY_HANG';
END;
$$;

-- 6. Xác nhận dự phòng (nhận lấy hàng & giao hàng chặng cuối) có ĐỐI SOÁT VÍ ĐẦY ĐỦ:
--    • NHAN_VIEN_LAY_HANG: Trừ TRU_PHI_LAY_HANG cho đơn không COD trả TIEN_MAT.
--    • NHAN_VIEN_GIAO_HANG: Trừ TRU_COD và cộng NHAN_COD cho người gửi khi giao đơn COD.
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
  v_vi_id BIGINT;
  v_so_du NUMERIC;
  v_thu_tien_mat NUMERIC := 0;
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

    IF UPPER(COALESCE(v_don.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'TIEN_MAT'
       AND COALESCE(v_don.cod, 0) <= 0
       AND UPPER(COALESCE(v_don.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'CHUA_THANH_TOAN' THEN
      v_thu_tien_mat := GREATEST(COALESCE(v_don.phi_van_chuyen, 0), 0);

      IF v_thu_tien_mat > 0 THEN
        PERFORM pg_advisory_xact_lock(v_don.id);
        INSERT INTO public.vi(nhan_vien_id)
        VALUES (v_nv.id)
        ON CONFLICT (nhan_vien_id) DO UPDATE
          SET nhan_vien_id = EXCLUDED.nhan_vien_id
        RETURNING id, so_du INTO v_vi_id, v_so_du;

        IF NOT EXISTS (
          SELECT 1 FROM public.giao_dich_vi gd
          WHERE gd.vi_id = v_vi_id
            AND gd.don_hang_id = v_don.id
            AND gd.loai = 'TRU_PHI_LAY_HANG'
        ) THEN
          IF COALESCE(v_so_du, 0) < v_thu_tien_mat THEN
            RAISE EXCEPTION
              'Số dư ví không đủ để đối soát phí vận chuyển. Cần %đ, số dư hiện tại %đ. Vui lòng nạp ví',
              ROUND(v_thu_tien_mat), ROUND(COALESCE(v_so_du, 0));
          END IF;

          UPDATE public.vi
          SET so_du = so_du - v_thu_tien_mat, ngay_cap_nhat = NOW()
          WHERE id = v_vi_id
          RETURNING so_du INTO v_so_du;

          INSERT INTO public.giao_dich_vi(
            vi_id, don_hang_id, loai, so_tien, so_du_sau, noi_dung
          ) VALUES (
            v_vi_id, v_don.id, 'TRU_PHI_LAY_HANG', v_thu_tien_mat, v_so_du,
            'Đối soát phí vận chuyển tiền mặt đã thu từ người gửi'
          );
        END IF;
        v_ghi_chu := 'Đã thu tiền mặt phí ship: ' || ROUND(v_thu_tien_mat) || 'đ và trừ ví đối soát';
      ELSE
        v_ghi_chu := 'Phí vận chuyển 0đ sau ưu đãi';
      END IF;
    ELSIF UPPER(COALESCE(v_don.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'VI'
          OR UPPER(COALESCE(v_don.trang_thai_thanh_toan, 'CHUA_THANH_TOAN')) = 'DA_THANH_TOAN' THEN
      v_ghi_chu := 'Khách đã thanh toán trước (không thu tiền mặt)';
    ELSE
      v_ghi_chu := 'Đơn có COD ' || ROUND(COALESCE(v_don.cod, 0)) || 'đ (thu tại đầu nhận)';
    END IF;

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

    -- Giao hàng thành công có COD: trừ ví đối soát của NV giao hàng & cộng ngay cho người gửi
    IF v_moi = 'DA_GIAO_HANG' AND COALESCE(v_don.cod, 0) > 0 THEN
      PERFORM public.tam_giu_cod_vi_shipper(v_nv.id, v_don.id, v_don.cod);
    END IF;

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
        THEN 'Đã thu hộ COD ' || ROUND(v_don.cod) || 'đ, đã trừ ví đối soát và chuyển về ví người gửi'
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
REVOKE ALL ON FUNCTION public.kiem_tra_vi_nhan_vien_lay_hang(BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.kiem_tra_vi_nhan_vien_lay_hang(BIGINT) TO authenticated;
REVOKE ALL ON FUNCTION public.kiem_tra_vi_nhan_vien_giao_hang(BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.kiem_tra_vi_nhan_vien_giao_hang(BIGINT) TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_lay_hang_xac_nhan_minh_chung(
  BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_lay_hang_xac_nhan_minh_chung(
  BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_chang_cuoi_xac_nhan(BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_chang_cuoi_xac_nhan(BIGINT) TO authenticated;

NOTIFY pgrst, 'reload schema';
