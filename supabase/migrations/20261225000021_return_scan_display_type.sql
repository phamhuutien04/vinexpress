-- New clients receive explicit return-parcel metadata; old clients keep the
-- original RPC and status codes. No changes to route validation or cargo data.
CREATE OR REPLACE FUNCTION public.nhan_vien_kho_quet_kien_tu_dong_v2(
  p_chuyen_xe_id bigint, p_ma text
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_status text;
  v_return boolean;
BEGIN
  -- Existing scanner authorizes employee/warehouse/trip and logs the operation.
  v_status := public.nhan_vien_kho_quet_kien_tu_dong(p_chuyen_xe_id,p_ma);
  SELECT ct.la_kien_hoan INTO v_return
  FROM public.chi_tiet_chuyen_xe ct JOIN public.don_hang d ON d.id=ct.don_hang_id
  WHERE ct.chuyen_xe_id=p_chuyen_xe_id
    AND (d.ma_qr::text=btrim(p_ma) OR upper(d.ma_van_don)=upper(btrim(p_ma)));
  RETURN jsonb_build_object('trang_thai',v_status,'la_kien_hoan',coalesce(v_return,false));
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_quet_kien_tu_dong_v2(bigint,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_quet_kien_tu_dong_v2(bigint,text) TO authenticated;
NOTIFY pgrst,'reload schema';
