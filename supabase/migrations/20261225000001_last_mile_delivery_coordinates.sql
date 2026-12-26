-- Expose the exact delivery point used by the failed-delivery check only
-- to the active last-mile employee assigned to this order.
CREATE OR REPLACE FUNCTION public.toa_do_diem_giao_nhan_vien(p_don_hang_id bigint)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
  SELECT jsonb_build_object(
    'nguoi_nhan_vi_do', d.nguoi_nhan_vi_do,
    'nguoi_nhan_kinh_do', d.nguoi_nhan_kinh_do
  )
  FROM public.don_hang d
  JOIN public.nhan_vien n ON n.id = d.nhan_vien_giao_hang_id
  WHERE d.id = p_don_hang_id
    AND n.auth_user_id = auth.uid()
    AND n.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND n.trang_thai_duyet = 'DA_DUYET'
    AND n.trang_thai = 'HOAT_DONG'
    AND n.kho_hang_id IS NOT NULL;
$$;
REVOKE ALL ON FUNCTION public.toa_do_diem_giao_nhan_vien(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.toa_do_diem_giao_nhan_vien(bigint) TO authenticated;
NOTIFY pgrst, 'reload schema';
