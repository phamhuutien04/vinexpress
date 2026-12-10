-- RPC cho Admin xem danh sách Ví điện tử & số dư hiện tại của tất cả Khách hàng và Nhân viên.

CREATE OR REPLACE FUNCTION public.admin_danh_sach_vi()
RETURNS TABLE (
    vi_id BIGINT,
    loai_chu_vi TEXT,
    vai_tro TEXT,
    ho_ten TEXT,
    email TEXT,
    so_dien_thoai TEXT,
    so_du NUMERIC,
    trang_thai TEXT,
    ngay_cap_nhat TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
BEGIN
    IF NOT public.la_admin() THEN
        RAISE EXCEPTION 'Chỉ ADMIN mới được xem danh sách ví điện tử';
    END IF;

    RETURN QUERY
    SELECT
        v.id AS vi_id,
        CASE WHEN v.khach_hang_id IS NOT NULL THEN 'KHACH_HANG' ELSE 'NHAN_VIEN' END AS loai_chu_vi,
        CASE WHEN v.khach_hang_id IS NOT NULL THEN 'KHACH_HANG' ELSE COALESCE(nv.vai_tro::TEXT, 'NHAN_VIEN') END AS vai_tro,
        COALESCE(kh.ho_ten::TEXT, nv.ho_ten::TEXT, 'Không rõ') AS ho_ten,
        COALESCE(kh.email::TEXT, nv.email::TEXT, '') AS email,
        COALESCE(kh.so_dien_thoai::TEXT, nv.so_dien_thoai::TEXT, '') AS so_dien_thoai,
        COALESCE(v.so_du, 0) AS so_du,
        CASE
            WHEN v.khach_hang_id IS NOT NULL THEN
                CASE WHEN COALESCE(kh.trang_thai::TEXT, 'HOAT_DONG') IN ('HOAT_DONG', 'ACTIVE') THEN 'HOAT_DONG' ELSE 'BI_KHOA' END
            ELSE
                CASE WHEN COALESCE(nv.trang_thai::TEXT, 'HOAT_DONG') IN ('HOAT_DONG', 'ACTIVE', 'DA_DUYET') THEN 'HOAT_DONG' ELSE 'BI_KHOA' END
        END AS trang_thai,
        v.ngay_cap_nhat
    FROM public.vi v
    LEFT JOIN public.khach_hang kh ON kh.id = v.khach_hang_id
    LEFT JOIN public.nhan_vien nv ON nv.id = v.nhan_vien_id
    ORDER BY v.so_du DESC, v.ngay_cap_nhat DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_danh_sach_vi() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_danh_sach_vi() TO authenticated;
NOTIFY pgrst, 'reload schema';
