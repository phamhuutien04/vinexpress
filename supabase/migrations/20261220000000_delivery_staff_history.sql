-- Return only deliveries completed by the authenticated last-mile employee.
CREATE OR REPLACE FUNCTION public.nhan_vien_giao_hang_lich_su()
RETURNS SETOF jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_nhan_vien_id public.nhan_vien.id%TYPE;
BEGIN
  SELECT nv.id INTO v_nhan_vien_id
  FROM public.nhan_vien nv
  WHERE nv.auth_user_id = auth.uid()
    AND nv.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND nv.trang_thai_duyet = 'DA_DUYET'
    AND nv.trang_thai = 'HOAT_DONG';

  IF v_nhan_vien_id IS NULL THEN
    RAISE EXCEPTION 'Không tìm thấy nhân viên giao hàng đang hoạt động';
  END IF;

  RETURN QUERY
  SELECT jsonb_build_object(
    'id', dh.id, 'ma_van_don', dh.ma_van_don, 'trang_thai', dh.trang_thai,
    'nguoi_nhan_dia_chi', dh.nguoi_nhan_dia_chi,
    'ngay_giao_hang', dh.ngay_giao_hang,
    'phi_van_chuyen', dh.phi_van_chuyen, 'cod', dh.cod,
    'phuong_thuc_thanh_toan', dh.phuong_thuc_thanh_toan,
    'trang_thai_thanh_toan', dh.trang_thai_thanh_toan,
    'ma_voucher', dh.ma_voucher, 'tien_giam_voucher', dh.tien_giam_voucher
  )
  FROM public.don_hang dh
  WHERE dh.trang_thai = 'DA_GIAO_HANG'
    AND (EXISTS (
      SELECT 1 FROM public.nhat_ky_don_hang nk
      WHERE nk.don_hang_id = dh.id
        AND nk.nhan_vien_id = v_nhan_vien_id
        AND nk.trang_thai_moi = 'DA_GIAO_HANG'
    ) OR (dh.nhan_vien_giao_hang_id = v_nhan_vien_id AND NOT EXISTS (
      SELECT 1 FROM public.nhat_ky_don_hang nk
      WHERE nk.don_hang_id = dh.id AND nk.trang_thai_moi = 'DA_GIAO_HANG'
    )))
  ORDER BY dh.ngay_giao_hang DESC NULLS LAST, dh.id DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_lich_su() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hang_lich_su() TO authenticated;
NOTIFY pgrst, 'reload schema';
