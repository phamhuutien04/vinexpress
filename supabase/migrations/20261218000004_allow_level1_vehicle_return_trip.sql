-- VINEXPRESS - Cho phép tạo chuyến quay về cho XE KHO CẤP 1 đang đậu tại kho cấp 1 khác
-- (Ví dụ: Xe của Kho Hoàn Kiếm chạy vào Kho Sài Gòn, sau khi dỡ xong hàng thì Kho Sài Gòn
-- có thể chọn xe đó để tạo chuyến quay về Hoàn Kiếm).
-- Chạy an toàn trong Supabase SQL Editor, không xóa dữ liệu hiện có.

-- 1. Hiển thị cả xe cấp 2 trực thuộc VÀ xe cấp 1 khác đang đậu tại kho với trạng thái CHO_CHANG_VE
CREATE OR REPLACE FUNCTION public.quan_ly_kho_danh_sach_xe(p_kho_id BIGINT)
RETURNS TABLE(
  id BIGINT,
  bien_so_xe VARCHAR,
  tai_trong NUMERIC,
  trang_thai VARCHAR,
  tai_xe_id BIGINT,
  ten_tai_xe VARCHAR,
  so_dien_thoai VARCHAR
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
      WHEN x.kho_hien_tai_id = p_kho_id
        AND nv.kho_hang_id <> p_kho_id
        AND (
          (k_tx.cap_kho = 2 AND k_tx.kho_trung_tam_id = p_kho_id)
          OR k_tx.cap_kho = 1
        )
      THEN 'CHO_CHANG_VE'::VARCHAR
      ELSE 'SAN_SANG'::VARCHAR
    END AS trang_thai,
    x.tai_xe_id,
    nv.ho_ten::VARCHAR,
    nv.so_dien_thoai::VARCHAR
  FROM public.xe x
  JOIN public.nhan_vien nv ON nv.id = x.tai_xe_id
  LEFT JOIN public.kho_hang k_tx ON k_tx.id = nv.kho_hang_id
  WHERE x.trang_thai = 'SAN_SANG'
    AND nv.vai_tro = 'VAN_CHUYEN'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG'
    AND (
      nv.kho_hang_id = p_kho_id
      OR (
        x.kho_hien_tai_id = p_kho_id
        AND nv.kho_hang_id <> p_kho_id
        AND (
          (k_tx.cap_kho = 2 AND k_tx.kho_trung_tam_id = p_kho_id)
          OR k_tx.cap_kho = 1
        )
      )
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.chuyen_xe cx
      WHERE cx.xe_id = x.id
        AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
    )
  ORDER BY CASE
      WHEN x.kho_hien_tai_id = p_kho_id AND nv.kho_hang_id <> p_kho_id THEN 0
      ELSE 1
    END,
    x.bien_so_xe;
END;
$$;

-- 2. Trả về kho gốc mặc định cho cả xe cấp 2 trực thuộc và xe cấp 1 khác đang đậu tại kho
CREATE OR REPLACE FUNCTION public.quan_ly_kho_chang_ve_mac_dinh(
  p_kho_id BIGINT,
  p_xe_id BIGINT
) RETURNS BIGINT
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
  v_kho_goc_id BIGINT;
BEGIN
  IF NOT public.quan_ly_kho_duoc_quan_ly(p_kho_id) THEN
    RAISE EXCEPTION 'Kho không thuộc phạm vi quản lý';
  END IF;

  SELECT tx.kho_hang_id INTO v_kho_goc_id
  FROM public.xe x
  JOIN public.nhan_vien tx ON tx.id = x.tai_xe_id
  JOIN public.kho_hang k_tx ON k_tx.id = tx.kho_hang_id
  WHERE x.id = p_xe_id
    AND x.trang_thai = 'SAN_SANG'
    AND x.kho_hien_tai_id = p_kho_id
    AND tx.kho_hang_id <> p_kho_id
    AND (
      (k_tx.cap_kho = 2 AND k_tx.kho_trung_tam_id = p_kho_id)
      OR k_tx.cap_kho = 1
    )
    AND NOT EXISTS (
      SELECT 1 FROM public.chuyen_xe cx
      WHERE cx.xe_id = x.id
        AND cx.trang_thai NOT IN ('DA_HOAN_THANH', 'DA_HUY')
    );

  RETURN v_kho_goc_id;
END;
$$;

-- 3. Cho phép tạo tuyến quay về cho cả xe cấp 2 (ghé kho cấp 2 trực thuộc) và xe cấp 1 (ghé kho cấp 1)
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

  PERFORM 1 FROM public.xe x WHERE x.id = p_xe_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy xe';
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
    LEFT JOIN public.kho_hang k_tx ON k_tx.id = tx.kho_hang_id
    WHERE x.id = p_xe_id
      AND x.trang_thai = 'SAN_SANG'
      AND (
        (NOT v_xe_cap2_quay_ve AND NOT v_xe_cap1_quay_ve AND tx.kho_hang_id = p_kho_di_id)
        OR (v_xe_cap2_quay_ve AND x.kho_hien_tai_id = p_kho_di_id AND tx.kho_hang_id = ANY(p_kho_den_ids))
        OR (v_xe_cap1_quay_ve AND x.kho_hien_tai_id = p_kho_di_id AND tx.kho_hang_id = ANY(p_kho_den_ids))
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

NOTIFY pgrst, 'reload schema';
