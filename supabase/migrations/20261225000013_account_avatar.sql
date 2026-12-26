ALTER TABLE public.nhan_vien ADD COLUMN IF NOT EXISTS avt text;

-- Only update the authenticated user's own active profile, for every role.
CREATE OR REPLACE FUNCTION public.cap_nhat_anh_dai_dien(p_url text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Bạn cần đăng nhập'; END IF;
  IF p_url IS NULL OR length(p_url) > 2048
    OR p_url !~ '^https://res[.]cloudinary[.]com/[^/]+/image/upload/' THEN
    RAISE EXCEPTION 'Đường dẫn ảnh đại diện không hợp lệ';
  END IF;
  UPDATE public.khach_hang SET avt = p_url
    WHERE auth_user_id = auth.uid() AND trang_thai = 'HOAT_DONG';
  UPDATE public.nhan_vien SET avt = p_url
    WHERE auth_user_id = auth.uid() AND trang_thai = 'HOAT_DONG'
      AND trang_thai_duyet = 'DA_DUYET';
  IF NOT EXISTS (SELECT 1 FROM public.khach_hang WHERE auth_user_id = auth.uid()
      AND trang_thai = 'HOAT_DONG')
    AND NOT EXISTS (SELECT 1 FROM public.nhan_vien WHERE auth_user_id = auth.uid()
      AND trang_thai = 'HOAT_DONG' AND trang_thai_duyet = 'DA_DUYET') THEN
    RAISE EXCEPTION 'Tài khoản không được phép cập nhật ảnh';
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.cap_nhat_anh_dai_dien(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cap_nhat_anh_dai_dien(text) TO authenticated;
NOTIFY pgrst, 'reload schema';
