-- VINEXPRESS - Chặn gán xe tại kho gốc khi xe đang ở kho khác chưa chạy chuyến về
-- & Xóa bản ghi chuyến gán nhầm CX261218101176593
-- Chạy an toàn trong Supabase SQL Editor.

-- 1. Xóa chuyến gán nhầm CX261218101176593 (cùng các chặng liên quan qua ON DELETE CASCADE)
DELETE FROM public.chuyen_xe
WHERE UPPER(BTRIM(ma_chuyen)) = 'CX261218101176593'
   OR UPPER(BTRIM(ma_chuyen)) LIKE 'CX2612181011%76593%';

-- 2. Đồng bộ lại đúng kho hiện tại (kho_hien_tai_id) và trạng thái SAN_SANG cho mọi xe không có chuyến đang chạy
WITH chuyen_hoan_thanh_gan_nhat AS (
  SELECT DISTINCT ON (cx.xe_id)
    cx.xe_id,
    c_cuoi.kho_den_id
  FROM public.chuyen_xe cx
  JOIN LATERAL (
    SELECT c.kho_den_id
    FROM public.chuyen_xe_chang c
    WHERE c.chuyen_xe_id = cx.id
      AND c.trang_thai = 'DA_DEN'
    ORDER BY c.thu_tu_chuyen DESC
    LIMIT 1
  ) c_cuoi ON TRUE
  WHERE cx.trang_thai = 'DA_HOAN_THANH'
    AND NOT EXISTS (
      SELECT 1 FROM public.chuyen_xe cx_moi
      WHERE cx_moi.xe_id = cx.xe_id
        AND cx_moi.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
    )
  ORDER BY cx.xe_id,
    COALESCE(cx.ngay_den_thuc_te, cx.ngay_cap_nhat, cx.ngay_tao) DESC,
    cx.id DESC
)
UPDATE public.xe x
SET trang_thai = 'SAN_SANG',
    kho_hien_tai_id = g.kho_den_id,
    ngay_cap_nhat = NOW()
FROM chuyen_hoan_thanh_gan_nhat g
WHERE x.id = g.xe_id
  AND x.trang_thai IN ('DANG_CHAY', 'SAN_SANG');

-- Với xe chưa từng hoàn thành chuyến nào và không có chuyến đang chạy, vị trí mặc định là kho gốc của tài xế
UPDATE public.xe x
SET kho_hien_tai_id = nv.kho_hang_id,
    trang_thai = CASE WHEN x.trang_thai = 'DANG_CHAY' THEN 'SAN_SANG' ELSE x.trang_thai END,
    ngay_cap_nhat = NOW()
FROM public.nhan_vien nv
WHERE nv.id = x.tai_xe_id
  AND x.kho_hien_tai_id IS NULL
  AND NOT EXISTS (
    SELECT 1 FROM public.chuyen_xe cx
    WHERE cx.xe_id = x.id
      AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
  );

-- 3. Danh sách xe tại kho:
-- • Trả về đầy đủ tất cả xe thuộc kho (kể cả xe đang chạy hoặc đang đậu ở kho xa chờ quay về)
--   với trạng thái DANG_CHAY / DANG_O_KHO_KHAC để UI hiển thị mờ (không cho chọn).
-- • Trả về các xe của kho khác đang thực sự đậu tại kho này với trạng thái CHO_CHANG_VE để kho này tạo chuyến quay về.
DROP FUNCTION IF EXISTS public.quan_ly_kho_danh_sach_xe(BIGINT);

CREATE OR REPLACE FUNCTION public.quan_ly_kho_danh_sach_xe(p_kho_id BIGINT)
RETURNS TABLE(
  id BIGINT,
  bien_so_xe VARCHAR,
  tai_trong NUMERIC,
  trang_thai VARCHAR,
  tai_xe_id BIGINT,
  ten_tai_xe VARCHAR,
  so_dien_thoai VARCHAR,
  ten_kho_hien_tai VARCHAR
)
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
BEGIN
  IF NOT public.quan_ly_kho_duoc_quan_ly(p_kho_id) THEN
    RAISE EXCEPTION 'Kho không thuộc phạm vi quản lý';
  END IF;

  RETURN QUERY
  SELECT
    x.id,
    x.bien_so_xe::VARCHAR,
    x.tai_trong,
    CASE
      -- Xe từ kho khác đang thực sự đậu tại kho này & rảnh -> kho này được tạo chuyến quay về
      WHEN nv.kho_hang_id <> p_kho_id
        AND x.kho_hien_tai_id = p_kho_id
      THEN 'CHO_CHANG_VE'::VARCHAR
      -- Xe thuộc kho này nhưng đang có chuyến chưa hoàn thành
      WHEN nv.kho_hang_id = p_kho_id
        AND (
          x.trang_thai = 'DANG_CHAY'
          OR EXISTS (
            SELECT 1 FROM public.chuyen_xe cx
            WHERE cx.xe_id = x.id
              AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
          )
        )
      THEN 'DANG_CHAY'::VARCHAR
      -- Xe thuộc kho này nhưng đang đậu ở kho khác chưa chạy chuyến về -> hiện mờ, không cho chọn
      WHEN nv.kho_hang_id = p_kho_id
        AND COALESCE(x.kho_hien_tai_id, nv.kho_hang_id) <> p_kho_id
      THEN 'DANG_O_KHO_KHAC'::VARCHAR
      -- Xe thuộc kho này và đang đậu sẵn sàng tại kho
      ELSE 'SAN_SANG'::VARCHAR
    END AS trang_thai,
    x.tai_xe_id,
    nv.ho_ten::VARCHAR,
    nv.so_dien_thoai::VARCHAR,
    COALESCE(k_ht.ten_kho, k_tx.ten_kho)::VARCHAR AS ten_kho_hien_tai
  FROM public.xe x
  JOIN public.nhan_vien nv ON nv.id = x.tai_xe_id
  LEFT JOIN public.kho_hang k_tx ON k_tx.id = nv.kho_hang_id
  LEFT JOIN public.kho_hang k_ht ON k_ht.id = COALESCE(x.kho_hien_tai_id, nv.kho_hang_id)
  WHERE nv.vai_tro = 'VAN_CHUYEN'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG'
    AND x.trang_thai IN ('SAN_SANG', 'DANG_CHAY')
    AND (
      -- Nhóm 1: Toàn bộ xe thuộc kho này (sẵn sàng, đang chạy, hoặc đang ở kho khác)
      nv.kho_hang_id = p_kho_id
      -- Nhóm 2: Xe từ kho khác đang thực sự đậu tại kho này & rảnh chờ chuyến quay về
      OR (
        nv.kho_hang_id <> p_kho_id
        AND x.trang_thai = 'SAN_SANG'
        AND x.kho_hien_tai_id = p_kho_id
        AND (
          (k_tx.cap_kho = 2 AND k_tx.kho_trung_tam_id = p_kho_id)
          OR k_tx.cap_kho = 1
        )
        AND NOT EXISTS (
          SELECT 1 FROM public.chuyen_xe cx
          WHERE cx.xe_id = x.id
            AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
        )
      )
    )
  ORDER BY CASE
      WHEN nv.kho_hang_id = p_kho_id AND COALESCE(x.kho_hien_tai_id, nv.kho_hang_id) = p_kho_id AND x.trang_thai = 'SAN_SANG' THEN 0
      WHEN nv.kho_hang_id <> p_kho_id AND x.kho_hien_tai_id = p_kho_id THEN 1
      ELSE 2
    END,
    x.bien_so_xe;
END;
$$;

-- 4. Gán xe tạo chuyến đơn chặng (ví dụ từ Kho cấp 2 lên Kho cấp 1): chặn cứng nếu xe đang ở kho khác chưa về
CREATE OR REPLACE FUNCTION public.quan_ly_kho_gan_xe_tao_chuyen(
  p_kho_di_id BIGINT,
  p_kho_den_id BIGINT,
  p_xe_id BIGINT,
  p_ngay_du_kien TIMESTAMPTZ DEFAULT NULL
) RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv_id BIGINT;
  v_chuyen_id BIGINT;
  v_ma VARCHAR;
  v_cap_di SMALLINT;
  v_kho_cha BIGINT;
  v_vi_tri_xe BIGINT;
BEGIN
  IF p_kho_di_id = p_kho_den_id THEN
    RAISE EXCEPTION 'Kho đi và kho đến phải khác nhau';
  END IF;
  IF NOT public.quan_ly_kho_duoc_quan_ly(p_kho_di_id) THEN
    RAISE EXCEPTION 'Bạn không quản lý kho khởi hành';
  END IF;

  SELECT nv.id INTO v_nv_id
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'QUAN_LY_KHO'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';
  IF v_nv_id IS NULL THEN
    RAISE EXCEPTION 'Tài khoản không phải quản lý kho';
  END IF;

  SELECT kh.cap_kho, kh.kho_trung_tam_id
  INTO v_cap_di, v_kho_cha
  FROM public.kho_hang kh
  WHERE kh.id = p_kho_di_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy kho khởi hành';
  END IF;
  IF v_cap_di = 2 AND p_kho_den_id <> v_kho_cha THEN
    RAISE EXCEPTION 'Kho cấp 2 chỉ được tạo chuyến lên kho cấp 1 trực thuộc';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.quan_ly_kho_danh_sach_kho_den(p_kho_di_id) d
    WHERE d.id = p_kho_den_id
  ) THEN
    RAISE EXCEPTION 'Kho đến không đúng tuyến được phép';
  END IF;

  SELECT COALESCE(x.kho_hien_tai_id, tx.kho_hang_id)
  INTO v_vi_tri_xe
  FROM public.xe x
  JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
  WHERE x.id = p_xe_id
  FOR UPDATE OF x;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy xe';
  END IF;

  IF v_vi_tri_xe IS DISTINCT FROM p_kho_di_id THEN
    RAISE EXCEPTION 'Xe đang ở kho khác và chưa chạy chuyến quay về kho này';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.chuyen_xe cx
    WHERE cx.xe_id = p_xe_id
      AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
  ) THEN
    RAISE EXCEPTION 'Xe đang có chuyến chưa hoàn thành, không thể gán thêm chuyến';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.xe x
    JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
    LEFT JOIN public.kho_hang k_tx ON k_tx.id = tx.kho_hang_id
    WHERE x.id = p_xe_id
      AND x.trang_thai = 'SAN_SANG'
      AND tx.vai_tro = 'VAN_CHUYEN'
      AND COALESCE(x.kho_hien_tai_id, tx.kho_hang_id) = p_kho_di_id
      AND (
        (tx.kho_hang_id = p_kho_di_id AND EXISTS (
          SELECT 1 FROM public.kho_hang k_den
          WHERE k_den.id = p_kho_den_id AND k_den.cap_kho = 1
        ))
        OR (
          v_cap_di = 1
          AND tx.kho_hang_id <> p_kho_di_id
          AND k_tx.cap_kho = 2
          AND k_tx.kho_trung_tam_id = p_kho_di_id
          AND tx.kho_hang_id = p_kho_den_id
        )
        OR (
          v_cap_di = 1
          AND tx.kho_hang_id <> p_kho_di_id
          AND k_tx.cap_kho = 1
          AND tx.kho_hang_id = p_kho_den_id
        )
      )
      AND tx.trang_thai_duyet = 'DA_DUYET'
      AND tx.trang_thai = 'HOAT_DONG'
  ) THEN
    RAISE EXCEPTION 'Xe không hợp lệ hoặc tuyến quay về không khớp kho gốc của xe';
  END IF;

  v_ma := 'CX' || TO_CHAR(NOW(), 'YYMMDDHH24MISS')
    || UPPER(SUBSTR(REPLACE(gen_random_uuid()::TEXT, '-', ''), 1, 5));

  INSERT INTO public.chuyen_xe (xe_id, ma_chuyen, trang_thai, ngay_du_kien)
  VALUES (p_xe_id, v_ma, 'CHO_KHOI_HANH', p_ngay_du_kien)
  RETURNING id INTO v_chuyen_id;

  INSERT INTO public.chuyen_xe_chang (
    chuyen_xe_id, thu_tu_chuyen, kho_di_id, kho_den_id,
    nguoi_phan_cong_id, ngay_den_du_kien
  ) VALUES (
    v_chuyen_id, 1, p_kho_di_id, p_kho_den_id, v_nv_id, p_ngay_du_kien
  );

  RETURN v_chuyen_id;
END;
$$;

-- 5. Gán xe tạo tuyến nhiều điểm từ Kho cấp 1: chặn cứng nếu xe thuộc kho đang ở kho khác chưa về
CREATE OR REPLACE FUNCTION public.quan_ly_kho_gan_xe_tao_tuyen(
  p_kho_di_id BIGINT,
  p_kho_den_ids BIGINT[],
  p_xe_id BIGINT,
  p_ngay_du_kien TIMESTAMPTZ DEFAULT NULL
) RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nv_id BIGINT;
  v_chuyen_id BIGINT;
  v_ma VARCHAR;
  v_kho_den_id BIGINT;
  v_kho_truoc_id BIGINT;
  v_thu_tu INTEGER;
  v_vi_tri_xe BIGINT;
  v_xe_cap2_quay_ve BOOLEAN := FALSE;
  v_xe_cap1_quay_ve BOOLEAN := FALSE;
BEGIN
  IF COALESCE(array_length(p_kho_den_ids, 1), 0) = 0 THEN
    RAISE EXCEPTION 'Hãy chọn ít nhất một kho điểm đến';
  END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(p_kho_den_ids) d(id)
    WHERE d.id IS NULL OR d.id = p_kho_di_id
  ) THEN
    RAISE EXCEPTION 'Danh sách điểm dừng không hợp lệ';
  END IF;
  IF (SELECT COUNT(*) FROM unnest(p_kho_den_ids) d(id)) <>
     (SELECT COUNT(DISTINCT d.id) FROM unnest(p_kho_den_ids) d(id)) THEN
    RAISE EXCEPTION 'Không được chọn trùng kho trong cùng một tuyến';
  END IF;
  IF NOT public.quan_ly_kho_duoc_quan_ly(p_kho_di_id) THEN
    RAISE EXCEPTION 'Bạn không quản lý kho khởi hành';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.kho_hang k
    WHERE k.id = p_kho_di_id AND k.cap_kho = 1
  ) THEN
    RAISE EXCEPTION 'Chỉ kho cấp 1 được tạo tuyến nhiều điểm';
  END IF;

  SELECT nv.id INTO v_nv_id
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'QUAN_LY_KHO'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';
  IF v_nv_id IS NULL THEN
    RAISE EXCEPTION 'Tài khoản không phải quản lý kho';
  END IF;

  SELECT COALESCE(x.kho_hien_tai_id, tx.kho_hang_id)
  INTO v_vi_tri_xe
  FROM public.xe x
  JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
  WHERE x.id = p_xe_id
  FOR UPDATE OF x;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy xe';
  END IF;

  IF v_vi_tri_xe IS DISTINCT FROM p_kho_di_id THEN
    RAISE EXCEPTION 'Xe đang ở kho khác và chưa chạy chuyến quay về kho này';
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.xe x
    JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
    JOIN public.kho_hang k_tx ON k_tx.id = tx.kho_hang_id
    WHERE x.id = p_xe_id
      AND x.kho_hien_tai_id = p_kho_di_id
      AND k_tx.cap_kho = 2
      AND k_tx.kho_trung_tam_id = p_kho_di_id
  ) INTO v_xe_cap2_quay_ve;

  SELECT EXISTS (
    SELECT 1 FROM public.xe x
    JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
    JOIN public.kho_hang k_tx ON k_tx.id = tx.kho_hang_id
    WHERE x.id = p_xe_id
      AND x.kho_hien_tai_id = p_kho_di_id
      AND k_tx.cap_kho = 1
      AND tx.kho_hang_id <> p_kho_di_id
  ) INTO v_xe_cap1_quay_ve;

  IF v_xe_cap2_quay_ve THEN
    IF EXISTS (
      SELECT 1 FROM unnest(p_kho_den_ids) d(id)
      LEFT JOIN public.kho_hang k ON k.id = d.id
      WHERE k.id IS NULL OR k.cap_kho <> 2 OR k.kho_trung_tam_id <> p_kho_di_id
    ) THEN
      RAISE EXCEPTION 'Chuyến quay về xe cấp 2 chỉ được ghé các kho cấp 2 trực thuộc';
    END IF;
    IF NOT EXISTS (
      SELECT 1 FROM public.xe x JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
      WHERE x.id = p_xe_id AND tx.kho_hang_id = ANY(p_kho_den_ids)
    ) THEN
      RAISE EXCEPTION 'Tuyến quay về phải có kho cấp 2 mà xe trực thuộc';
    END IF;
  ELSE
    IF EXISTS (
      SELECT 1 FROM unnest(p_kho_den_ids) d(id)
      LEFT JOIN public.kho_hang k ON k.id = d.id
      WHERE k.id IS NULL OR k.cap_kho <> 1
    ) THEN
      RAISE EXCEPTION 'Xe kho cấp 1 chỉ được chạy đến các kho cấp 1 khác';
    END IF;
    IF v_xe_cap1_quay_ve AND NOT EXISTS (
      SELECT 1 FROM public.xe x JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
      WHERE x.id = p_xe_id AND tx.kho_hang_id = ANY(p_kho_den_ids)
    ) THEN
      RAISE EXCEPTION 'Chuyến quay về phải có kho cấp 1 mà xe trực thuộc';
    END IF;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.chuyen_xe cx
    WHERE cx.xe_id = p_xe_id
      AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
  ) THEN
    RAISE EXCEPTION 'Xe đang có chuyến chưa hoàn thành, không thể tạo chuyến mới';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.xe x
    JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
    WHERE x.id = p_xe_id
      AND x.trang_thai = 'SAN_SANG'
      AND COALESCE(x.kho_hien_tai_id, tx.kho_hang_id) = p_kho_di_id
      AND (
        (NOT v_xe_cap2_quay_ve AND NOT v_xe_cap1_quay_ve AND tx.kho_hang_id = p_kho_di_id)
        OR (v_xe_cap2_quay_ve AND tx.kho_hang_id = ANY(p_kho_den_ids))
        OR (v_xe_cap1_quay_ve AND tx.kho_hang_id = ANY(p_kho_den_ids))
      )
      AND tx.vai_tro = 'VAN_CHUYEN'
      AND tx.trang_thai_duyet = 'DA_DUYET'
      AND tx.trang_thai = 'HOAT_DONG'
  ) THEN
    RAISE EXCEPTION 'Xe chưa sẵn sàng tại kho hoặc tuyến quay về thiếu kho gốc của xe';
  END IF;

  v_ma := 'CX' || TO_CHAR(NOW(), 'YYMMDDHH24MISS')
    || UPPER(SUBSTR(REPLACE(gen_random_uuid()::TEXT, '-', ''), 1, 5));

  INSERT INTO public.chuyen_xe (xe_id, ma_chuyen, trang_thai, ngay_du_kien)
  VALUES (p_xe_id, v_ma, 'CHO_KHOI_HANH', p_ngay_du_kien)
  RETURNING id INTO v_chuyen_id;

  v_kho_truoc_id := p_kho_di_id;
  v_thu_tu := 0;

  FOREACH v_kho_den_id IN ARRAY p_kho_den_ids LOOP
    v_thu_tu := v_thu_tu + 1;
    INSERT INTO public.chuyen_xe_chang (
      chuyen_xe_id, thu_tu_chuyen, kho_di_id, kho_den_id,
      nguoi_phan_cong_id, ngay_den_du_kien
    ) VALUES (
      v_chuyen_id, v_thu_tu, v_kho_truoc_id, v_kho_den_id,
      v_nv_id, p_ngay_du_kien
    );
    v_kho_truoc_id := v_kho_den_id;
  END LOOP;

  RETURN v_chuyen_id;
END;
$$;

GRANT EXECUTE ON FUNCTION public.quan_ly_kho_danh_sach_xe(BIGINT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.quan_ly_kho_gan_xe_tao_chuyen(BIGINT, BIGINT, BIGINT, TIMESTAMPTZ) TO authenticated;
GRANT EXECUTE ON FUNCTION public.quan_ly_kho_gan_xe_tao_tuyen(BIGINT, BIGINT[], BIGINT, TIMESTAMPTZ) TO authenticated;
NOTIFY pgrst, 'reload schema';
