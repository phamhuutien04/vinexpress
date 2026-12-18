-- ============================================================================
-- VINEXPRESS - Giữ nguyên thu nhập Shipper theo PHÍ GỐC (chưa trừ giảm giá voucher)
-- & đồng bộ đối soát phí vận chuyển tiền mặt / hoàn bù các đơn voucher đã giao.
-- Chạy an toàn trong Supabase SQL Editor.
-- ============================================================================

-- 1. Trigger tự động ghi lương shipper khi đơn chuyển sang DA_GIAO_HANG:
--    Bắt buộc tính trên PHÍ GỐC = phi_van_chuyen + tien_giam_voucher
--    (Shipper chỉ bị trừ % phí sàn, KHÔNG bị trừ tiền giảm giá của khách).
--    Chỉ áp dụng cho vai_tro = 'SHIPPER' (không chạy cho nhân viên giao hàng lương tháng).
CREATE OR REPLACE FUNCTION public.tu_dong_ghi_luong_shipper()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_vai_tro TEXT;
    v_phan_tram_san NUMERIC;
    v_phi_goc NUMERIC;
    v_tien_san NUMERIC;
    v_tien_shipper NUMERIC;
BEGIN
    IF NEW.trang_thai <> 'DA_GIAO_HANG'
       OR OLD.trang_thai = 'DA_GIAO_HANG' THEN
        RETURN NEW;
    END IF;

    IF NEW.nhan_vien_hien_tai_id IS NULL THEN
        RETURN NEW;
    END IF;

    SELECT nv.vai_tro INTO v_vai_tro
    FROM public.nhan_vien nv
    WHERE nv.id = NEW.nhan_vien_hien_tai_id;

    -- Chỉ tính thu nhập theo đơn cho SHIPPER chặng ngắn
    IF v_vai_tro IS DISTINCT FROM 'SHIPPER' THEN
        RETURN NEW;
    END IF;

    SELECT COALESCE(pvc.phan_tram_san, 20)
    INTO v_phan_tram_san
    FROM public.phi_van_chuyen pvc
    WHERE pvc.id = 1;

    IF v_phan_tram_san IS NULL THEN
        v_phan_tram_san := 20;
    END IF;

    -- PHÍ GỐC mặc định chưa trừ giảm giá voucher (sàn trợ giá 100% phần giảm)
    v_phi_goc := GREATEST(
        COALESCE(NEW.phi_van_chuyen, 0) + COALESCE(NEW.tien_giam_voucher, 0),
        0
    );
    v_tien_san := ROUND(v_phi_goc * v_phan_tram_san / 100, 0);
    v_tien_shipper := v_phi_goc - v_tien_san;

    INSERT INTO public.luong_shipper (
        nhan_vien_id,
        don_hang_id,
        phi_van_chuyen,
        phan_tram_san,
        tien_san,
        tien_shipper,
        trang_thai,
        ngay_thanh_toan
    ) VALUES (
        NEW.nhan_vien_hien_tai_id,
        NEW.id,
        v_phi_goc,
        v_phan_tram_san,
        v_tien_san,
        v_tien_shipper,
        'DA_THANH_TOAN',
        NOW()
    )
    ON CONFLICT (don_hang_id) DO UPDATE
    SET phi_van_chuyen = EXCLUDED.phi_van_chuyen,
        phan_tram_san = EXCLUDED.phan_tram_san,
        tien_san = EXCLUDED.tien_san,
        tien_shipper = EXCLUDED.tien_shipper,
        trang_thai = 'DA_THANH_TOAN',
        ngay_thanh_toan = COALESCE(public.luong_shipper.ngay_thanh_toan, NOW());

    PERFORM public.cong_thu_nhap_vi_shipper(
        NEW.nhan_vien_hien_tai_id,
        NEW.id,
        v_tien_shipper
    );

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_tu_dong_ghi_luong_shipper ON public.don_hang;
CREATE TRIGGER trg_tu_dong_ghi_luong_shipper
AFTER UPDATE OF trang_thai ON public.don_hang
FOR EACH ROW
WHEN (NEW.trang_thai = 'DA_GIAO_HANG')
EXECUTE FUNCTION public.tu_dong_ghi_luong_shipper();

-- 2. Đối soát phí vận chuyển lúc lấy hàng (đơn không COD):
--    Chỉ trừ ví khi khách trả TIỀN MẶT cho shipper (không trừ nếu khách đã trả qua VÍ).
CREATE OR REPLACE FUNCTION public.tru_phi_lay_hang_shipper_khong_cod()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_vai_tro TEXT;
  v_vi_id BIGINT;
  v_so_du NUMERIC;
  v_so_tien NUMERIC := COALESCE(NEW.phi_van_chuyen, 0);
BEGIN
  IF OLD.trang_thai IS DISTINCT FROM 'CHO_LAY_HANG'
     OR NEW.trang_thai IS DISTINCT FROM 'DA_LAY_HANG'
     OR COALESCE(NEW.cod, 0) > 0
     OR UPPER(COALESCE(NEW.phuong_thuc_thanh_toan, 'TIEN_MAT')) = 'VI'
     OR v_so_tien <= 0
     OR NEW.nhan_vien_hien_tai_id IS NULL THEN
    RETURN NEW;
  END IF;

  SELECT nv.vai_tro INTO v_vai_tro
  FROM public.nhan_vien nv
  WHERE nv.id = NEW.nhan_vien_hien_tai_id;

  IF v_vai_tro IS DISTINCT FROM 'SHIPPER' THEN
    RETURN NEW;
  END IF;

  INSERT INTO public.vi(nhan_vien_id)
  VALUES (NEW.nhan_vien_hien_tai_id)
  ON CONFLICT (nhan_vien_id) DO NOTHING;

  SELECT v.id, v.so_du INTO v_vi_id, v_so_du
  FROM public.vi v
  WHERE v.nhan_vien_id = NEW.nhan_vien_hien_tai_id
  FOR UPDATE;

  IF EXISTS (
    SELECT 1 FROM public.giao_dich_vi gd
    WHERE gd.vi_id = v_vi_id
      AND gd.don_hang_id = NEW.id
      AND gd.loai = 'TRU_PHI_LAY_HANG'
  ) THEN
    RETURN NEW;
  END IF;

  IF COALESCE(v_so_du, 0) < v_so_tien THEN
    RAISE EXCEPTION
      'Số dư ví không đủ để đối soát phí vận chuyển. Cần %đ, số dư %đ. Vui lòng nạp ví',
      ROUND(v_so_tien), ROUND(COALESCE(v_so_du, 0));
  END IF;

  UPDATE public.vi
  SET so_du = so_du - v_so_tien,
      ngay_cap_nhat = NOW()
  WHERE id = v_vi_id
  RETURNING so_du INTO v_so_du;

  INSERT INTO public.giao_dich_vi(
    vi_id, don_hang_id, loai, so_tien, so_du_sau, noi_dung
  ) VALUES (
    v_vi_id, NEW.id, 'TRU_PHI_LAY_HANG', v_so_tien, v_so_du,
    'Đối soát phí vận chuyển tiền mặt shipper đã thu từ người gửi (đơn không COD)'
  );

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_tru_phi_lay_hang_shipper_khong_cod ON public.don_hang;
CREATE TRIGGER trg_tru_phi_lay_hang_shipper_khong_cod
BEFORE UPDATE OF trang_thai ON public.don_hang
FOR EACH ROW
EXECUTE FUNCTION public.tru_phi_lay_hang_shipper_khong_cod();

-- 3. Danh sách lời mời đơn gần Shipper:
--    Hiển thị đúng tien_shipper_du_kien theo PHÍ GỐC (chưa trừ giảm giá, chỉ trừ % sàn).
DROP FUNCTION IF EXISTS public.don_hang_gan_shipper(DOUBLE PRECISION);

CREATE OR REPLACE FUNCTION public.don_hang_gan_shipper(
    p_ban_kinh_km DOUBLE PRECISION DEFAULT 10
)
RETURNS TABLE (
    id BIGINT,
    ma_van_don VARCHAR,
    nguoi_gui_ten VARCHAR,
    nguoi_gui_sdt VARCHAR,
    nguoi_gui_dia_chi TEXT,
    nguoi_nhan_ten VARCHAR,
    nguoi_nhan_sdt VARCHAR,
    nguoi_nhan_dia_chi TEXT,
    nguoi_gui_vi_do DOUBLE PRECISION,
    nguoi_gui_kinh_do DOUBLE PRECISION,
    nguoi_nhan_vi_do DOUBLE PRECISION,
    nguoi_nhan_kinh_do DOUBLE PRECISION,
    can_nang NUMERIC,
    cod NUMERIC,
    phi_van_chuyen NUMERIC,
    tien_shipper_du_kien NUMERIC,
    khoang_cach_den_diem_lay_km DOUBLE PRECISION,
    loi_moi_het_han_luc TIMESTAMPTZ,
    ma_voucher VARCHAR,
    tien_giam_voucher NUMERIC,
    phuong_thuc_thanh_toan VARCHAR
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_nhan_vien_id BIGINT;
    v_vi_do DOUBLE PRECISION;
    v_kinh_do DOUBLE PRECISION;
BEGIN
    PERFORM public.xu_ly_phan_don_shipper();
    SELECT nv.id, vt.vi_do, vt.kinh_do
    INTO v_nhan_vien_id, v_vi_do, v_kinh_do
    FROM public.nhan_vien nv
    JOIN public.vi_tri_nhan_vien vt ON vt.nhan_vien_id = nv.id
    WHERE nv.auth_user_id = auth.uid()
      AND nv.vai_tro = 'SHIPPER'
      AND nv.trang_thai = 'HOAT_DONG'
      AND nv.trang_thai_duyet = 'DA_DUYET'
      AND vt.dang_truc_tuyen = TRUE
      AND vt.thoi_gian_cap_nhat >= NOW() - INTERVAL '15 minutes';

    IF v_nhan_vien_id IS NULL THEN
        RAISE EXCEPTION 'Vui lòng cập nhật vị trí hiện tại trước';
    END IF;

    IF EXISTS (
        SELECT 1 FROM public.don_hang dang_giao
        WHERE dang_giao.nhan_vien_hien_tai_id = v_nhan_vien_id
          AND dang_giao.trang_thai IN (
              'CHO_LAY_HANG', 'DA_LAY_HANG',
              'GIAO_CHO_SHIPPER', 'DANG_GIAO_HANG', 'GIAO_HANG_THAT_BAI'
          )
    ) THEN
        RETURN;
    END IF;

    RETURN QUERY
    SELECT
        dh.id,
        dh.ma_van_don,
        dh.nguoi_gui_ten,
        dh.nguoi_gui_sdt,
        dh.nguoi_gui_dia_chi,
        dh.nguoi_nhan_ten,
        dh.nguoi_nhan_sdt,
        dh.nguoi_nhan_dia_chi,
        dh.nguoi_gui_vi_do,
        dh.nguoi_gui_kinh_do,
        dh.nguoi_nhan_vi_do,
        dh.nguoi_nhan_kinh_do,
        dh.can_nang,
        dh.cod,
        dh.phi_van_chuyen,
        ROUND(
            (COALESCE(dh.phi_van_chuyen, 0) + COALESCE(dh.tien_giam_voucher, 0)) *
            (100 - COALESCE((
                SELECT pvc.phan_tram_san
                FROM public.phi_van_chuyen pvc
                WHERE pvc.id = 1
            ), 20)) / 100,
            0
        ),
        public.khoang_cach_km(
            v_vi_do, v_kinh_do,
            dh.nguoi_gui_vi_do, dh.nguoi_gui_kinh_do
        ) AS khoang_cach_den_diem_lay_km,
        lm.het_han_luc,
        dh.ma_voucher,
        COALESCE(dh.tien_giam_voucher, 0),
        dh.phuong_thuc_thanh_toan
    FROM public.don_hang dh
    JOIN public.loi_moi_don_hang_shipper lm
      ON lm.don_hang_id = dh.id
     AND lm.nhan_vien_id = v_nhan_vien_id
     AND lm.trang_thai = 'DANG_MOI'
     AND lm.het_han_luc > NOW()
    WHERE dh.trang_thai = 'CHO_LAY_HANG'
      AND dh.phuong_tien = 'XE_MAY'
      AND dh.nhan_vien_hien_tai_id IS NULL
      AND dh.nguoi_gui_vi_do IS NOT NULL
      AND dh.nguoi_gui_kinh_do IS NOT NULL
      AND NOT EXISTS (
          SELECT 1
          FROM public.tu_choi_don_hang_shipper tc
          WHERE tc.don_hang_id = dh.id
            AND tc.nhan_vien_id = v_nhan_vien_id
      )
      AND public.khoang_cach_km(
          v_vi_do, v_kinh_do,
          dh.nguoi_gui_vi_do, dh.nguoi_gui_kinh_do
      ) <= p_ban_kinh_km
    ORDER BY khoang_cach_den_diem_lay_km, dh.ngay_tao;
END;
$$;

-- 4. Đơn đang giao của Shipper (tính thu nhập dự kiến trên PHÍ GỐC chưa trừ giảm giá):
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

-- 5. Cập nhật chặng giao Shipper & Hoàn hàng (đồng bộ 100% thu nhập trên PHÍ GỐC):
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

        SELECT COALESCE(pvc.phan_tram_san, 20)
        INTO v_phan_tram_san
        FROM public.phi_van_chuyen pvc
        WHERE pvc.id = 1;

        IF v_phan_tram_san IS NULL THEN
            v_phan_tram_san := 20;
        END IF;

        -- Tính thu nhập shipper trên PHÍ GỐC (chưa trừ giảm giá voucher, chỉ trừ tiền sàn)
        v_phi_goc := GREATEST(
            COALESCE(v_don.phi_van_chuyen, 0) + COALESCE(v_don.tien_giam_voucher, 0),
            0
        );
        v_tien_san := ROUND(v_phi_goc * v_phan_tram_san / 100, 0);
        v_tien_shipper := v_phi_goc - v_tien_san;

        UPDATE public.don_hang
        SET trang_thai = 'DA_GIAO_HANG', ngay_giao_hang = NOW()
        WHERE id = p_don_hang_id;

        INSERT INTO public.luong_shipper (
            nhan_vien_id, don_hang_id, phi_van_chuyen,
            phan_tram_san, tien_san, tien_shipper,
            trang_thai, ngay_thanh_toan
        ) VALUES (
            v_nhan_vien_id, v_don.id, v_phi_goc,
            v_phan_tram_san, v_tien_san, v_tien_shipper,
            'DA_THANH_TOAN', NOW()
        )
        ON CONFLICT (don_hang_id) DO UPDATE
        SET phi_van_chuyen = EXCLUDED.phi_van_chuyen,
            phan_tram_san = EXCLUDED.phan_tram_san,
            tien_san = EXCLUDED.tien_san,
            tien_shipper = EXCLUDED.tien_shipper;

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

-- 6. Hoàn bù tự động cho các đơn voucher đã giao trước đó bị tính thiếu thu nhập (VD: VEX450E18001B46):
DO $$
DECLARE
    r RECORD;
    v_phi_goc NUMERIC;
    v_tien_san_dung NUMERIC;
    v_tien_shipper_dung NUMERIC;
    v_chenh_lech NUMERIC;
    v_vi_id BIGINT;
    v_so_du_moi NUMERIC;
    v_gd_id BIGINT;
BEGIN
    FOR r IN
        SELECT
            ls.id AS luong_id,
            ls.nhan_vien_id,
            ls.don_hang_id,
            ls.phan_tram_san,
            ls.tien_shipper AS tien_shipper_cu,
            dh.phi_van_chuyen,
            dh.tien_giam_voucher
        FROM public.luong_shipper ls
        JOIN public.don_hang dh ON dh.id = ls.don_hang_id
        WHERE COALESCE(dh.tien_giam_voucher, 0) > 0
          AND ls.phi_van_chuyen < (COALESCE(dh.phi_van_chuyen, 0) + COALESCE(dh.tien_giam_voucher, 0))
    LOOP
        v_phi_goc := COALESCE(r.phi_van_chuyen, 0) + COALESCE(r.tien_giam_voucher, 0);
        v_tien_san_dung := ROUND(v_phi_goc * COALESCE(r.phan_tram_san, 20) / 100, 0);
        v_tien_shipper_dung := v_phi_goc - v_tien_san_dung;
        v_chenh_lech := v_tien_shipper_dung - COALESCE(r.tien_shipper_cu, 0);

        UPDATE public.luong_shipper
        SET phi_van_chuyen = v_phi_goc,
            tien_san = v_tien_san_dung,
            tien_shipper = v_tien_shipper_dung
        WHERE id = r.luong_id;

        IF v_chenh_lech > 0 THEN
            SELECT v.id INTO v_vi_id
            FROM public.vi v
            WHERE v.nhan_vien_id = r.nhan_vien_id
            FOR UPDATE;

            IF v_vi_id IS NOT NULL THEN
                UPDATE public.vi
                SET so_du = so_du + v_chenh_lech,
                    ngay_cap_nhat = NOW()
                WHERE id = v_vi_id
                RETURNING so_du INTO v_so_du_moi;

                v_gd_id := NULL;
                UPDATE public.giao_dich_vi
                SET so_tien = v_tien_shipper_dung,
                    so_du_sau = so_du_sau + v_chenh_lech
                WHERE vi_id = v_vi_id
                  AND don_hang_id = r.don_hang_id
                  AND loai = 'THU_NHAP_GIAO_HANG'
                RETURNING id INTO v_gd_id;

                IF v_gd_id IS NOT NULL THEN
                    UPDATE public.giao_dich_vi
                    SET so_du_sau = so_du_sau + v_chenh_lech
                    WHERE vi_id = v_vi_id
                      AND id > v_gd_id;
                END IF;
            END IF;
        END IF;
    END LOOP;
END;
$$;

REVOKE ALL ON FUNCTION public.don_hang_gan_shipper(DOUBLE PRECISION) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.don_hang_gan_shipper(DOUBLE PRECISION) TO authenticated;
REVOKE ALL ON FUNCTION public.don_hang_dang_giao_cua_shipper() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.don_hang_dang_giao_cua_shipper() TO authenticated;
REVOKE ALL ON FUNCTION public.cap_nhat_chang_giao_shipper(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cap_nhat_chang_giao_shipper(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION, TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.shipper_xac_nhan_hoan_hang(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.shipper_xac_nhan_hoan_hang(BIGINT, TEXT, DOUBLE PRECISION, DOUBLE PRECISION) TO authenticated;
NOTIFY pgrst, 'reload schema';
