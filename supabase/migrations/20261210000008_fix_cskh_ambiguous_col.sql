-- Sửa lỗi ambiguous column "nguoi_gui_la_admin" / "da_doc" trong cskh_danh_sach_tin_nhan

CREATE OR REPLACE FUNCTION public.cskh_danh_sach_tin_nhan(
    p_user_auth_id UUID DEFAULT NULL
)
RETURNS TABLE (
    id BIGINT,
    user_auth_id UUID,
    user_ten TEXT,
    user_vai_tro TEXT,
    nguoi_gui_la_admin BOOLEAN,
    noi_dung TEXT,
    da_doc BOOLEAN,
    ngay_tao TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_is_admin BOOLEAN := public.la_admin();
    v_target_uid UUID;
BEGIN
    IF v_is_admin AND p_user_auth_id IS NOT NULL THEN
        v_target_uid := p_user_auth_id;
        UPDATE public.tin_nhan_cskh AS tn
        SET da_doc = TRUE
        WHERE tn.user_auth_id = v_target_uid
          AND tn.nguoi_gui_la_admin = FALSE
          AND tn.da_doc = FALSE;
    ELSE
        v_target_uid := auth.uid();
        IF v_target_uid IS NULL THEN
            RAISE EXCEPTION 'Bạn cần đăng nhập để xem tin nhắn CSKH';
        END IF;
        UPDATE public.tin_nhan_cskh AS tn
        SET da_doc = TRUE
        WHERE tn.user_auth_id = v_target_uid
          AND tn.nguoi_gui_la_admin = TRUE
          AND tn.da_doc = FALSE;
    END IF;

    RETURN QUERY
    SELECT t.id, t.user_auth_id, t.user_ten, t.user_vai_tro,
           t.nguoi_gui_la_admin, t.noi_dung, t.da_doc, t.ngay_tao
    FROM public.tin_nhan_cskh t
    WHERE t.user_auth_id = v_target_uid
    ORDER BY t.ngay_tao ASC, t.id ASC;
END;
$$;

REVOKE ALL ON FUNCTION public.cskh_danh_sach_tin_nhan(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.cskh_danh_sach_tin_nhan(UUID) TO authenticated;
NOTIFY pgrst, 'reload schema';
