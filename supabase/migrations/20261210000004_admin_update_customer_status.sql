-- RPC cho Admin khóa / mở khóa tài khoản khách hàng.

CREATE OR REPLACE FUNCTION public.admin_cap_nhat_trang_thai_khach_hang(
    p_khach_hang_id BIGINT,
    p_trang_thai TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_status TEXT := UPPER(BTRIM(COALESCE(p_trang_thai, '')));
BEGIN
    IF NOT public.la_admin() THEN
        RAISE EXCEPTION 'Chỉ ADMIN mới được cập nhật trạng thái khách hàng';
    END IF;
    IF v_status NOT IN ('HOAT_DONG', 'TAM_KHOA', 'DA_KHOA') THEN
        RAISE EXCEPTION 'Trạng thái khách hàng không hợp lệ';
    END IF;

    UPDATE public.khach_hang
    SET trang_thai = v_status,
        ngay_cap_nhat = NOW()
    WHERE id = p_khach_hang_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy tài khoản khách hàng';
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_cap_nhat_trang_thai_khach_hang(BIGINT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_cap_nhat_trang_thai_khach_hang(BIGINT, TEXT) TO authenticated;
NOTIFY pgrst, 'reload schema';
