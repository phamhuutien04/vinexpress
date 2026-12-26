-- Acknowledging a partial unload must never fabricate inbound parcel scans.
CREATE OR REPLACE FUNCTION public.nhan_vien_kho_xac_nhan_do_thieu(p_chuyen_xe_id bigint)
RETURNS varchar LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  n public.nhan_vien%ROWTYPE;
  c public.chuyen_xe_chang%ROWTYPE;
  missing_ids bigint[];
  trip_status text;
BEGIN
  SELECT * INTO n FROM public.nhan_vien
  WHERE auth_user_id=auth.uid() AND vai_tro='NHAN_VIEN_KHO'
    AND trang_thai_duyet='DA_DUYET' AND trang_thai='HOAT_DONG';
  IF n.kho_hang_id IS NULL THEN RAISE EXCEPTION 'Nhân viên chưa được gán kho'; END IF;
  SELECT trang_thai INTO trip_status FROM public.chuyen_xe WHERE id=p_chuyen_xe_id FOR UPDATE;
  IF trip_status IS NULL OR trip_status IN ('DA_HOAN_THANH','DA_HUY') THEN
    RAISE EXCEPTION 'Chuyến không còn trong quá trình xử lý';
  END IF;
  SELECT * INTO c FROM public.chuyen_xe_chang
  WHERE chuyen_xe_id=p_chuyen_xe_id AND kho_den_id=n.kho_hang_id AND trang_thai='DA_DEN'
  ORDER BY thu_tu_chuyen DESC LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'Xe chưa đến kho bạn phụ trách'; END IF;
  IF EXISTS (SELECT 1 FROM public.niem_phong_xe
    WHERE chuyen_xe_id=p_chuyen_xe_id AND trang_thai='DA_NIEM_PHONG') THEN
    RAISE EXCEPTION 'Hãy mở niêm phong trước khi xác nhận';
  END IF;
  SELECT array_agg(ct.don_hang_id) INTO missing_ids FROM public.chi_tiet_chuyen_xe ct
  WHERE ct.chuyen_xe_id=p_chuyen_xe_id AND ct.chuyen_xe_chang_id=c.id
    AND NOT EXISTS (SELECT 1 FROM public.quet_nhap_kho_chang q
      WHERE q.chuyen_xe_chang_id=c.id AND q.don_hang_id=ct.don_hang_id);
  IF coalesce(cardinality(missing_ids),0)=0 THEN
    RETURN public.nhan_vien_kho_xac_nhan_do_xong(p_chuyen_xe_id);
  END IF;
  INSERT INTO public.nhat_ky_don_hang(nhan_vien_id,don_hang_id,khach_hang_id,
    hanh_dong,trang_thai_cu,trang_thai_moi,kho_id,ghi_chu)
  SELECT n.id,d.id,d.khach_hang_id,'Nhân viên kho xác nhận dỡ thiếu',
    d.trang_thai,d.trang_thai,n.kho_hang_id,
    format('Chặng #%s của chuyến #%s: chưa quét nhận kiện tại thời điểm xác nhận. Chưa xác định vị trí thực tế của kiện.',c.id,p_chuyen_xe_id)
  FROM public.don_hang d WHERE d.id=ANY(missing_ids)
    AND NOT EXISTS (SELECT 1 FROM public.nhat_ky_don_hang j
      WHERE j.don_hang_id=d.id AND j.kho_id=n.kho_hang_id
        AND j.hanh_dong='Nhân viên kho xác nhận dỡ thiếu'
        AND j.ghi_chu=format('Chặng #%s của chuyến #%s: chưa quét nhận kiện tại thời điểm xác nhận. Chưa xác định vị trí thực tế của kiện.',c.id,p_chuyen_xe_id));
  -- Leave the unresolved cargo and trip intact for follow-up, not "received".
  RETURN 'DA_GHI_NHAN_DO_THIEU';
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_xac_nhan_do_thieu(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_xac_nhan_do_thieu(bigint) TO authenticated;
NOTIFY pgrst,'reload schema';
