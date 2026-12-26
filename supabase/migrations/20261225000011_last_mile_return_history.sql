-- Preserve the ordinary delivery history and add completed returns belonging
-- to the authenticated return employee (not the original delivery employee).
ALTER FUNCTION public.nhan_vien_giao_hang_lich_su()
  RENAME TO nhan_vien_giao_hang_lich_su_chieu_giao;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_lich_su_chieu_giao()
  FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.nhan_vien_giao_hang_lich_su()
RETURNS SETOF jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT h.item
  FROM (
    SELECT b.item,
      coalesce(nullif(b.item->>'ngay_bao_that_bai','')::timestamptz,
               nullif(b.item->>'ngay_giao_hang','')::timestamptz) AS happened_at
    FROM public.nhan_vien_giao_hang_lich_su_chieu_giao() AS b(item)
    UNION ALL
    SELECT jsonb_build_object(
      'id', d.id, 'ma_van_don', d.ma_van_don,
      'trang_thai', 'HOAN_HANG', 'la_giao_hoan', true,
      'nguoi_nhan_dia_chi', d.nguoi_gui_dia_chi,
      'ten_nguoi_nhan_hoan', d.nguoi_gui_ten,
      'ngay_hoan_hang', g.tra_luc
    ), g.tra_luc
    FROM public.giao_hoan_nguoi_gui g
    JOIN public.don_hang d ON d.id = g.don_hang_id
    JOIN public.nhan_vien n ON n.id = g.nhan_vien_id
    WHERE g.tra_luc IS NOT NULL
      AND n.auth_user_id = auth.uid()
      AND n.vai_tro = 'NHAN_VIEN_GIAO_HANG'
      AND n.trang_thai_duyet = 'DA_DUYET' AND n.trang_thai = 'HOAT_DONG'
  ) h
  ORDER BY h.happened_at DESC NULLS LAST, (h.item->>'id')::bigint DESC;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hang_lich_su() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hang_lich_su() TO authenticated;
NOTIFY pgrst, 'reload schema';
