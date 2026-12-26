-- Optional coordinates allow routing without an external address lookup.
ALTER TABLE public.kho_hang ADD COLUMN IF NOT EXISTS vi_do double precision;
ALTER TABLE public.kho_hang ADD COLUMN IF NOT EXISTS kinh_do double precision;

CREATE OR REPLACE FUNCTION public.kho_xuat_phat_giao_hoan(p_don_hang_id bigint)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT jsonb_build_object(
    'id', k.id, 'ten_kho', k.ten_kho, 'vi_do', k.vi_do, 'kinh_do', k.kinh_do,
    'dia_chi', concat_ws(', ', nullif(btrim(k.dia_chi), ''),
      nullif(btrim(a.phuong_xa), ''), nullif(btrim(a.quan_huyen), ''),
      nullif(btrim(a.tinh_thanh), ''))
  )
  FROM public.giao_hoan_nguoi_gui g
  JOIN public.don_hang d ON d.id = g.don_hang_id
  JOIN public.nhan_vien n ON n.id = g.nhan_vien_id
  JOIN public.kho_hang k ON k.id = n.kho_hang_id AND k.id = d.kho_hien_tai_id
  LEFT JOIN public.khu_vuc a ON a.id = k.khu_vuc_id
  WHERE g.don_hang_id = p_don_hang_id AND g.tra_luc IS NULL
    AND d.trang_thai = 'GIAO_HANG_THAT_BAI'
    AND n.auth_user_id = auth.uid() AND n.vai_tro = 'NHAN_VIEN_GIAO_HANG'
    AND n.trang_thai_duyet = 'DA_DUYET' AND n.trang_thai = 'HOAT_DONG';
$$;
REVOKE ALL ON FUNCTION public.kho_xuat_phat_giao_hoan(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.kho_xuat_phat_giao_hoan(bigint) TO authenticated;
NOTIFY pgrst, 'reload schema';
