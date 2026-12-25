-- ============================================================================
-- VINEXPRESS - Kiểm tra chặt chẽ phạm vi kho & phường/xã khi QUÉT MÃ / NHẬP KHO
--
-- Một kiện hàng ĐƯỢC PHÉP nhập kho / dỡ nhập kho tại kho W khi thỏa MỘT trong 2:
--   1. Kho trên đơn (kho_gui / kho_trung_tam_gui, hoặc kho_dich / kho_trung_tam_dich
--      khi luân chuyển / dỡ chuyến) thuộc chính kho W hoặc kho cấp 2 CON của W
--      (khi W là kho cấp 1).
--   2. Địa chỉ người gửi (người lấy) hoặc người nhận (khi luân chuyển / dỡ chuyến)
--      thuộc đúng phường/xã + tỉnh/thành của kho W hoặc kho cấp 2 CON của W.
--
-- Riêng đơn mới DA_LAY_HANG (vừa lấy từ người gửi) khi quét nhập kho lẻ:
--   • Chỉ kiểm tra phía GỬI (kho_gui / kho_trung_tam_gui hoặc địa chỉ người gửi)
--     để chặn kho đích / kho lạ quét nhận sớm.
--
-- Áp dụng cho cả:
--   • public.nhan_vien_kho_nhap_kien(p_ma)
--   • public.nhan_vien_kho_quet_kien_chuyen(p_chuyen_xe_id, p_ma, 'NHAP_KHO')
--
-- An toàn chạy lại trực tiếp trong Supabase SQL Editor (không xóa dữ liệu).
-- ============================================================================

-- 1. Chuẩn hóa tên đơn vị hành chính (bỏ dấu, bỏ tiền tố Phường/Xã/TP/Tỉnh)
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

-- 2. Kiểm tra địa chỉ / khu_vuc_id của đơn có khớp phường/xã của 1 kho cụ thể không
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

-- 3. Kiểm tra địa chỉ có thuộc phường/xã của KHO NÀY hoặc KHO CẤP 2 CON (nếu là kho cấp 1)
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

  IF public.dia_chi_khop_khu_vuc_kho(p_dia_chi, p_don_khu_vuc_id, p_kho_id) THEN
    RETURN TRUE;
  END IF;

  IF v_cap_kho = 1 THEN
    RETURN EXISTS (
      SELECT 1
      FROM public.kho_hang kh2
      WHERE kh2.cap_kho = 2
        AND kh2.kho_trung_tam_id = p_kho_id
        AND public.dia_chi_khop_khu_vuc_kho(p_dia_chi, p_don_khu_vuc_id, kh2.id)
    );
  END IF;

  RETURN FALSE;
END;
$$;

-- 4. Kiểm tra tổng hợp: KHO TRÊN ĐƠN thuộc hệ thống kho mình quản lý (mình / cấp 2 con)
--    HOẶC ĐỊA CHỈ người lấy / người nhận thuộc phường kho mình hoặc kho cấp 2 con
CREATE OR REPLACE FUNCTION public.don_thuoc_pham_vi_kho_nhap(
  p_don_hang_id BIGINT,
  p_kho_id BIGINT,
  p_chi_kiem_tra_gui BOOLEAN DEFAULT FALSE
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_don public.don_hang%ROWTYPE;
  v_cap_kho SMALLINT;
  v_kho_tt_gui_id BIGINT;
  v_kho_tt_dich_id BIGINT;
BEGIN
  IF p_don_hang_id IS NULL OR p_kho_id IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  SELECT kh.cap_kho INTO v_cap_kho
  FROM public.kho_hang kh
  WHERE kh.id = p_kho_id;
  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  SELECT COALESCE(v_don.kho_trung_tam_gui_id, kh.kho_trung_tam_id)
  INTO v_kho_tt_gui_id
  FROM public.kho_hang kh
  WHERE kh.id = v_don.kho_gui_id;

  SELECT COALESCE(v_don.kho_trung_tam_dich_id, kh.kho_trung_tam_id)
  INTO v_kho_tt_dich_id
  FROM public.kho_hang kh
  WHERE kh.id = v_don.kho_dich_id;

  -- (1) Kho gửi thuộc chính kho này hoặc kho cấp 2 con của kho cấp 1 này
  IF v_don.kho_gui_id = p_kho_id
     OR (
       v_cap_kho = 1 AND (
         COALESCE(v_don.kho_trung_tam_gui_id, v_kho_tt_gui_id) = p_kho_id
         OR EXISTS (
           SELECT 1 FROM public.kho_hang kh2
           WHERE kh2.id = v_don.kho_gui_id
             AND kh2.cap_kho = 2
             AND kh2.kho_trung_tam_id = p_kho_id
         )
       )
     ) THEN
    RETURN TRUE;
  END IF;

  -- (2) Địa chỉ người gửi / người lấy thuộc phường kho mình hoặc kho cấp 2 con
  IF public.dia_chi_thuoc_kho_hoac_cap2(
    v_don.nguoi_gui_dia_chi,
    v_don.khu_vuc_lay_hang_id,
    p_kho_id
  ) THEN
    RETURN TRUE;
  END IF;

  -- Đơn mới DA_LAY_HANG: chỉ chấp nhận phía gửi (chặn kho đích / kho lạ quét sớm)
  IF p_chi_kiem_tra_gui THEN
    RETURN FALSE;
  END IF;

  -- (3) Kho đích thuộc chính kho này hoặc kho cấp 2 con của kho cấp 1 này
  IF v_don.kho_dich_id = p_kho_id
     OR (
       v_cap_kho = 1 AND (
         COALESCE(v_don.kho_trung_tam_dich_id, v_kho_tt_dich_id) = p_kho_id
         OR EXISTS (
           SELECT 1 FROM public.kho_hang kh2
           WHERE kh2.id = v_don.kho_dich_id
             AND kh2.cap_kho = 2
             AND kh2.kho_trung_tam_id = p_kho_id
         )
       )
     ) THEN
    RETURN TRUE;
  END IF;

  -- (4) Địa chỉ người nhận thuộc phường kho mình hoặc kho cấp 2 con
  RETURN public.dia_chi_thuoc_kho_hoac_cap2(
    v_don.nguoi_nhan_dia_chi,
    v_don.khu_vuc_giao_hang_id,
    p_kho_id
  );
END;
$$;

-- 5. RPC quét nhập kho lẻ (QR / mã vận đơn) — tự đồng bộ luôn chặng xe DA_DEN nếu có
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
  v_chang_den RECORD;
  v_has_pending_trip BOOLEAN := FALSE;
  v_trang_thai_moi VARCHAR;
  v_hanh_dong TEXT;
  v_ghi_chu TEXT;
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

  -- Tìm chặng xe đã đến kho này nhưng chưa ghi nhận dỡ kiện
  SELECT
    c.id AS chang_id,
    c.chuyen_xe_id,
    cx.ma_chuyen,
    EXISTS (
      SELECT 1 FROM public.niem_phong_xe np
      WHERE np.chuyen_xe_id = cx.id
        AND np.trang_thai = 'DA_NIEM_PHONG'
    ) AS da_niem_phong
  INTO v_chang_den
  FROM public.chi_tiet_chuyen_xe ct
  JOIN public.chuyen_xe cx ON cx.id = ct.chuyen_xe_id
  JOIN public.chuyen_xe_chang c ON c.chuyen_xe_id = cx.id
  WHERE ct.don_hang_id = v_don.id
    AND (ct.chuyen_xe_chang_id = c.id OR ct.chuyen_xe_chang_id IS NULL)
    AND c.kho_den_id = v_nv.kho_hang_id
    AND c.trang_thai = 'DA_DEN'
    AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
    AND NOT EXISTS (
      SELECT 1 FROM public.quet_nhap_kho_chang qn
      WHERE qn.chuyen_xe_chang_id = c.id
        AND qn.don_hang_id = v_don.id
    )
  ORDER BY c.thu_tu_chuyen DESC, ct.id DESC
  LIMIT 1;
  v_has_pending_trip := FOUND;

  IF v_has_pending_trip AND v_chang_den.da_niem_phong THEN
    RAISE EXCEPTION 'Hãy mở niêm phong xe trước khi quét dỡ kiện';
  END IF;

  IF v_don.kho_hien_tai_id = v_nv.kho_hang_id
     AND v_don.trang_thai IN ('DEN_KHO_TRUNG_CHUYEN', 'DEN_KHO_DICH') THEN
    IF v_has_pending_trip THEN
      -- Đơn đã nhập kho lẻ trước đó nhưng chưa đồng bộ trạng thái dỡ trên chuyến xe
      UPDATE public.chi_tiet_chuyen_xe
      SET chuyen_xe_chang_id = v_chang_den.chang_id,
          trang_thai = 'DA_DO_HANG',
          da_quet_nhap_kho = TRUE,
          ngay_do_hang = NOW()
      WHERE chuyen_xe_id = v_chang_den.chuyen_xe_id
        AND don_hang_id = v_don.id;

      INSERT INTO public.quet_nhap_kho_chang (
        chuyen_xe_chang_id, don_hang_id, kho_hang_id, nhan_vien_id, quet_luc
      ) VALUES (
        v_chang_den.chang_id, v_don.id, v_nv.kho_hang_id, v_nv.id, NOW()
      )
      ON CONFLICT (chuyen_xe_chang_id, don_hang_id) DO NOTHING;

      INSERT INTO public.nhat_ky_don_hang (
        nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
        trang_thai_cu, trang_thai_moi, kho_id, ghi_chu
      ) VALUES (
        v_nv.id, v_don.id, v_don.khach_hang_id,
        'Nhân viên kho đã quét dỡ kiện từ xe',
        v_don.trang_thai, v_don.trang_thai, v_nv.kho_hang_id,
        'Đã đồng bộ dỡ kiện từ chuyến ' || COALESCE(v_chang_den.ma_chuyen, '#' || v_chang_den.chuyen_xe_id::TEXT)
      );

      RETURN 'DA_NHAP_KHO';
    END IF;
    RAISE EXCEPTION 'Kiện hàng đã được quét nhập tại kho này';
  END IF;

  IF v_don.trang_thai NOT IN ('DA_LAY_HANG', 'DANG_VAN_CHUYEN', 'DEN_KHO_TRUNG_CHUYEN') THEN
    RAISE EXCEPTION 'Trạng thái kiện hàng (%) không cho phép nhập kho', v_don.trang_thai;
  END IF;

  IF NOT public.don_thuoc_pham_vi_kho_nhap(
    v_don.id,
    v_nv.kho_hang_id,
    v_don.trang_thai = 'DA_LAY_HANG'
  ) THEN
    IF v_don.trang_thai = 'DA_LAY_HANG' THEN
      RAISE EXCEPTION
        'Không thể nhập kho: kho gửi và địa chỉ người gửi (%) không thuộc % (%)%',
        v_don.nguoi_gui_dia_chi,
        COALESCE(v_kho_nv.ten_kho, 'kho này'),
        COALESCE(v_kho_nv.phuong_xa || ', ' || v_kho_nv.tinh_thanh, 'chưa gán khu vực'),
        CASE WHEN v_kho_nv.cap_kho = 1 THEN ' hoặc các kho cấp 2 trực thuộc' ELSE '' END;
    ELSE
      RAISE EXCEPTION
        'Không thể nhập kho: kho trên đơn và địa chỉ gửi/nhận (% / %) đều không thuộc % (%)%',
        v_don.nguoi_gui_dia_chi,
        v_don.nguoi_nhan_dia_chi,
        COALESCE(v_kho_nv.ten_kho, 'kho này'),
        COALESCE(v_kho_nv.phuong_xa || ', ' || v_kho_nv.tinh_thanh, 'chưa gán khu vực'),
        CASE WHEN v_kho_nv.cap_kho = 1 THEN ' hoặc các kho cấp 2 trực thuộc' ELSE '' END;
    END IF;
  END IF;

  IF v_has_pending_trip THEN
    UPDATE public.chi_tiet_chuyen_xe
    SET chuyen_xe_chang_id = v_chang_den.chang_id,
        trang_thai = 'DA_DO_HANG',
        da_quet_nhap_kho = TRUE,
        ngay_do_hang = NOW()
    WHERE chuyen_xe_id = v_chang_den.chuyen_xe_id
      AND don_hang_id = v_don.id;

    INSERT INTO public.quet_nhap_kho_chang (
      chuyen_xe_chang_id, don_hang_id, kho_hang_id, nhan_vien_id, quet_luc
    ) VALUES (
      v_chang_den.chang_id, v_don.id, v_nv.kho_hang_id, v_nv.id, NOW()
    )
    ON CONFLICT (chuyen_xe_chang_id, don_hang_id) DO NOTHING;

    v_hanh_dong := 'Nhân viên kho đã quét dỡ kiện từ xe';
    v_ghi_chu := 'Đã dỡ kiện từ chuyến ' || COALESCE(v_chang_den.ma_chuyen, '#' || v_chang_den.chuyen_xe_id::TEXT);
  ELSE
    v_hanh_dong := 'Nhân viên kho đã quét nhập kiện';
    v_ghi_chu := 'Đã xác minh thuộc phạm vi ' || COALESCE(v_kho_nv.ten_kho, 'kho');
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
    v_hanh_dong,
    v_don.trang_thai, v_trang_thai_moi, v_nv.kho_hang_id,
    v_ghi_chu
  );

  RETURN 'DA_NHAP_KHO';
END;
$$;

-- 6. RPC quét mã kiện hàng theo chuyến (xếp lên xe / dỡ nhập kho)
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

    -- Cho phép nếu kho trên đơn thuộc hệ thống kho mình quản lý (mình / cấp 2 con)
    -- HOẶC địa chỉ người gửi/nhận thuộc phường kho mình / kho cấp 2 con
    IF NOT public.don_thuoc_pham_vi_kho_nhap(v_don.id, v_nv.kho_hang_id, FALSE) THEN
      RAISE EXCEPTION
        'Không thể dỡ nhập kho: kho trên đơn và địa chỉ gửi/nhận (% / %) đều không thuộc % (%)%',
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
REVOKE ALL ON FUNCTION public.don_thuoc_pham_vi_kho_nhap(BIGINT, BIGINT, BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.don_thuoc_pham_vi_kho_nhap(BIGINT, BIGINT, BOOLEAN) TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_nhap_kien(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_nhap_kien(TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_quet_kien_chuyen(BIGINT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_quet_kien_chuyen(BIGINT, TEXT, TEXT) TO authenticated;

-- 7. Đồng bộ dữ liệu cho các kiện đã quét nhập kho lẻ trước đó nhưng chưa cập nhật
--    trạng thái dỡ trên chặng chuyến xe đã đến (ví dụ VEXE9079584A3B8, VEX168A41E75D69)
WITH pending_sync AS (
  SELECT DISTINCT ON (c.id, ct.don_hang_id)
    ct.chuyen_xe_id,
    c.id AS chang_id,
    ct.don_hang_id,
    c.kho_den_id,
    nk.nhan_vien_id,
    nk.thoi_gian
  FROM public.chi_tiet_chuyen_xe ct
  JOIN public.chuyen_xe cx ON cx.id = ct.chuyen_xe_id
  JOIN public.chuyen_xe_chang c ON c.chuyen_xe_id = cx.id
  JOIN public.don_hang dh ON dh.id = ct.don_hang_id
  JOIN public.nhat_ky_don_hang nk
    ON nk.don_hang_id = ct.don_hang_id
   AND nk.kho_id = c.kho_den_id
   AND nk.hanh_dong = 'Nhân viên kho đã quét nhập kiện'
   AND nk.thoi_gian >= ct.ngay_xep_hang
  WHERE (ct.chuyen_xe_chang_id = c.id OR ct.chuyen_xe_chang_id IS NULL)
    AND c.trang_thai = 'DA_DEN'
    AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
    AND dh.kho_hien_tai_id = c.kho_den_id
    AND dh.trang_thai IN ('DEN_KHO_TRUNG_CHUYEN', 'DEN_KHO_DICH')
    AND NOT EXISTS (
      SELECT 1 FROM public.quet_nhap_kho_chang qn
      WHERE qn.chuyen_xe_chang_id = c.id
        AND qn.don_hang_id = ct.don_hang_id
    )
  ORDER BY c.id, ct.don_hang_id, nk.thoi_gian DESC
),
upd AS (
  UPDATE public.chi_tiet_chuyen_xe ct
  SET chuyen_xe_chang_id = ps.chang_id,
      trang_thai = 'DA_DO_HANG',
      da_quet_nhap_kho = TRUE,
      ngay_do_hang = COALESCE(ct.ngay_do_hang, ps.thoi_gian, NOW())
  FROM pending_sync ps
  WHERE ct.chuyen_xe_id = ps.chuyen_xe_id
    AND ct.don_hang_id = ps.don_hang_id
  RETURNING ps.chang_id, ps.don_hang_id, ps.kho_den_id, ps.nhan_vien_id, ps.thoi_gian
)
INSERT INTO public.quet_nhap_kho_chang (
  chuyen_xe_chang_id, don_hang_id, kho_hang_id, nhan_vien_id, quet_luc
)
SELECT chang_id, don_hang_id, kho_den_id, nhan_vien_id, COALESCE(thoi_gian, NOW())
FROM upd
ON CONFLICT (chuyen_xe_chang_id, don_hang_id) DO NOTHING;

NOTIFY pgrst, 'reload schema';
