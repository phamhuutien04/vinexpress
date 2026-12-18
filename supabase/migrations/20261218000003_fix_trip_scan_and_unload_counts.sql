-- VINEXPRESS - Fix lỗi quét dỡ hàng theo chuyến vẫn hiện 0/0 kiện
-- Nguyên nhân: Bản migration 20261115000002 ghi đè hàm nhan_vien_kho_quet_kien_chuyen bằng phiên bản cũ
-- không ghi chuyen_xe_chang_id khi xếp hàng và không ghi bảng quet_nhap_kho_chang khi dỡ hàng.
-- Chạy an toàn trong Supabase SQL Editor, không xóa dữ liệu hiện có.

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
    -- Tìm chặng chờ khởi hành từ kho của nhân viên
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

    -- Xác định chặng dỡ phù hợp (kho đích hoặc kho cấp 1 cha của kho đích)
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
      -- Dự phòng: gắn vào chặng cuối còn chờ khởi hành của chuyến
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
    -- Tìm chặng đã đến tại kho của nhân viên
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

-- Đồng bộ dữ liệu các kiện đang bị thiếu chuyen_xe_chang_id trên chuyến đang chạy
UPDATE public.chi_tiet_chuyen_xe ct
SET chuyen_xe_chang_id = COALESCE(
  (
    SELECT c.id
    FROM public.chuyen_xe_chang c
    JOIN public.don_hang dh ON dh.id = ct.don_hang_id
    LEFT JOIN public.kho_hang kd ON kd.id = dh.kho_dich_id
    WHERE c.chuyen_xe_id = ct.chuyen_xe_id
      AND (
        c.kho_den_id = dh.kho_dich_id
        OR c.kho_den_id = dh.kho_trung_tam_dich_id
        OR (kd.cap_kho = 2 AND kd.kho_trung_tam_id = c.kho_den_id)
      )
    ORDER BY c.thu_tu_chuyen
    LIMIT 1
  ),
  (
    SELECT c.id
    FROM public.chuyen_xe_chang c
    WHERE c.chuyen_xe_id = ct.chuyen_xe_id
    ORDER BY c.thu_tu_chuyen
    LIMIT 1
  )
)
WHERE ct.chuyen_xe_chang_id IS NULL;

-- Đồng bộ các kiện đã quét dỡ (DA_DO_HANG) vào bảng quet_nhap_kho_chang để bộ đếm hiển thị đúng
INSERT INTO public.quet_nhap_kho_chang (chuyen_xe_chang_id, don_hang_id, kho_hang_id, quet_luc)
SELECT
  ct.chuyen_xe_chang_id,
  ct.don_hang_id,
  c.kho_den_id,
  COALESCE(ct.ngay_do_hang, NOW())
FROM public.chi_tiet_chuyen_xe ct
JOIN public.chuyen_xe_chang c ON c.id = ct.chuyen_xe_chang_id
WHERE ct.trang_thai = 'DA_DO_HANG'
  AND ct.chuyen_xe_chang_id IS NOT NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.quet_nhap_kho_chang qn
    WHERE qn.chuyen_xe_chang_id = ct.chuyen_xe_chang_id
      AND qn.don_hang_id = ct.don_hang_id
  )
ON CONFLICT (chuyen_xe_chang_id, don_hang_id) DO NOTHING;

GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_quet_kien_chuyen(BIGINT, TEXT, TEXT) TO authenticated;

-- Cập nhật hàm tra cứu chuyến theo xe: so_kien chỉ đếm các kiện ĐANG NẰM TRÊN XE (DA_XEP_HANG),
-- không cộng các kiện đã dỡ xuống các kho trước đó (DA_DO_HANG).
CREATE OR REPLACE FUNCTION public.nhan_vien_kho_tim_chuyen_theo_xe(
  p_tu_khoa TEXT
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_kho_id BIGINT;
  v_xe public.xe%ROWTYPE;
  v_tu_khoa TEXT := BTRIM(COALESCE(p_tu_khoa, ''));
  v_bien_so_chuan TEXT;
  v_chuyen_xe JSONB;
BEGIN
  SELECT nv.kho_hang_id INTO v_kho_id
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_KHO'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';
  IF v_kho_id IS NULL THEN
    RAISE EXCEPTION 'Nhân viên chưa được gán kho';
  END IF;
  IF v_tu_khoa = '' THEN
    RAISE EXCEPTION 'Hãy nhập ID xe hoặc biển số xe';
  END IF;

  v_bien_so_chuan := regexp_replace(UPPER(v_tu_khoa), '[^A-Z0-9]', '', 'g');
  SELECT x.* INTO v_xe
  FROM public.xe x
  LEFT JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
  WHERE (
      (v_tu_khoa ~ '^[0-9]+$' AND x.id::TEXT = v_tu_khoa)
      OR regexp_replace(UPPER(x.bien_so_xe), '[^A-Z0-9]', '', 'g') = v_bien_so_chuan
    )
    AND (
      tx.kho_hang_id = v_kho_id
      OR EXISTS (
        SELECT 1 FROM public.chuyen_xe cx
        JOIN public.chuyen_xe_chang c ON c.chuyen_xe_id = cx.id
        WHERE cx.xe_id = x.id
          AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
          AND (c.kho_di_id = v_kho_id OR c.kho_den_id = v_kho_id)
      )
    )
  ORDER BY CASE WHEN x.id::TEXT = v_tu_khoa THEN 0 ELSE 1 END
  LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy xe trong phạm vi kho với ID hoặc biển số đã nhập';
  END IF;

  SELECT COALESCE(jsonb_agg(to_jsonb(q) - 'ngay_tao' ORDER BY q.ngay_tao DESC), '[]'::JSONB)
  INTO v_chuyen_xe
  FROM (
    SELECT cx.id, cx.ma_chuyen::VARCHAR, cx.trang_thai::VARCHAR,
      x.bien_so_xe::VARCHAR, tx.ho_ten::VARCHAR AS ten_tai_xe,
      c.id AS chang_id, c.thu_tu_chuyen, c.kho_di_id,
      kd.ten_kho::VARCHAR AS ten_kho_di, c.kho_den_id,
      kn.ten_kho::VARCHAR AS ten_kho_den,
      CASE WHEN c.kho_di_id = v_kho_id THEN 'XEP_LEN_XE' ELSE 'NHAP_KHO' END AS thao_tac,
      EXISTS (
        SELECT 1 FROM public.niem_phong_xe np
        WHERE np.chuyen_xe_id = cx.id AND np.trang_thai = 'DA_NIEM_PHONG'
      ) AS da_niem_phong,
      (SELECT np.ma_niem_phong FROM public.niem_phong_xe np
        WHERE np.chuyen_xe_id = cx.id AND np.trang_thai = 'DA_NIEM_PHONG'
        ORDER BY np.thoi_gian_niem_phong DESC LIMIT 1) AS ma_niem_phong,
      -- Chỉ đếm số kiện đang thực sự nằm trên xe (gồm đã xếp & đang vận chuyển, loại trừ kiện đã dỡ)
      (SELECT COUNT(*) FROM public.chi_tiet_chuyen_xe ct
        WHERE ct.chuyen_xe_id = cx.id
          AND COALESCE(ct.trang_thai, '') <> 'DA_DO_HANG'
          AND COALESCE(ct.da_quet_nhap_kho, FALSE) = FALSE)::BIGINT AS so_kien,
      (SELECT COUNT(*) FROM public.chi_tiet_chuyen_xe ct
        WHERE ct.chuyen_xe_chang_id = c.id)::BIGINT AS so_kien_chang,
      (SELECT COUNT(*) FROM public.quet_nhap_kho_chang qn
        WHERE qn.chuyen_xe_chang_id = c.id)::BIGINT AS so_kien_da_nhap,
      NOT EXISTS (
        SELECT 1 FROM public.chi_tiet_chuyen_xe ct
        WHERE ct.chuyen_xe_chang_id = c.id
          AND NOT EXISTS (
            SELECT 1 FROM public.quet_nhap_kho_chang qn
            WHERE qn.chuyen_xe_chang_id = c.id
              AND qn.don_hang_id = ct.don_hang_id
          )
      ) AS da_do_xong,
      cx.ngay_tao
    FROM public.chuyen_xe cx
    JOIN public.xe x ON x.id = cx.xe_id
    LEFT JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
    JOIN LATERAL (
      SELECT c0.*
      FROM public.chuyen_xe_chang c0
      LEFT JOIN LATERAL (
        SELECT 1 AS tim_thay
        FROM public.niem_phong_xe np0
        WHERE np0.chuyen_xe_id = cx.id
          AND np0.kho_niem_phong_id = c0.kho_di_id
          AND np0.trang_thai = 'DA_NIEM_PHONG'
        LIMIT 1
      ) niem_phong_chang ON TRUE
      LEFT JOIN LATERAL (
        SELECT 1 AS tim_thay
        FROM public.chi_tiet_chuyen_xe ct0
        WHERE ct0.chuyen_xe_id = cx.id
          AND ct0.chuyen_xe_chang_id = c0.id
          AND NOT EXISTS (
            SELECT 1 FROM public.quet_nhap_kho_chang qn0
            WHERE qn0.chuyen_xe_chang_id = c0.id
              AND qn0.don_hang_id = ct0.don_hang_id
          )
        LIMIT 1
      ) kien_chua_do ON TRUE
      WHERE c0.chuyen_xe_id = cx.id
        AND (
          (
            c0.kho_den_id = v_kho_id
            AND c0.trang_thai IN ('DANG_DI', 'DA_DEN')
            AND (
              c0.trang_thai = 'DANG_DI'
              OR cx.trang_thai = 'DA_DEN'
              OR niem_phong_chang.tim_thay IS NOT NULL
              OR kien_chua_do.tim_thay IS NOT NULL
            )
          )
          OR (
            c0.kho_di_id = v_kho_id
            AND c0.trang_thai = 'CHO_KHOI_HANH'
            AND cx.trang_thai IN ('CHO_KHOI_HANH', 'DANG_XEP_HANG')
            AND NOT EXISTS (
              SELECT 1 FROM public.chuyen_xe_chang truoc
              WHERE truoc.chuyen_xe_id = cx.id
                AND truoc.thu_tu_chuyen < c0.thu_tu_chuyen
                AND truoc.trang_thai <> 'DA_DEN'
            )
            AND NOT EXISTS (
              SELECT 1
              FROM public.chuyen_xe_chang truoc
              JOIN public.chi_tiet_chuyen_xe ct_truoc
                ON ct_truoc.chuyen_xe_id = truoc.chuyen_xe_id
               AND ct_truoc.chuyen_xe_chang_id = truoc.id
              WHERE truoc.chuyen_xe_id = c0.chuyen_xe_id
                AND truoc.thu_tu_chuyen < c0.thu_tu_chuyen
                AND NOT EXISTS (
                  SELECT 1 FROM public.quet_nhap_kho_chang qn_truoc
                  WHERE qn_truoc.chuyen_xe_chang_id = truoc.id
                    AND qn_truoc.don_hang_id = ct_truoc.don_hang_id
                )
            )
          )
        )
      ORDER BY CASE WHEN c0.kho_den_id = v_kho_id THEN 0 ELSE 1 END,
        c0.thu_tu_chuyen
      LIMIT 1
    ) c ON TRUE
    JOIN public.kho_hang kd ON kd.id = c.kho_di_id
    JOIN public.kho_hang kn ON kn.id = c.kho_den_id
    WHERE cx.xe_id = v_xe.id
      AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
  ) q;

  RETURN jsonb_build_object(
    'xe', jsonb_build_object(
      'id', v_xe.id,
      'bien_so_xe', v_xe.bien_so_xe,
      'trang_thai', v_xe.trang_thai,
      'ten_tai_xe', (SELECT nv.ho_ten FROM public.nhan_vien nv WHERE nv.id = v_xe.tai_xe_id)
    ),
    'chuyen_xe', v_chuyen_xe
  );
END;
$$;

GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_tim_chuyen_theo_xe(TEXT) TO authenticated;
NOTIFY pgrst, 'reload schema';
