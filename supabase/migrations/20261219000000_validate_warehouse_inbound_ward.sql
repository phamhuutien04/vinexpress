-- ============================================================================
-- VINEXPRESS - Kiểm tra chặt chẽ địa chỉ phường/xã khi NHẬP KHO & DỠ NHẬP KHO
--
-- Quy tắc nghiệp vụ:
-- • Khi nhân viên kho quét nhập kho (lẻ qua QR/mã vận đơn hoặc dỡ từ chuyến xe):
--   - Với KHO CẤP 2: Chỉ cho phép nhập kiện có địa chỉ thuộc đúng phường/xã
--     của chính kho cấp 2 đó.
--   - Với KHO CẤP 1: Cho phép nhập kiện có địa chỉ thuộc phường/xã của chính
--     kho cấp 1 đó HOẶC bất kỳ kho cấp 2 trực thuộc (kho_trung_tam_id = kho cấp 1).
-- • Phân biệt theo trạng thái đơn khi quét nhập kho lẻ (nhan_vien_kho_nhap_kien):
--   - DA_LAY_HANG: Chỉ kiểm tra địa chỉ NGƯỜI GỬI (chặn kho đích/kho lạ quét sớm).
--   - DANG_VAN_CHUYEN / DEN_KHO_TRUNG_CHUYEN: Kiểm tra NGƯỜI GỬI hoặc NGƯỜI NHẬN.
-- • Khi dỡ nhập kho từ chuyến xe (nhan_vien_kho_quet_kien_chuyen, 'NHAP_KHO'):
--   - Kiểm tra cả tuyến chặng đến kho lẫn địa chỉ NGƯỜI GỬI / NGƯỜI NHẬN thuộc
--     phường/xã của kho mình hoặc kho cấp 2 trực thuộc.
--
-- An toàn chạy trực tiếp trong Supabase SQL Editor, không xóa dữ liệu hiện có.
-- ============================================================================

-- 1. Chuẩn hóa tên đơn vị hành chính để so khớp không phân biệt dấu/tiền tố
CREATE OR REPLACE FUNCTION public.chuan_hoa_ten_hanh_chinh(p_text TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
PARALLEL SAFE
SET search_path = public
AS $$
  SELECT BTRIM(
    regexp_replace(
      regexp_replace(public.bo_dau_lower(COALESCE(p_text, '')), '\s+', ' ', 'g'),
      '^(phuong|xa|thi tran|tp\.?|thanh pho|tinh)\s+',
      ''
    )
  );
$$;

-- 2. Kiểm tra 1 địa chỉ / khu_vuc_id của đơn có khớp phường/xã của 1 kho cụ thể không
CREATE OR REPLACE FUNCTION public.dia_chi_khop_khu_vuc_kho(
  p_dia_chi TEXT,
  p_don_khu_vuc_id BIGINT,
  p_kho_id BIGINT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_kho_px TEXT;
  v_kho_tt TEXT;
  v_don_px TEXT;
  v_don_tt TEXT;
  v_addr_norm TEXT;
BEGIN
  IF p_kho_id IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT
    public.chuan_hoa_ten_hanh_chinh(kv.phuong_xa),
    public.chuan_hoa_ten_hanh_chinh(kv.tinh_thanh)
  INTO v_kho_px, v_kho_tt
  FROM public.kho_hang kh
  JOIN public.khu_vuc kv ON kv.id = kh.khu_vuc_id
  WHERE kh.id = p_kho_id;

  IF COALESCE(v_kho_px, '') = '' OR COALESCE(v_kho_tt, '') = '' THEN
    RETURN FALSE;
  END IF;

  -- Ưu tiên so khớp theo khu_vuc của đơn (hoặc phân tích từ địa chỉ)
  SELECT
    public.chuan_hoa_ten_hanh_chinh(kv.phuong_xa),
    public.chuan_hoa_ten_hanh_chinh(kv.tinh_thanh)
  INTO v_don_px, v_don_tt
  FROM public.khu_vuc kv
  WHERE kv.id = COALESCE(
    p_don_khu_vuc_id,
    public.tim_khu_vuc_theo_dia_chi(p_dia_chi)
  );

  IF COALESCE(v_don_px, '') <> '' AND COALESCE(v_don_tt, '') <> '' THEN
    IF v_don_px = v_kho_px AND v_don_tt = v_kho_tt THEN
      RETURN TRUE;
    END IF;
  END IF;

  -- Dự phòng: kiểm tra trực tiếp tên phường/xã và tỉnh/thành nằm trong chuỗi địa chỉ
  v_addr_norm := regexp_replace(public.bo_dau_lower(COALESCE(p_dia_chi, '')), '\s+', ' ', 'g');
  IF v_addr_norm = '' THEN
    RETURN FALSE;
  END IF;

  RETURN (
    v_addr_norm LIKE '%' || v_kho_px || '%'
    AND v_addr_norm LIKE '%' || v_kho_tt || '%'
  );
END;
$$;

-- 3. Kiểm tra địa chỉ có thuộc phường/xã của KHO NÀY hoặc KHO CẤP 2 trực thuộc (nếu là kho cấp 1)
CREATE OR REPLACE FUNCTION public.dia_chi_thuoc_kho_hoac_cap2(
  p_dia_chi TEXT,
  p_don_khu_vuc_id BIGINT,
  p_kho_id BIGINT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_cap_kho SMALLINT;
BEGIN
  IF p_kho_id IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT kh.cap_kho INTO v_cap_kho
  FROM public.kho_hang kh
  WHERE kh.id = p_kho_id;

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  -- Khớp chính phường/xã của kho hiện tại
  IF public.dia_chi_khop_khu_vuc_kho(p_dia_chi, p_don_khu_vuc_id, p_kho_id) THEN
    RETURN TRUE;
  END IF;

  -- Nếu là kho cấp 1: cho phép khớp thêm bất kỳ kho cấp 2 nào trực thuộc kho này
  IF v_cap_kho = 1 THEN
    RETURN EXISTS (
      SELECT 1
      FROM public.kho_hang kh2
      WHERE kh2.cap_kho = 2
        AND kh2.kho_trung_tam_id = p_kho_id
        AND kh2.trang_thai = 'HOAT_DONG'
        AND public.dia_chi_khop_khu_vuc_kho(p_dia_chi, p_don_khu_vuc_id, kh2.id)
    );
  END IF;

  RETURN FALSE;
END;
$$;

-- 4. Cập nhật RPC quét nhập kho lẻ (nhan_vien_kho_nhap_kien)
CREATE OR REPLACE FUNCTION public.nhan_vien_kho_nhap_kien(p_ma TEXT)
RETURNS VARCHAR
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_kho_nv RECORD;
  v_khop_gui BOOLEAN := FALSE;
  v_khop_nhan BOOLEAN := FALSE;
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

  SELECT kh.id, kh.ten_kho, kh.cap_kho, kv.phuong_xa, kv.tinh_thanh
  INTO v_kho_nv
  FROM public.kho_hang kh
  LEFT JOIN public.khu_vuc kv ON kv.id = kh.khu_vuc_id
  WHERE kh.id = v_nv.kho_hang_id;

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.ma_qr::TEXT = BTRIM(p_ma)
     OR UPPER(dh.ma_van_don) = UPPER(BTRIM(p_ma))
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy kiện hàng';
  END IF;

  IF v_don.kho_hien_tai_id = v_nv.kho_hang_id
     AND v_don.trang_thai IN ('DEN_KHO_TRUNG_CHUYEN', 'DEN_KHO_DICH') THEN
    RAISE EXCEPTION 'Kiện hàng đã được quét nhập tại kho này';
  END IF;

  IF v_don.trang_thai NOT IN ('DA_LAY_HANG', 'DANG_VAN_CHUYEN', 'DEN_KHO_TRUNG_CHUYEN') THEN
    RAISE EXCEPTION 'Trạng thái kiện hàng (%) không cho phép nhập kho', v_don.trang_thai;
  END IF;

  -- Kiểm tra thực tế địa chỉ phường/xã người gửi & người nhận theo kho hiện tại (hoặc kho cấp 2 trực thuộc)
  v_khop_gui := public.dia_chi_thuoc_kho_hoac_cap2(
    v_don.nguoi_gui_dia_chi,
    v_don.khu_vuc_lay_hang_id,
    v_nv.kho_hang_id
  );
  v_khop_nhan := public.dia_chi_thuoc_kho_hoac_cap2(
    v_don.nguoi_nhan_dia_chi,
    v_don.khu_vuc_giao_hang_id,
    v_nv.kho_hang_id
  );

  IF v_don.trang_thai = 'DA_LAY_HANG' THEN
    -- Đơn vừa lấy từ người gửi: bắt buộc khớp địa chỉ NGƯỜI GỬI (chặn kho đích/kho khác quét sớm)
    IF NOT v_khop_gui THEN
      RAISE EXCEPTION
        'Không thể nhập kho: địa chỉ người gửi (%) không thuộc phường/xã của % (%)%',
        v_don.nguoi_gui_dia_chi,
        COALESCE(v_kho_nv.ten_kho, 'kho này'),
        COALESCE(v_kho_nv.phuong_xa || ', ' || v_kho_nv.tinh_thanh, 'chưa gán khu vực'),
        CASE WHEN v_kho_nv.cap_kho = 1 THEN ' hoặc các kho cấp 2 trực thuộc' ELSE '' END;
    END IF;
  ELSE
    -- Đơn đang luân chuyển: phải khớp địa chỉ NGƯỜI GỬI hoặc NGƯỜI NHẬN
    IF NOT (v_khop_gui OR v_khop_nhan) THEN
      RAISE EXCEPTION
        'Không thể nhập kho: cả địa chỉ người gửi (%) và người nhận (%) đều không thuộc phường/xã của % (%)%',
        v_don.nguoi_gui_dia_chi,
        v_don.nguoi_nhan_dia_chi,
        COALESCE(v_kho_nv.ten_kho, 'kho này'),
        COALESCE(v_kho_nv.phuong_xa || ', ' || v_kho_nv.tinh_thanh, 'chưa gán khu vực'),
        CASE WHEN v_kho_nv.cap_kho = 1 THEN ' hoặc các kho cấp 2 trực thuộc' ELSE '' END;
    END IF;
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
    'Đã xác minh địa chỉ khớp phạm vi ' || COALESCE(v_kho_nv.ten_kho, 'kho')
  );

  RETURN 'DA_NHAP_KHO';
END;
$$;

-- 5. Cập nhật RPC quét xếp/dỡ kiện theo chuyến (thêm kiểm tra phường/xã khi dỡ NHAP_KHO)
CREATE OR REPLACE FUNCTION public.nhan_vien_kho_quet_kien_chuyen(
  p_chuyen_xe_id BIGINT,
  p_ma TEXT,
  p_thao_tac TEXT
)
RETURNS VARCHAR
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_kho_nv RECORD;
  v_don public.don_hang%ROWTYPE;
  v_chang public.chuyen_xe_chang%ROWTYPE;
  v_chang_do public.chuyen_xe_chang%ROWTYPE;
  v_thao_tac TEXT;
  v_trang_thai VARCHAR;
  v_ma_chuyen VARCHAR;
  v_trang_thai_moi VARCHAR;
  v_hanh_dong TEXT;
  v_ghi_chu TEXT;
  v_khop_gui BOOLEAN := FALSE;
  v_khop_nhan BOOLEAN := FALSE;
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

  SELECT kh.id, kh.ten_kho, kh.cap_kho, kv.phuong_xa, kv.tinh_thanh
  INTO v_kho_nv
  FROM public.kho_hang kh
  LEFT JOIN public.khu_vuc kv ON kv.id = kh.khu_vuc_id
  WHERE kh.id = v_nv.kho_hang_id;

  SELECT ma_chuyen INTO v_ma_chuyen
  FROM public.chuyen_xe
  WHERE id = p_chuyen_xe_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy chuyến xe';
  END IF;

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.ma_qr::TEXT = BTRIM(p_ma)
     OR UPPER(dh.ma_van_don) = UPPER(BTRIM(p_ma))
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy kiện hàng';
  END IF;

  v_thao_tac := UPPER(BTRIM(p_thao_tac));

  IF v_thao_tac = 'XEP_LEN_XE' THEN
    SELECT c.* INTO v_chang
    FROM public.chuyen_xe_chang c
    WHERE c.chuyen_xe_id = p_chuyen_xe_id
      AND c.kho_di_id = v_nv.kho_hang_id
      AND c.trang_thai = 'CHO_KHOI_HANH'
    ORDER BY c.thu_tu_chuyen
    LIMIT 1;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Chuyến xe không có chặng chờ khởi hành từ kho của bạn';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.niem_phong_xe np
      WHERE np.chuyen_xe_id = p_chuyen_xe_id
        AND np.trang_thai = 'DA_NIEM_PHONG'
    ) THEN
      RAISE EXCEPTION 'Xe đã niêm phong, không thể xếp thêm kiện';
    END IF;

    IF v_don.kho_hien_tai_id IS DISTINCT FROM v_nv.kho_hang_id THEN
      RAISE EXCEPTION 'Kiện hàng chưa có trong kho này';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.chi_tiet_chuyen_xe ct
      WHERE ct.chuyen_xe_id = p_chuyen_xe_id
        AND ct.don_hang_id = v_don.id
        AND ct.trang_thai = 'DA_XEP_HANG'
    ) THEN
      RAISE EXCEPTION 'Kiện hàng đã được quét xếp lên chuyến xe này';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.chi_tiet_chuyen_xe ct
      JOIN public.chuyen_xe cx ON cx.id = ct.chuyen_xe_id
      WHERE ct.don_hang_id = v_don.id
        AND cx.id <> p_chuyen_xe_id
        AND cx.trang_thai IN ('CHO_KHOI_HANH', 'DANG_XEP_HANG', 'DANG_DI')
        AND ct.trang_thai = 'DA_XEP_HANG'
    ) THEN
      RAISE EXCEPTION 'Kiện hàng đã thuộc chuyến xe khác';
    END IF;

    SELECT c_do.* INTO v_chang_do
    FROM public.chuyen_xe_chang c_do
    LEFT JOIN public.kho_hang k_dich ON k_dich.id = v_don.kho_dich_id
    WHERE c_do.chuyen_xe_id = p_chuyen_xe_id
      AND c_do.thu_tu_chuyen >= v_chang.thu_tu_chuyen
      AND c_do.trang_thai = 'CHO_KHOI_HANH'
      AND (
        c_do.kho_den_id = v_don.kho_dich_id
        OR c_do.kho_den_id = v_don.kho_trung_tam_dich_id
        OR (k_dich.cap_kho = 2 AND k_dich.kho_trung_tam_id = c_do.kho_den_id)
      )
    ORDER BY c_do.thu_tu_chuyen
    LIMIT 1;

    IF NOT FOUND THEN
      SELECT c_cuoi.* INTO v_chang_do
      FROM public.chuyen_xe_chang c_cuoi
      WHERE c_cuoi.chuyen_xe_id = p_chuyen_xe_id
        AND c_cuoi.thu_tu_chuyen >= v_chang.thu_tu_chuyen
        AND c_cuoi.trang_thai = 'CHO_KHOI_HANH'
      ORDER BY c_cuoi.thu_tu_chuyen DESC
      LIMIT 1;
    END IF;

    IF v_chang_do.id IS NULL THEN
      v_chang_do := v_chang;
    END IF;

    INSERT INTO public.chi_tiet_chuyen_xe (
      chuyen_xe_id, don_hang_id, chuyen_xe_chang_id, trang_thai, da_quet_nhap_kho
    ) VALUES (
      p_chuyen_xe_id, v_don.id, v_chang_do.id, 'DA_XEP_HANG', FALSE
    )
    ON CONFLICT (chuyen_xe_id, don_hang_id) DO UPDATE
      SET chuyen_xe_chang_id = EXCLUDED.chuyen_xe_chang_id,
          trang_thai = 'DA_XEP_HANG',
          da_quet_nhap_kho = FALSE,
          ngay_xep_hang = NOW(),
          ngay_do_hang = NULL;

    UPDATE public.chuyen_xe
    SET trang_thai = 'DANG_XEP_HANG', ngay_cap_nhat = NOW()
    WHERE id = p_chuyen_xe_id
      AND trang_thai IN ('CHO_KHOI_HANH', 'DA_DEN');

    v_trang_thai := 'DA_XEP_HANG';
    v_trang_thai_moi := v_don.trang_thai;
    v_hanh_dong := 'Nhân viên kho đã quét xếp kiện lên xe';
    v_ghi_chu := 'Đã xếp kiện vào chuyến ' || COALESCE(v_ma_chuyen, '#' || p_chuyen_xe_id::TEXT);

  ELSIF v_thao_tac = 'NHAP_KHO' THEN
    SELECT c.* INTO v_chang
    FROM public.chuyen_xe_chang c
    WHERE c.chuyen_xe_id = p_chuyen_xe_id
      AND c.kho_den_id = v_nv.kho_hang_id
      AND c.trang_thai = 'DA_DEN'
    ORDER BY c.thu_tu_chuyen DESC
    LIMIT 1;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Chuyến xe chưa đến kho của bạn';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.niem_phong_xe np
      WHERE np.chuyen_xe_id = p_chuyen_xe_id
        AND np.trang_thai = 'DA_NIEM_PHONG'
    ) THEN
      RAISE EXCEPTION 'Hãy mở niêm phong xe trước khi quét dỡ kiện';
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM public.chi_tiet_chuyen_xe ct
      WHERE ct.chuyen_xe_id = p_chuyen_xe_id
        AND ct.don_hang_id = v_don.id
        AND (ct.chuyen_xe_chang_id = v_chang.id OR ct.chuyen_xe_chang_id IS NULL)
    ) THEN
      RAISE EXCEPTION 'Kiện hàng không thuộc chặng dỡ tại kho này';
    END IF;

    -- Xác minh địa chỉ người gửi/người nhận thuộc phường/xã kho này hoặc kho cấp 2 trực thuộc
    v_khop_gui := public.dia_chi_thuoc_kho_hoac_cap2(
      v_don.nguoi_gui_dia_chi,
      v_don.khu_vuc_lay_hang_id,
      v_nv.kho_hang_id
    );
    v_khop_nhan := public.dia_chi_thuoc_kho_hoac_cap2(
      v_don.nguoi_nhan_dia_chi,
      v_don.khu_vuc_giao_hang_id,
      v_nv.kho_hang_id
    );
    IF NOT (v_khop_gui OR v_khop_nhan) THEN
      RAISE EXCEPTION
        'Không thể dỡ nhập kho: cả địa chỉ người gửi (%) và người nhận (%) đều không thuộc phường/xã của % (%)%',
        v_don.nguoi_gui_dia_chi,
        v_don.nguoi_nhan_dia_chi,
        COALESCE(v_kho_nv.ten_kho, 'kho này'),
        COALESCE(v_kho_nv.phuong_xa || ', ' || v_kho_nv.tinh_thanh, 'chưa gán khu vực'),
        CASE WHEN v_kho_nv.cap_kho = 1 THEN ' hoặc các kho cấp 2 trực thuộc' ELSE '' END;
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.quet_nhap_kho_chang qn
      WHERE qn.chuyen_xe_chang_id = v_chang.id
        AND qn.don_hang_id = v_don.id
    ) THEN
      RAISE EXCEPTION 'Kiện hàng đã được quét dỡ tại kho này';
    END IF;

    UPDATE public.chi_tiet_chuyen_xe
    SET chuyen_xe_chang_id = v_chang.id,
        trang_thai = 'DA_DO_HANG',
        da_quet_nhap_kho = TRUE,
        ngay_do_hang = NOW()
    WHERE chuyen_xe_id = p_chuyen_xe_id
      AND don_hang_id = v_don.id;

    INSERT INTO public.quet_nhap_kho_chang (
      chuyen_xe_chang_id, don_hang_id, kho_hang_id, nhan_vien_id, quet_luc
    ) VALUES (
      v_chang.id, v_don.id, v_nv.kho_hang_id, v_nv.id, NOW()
    )
    ON CONFLICT (chuyen_xe_chang_id, don_hang_id) DO NOTHING;

    v_trang_thai_moi := CASE
      WHEN v_don.kho_dich_id = v_nv.kho_hang_id THEN 'DEN_KHO_DICH'
      ELSE 'DEN_KHO_TRUNG_CHUYEN'
    END;

    UPDATE public.don_hang
    SET kho_hien_tai_id = v_nv.kho_hang_id,
        nhan_vien_hien_tai_id = v_nv.id,
        trang_thai = v_trang_thai_moi,
        ngay_cap_nhat = NOW()
    WHERE id = v_don.id;

    v_trang_thai := 'DA_NHAP_KHO';
    v_hanh_dong := 'Nhân viên kho đã quét dỡ kiện từ xe';
    v_ghi_chu := 'Đã dỡ kiện từ chuyến ' || COALESCE(v_ma_chuyen, '#' || p_chuyen_xe_id::TEXT);
  ELSE
    RAISE EXCEPTION 'Thao tác quét không hợp lệ';
  END IF;

  INSERT INTO public.nhat_ky_don_hang (
    nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
    trang_thai_cu, trang_thai_moi, kho_id, ghi_chu
  ) VALUES (
    v_nv.id, v_don.id, v_don.khach_hang_id, v_hanh_dong,
    v_don.trang_thai, v_trang_thai_moi, v_nv.kho_hang_id, v_ghi_chu
  );

  RETURN v_trang_thai;
END;
$$;

REVOKE ALL ON FUNCTION public.dia_chi_khop_khu_vuc_kho(TEXT, BIGINT, BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dia_chi_khop_khu_vuc_kho(TEXT, BIGINT, BIGINT) TO authenticated;
REVOKE ALL ON FUNCTION public.dia_chi_thuoc_kho_hoac_cap2(TEXT, BIGINT, BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.dia_chi_thuoc_kho_hoac_cap2(TEXT, BIGINT, BIGINT) TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_nhap_kien(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_nhap_kien(TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_quet_kien_chuyen(BIGINT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_quet_kien_chuyen(BIGINT, TEXT, TEXT) TO authenticated;

NOTIFY pgrst, 'reload schema';
