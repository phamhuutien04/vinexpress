-- Preflight repeated scans before the existing scanner chooses load vs unload.
-- Preserve the existing routing, return, seal, receipt and journal rules.
BEGIN;
ALTER FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(bigint,text)
  RENAME TO nhan_vien_kho_quet_kien_tu_dong_xu_ly;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_quet_kien_tu_dong_xu_ly(bigint,text)
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(p_chuyen_xe_id bigint,p_ma text)
RETURNS varchar LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_kho_id bigint;
  v_don_id bigint;
  v_ct public.chi_tiet_chuyen_xe%ROWTYPE;
  v_label text;
BEGIN
  SELECT n.kho_hang_id INTO v_kho_id FROM public.nhan_vien n
  WHERE n.auth_user_id=auth.uid() AND n.vai_tro='NHAN_VIEN_KHO'
    AND n.trang_thai_duyet='DA_DUYET' AND n.trang_thai='HOAT_DONG';
  IF v_kho_id IS NULL THEN RAISE EXCEPTION 'Nhân viên chưa được gán kho'; END IF;
  PERFORM 1 FROM public.chuyen_xe WHERE id=p_chuyen_xe_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy chuyến xe'; END IF;
  SELECT d.id INTO v_don_id FROM public.don_hang d
  WHERE d.ma_qr::text=btrim(p_ma) OR upper(d.ma_van_don)=upper(btrim(p_ma)) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy kiện hàng'; END IF;
  SELECT * INTO v_ct FROM public.chi_tiet_chuyen_xe
  WHERE chuyen_xe_id=p_chuyen_xe_id AND don_hang_id=v_don_id;
  IF FOUND THEN
    v_label := CASE WHEN v_ct.la_kien_hoan THEN 'Đơn hoàn: ' ELSE 'Kiện hàng: ' END;
    IF v_ct.trang_thai='DA_DO_HANG' OR coalesce(v_ct.da_quet_nhap_kho,false) THEN
      RAISE EXCEPTION '%đã được ghi nhận dỡ trên chuyến này, không cần quét lại.',v_label;
    END IF;
    IF v_ct.trang_thai IN ('DA_XEP_HANG','DANG_VAN_CHUYEN')
      AND NOT EXISTS (
        SELECT 1 FROM public.chuyen_xe_chang c
        WHERE c.id=v_ct.chuyen_xe_chang_id AND c.chuyen_xe_id=p_chuyen_xe_id
          AND c.kho_den_id=v_kho_id AND c.trang_thai='DA_DEN'
      )
      AND EXISTS (
        SELECT 1 FROM public.chuyen_xe_chang departure
        JOIN public.chuyen_xe_chang unload_leg ON unload_leg.id=v_ct.chuyen_xe_chang_id
          AND unload_leg.chuyen_xe_id=departure.chuyen_xe_id
        WHERE departure.chuyen_xe_id=p_chuyen_xe_id AND departure.kho_di_id=v_kho_id
          AND departure.trang_thai IN ('CHO_KHOI_HANH','DANG_DI')
          AND departure.thu_tu_chuyen<=unload_leg.thu_tu_chuyen
      ) THEN
      RAISE EXCEPTION '%đã được xếp lên chuyến xe này. Không cần quét lại tại kho xuất phát.',v_label;
    END IF;
  END IF;
  RETURN public.nhan_vien_kho_quet_kien_tu_dong_xu_ly(p_chuyen_xe_id,p_ma);
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(bigint,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(bigint,text) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
