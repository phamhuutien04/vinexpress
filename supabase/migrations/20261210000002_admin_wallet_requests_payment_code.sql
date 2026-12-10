-- Bổ sung ma_don_payos (để tạo mã nội dung CK VXN<ma_don_payos>) và ma_tham_chieu
-- vào RPC admin_danh_sach_yeu_cau_vi giúp Admin đối soát giao dịch nạp/rút dễ dàng.

DROP FUNCTION IF EXISTS public.admin_danh_sach_yeu_cau_vi(TEXT, TEXT);

CREATE OR REPLACE FUNCTION public.admin_danh_sach_yeu_cau_vi(
    p_trang_thai TEXT DEFAULT NULL,
    p_loai TEXT DEFAULT NULL
)
RETURNS TABLE (
    id BIGINT,
    vi_id BIGINT,
    loai VARCHAR,
    so_tien NUMERIC,
    phuong_thuc VARCHAR,
    ngan_hang VARCHAR,
    so_tai_khoan VARCHAR,
    chu_tai_khoan VARCHAR,
    trang_thai VARCHAR,
    ly_do_tu_choi TEXT,
    ngay_tao TIMESTAMPTZ,
    ngay_xu_ly TIMESTAMPTZ,
    loai_chu_vi TEXT,
    chu_vi TEXT,
    email TEXT,
    so_dien_thoai TEXT,
    so_du_hien_tai NUMERIC,
    ma_don_payos BIGINT,
    ma_tham_chieu TEXT
)
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
BEGIN
    IF NOT public.la_admin() THEN
        RAISE EXCEPTION 'Chỉ ADMIN mới được xem yêu cầu nạp/rút ví';
    END IF;
    IF p_trang_thai IS NOT NULL
       AND UPPER(BTRIM(p_trang_thai)) NOT IN ('CHO_DUYET', 'DA_DUYET', 'TU_CHOI') THEN
        RAISE EXCEPTION 'Trạng thái yêu cầu không hợp lệ';
    END IF;
    IF p_loai IS NOT NULL
       AND UPPER(BTRIM(p_loai)) NOT IN ('NAP_TIEN', 'RUT_TIEN') THEN
        RAISE EXCEPTION 'Loại yêu cầu không hợp lệ';
    END IF;

    RETURN QUERY
    SELECT yc.id, yc.vi_id, yc.loai, yc.so_tien, yc.phuong_thuc,
           yc.ngan_hang, yc.so_tai_khoan, yc.chu_tai_khoan,
           yc.trang_thai, yc.ly_do_tu_choi, yc.ngay_tao, yc.ngay_xu_ly,
           CASE WHEN v.khach_hang_id IS NOT NULL
                THEN 'KHACH_HANG'
                ELSE COALESCE(nv.vai_tro::TEXT, 'NHAN_VIEN') END,
           COALESCE(kh.ho_ten::TEXT, nv.ho_ten::TEXT, 'Không rõ'),
           COALESCE(kh.email::TEXT, nv.email::TEXT),
           COALESCE(kh.so_dien_thoai::TEXT, nv.so_dien_thoai::TEXT),
           v.so_du,
           yc.ma_don_payos,
           yc.ma_tham_chieu
    FROM public.yeu_cau_nap_rut_vi yc
    JOIN public.vi v ON v.id = yc.vi_id
    LEFT JOIN public.khach_hang kh ON kh.id = v.khach_hang_id
    LEFT JOIN public.nhan_vien nv ON nv.id = v.nhan_vien_id
    WHERE (p_trang_thai IS NULL
           OR yc.trang_thai = UPPER(BTRIM(p_trang_thai)))
      AND (p_loai IS NULL OR yc.loai = UPPER(BTRIM(p_loai)))
    ORDER BY yc.ngay_tao DESC;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_danh_sach_yeu_cau_vi(TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_danh_sach_yeu_cau_vi(TEXT, TEXT) TO authenticated;
NOTIFY pgrst, 'reload schema';
