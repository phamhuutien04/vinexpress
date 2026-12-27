-- General warehouse scan must distinguish the initial employee handoff from
-- a later return-transport receipt. Keep both existing flows intact.
BEGIN;
ALTER FUNCTION public.nhan_vien_kho_nhap_kien(text)
  RENAME TO nhan_vien_kho_nhap_kien_ban_giao;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_nhap_kien_ban_giao(text)
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.nhan_vien_kho_nhap_kien(p_ma text)
RETURNS varchar LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_kho_id bigint;
  v_don public.don_hang%ROWTYPE;
  v_trip_ids bigint[];
  v_status text;
BEGIN
  SELECT n.kho_hang_id INTO v_kho_id FROM public.nhan_vien n
  WHERE n.auth_user_id=auth.uid() AND n.vai_tro='NHAN_VIEN_KHO'
    AND n.trang_thai_duyet='DA_DUYET' AND n.trang_thai='HOAT_DONG';
  IF v_kho_id IS NULL THEN RAISE EXCEPTION 'Nhân viên chưa được gán kho'; END IF;
  -- Read only for dispatch; the trip scanner takes its normal trip/order locks
  -- and revalidates all state before writing a receipt.
  SELECT * INTO v_don FROM public.don_hang d
  WHERE d.ma_qr::text=btrim(p_ma) OR upper(d.ma_van_don)=upper(btrim(p_ma));
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy kiện hàng'; END IF;

  IF v_don.trang_thai='GIAO_HANG_THAT_BAI' THEN
    SELECT array_agg(ct.chuyen_xe_id ORDER BY ct.chuyen_xe_id) INTO v_trip_ids
    FROM public.chi_tiet_chuyen_xe ct
    JOIN public.chuyen_xe_chang c ON c.id=ct.chuyen_xe_chang_id
      AND c.chuyen_xe_id=ct.chuyen_xe_id
    WHERE ct.don_hang_id=v_don.id AND ct.la_kien_hoan
      AND ct.trang_thai IN ('DA_XEP_HANG','DANG_VAN_CHUYEN')
      AND NOT coalesce(ct.da_quet_nhap_kho,false)
      AND c.kho_den_id=v_kho_id AND c.trang_thai='DA_DEN';
    IF cardinality(v_trip_ids)>1 THEN
      RAISE EXCEPTION 'Đơn hoàn đang thuộc nhiều chuyến. Hãy chọn đúng chuyến xe để kiểm tra.';
    END IF;
    IF cardinality(v_trip_ids)=1 THEN
      v_status := public.nhan_vien_kho_quet_kien_tu_dong(v_trip_ids[1],p_ma);
      RETURN v_status;
    END IF;
    IF EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe ct
      WHERE ct.don_hang_id=v_don.id AND ct.la_kien_hoan
        AND ct.trang_thai IN ('DA_XEP_HANG','DANG_VAN_CHUYEN')
        AND NOT coalesce(ct.da_quet_nhap_kho,false)) THEN
      RAISE EXCEPTION 'Đơn hoàn: xe chưa đến đúng kho dỡ của bạn. Kiểm tra chuyến và xác nhận xe đến kho.';
    END IF;
    IF v_don.kho_hien_tai_id=v_kho_id AND EXISTS (
      SELECT 1 FROM public.nhat_ky_don_hang j WHERE j.don_hang_id=v_don.id
        AND j.kho_id=v_kho_id AND j.hanh_dong='Nhân viên kho đã dỡ kiện hoàn'
    ) THEN
      RAISE EXCEPTION 'Đơn hoàn: kho đã nhận kiện từ xe, không cần quét lại.';
    END IF;
  END IF;
  RETURN public.nhan_vien_kho_nhap_kien_ban_giao(p_ma);
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_nhap_kien(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_nhap_kien(text) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
