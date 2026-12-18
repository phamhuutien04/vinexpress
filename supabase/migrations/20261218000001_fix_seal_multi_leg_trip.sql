-- VINEXPRESS - Fix lỗi niêm phong chuyến xe nhiều chặng báo "Chuyến chưa có kiện hàng để niêm phong"
-- Nguyên nhân: Chuyến đi qua nhiều kho (VD: Hoàn Kiếm -> Đà Nẵng -> Sài Gòn), các kiện đi Sài Gòn
-- thuộc chuyen_xe_chang_id của chặng 2 nên khi kiểm tra riêng chặng 1 bị đếm ra 0 kiện.
-- Fix: Tính tất cả các kiện DA_XEP_HANG trên chuyến có thu_tu_chuyen >= chặng đang khởi hành.

CREATE OR REPLACE FUNCTION public.nhan_vien_kho_niem_phong_chuyen(
  p_chuyen_xe_id BIGINT,
  p_ma_niem_phong TEXT
) RETURNS VARCHAR
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_chuyen public.chuyen_xe%ROWTYPE;
  v_chang public.chuyen_xe_chang%ROWTYPE;
  v_ma TEXT := UPPER(BTRIM(COALESCE(p_ma_niem_phong, '')));
  v_so_kien BIGINT;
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
  IF v_ma = '' THEN
    RAISE EXCEPTION 'Hãy nhập mã niêm phong';
  END IF;

  SELECT cx.* INTO v_chuyen
  FROM public.chuyen_xe cx
  WHERE cx.id = p_chuyen_xe_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy chuyến xe';
  END IF;

  SELECT c.* INTO v_chang
  FROM public.chuyen_xe_chang c
  WHERE c.chuyen_xe_id = p_chuyen_xe_id
    AND c.kho_di_id = v_nv.kho_hang_id
    AND c.trang_thai = 'CHO_KHOI_HANH'
    AND NOT EXISTS (
      SELECT 1 FROM public.chuyen_xe_chang truoc
      WHERE truoc.chuyen_xe_id = c.chuyen_xe_id
        AND truoc.thu_tu_chuyen < c.thu_tu_chuyen
        AND truoc.trang_thai <> 'DA_DEN'
    )
  ORDER BY c.thu_tu_chuyen
  LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không có chặng chờ khởi hành từ kho của bạn';
  END IF;

  IF v_chuyen.trang_thai NOT IN ('CHO_KHOI_HANH', 'DANG_XEP_HANG', 'DA_DEN') THEN
    RAISE EXCEPTION 'Trạng thái chuyến không cho phép niêm phong';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.niem_phong_xe np
    WHERE np.chuyen_xe_id = p_chuyen_xe_id
      AND np.trang_thai = 'DA_NIEM_PHONG'
  ) THEN
    RAISE EXCEPTION 'Xe đã được niêm phong';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.niem_phong_xe np
    WHERE UPPER(BTRIM(np.ma_niem_phong)) = v_ma
  ) THEN
    RAISE EXCEPTION 'Mã niêm phong đã được sử dụng';
  END IF;

  IF v_chang.thu_tu_chuyen > 1 THEN
    IF EXISTS (
      SELECT 1
      FROM public.chuyen_xe_chang truoc
      JOIN public.chi_tiet_chuyen_xe ct
        ON ct.chuyen_xe_id = truoc.chuyen_xe_id
       AND ct.chuyen_xe_chang_id = truoc.id
      WHERE truoc.chuyen_xe_id = p_chuyen_xe_id
        AND truoc.thu_tu_chuyen < v_chang.thu_tu_chuyen
        AND NOT EXISTS (
          SELECT 1 FROM public.quet_nhap_kho_chang qn
          WHERE qn.chuyen_xe_chang_id = truoc.id
            AND qn.don_hang_id = ct.don_hang_id
        )
    ) THEN
      RAISE EXCEPTION 'Phải dỡ hết kiện của chặng trước trước khi niêm phong chặng về';
    END IF;
  END IF;

  -- Đếm tất cả các kiện đã xếp lên xe cho chặng hiện tại hoặc các chặng tiếp theo
  SELECT COUNT(*) INTO v_so_kien
  FROM public.chi_tiet_chuyen_xe ct
  LEFT JOIN public.chuyen_xe_chang c ON c.id = ct.chuyen_xe_chang_id
  WHERE ct.chuyen_xe_id = p_chuyen_xe_id
    AND ct.trang_thai = 'DA_XEP_HANG'
    AND (ct.chuyen_xe_chang_id IS NULL OR c.thu_tu_chuyen >= v_chang.thu_tu_chuyen);

  IF v_so_kien = 0 AND v_chang.thu_tu_chuyen = 1 THEN
    RAISE EXCEPTION 'Chuyến chưa có kiện hàng để niêm phong';
  END IF;

  BEGIN
    INSERT INTO public.niem_phong_xe (
      chuyen_xe_id, ma_niem_phong, kho_niem_phong_id, nguoi_niem_phong_id, trang_thai
    ) VALUES (
      p_chuyen_xe_id, v_ma, v_nv.kho_hang_id, v_nv.id, 'DA_NIEM_PHONG'
    );
  EXCEPTION WHEN unique_violation THEN
    RAISE EXCEPTION 'Mã niêm phong đã được sử dụng';
  END;

  RETURN v_ma;
END;
$$;

NOTIFY pgrst, 'reload schema';
