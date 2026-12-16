-- Đổi nội dung hiển thị giao dịch nạp ví QR sang ngôn ngữ thân thiện của VinExpress,
-- không hiển thị tên cổng trung gian "PayOS" trên thông báo và lịch sử ví.

CREATE OR REPLACE FUNCTION public.xac_nhan_giao_dich_payos_nap_vi(
  p_ma_don_payos BIGINT,
  p_payment_link_id TEXT,
  p_ma_tham_chieu TEXT,
  p_so_tien NUMERIC,
  p_du_lieu_webhook JSONB DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_yeu_cau public.yeu_cau_nap_rut_vi%ROWTYPE;
BEGIN
  IF auth.role() <> 'service_role' THEN
    RAISE EXCEPTION 'Chỉ hệ thống thanh toán được xác nhận giao dịch';
  END IF;
  SELECT * INTO v_yeu_cau
  FROM public.yeu_cau_nap_rut_vi
  WHERE ma_don_payos = p_ma_don_payos
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy yêu cầu nạp ví';
  END IF;
  IF v_yeu_cau.trang_thai = 'DA_DUYET' THEN
    RETURN;
  END IF;
  IF v_yeu_cau.loai <> 'NAP_TIEN'
     OR v_yeu_cau.phuong_thuc <> 'PAYOS'
     OR v_yeu_cau.trang_thai <> 'CHO_DUYET' THEN
    RAISE EXCEPTION 'Yêu cầu nạp ví không còn chờ thanh toán';
  END IF;
  IF ROUND(COALESCE(p_so_tien, 0), 0) <> ROUND(v_yeu_cau.so_tien, 0) THEN
    RAISE EXCEPTION 'Số tiền thanh toán không khớp';
  END IF;

  UPDATE public.vi
  SET so_du = so_du + v_yeu_cau.so_tien, ngay_cap_nhat = NOW()
  WHERE id = v_yeu_cau.vi_id;

  UPDATE public.yeu_cau_nap_rut_vi
  SET trang_thai = 'DA_DUYET',
      ma_tham_chieu = NULLIF(BTRIM(p_ma_tham_chieu), ''),
      ngay_xu_ly = NOW()
  WHERE id = v_yeu_cau.id;

  INSERT INTO public.giao_dich_vi(
    vi_id, yeu_cau_nap_rut_id, loai, so_tien, so_du_sau, noi_dung
  )
  SELECT v.id, v_yeu_cau.id, 'NAP_TIEN', v_yeu_cau.so_tien, v.so_du,
         'Nạp tiền qua mã QR ngân hàng'
  FROM public.vi v
  WHERE v.id = v_yeu_cau.vi_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.huy_giao_dich_payos_nap_vi(
  p_ma_don_payos BIGINT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_yeu_cau public.yeu_cau_nap_rut_vi%ROWTYPE;
BEGIN
  SELECT yc.* INTO v_yeu_cau
  FROM public.yeu_cau_nap_rut_vi yc
  JOIN public.vi v ON v.id = yc.vi_id
  LEFT JOIN public.khach_hang kh ON kh.id = v.khach_hang_id
  LEFT JOIN public.nhan_vien nv ON nv.id = v.nhan_vien_id
  WHERE yc.ma_don_payos = p_ma_don_payos
    AND (kh.auth_user_id = auth.uid() OR nv.auth_user_id = auth.uid())
  FOR UPDATE OF yc;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Không tìm thấy giao dịch nạp ví của bạn';
  END IF;
  IF v_yeu_cau.trang_thai = 'DA_DUYET' THEN
    RAISE EXCEPTION 'Giao dịch đã thanh toán, không thể hủy';
  END IF;
  IF v_yeu_cau.trang_thai <> 'CHO_DUYET' THEN
    RETURN;
  END IF;

  UPDATE public.yeu_cau_nap_rut_vi
  SET trang_thai = 'TU_CHOI',
      ly_do_tu_choi = 'Đã hủy giao dịch nạp ví qua mã QR',
      ngay_xu_ly = NOW()
  WHERE id = v_yeu_cau.id;
END;
$$;

-- Cập nhật luôn các bản ghi lịch sử cũ đang có chữ "PayOS"
UPDATE public.giao_dich_vi
SET noi_dung = 'Nạp tiền qua mã QR ngân hàng'
WHERE noi_dung ILIKE '%payos%';

UPDATE public.yeu_cau_nap_rut_vi
SET ly_do_tu_choi = 'Đã hủy giao dịch nạp ví qua mã QR'
WHERE ly_do_tu_choi ILIKE '%payos%';

NOTIFY pgrst, 'reload schema';
