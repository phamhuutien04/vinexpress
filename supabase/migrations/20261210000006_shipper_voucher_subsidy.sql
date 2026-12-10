-- Voucher do Admin tạo là ưu đãi sàn trợ giá:
-- 1) Khách hàng chỉ trả phí sau giảm (don_hang.phi_van_chuyen).
-- 2) Shipper thấy rõ mã giảm giá & số tiền cần thu khách.
-- 3) Khi giao thành công (hoặc hoàn hàng), thu nhập shipper luôn tính trên PHÍ GỐC
--    (phi_van_chuyen + tien_giam_voucher) để shipper nhận đủ 100% thu nhập!

DROP FUNCTION IF EXISTS public.don_hang_dang_giao_cua_shipper();

CREATE OR REPLACE FUNCTION public.don_hang_dang_giao_cua_shipper()
RETURNS TABLE (
  id BIGINT, ma_van_don VARCHAR, trang_thai VARCHAR,
  nguoi_gui_ten VARCHAR, nguoi_gui_sdt VARCHAR, nguoi_gui_dia_chi TEXT,
  nguoi_nhan_ten VARCHAR, nguoi_nhan_sdt VARCHAR, nguoi_nhan_dia_chi TEXT,
  nguoi_gui_vi_do DOUBLE PRECISION, nguoi_gui_kinh_do DOUBLE PRECISION,
  nguoi_nhan_vi_do DOUBLE PRECISION, nguoi_nhan_kinh_do DOUBLE PRECISION,
  can_nang NUMERIC, cod NUMERIC, phi_van_chuyen NUMERIC,
  tien_shipper_du_kien NUMERIC,
  ma_voucher VARCHAR,
  tien_giam_voucher NUMERIC,
  phuong_thuc_thanh_toan VARCHAR
)
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
  SELECT
    dh.id, dh.ma_van_don, dh.trang_thai,
    dh.nguoi_gui_ten, dh.nguoi_gui_sdt, dh.nguoi_gui_dia_chi,
    dh.nguoi_nhan_ten, dh.nguoi_nhan_sdt, dh.nguoi_nhan_dia_chi,
    dh.nguoi_gui_vi_do, dh.nguoi_gui_kinh_do,
    dh.nguoi_nhan_vi_do, dh.nguoi_nhan_kinh_do,
    dh.can_nang, dh.cod, dh.phi_van_chuyen,
    ROUND(
      (COALESCE(dh.phi_van_chuyen, 0) + COALESCE(dh.tien_giam_voucher, 0)) *
      (100 - COALESCE((SELECT pvc.phan_tram_san
                       FROM public.phi_van_chuyen pvc WHERE pvc.id = 1), 20)) / 100,
      0
    ),
    dh.ma_voucher,
    COALESCE(dh.tien_giam_voucher, 0),
    dh.phuong_thuc_thanh_toan
  FROM public.don_hang dh
  JOIN public.nhan_vien nv ON nv.id = dh.nhan_vien_hien_tai_id
  WHERE nv.auth_user_id = auth.uid()
    AND dh.trang_thai IN (
      'CHO_LAY_HANG', 'DA_LAY_HANG', 'GIAO_CHO_SHIPPER',
      'DANG_GIAO_HANG', 'GIAO_HANG_THAT_BAI'
    )
  ORDER BY dh.ngay_tao DESC;
$$;

CREATE OR REPLACE FUNCTION public.cap_nhat_chang_giao_shipper(
    p_don_hang_id BIGINT,
    p_trang_thai_moi TEXT,
    p_vi_do DOUBLE PRECISION DEFAULT NULL,
    p_kinh_do DOUBLE PRECISION DEFAULT NULL,
    p_minh_chung TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_nhan_vien_id BIGINT;
    v_don public.don_hang%ROWTYPE;
    v_trang_thai_moi TEXT := UPPER(BTRIM(p_trang_thai_moi));
    v_phan_tram_san NUMERIC;
    v_phi_goc NUMERIC;
    v_tien_san NUMERIC;
    v_tien_shipper NUMERIC;
BEGIN
    SELECT nv.id INTO v_nhan_vien_id
    FROM public.nhan_vien nv
    WHERE nv.auth_user_id = auth.uid()
      AND nv.vai_tro = 'SHIPPER'
      AND nv.trang_thai = 'HOAT_DONG'
      AND nv.trang_thai_duyet = 'DA_DUYET';

    SELECT * INTO v_don
    FROM public.don_hang dh
    WHERE dh.id = p_don_hang_id
    FOR UPDATE;

    IF v_nhan_vien_id IS NULL OR NOT FOUND
       OR v_don.nhan_vien_hien_tai_id IS DISTINCT FROM v_nhan_vien_id THEN
        RAISE EXCEPTION 'Bạn không được phân công giao đơn hàng này';
    END IF;

    IF v_trang_thai_moi = 'DA_LAY_HANG'
       AND v_don.trang_thai = 'CHO_LAY_HANG' THEN
        IF p_minh_chung IS NULL OR BTRIM(p_minh_chung) = '' THEN
            RAISE EXCEPTION 'Phải có ảnh minh chứng khi xác nhận đã lấy hàng';
        END IF;
        UPDATE public.don_hang
        SET trang_thai = 'DA_LAY_HANG', ngay_lay_hang = NOW()
        WHERE id = p_don_hang_id;

        UPDATE public.loi_moi_don_hang_shipper
        SET trang_thai = 'DA_NHAN', phan_hoi_luc = NOW()
        WHERE don_hang_id = p_don_hang_id
          AND nhan_vien_id = v_nhan_vien_id
          AND trang_thai = 'DANG_MOI';
    ELSIF v_trang_thai_moi = 'DA_GIAO_HANG'
       AND v_don.trang_thai IN ('DA_LAY_HANG', 'DANG_GIAO_HANG') THEN
        IF p_minh_chung IS NULL OR BTRIM(p_minh_chung) = '' THEN
            RAISE EXCEPTION 'Phải có ảnh minh chứng khi xác nhận đã giao hàng';
        END IF;

        PERFORM public.tam_giu_cod_vi_shipper(
            v_nhan_vien_id,
            v_don.id,
            COALESCE(v_don.cod, 0)
        );

        UPDATE public.don_hang
        SET trang_thai = 'DA_GIAO_HANG', ngay_giao_hang = NOW()
        WHERE id = p_don_hang_id;

        SELECT pvc.phan_tram_san
        INTO v_phan_tram_san
        FROM public.phi_van_chuyen pvc
        WHERE pvc.id = 1;

        IF v_phan_tram_san IS NULL THEN
            RAISE EXCEPTION 'Chưa cấu hình phần trăm phí sàn';
        END IF;

        -- Tính thu nhập shipper trên PHÍ GỐC trước khi trừ voucher Admin (sàn trợ giá).
        v_phi_goc := COALESCE(v_don.phi_van_chuyen, 0)
                   + COALESCE(v_don.tien_giam_voucher, 0);
        v_tien_san := ROUND(v_phi_goc * v_phan_tram_san / 100, 0);
        v_tien_shipper := v_phi_goc - v_tien_san;

        INSERT INTO public.luong_shipper (
            nhan_vien_id, don_hang_id, phi_van_chuyen,
            phan_tram_san, tien_san, tien_shipper,
            trang_thai, ngay_thanh_toan
        ) VALUES (
            v_nhan_vien_id, v_don.id, v_phi_goc,
            v_phan_tram_san, v_tien_san, v_tien_shipper,
            'DA_THANH_TOAN', NOW()
        )
        ON CONFLICT (don_hang_id) DO NOTHING;

        PERFORM public.cong_thu_nhap_vi_shipper(
            v_nhan_vien_id,
            v_don.id,
            v_tien_shipper
        );
    ELSE
        RAISE EXCEPTION 'Không thể chuyển từ trạng thái % sang %',
            v_don.trang_thai, v_trang_thai_moi;
    END IF;

    INSERT INTO public.nhat_ky_don_hang (
        nhan_vien_id, don_hang_id, khach_hang_id,
        hanh_dong, trang_thai_cu, trang_thai_moi,
        ghi_chu, minh_chung, vi_do, kinh_do
    ) VALUES (
        v_nhan_vien_id, v_don.id, v_don.khach_hang_id,
        CASE
            WHEN v_trang_thai_moi = 'DA_LAY_HANG' THEN 'Shipper đã lấy hàng'
            ELSE 'Shipper đã giao hàng thành công'
        END,
        v_don.trang_thai, v_trang_thai_moi,
        CASE
            WHEN v_trang_thai_moi = 'DA_GIAO_HANG' AND COALESCE(v_don.tien_giam_voucher, 0) > 0
                THEN 'Đã giao thành công (Sàn trợ giá voucher ' || COALESCE(v_don.ma_voucher, '') || ': ' || ROUND(v_don.tien_giam_voucher) || 'đ)'
            ELSE NULL
        END,
        NULLIF(BTRIM(p_minh_chung), ''), p_vi_do, p_kinh_do
    );
END;
$$;

CREATE OR REPLACE FUNCTION public.shipper_xac_nhan_hoan_hang(
  p_don_hang_id BIGINT,
  p_minh_chung TEXT,
  p_vi_do DOUBLE PRECISION DEFAULT NULL,
  p_kinh_do DOUBLE PRECISION DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv_id BIGINT;
  v_don public.don_hang%ROWTYPE;
  v_khoang_cach_met DOUBLE PRECISION;
  v_phan_tram_san NUMERIC := 20;
  v_phi_hoan_hang NUMERIC := 0;
  v_tien_san NUMERIC := 0;
  v_tien_shipper NUMERIC := 0;
BEGIN
  SELECT id INTO v_nv_id
  FROM public.nhan_vien
  WHERE auth_user_id = auth.uid()
    AND vai_tro = 'SHIPPER'
    AND trang_thai = 'HOAT_DONG'
    AND trang_thai_duyet = 'DA_DUYET';
  IF v_nv_id IS NULL THEN
    RAISE EXCEPTION 'Không tìm thấy tài khoản shipper hợp lệ';
  END IF;

  SELECT * INTO v_don
  FROM public.don_hang
  WHERE id = p_don_hang_id
  FOR UPDATE;
  IF NOT FOUND OR v_don.nhan_vien_hien_tai_id IS DISTINCT FROM v_nv_id THEN
    RAISE EXCEPTION 'Bạn không được phân công xử lý đơn hàng này';
  END IF;
  IF v_don.phuong_tien <> 'XE_MAY' OR v_don.trang_thai <> 'GIAO_HANG_THAT_BAI' THEN
    RAISE EXCEPTION 'Đơn hàng chưa được ghi nhận giao thất bại';
  END IF;
  IF NULLIF(BTRIM(p_minh_chung), '') IS NULL THEN
    RAISE EXCEPTION 'Phải có ảnh minh chứng người gửi đã nhận lại kiện hàng';
  END IF;
  IF p_vi_do IS NULL OR p_kinh_do IS NULL
     OR v_don.nguoi_gui_vi_do IS NULL OR v_don.nguoi_gui_kinh_do IS NULL THEN
    RAISE EXCEPTION 'Thiếu tọa độ để xác minh vị trí hoàn hàng';
  END IF;

  v_khoang_cach_met := 6371000 * 2 * ASIN(SQRT(
    POWER(SIN(RADIANS(v_don.nguoi_gui_vi_do - p_vi_do) / 2), 2)
    + COS(RADIANS(p_vi_do)) * COS(RADIANS(v_don.nguoi_gui_vi_do))
    * POWER(SIN(RADIANS(v_don.nguoi_gui_kinh_do - p_kinh_do) / 2), 2)
  ));
  IF v_khoang_cach_met > 500 THEN
    RAISE EXCEPTION 'Chỉ được xác nhận hoàn hàng trong phạm vi 500 m. Hiện cách % m',
      ROUND(v_khoang_cach_met);
  END IF;

  UPDATE public.don_hang
  SET trang_thai = 'HOAN_HANG', nhan_vien_hien_tai_id = NULL, ngay_cap_nhat = NOW()
  WHERE id = v_don.id;

  -- Hoàn hàng cũng tính trên phí gốc (bao gồm phần voucher sàn trợ giá).
  v_phi_hoan_hang := GREATEST(
    COALESCE(v_don.phi_van_chuyen, 0) + COALESCE(v_don.tien_giam_voucher, 0),
    0
  );
  IF v_phi_hoan_hang > 0 THEN
    SELECT COALESCE(pvc.phan_tram_san, 20) INTO v_phan_tram_san
    FROM public.phi_van_chuyen pvc WHERE pvc.id = 1;
    v_tien_san := ROUND(v_phi_hoan_hang * v_phan_tram_san / 100, 0);
    v_tien_shipper := v_phi_hoan_hang - v_tien_san;
    INSERT INTO public.luong_shipper(
      nhan_vien_id, don_hang_id, phi_van_chuyen,
      phan_tram_san, tien_san, tien_shipper, trang_thai, ngay_thanh_toan
    ) VALUES (
      v_nv_id, v_don.id, v_phi_hoan_hang,
      v_phan_tram_san, v_tien_san, v_tien_shipper, 'DA_THANH_TOAN', NOW()
    ) ON CONFLICT (don_hang_id) DO NOTHING;
    PERFORM public.cong_thu_nhap_vi_shipper(v_nv_id, v_don.id, v_tien_shipper);
  END IF;

  INSERT INTO public.nhat_ky_don_hang(
    nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
    trang_thai_cu, trang_thai_moi, minh_chung, ghi_chu,
    vi_do, kinh_do, thoi_gian
  ) VALUES (
    v_nv_id, v_don.id, v_don.khach_hang_id,
    'Shipper đã hoàn kiện hàng cho người gửi',
    v_don.trang_thai, 'HOAN_HANG', BTRIM(p_minh_chung),
    'Khoảng cách xác nhận: ' || ROUND(v_khoang_cach_met)
      || ' m. Chia phí gốc: sàn ' || ROUND(v_tien_san) || 'đ, shipper '
      || ROUND(v_tien_shipper) || 'đ',
    p_vi_do, p_kinh_do, NOW()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.don_hang_dang_giao_cua_shipper() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.don_hang_dang_giao_cua_shipper() TO authenticated;
REVOKE ALL ON FUNCTION public.cap_nhat_chang_giao_shipper(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cap_nhat_chang_giao_shipper(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.shipper_xac_nhan_hoan_hang(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.shipper_xac_nhan_hoan_hang(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) TO authenticated;
NOTIFY pgrst, 'reload schema';
