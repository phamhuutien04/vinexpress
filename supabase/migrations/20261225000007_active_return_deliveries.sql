CREATE FUNCTION public.nhan_vien_danh_sach_dang_giao_hoan()
RETURNS SETOF jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object(
    'id', d.id, 'ma_van_don', d.ma_van_don, 'dia_chi', d.nguoi_gui_dia_chi,
    'vi_do', d.nguoi_gui_vi_do, 'kinh_do', d.nguoi_gui_kinh_do
  )
  FROM public.giao_hoan_nguoi_gui g
  JOIN public.nhan_vien n ON n.id = g.nhan_vien_id
  JOIN public.don_hang d ON d.id = g.don_hang_id
  WHERE n.auth_user_id = auth.uid()
    AND n.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND n.trang_thai_duyet = 'DA_DUYET' AND n.trang_thai = 'HOAT_DONG'
    AND g.tra_luc IS NULL AND d.trang_thai = 'GIAO_HANG_THAT_BAI'
  ORDER BY g.nhan_luc DESC, d.id DESC;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_danh_sach_dang_giao_hoan() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_danh_sach_dang_giao_hoan() TO authenticated;
NOTIFY pgrst, 'reload schema';
