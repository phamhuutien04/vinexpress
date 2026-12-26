CREATE OR REPLACE FUNCTION public.nhan_vien_giao_hang_lich_su()
RETURNS SETOF jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT jsonb_build_object(
    'id', d.id, 'ma_van_don', d.ma_van_don,
    'nguoi_nhan_dia_chi', d.nguoi_nhan_dia_chi,
    'ngay_giao_hang', d.ngay_giao_hang, 'ngay_bao_that_bai', k.thoi_gian,
    'trang_thai', d.trang_thai,
    'phi_van_chuyen', d.phi_van_chuyen, 'cod', d.cod,
    'phuong_thuc_thanh_toan', d.phuong_thuc_thanh_toan,
    'trang_thai_thanh_toan', d.trang_thai_thanh_toan,
    'ma_voucher', d.ma_voucher, 'tien_giam_voucher', d.tien_giam_voucher
  )
  FROM public.don_hang d
  LEFT JOIN LATERAL (
    SELECT j.nhan_vien_id, j.thoi_gian
    FROM public.nhat_ky_don_hang j
    WHERE j.don_hang_id = d.id AND j.trang_thai_moi = d.trang_thai
      AND (d.trang_thai = 'DA_GIAO_HANG'
        OR j.hanh_dong = 'Nhân viên giao hàng báo không liên lạc được')
    ORDER BY j.thoi_gian DESC NULLS LAST, j.id DESC
    LIMIT 1
  ) k ON true
  JOIN public.nhan_vien n ON n.id = coalesce(k.nhan_vien_id, d.nhan_vien_giao_hang_id)
  WHERE n.auth_user_id = auth.uid()
    AND n.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND n.trang_thai_duyet = 'DA_DUYET' AND n.trang_thai = 'HOAT_DONG'
    AND (d.trang_thai = 'DA_GIAO_HANG'
      OR (d.trang_thai = 'GIAO_HANG_THAT_BAI' AND k.nhan_vien_id IS NOT NULL))
  ORDER BY (CASE WHEN d.trang_thai = 'GIAO_HANG_THAT_BAI'
    THEN k.thoi_gian ELSE coalesce(d.ngay_giao_hang, k.thoi_gian) END) DESC NULLS LAST, d.id DESC;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_lich_su() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hang_lich_su() TO authenticated;
NOTIFY pgrst, 'reload schema';
