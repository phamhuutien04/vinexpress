-- Nhân viên kho: kiểm tra trạng thái kiện hàng (quét QR/Code 128 hoặc nhập mã)
-- và gỡ kiện khỏi chuyến xe nếu kiện bị quét nhầm hoặc rớt lại tại kho.

CREATE OR REPLACE FUNCTION public.nhan_vien_kho_kiem_tra_kien(
  p_ma TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_kho_gui RECORD;
  v_kho_dich RECORD;
  v_kho_ht RECORD;
  v_chuyen JSONB := NULL;
  v_co_the_go BOOLEAN := FALSE;
  v_ly_do_khong_the_go TEXT := NULL;
  v_nhat_ky JSONB := '[]'::JSONB;
  v_ct RECORD;
  v_da_quet_nhap BOOLEAN := FALSE;
  v_da_niem_phong BOOLEAN := FALSE;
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

  IF COALESCE(BTRIM(p_ma), '') = '' THEN
    RAISE EXCEPTION 'Hãy nhập hoặc quét mã kiện hàng';
  END IF;

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.ma_qr::TEXT = BTRIM(p_ma)
     OR UPPER(dh.ma_van_don) = UPPER(BTRIM(p_ma))
  LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy kiện hàng với mã đã nhập';
  END IF;

  SELECT id, ma_kho, ten_kho INTO v_kho_gui
  FROM public.kho_hang WHERE id = v_don.kho_gui_id;

  SELECT id, ma_kho, ten_kho INTO v_kho_dich
  FROM public.kho_hang WHERE id = v_don.kho_dich_id;

  SELECT id, ma_kho, ten_kho INTO v_kho_ht
  FROM public.kho_hang WHERE id = v_don.kho_hien_tai_id;

  -- Kiểm tra kiện có đang gắn trên chuyến xe chưa hoàn thành / chưa hủy nào không.
  SELECT
    ct.id AS chi_tiet_id,
    ct.chuyen_xe_id,
    ct.chuyen_xe_chang_id,
    ct.trang_thai AS trang_thai_kien_tren_chuyen,
    ct.da_quet_nhap_kho,
    ct.ngay_xep_hang,
    cx.ma_chuyen,
    cx.trang_thai AS trang_thai_chuyen,
    x.bien_so_xe,
    tx.ho_ten AS ten_tai_xe,
    c.kho_di_id,
    c.kho_den_id,
    kd.ten_kho AS ten_kho_di,
    kn.ten_kho AS ten_kho_den
  INTO v_ct
  FROM public.chi_tiet_chuyen_xe ct
  JOIN public.chuyen_xe cx ON cx.id = ct.chuyen_xe_id
  JOIN public.xe x ON x.id = cx.xe_id
  LEFT JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
  LEFT JOIN LATERAL (
    SELECT c0.*
    FROM public.chuyen_xe_chang c0
    WHERE (ct.chuyen_xe_chang_id IS NOT NULL AND c0.id = ct.chuyen_xe_chang_id)
       OR (ct.chuyen_xe_chang_id IS NULL AND c0.chuyen_xe_id = cx.id AND c0.thu_tu_chuyen = 1)
    ORDER BY c0.thu_tu_chuyen
    LIMIT 1
  ) c ON TRUE
  LEFT JOIN public.kho_hang kd ON kd.id = c.kho_di_id
  LEFT JOIN public.kho_hang kn ON kn.id = c.kho_den_id
  WHERE ct.don_hang_id = v_don.id
    AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
  ORDER BY ct.ngay_xep_hang DESC, ct.id DESC
  LIMIT 1;

  IF FOUND THEN
    v_da_quet_nhap := COALESCE(v_ct.da_quet_nhap_kho, FALSE)
      OR v_ct.trang_thai_kien_tren_chuyen = 'DA_DO_HANG'
      OR (
        v_ct.chuyen_xe_chang_id IS NOT NULL
        AND EXISTS (
          SELECT 1 FROM public.quet_nhap_kho_chang qn
          WHERE qn.chuyen_xe_chang_id = v_ct.chuyen_xe_chang_id
            AND qn.don_hang_id = v_don.id
        )
      );

    SELECT EXISTS (
      SELECT 1 FROM public.niem_phong_xe np
      WHERE np.chuyen_xe_id = v_ct.chuyen_xe_id
        AND np.trang_thai = 'DA_NIEM_PHONG'
    ) INTO v_da_niem_phong;

    v_chuyen := jsonb_build_object(
      'chi_tiet_id', v_ct.chi_tiet_id,
      'chuyen_xe_id', v_ct.chuyen_xe_id,
      'ma_chuyen', v_ct.ma_chuyen,
      'bien_so_xe', v_ct.bien_so_xe,
      'ten_tai_xe', v_ct.ten_tai_xe,
      'trang_thai_chuyen', v_ct.trang_thai_chuyen,
      'trang_thai_kien_tren_chuyen', v_ct.trang_thai_kien_tren_chuyen,
      'da_quet_nhap_kho', v_da_quet_nhap,
      'da_niem_phong', v_da_niem_phong,
      'kho_di_id', v_ct.kho_di_id,
      'kho_den_id', v_ct.kho_den_id,
      'ten_kho_di', v_ct.ten_kho_di,
      'ten_kho_den', v_ct.ten_kho_den,
      'ngay_xep_hang', v_ct.ngay_xep_hang
    );

    IF v_da_quet_nhap THEN
      v_co_the_go := FALSE;
      v_ly_do_khong_the_go := 'Kiện đã được quét dỡ nhập tại kho đến';
    ELSIF v_don.kho_hien_tai_id = v_nv.kho_hang_id
       OR v_ct.kho_di_id = v_nv.kho_hang_id THEN
      v_co_the_go := TRUE;
    ELSE
      v_co_the_go := FALSE;
      v_ly_do_khong_the_go := 'Chỉ kho xuất phát hoặc kho đang giữ kiện mới được gỡ khỏi chuyến xe';
    END IF;
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'hanh_dong', q.hanh_dong,
        'ghi_chu', q.ghi_chu,
        'thoi_gian', q.thoi_gian,
        'ten_kho', q.ten_kho
      )
      ORDER BY q.thoi_gian DESC
    ),
    '[]'::JSONB
  )
  INTO v_nhat_ky
  FROM (
    SELECT nk.hanh_dong, nk.ghi_chu, nk.thoi_gian, k.ten_kho
    FROM public.nhat_ky_don_hang nk
    LEFT JOIN public.kho_hang k ON k.id = nk.kho_id
    WHERE nk.don_hang_id = v_don.id
    ORDER BY nk.thoi_gian DESC
    LIMIT 5
  ) q;

  RETURN jsonb_build_object(
    'don_hang', jsonb_build_object(
      'id', v_don.id,
      'ma_van_don', v_don.ma_van_don,
      'trang_thai', v_don.trang_thai,
      'can_nang', v_don.can_nang,
      'ngay_cap_nhat', v_don.ngay_cap_nhat,
      'kho_gui_id', v_don.kho_gui_id,
      'ma_kho_gui', v_kho_gui.ma_kho,
      'ten_kho_gui', v_kho_gui.ten_kho,
      'kho_dich_id', v_don.kho_dich_id,
      'ma_kho_dich', v_kho_dich.ma_kho,
      'ten_kho_dich', v_kho_dich.ten_kho,
      'kho_hien_tai_id', v_don.kho_hien_tai_id,
      'ma_kho_hien_tai', v_kho_ht.ma_kho,
      'ten_kho_hien_tai', v_kho_ht.ten_kho,
      'o_tai_kho_nay', (v_don.kho_hien_tai_id = v_nv.kho_hang_id)
    ),
    'chuyen_xe_hien_tai', v_chuyen,
    'co_the_go_khoi_xe', v_co_the_go,
    'ly_do_khong_the_go', v_ly_do_khong_the_go,
    'nhat_ky_gan_day', v_nhat_ky
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.nhan_vien_kho_go_kien_khoi_chuyen(
  p_don_hang_id BIGINT,
  p_chuyen_xe_id BIGINT,
  p_ly_do TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_don public.don_hang%ROWTYPE;
  v_chuyen public.chuyen_xe%ROWTYPE;
  v_ct public.chi_tiet_chuyen_xe%ROWTYPE;
  v_kho_di_id BIGINT;
  v_bien_so VARCHAR;
  v_trang_thai_moi VARCHAR;
  v_con_kien BIGINT;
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

  SELECT dh.* INTO v_don
  FROM public.don_hang dh
  WHERE dh.id = p_don_hang_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy kiện hàng';
  END IF;

  SELECT cx.* INTO v_chuyen
  FROM public.chuyen_xe cx
  WHERE cx.id = p_chuyen_xe_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy chuyến xe';
  END IF;
  IF v_chuyen.trang_thai IN ('DA_HOAN_THANH', 'DA_HUY') THEN
    RAISE EXCEPTION 'Chuyến xe đã kết thúc, không thể gỡ kiện';
  END IF;

  SELECT ct.* INTO v_ct
  FROM public.chi_tiet_chuyen_xe ct
  WHERE ct.chuyen_xe_id = p_chuyen_xe_id
    AND ct.don_hang_id = p_don_hang_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kiện hàng không còn gắn trên chuyến xe này';
  END IF;

  IF COALESCE(v_ct.da_quet_nhap_kho, FALSE)
     OR v_ct.trang_thai = 'DA_DO_HANG'
     OR (
       v_ct.chuyen_xe_chang_id IS NOT NULL
       AND EXISTS (
         SELECT 1 FROM public.quet_nhap_kho_chang qn
         WHERE qn.chuyen_xe_chang_id = v_ct.chuyen_xe_chang_id
           AND qn.don_hang_id = v_don.id
       )
     ) THEN
    RAISE EXCEPTION 'Kiện hàng đã được quét nhập tại kho đến, không thể gỡ khỏi chuyến';
  END IF;

  SELECT c.kho_di_id INTO v_kho_di_id
  FROM public.chuyen_xe_chang c
  WHERE (v_ct.chuyen_xe_chang_id IS NOT NULL AND c.id = v_ct.chuyen_xe_chang_id)
     OR (v_ct.chuyen_xe_chang_id IS NULL AND c.chuyen_xe_id = p_chuyen_xe_id AND c.thu_tu_chuyen = 1)
  ORDER BY c.thu_tu_chuyen
  LIMIT 1;

  IF v_don.kho_hien_tai_id IS DISTINCT FROM v_nv.kho_hang_id
     AND v_kho_di_id IS DISTINCT FROM v_nv.kho_hang_id THEN
    RAISE EXCEPTION 'Bạn chỉ có thể gỡ kiện đang rớt lại tại kho của mình';
  END IF;

  SELECT x.bien_so_xe INTO v_bien_so
  FROM public.xe x WHERE x.id = v_chuyen.xe_id;

  DELETE FROM public.chi_tiet_chuyen_xe
  WHERE id = v_ct.id;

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

  -- Nếu chuyến đang ở trạng thái đang xếp hàng và không còn kiện nào, đưa về chờ khởi hành.
  IF v_chuyen.trang_thai = 'DANG_XEP_HANG' THEN
    SELECT COUNT(*) INTO v_con_kien
    FROM public.chi_tiet_chuyen_xe
    WHERE chuyen_xe_id = p_chuyen_xe_id;

    IF v_con_kien = 0 AND NOT EXISTS (
      SELECT 1 FROM public.niem_phong_xe np
      WHERE np.chuyen_xe_id = p_chuyen_xe_id
        AND np.trang_thai = 'DA_NIEM_PHONG'
    ) THEN
      UPDATE public.chuyen_xe
      SET trang_thai = 'CHO_KHOI_HANH', ngay_cap_nhat = NOW()
      WHERE id = p_chuyen_xe_id;
    END IF;
  END IF;

  v_ghi_chu := 'Đã gỡ kiện khỏi chuyến '
    || COALESCE(v_chuyen.ma_chuyen, '#' || p_chuyen_xe_id::TEXT)
    || CASE WHEN v_bien_so IS NOT NULL THEN ' (' || v_bien_so || ')' ELSE '' END
    || CASE
         WHEN COALESCE(BTRIM(p_ly_do), '') <> '' THEN ' • Lý do: ' || BTRIM(p_ly_do)
         ELSE ' • Kiện còn ở lại tại kho'
       END;

  INSERT INTO public.nhat_ky_don_hang (
    nhan_vien_id, don_hang_id, khach_hang_id, hanh_dong,
    trang_thai_cu, trang_thai_moi, kho_id, ghi_chu
  ) VALUES (
    v_nv.id, v_don.id, v_don.khach_hang_id,
    'Nhân viên kho gỡ kiện khỏi chuyến xe',
    v_don.trang_thai, v_trang_thai_moi, v_nv.kho_hang_id,
    v_ghi_chu
  );

  RETURN jsonb_build_object(
    'ok', TRUE,
    'ma_van_don', v_don.ma_van_don,
    'ma_chuyen', v_chuyen.ma_chuyen,
    'trang_thai_moi', v_trang_thai_moi
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.nhan_vien_kho_lich_su_thao_tac(
  p_limit INTEGER DEFAULT 100
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_nv public.nhan_vien%ROWTYPE;
  v_limit INTEGER := GREATEST(1, LEAST(COALESCE(p_limit, 100), 300));
  v_result JSONB := '[]'::JSONB;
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

  WITH su_kien AS (
    -- 1. Nhật ký thao tác kiện hàng (nhập kho, xếp lên xe, dỡ xe, gỡ kiện)
    SELECT
      'nk-' || nk.id::TEXT AS id,
      CASE
        WHEN nk.hanh_dong ILIKE '%gỡ kiện%' THEN 'GO_KIEN'
        WHEN nk.hanh_dong ILIKE '%xếp kiện%' THEN 'XEP_LEN_XE'
        WHEN nk.hanh_dong ILIKE '%dỡ kiện%' THEN 'DO_XE'
        ELSE 'NHAP_KHO'
      END AS loai,
      nk.hanh_dong::TEXT AS tieu_de,
      COALESCE(nk.ghi_chu, '')::TEXT AS ghi_chu,
      dh.ma_van_don::TEXT AS ma_van_don,
      dh.can_nang AS can_nang,
      NULL::TEXT AS ma_chuyen,
      NULL::TEXT AS bien_so_xe,
      NULL::TEXT AS ma_niem_phong,
      k.ten_kho::TEXT AS ten_kho,
      nk.thoi_gian AS thoi_gian
    FROM public.nhat_ky_don_hang nk
    LEFT JOIN public.don_hang dh ON dh.id = nk.don_hang_id
    LEFT JOIN public.kho_hang k ON k.id = nk.kho_id
    WHERE nk.nhan_vien_id = v_nv.id

    UNION ALL

    -- 2. Quét dỡ kiện theo chặng (nếu chưa có bản ghi trùng thời điểm trong nhat_ky_don_hang)
    SELECT
      'qn-' || qn.id::TEXT AS id,
      'DO_XE' AS loai,
      'Quét dỡ kiện từ xe'::TEXT AS tieu_de,
      ('Đã dỡ kiện từ chuyến ' || COALESCE(cx.ma_chuyen, '#' || cx.id::TEXT))::TEXT AS ghi_chu,
      dh.ma_van_don::TEXT AS ma_van_don,
      dh.can_nang AS can_nang,
      cx.ma_chuyen::TEXT AS ma_chuyen,
      x.bien_so_xe::TEXT AS bien_so_xe,
      NULL::TEXT AS ma_niem_phong,
      k.ten_kho::TEXT AS ten_kho,
      qn.quet_luc AS thoi_gian
    FROM public.quet_nhap_kho_chang qn
    JOIN public.chuyen_xe_chang c ON c.id = qn.chuyen_xe_chang_id
    JOIN public.chuyen_xe cx ON cx.id = c.chuyen_xe_id
    LEFT JOIN public.xe x ON x.id = cx.xe_id
    LEFT JOIN public.don_hang dh ON dh.id = qn.don_hang_id
    LEFT JOIN public.kho_hang k ON k.id = qn.kho_hang_id
    WHERE qn.nhan_vien_id = v_nv.id
      AND NOT EXISTS (
        SELECT 1
        FROM public.nhat_ky_don_hang nk
        WHERE nk.nhan_vien_id = v_nv.id
          AND nk.don_hang_id = qn.don_hang_id
          AND nk.hanh_dong ILIKE '%dỡ kiện%'
          AND ABS(EXTRACT(EPOCH FROM (nk.thoi_gian - qn.quet_luc))) < 10
      )

    UNION ALL

    -- 3. Niêm phong xe
    SELECT
      'np-' || np.id::TEXT AS id,
      'NIEM_PHONG' AS loai,
      'Niêm phong chuyến xe'::TEXT AS tieu_de,
      ('Đã niêm phong xe ' || COALESCE(x.bien_so_xe, '') || ' • Mã dây: ' || np.ma_niem_phong)::TEXT AS ghi_chu,
      NULL::TEXT AS ma_van_don,
      NULL::NUMERIC AS can_nang,
      cx.ma_chuyen::TEXT AS ma_chuyen,
      x.bien_so_xe::TEXT AS bien_so_xe,
      np.ma_niem_phong::TEXT AS ma_niem_phong,
      k.ten_kho::TEXT AS ten_kho,
      np.thoi_gian_niem_phong AS thoi_gian
    FROM public.niem_phong_xe np
    JOIN public.chuyen_xe cx ON cx.id = np.chuyen_xe_id
    LEFT JOIN public.xe x ON x.id = cx.xe_id
    LEFT JOIN public.kho_hang k ON k.id = np.kho_niem_phong_id
    WHERE np.nguoi_niem_phong_id = v_nv.id

    UNION ALL

    -- 4. Mở niêm phong xe
    SELECT
      'mnp-' || np.id::TEXT AS id,
      'MO_NIEM_PHONG' AS loai,
      'Mở niêm phong chuyến xe'::TEXT AS tieu_de,
      ('Đã kiểm tra và mở niêm phong xe ' || COALESCE(x.bien_so_xe, '') || ' • Mã dây: ' || np.ma_niem_phong)::TEXT AS ghi_chu,
      NULL::TEXT AS ma_van_don,
      NULL::NUMERIC AS can_nang,
      cx.ma_chuyen::TEXT AS ma_chuyen,
      x.bien_so_xe::TEXT AS bien_so_xe,
      np.ma_niem_phong::TEXT AS ma_niem_phong,
      k.ten_kho::TEXT AS ten_kho,
      np.thoi_gian_mo AS thoi_gian
    FROM public.niem_phong_xe np
    JOIN public.chuyen_xe cx ON cx.id = np.chuyen_xe_id
    LEFT JOIN public.xe x ON x.id = cx.xe_id
    LEFT JOIN public.kho_hang k ON k.id = np.kho_mo_niem_phong_id
    WHERE np.nguoi_mo_id = v_nv.id
      AND np.thoi_gian_mo IS NOT NULL
  )
  SELECT COALESCE(
    jsonb_agg(to_jsonb(q) ORDER BY q.thoi_gian DESC),
    '[]'::JSONB
  )
  INTO v_result
  FROM (
    SELECT * FROM su_kien
    ORDER BY thoi_gian DESC
    LIMIT v_limit
  ) q;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.nhan_vien_kho_kiem_tra_kien(TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_go_kien_khoi_chuyen(BIGINT, BIGINT, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_lich_su_thao_tac(INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_kiem_tra_kien(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_go_kien_khoi_chuyen(BIGINT, BIGINT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_lich_su_thao_tac(INTEGER) TO authenticated;
NOTIFY pgrst, 'reload schema';
