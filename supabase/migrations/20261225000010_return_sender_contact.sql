CREATE OR REPLACE FUNCTION public.thong_tin_nguoi_gui_giao_hoan(p_don_hang_id bigint)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object('ten', d.nguoi_gui_ten, 'so_dien_thoai', d.nguoi_gui_sdt)
  FROM public.giao_hoan_nguoi_gui g
  JOIN public.don_hang d ON d.id = g.don_hang_id
  JOIN public.nhan_vien n ON n.id = g.nhan_vien_id
  WHERE d.id = p_don_hang_id AND g.tra_luc IS NULL
    AND d.trang_thai = 'GIAO_HANG_THAT_BAI'
    AND n.auth_user_id = auth.uid()
    AND n.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND n.trang_thai_duyet = 'DA_DUYET' AND n.trang_thai = 'HOAT_DONG';
$$;
REVOKE ALL ON FUNCTION public.thong_tin_nguoi_gui_giao_hoan(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.thong_tin_nguoi_gui_giao_hoan(bigint) TO authenticated;
NOTIFY pgrst, 'reload schema';
