-- ============================================================================
-- VINEXPRESS - Bắt buộc Nhân viên giao hàng (NHAN_VIEN_GIAO_HANG, lương tháng)
-- phải chụp ảnh minh chứng trong phạm vi <= 500 m khi xác nhận DA_GIAO_HANG
-- (giống Nhân viên lấy hàng và Shipper chặng ngắn), đồng thời vẫn đối soát COD
-- qua Ví đối soát (tam_giu_cod_vi_shipper).
--
-- An toàn chạy trực tiếp trong Supabase SQL Editor, không xóa dữ liệu hiện có.
-- ============================================================================

-- 1. RPC xác nhận đã giao hàng kèm ảnh minh chứng (<= 500m + đối soát COD ví)
CREATE OR REPLACE FUNCTION public.nhan_vien_giao_hang_xac_nhan_minh_chung(
  p_don_hang_id BIGINT,
  p_minh_chung TEXT,
  p_vi_do DOUBLE PRECISION,
  p_kinh_do DOUBLE PRECISION,
  p_diem_giao_vi_do DOUBLE PRECISION,
  p_diem_giao_kinh_do DOUBLE PRECISION
)
RETURNS VARCHAR
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_diem_giao_vi_do DOUBLE PRECISION;
  v_diem_giao_kinh_do DOUBLE PRECISION;
  v_khoang_cach_met DOUBLE PRECISION;
  v_ghi_chu TEXT;
BEGIN
  SELECT nv.* INTO v_nv
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tài khoản không phải nhân viên giao hàng đang hoạt động';
  END IF;

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id
  FOR UPDATE;

  IF NOT FOUND
     OR v_don.nhan_vien_giao_hang_id IS DISTINCT FROM v_nv.id
     OR v_don.trang_thai <> 'DANG_GIAO_HANG' THEN
    RAISE EXCEPTION 'Đơn hàng chưa ở trạng thái đang giao hoặc không thuộc phạm vi của bạn';
  END IF;

  IF p_minh_chung IS NULL OR BTRIM(p_minh_chung) = '' THEN
    RAISE EXCEPTION 'Bắt buộc có ảnh minh chứng giao hàng';
  END IF;

  v_diem_giao_vi_do := COALESCE(v_don.nguoi_nhan_vi_do, p_diem_giao_vi_do);
  v_diem_giao_kinh_do := COALESCE(v_don.nguoi_nhan_kinh_do, p_diem_giao_kinh_do);
  IF p_vi_do IS NULL OR p_kinh_do IS NULL
     OR v_diem_giao_vi_do IS NULL OR v_diem_giao_kinh_do IS NULL THEN
    RAISE EXCEPTION 'Thiếu tọa độ để xác minh khoảng cách giao hàng';
  END IF;

  v_khoang_cach_met := 6371000 * 2 * ASIN(SQRT(
    POWER(SIN(RADIANS(v_diem_giao_vi_do - p_vi_do) / 2), 2)
    + COS(RADIANS(p_vi_do)) * COS(RADIANS(v_diem_giao_vi_do))
    * POWER(SIN(RADIANS(v_diem_giao_kinh_do - p_kinh_do) / 2), 2)
  ));

  IF v_khoang_cach_met > 500 THEN
    RAISE EXCEPTION 'Chỉ được xác nhận giao hàng trong phạm vi 500 m. Hiện cách % m',
      ROUND(v_khoang_cach_met);
  END IF;

  -- Giao thành công có COD: trừ ví đối soát của NV giao hàng & cộng ngay cho người gửi
  IF COALESCE(v_don.cod, 0) > 0 THEN
    PERFORM public.tam_giu_cod_vi_shipper(v_nv.id, v_don.id, v_don.cod);
    v_ghi_chu := 'Khoảng cách xác nhận: ' || ROUND(v_khoang_cach_met)
      || ' m • Đã thu hộ COD ' || ROUND(v_don.cod)
      || 'đ, trừ ví đối soát và chuyển về ví người gửi';
  ELSE
    v_ghi_chu := 'Khoảng cách xác nhận: ' || ROUND(v_khoang_cach_met)
      || ' m • Đơn không có COD';
  END IF;

  UPDATE public.don_hang
  SET trang_thai = 'DA_GIAO_HANG',
      nhan_vien_hien_tai_id = v_nv.id,
      nguoi_nhan_vi_do = COALESCE(nguoi_nhan_vi_do, v_diem_giao_vi_do),
      nguoi_nhan_kinh_do = COALESCE(nguoi_nhan_kinh_do, v_diem_giao_kinh_do),
      ngay_giao_hang = NOW(),
      ngay_cap_nhat = NOW()
  WHERE id = p_don_hang_id;

  INSERT INTO public.nhat_ky_don_hang(
    nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
    trang_thai_cu, trang_thai_moi, minh_chung, kho_id,
    ghi_chu, vi_do, kinh_do, thoi_gian
  ) VALUES (
    v_nv.id, v_don.id, v_don.khach_hang_id,
    'Nhân viên giao hàng đã giao thành công và chụp minh chứng',
    v_don.trang_thai, 'DA_GIAO_HANG', BTRIM(p_minh_chung),
    COALESCE(v_nv.kho_hang_id, v_don.kho_dich_id),
    v_ghi_chu, p_vi_do, p_kinh_do, NOW()
  );

  RETURN 'DA_GIAO_HANG';
END;
$$;

-- 2. Siết lại RPC dự phòng nhan_vien_chang_cuoi_xac_nhan:
--    • NHAN_VIEN_GIAO_HANG vẫn bấm "Bắt đầu giao hàng" được (DEN_KHO_DICH/GIAO_CHO_SHIPPER -> DANG_GIAO_HANG)
--    • Chặn hoàn tất DA_GIAO_HANG nếu không chụp minh chứng <= 500m qua RPC mới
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

    IF v_don.trang_thai = 'DANG_GIAO_HANG' THEN
      RAISE EXCEPTION 'Bắt buộc chụp ảnh minh chứng trong phạm vi 500 m để hoàn tất giao hàng';
    END IF;

    v_moi := 'DANG_GIAO_HANG';

    UPDATE public.don_hang
    SET trang_thai = v_moi,
        nhan_vien_hien_tai_id = v_nv.id,
        ngay_cap_nhat = NOW()
    WHERE id = p_don_hang_id;

    INSERT INTO public.nhat_ky_don_hang(
      nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
      trang_thai_cu, trang_thai_moi, kho_id, ghi_chu, thoi_gian
    ) VALUES (
      v_nv.id, v_don.id, v_don.khach_hang_id,
      'Nhân viên giao hàng đang giao',
      v_don.trang_thai, v_moi,
      COALESCE(v_nv.kho_hang_id, v_don.kho_dich_id),
      NULL, NOW()
    );
  END IF;

  RETURN v_moi;
END;
$$;

REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_xac_nhan_minh_chung(
  BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hang_xac_nhan_minh_chung(
  BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION
) TO authenticated;
REVOKE ALL ON FUNCTION public.nhan_vien_chang_cuoi_xac_nhan(BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_chang_cuoi_xac_nhan(BIGINT) TO authenticated;

NOTIFY pgrst, 'reload schema';
