-- Thống kê chi tiết cho từng kho trong giao diện Admin.
-- Chạy an toàn nhiều lần trong Supabase SQL Editor hoặc qua supabase db push.

CREATE OR REPLACE FUNCTION public.admin_thong_ke_kho(p_kho_id BIGINT)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = public
AS $$
DECLARE
    v_kho public.kho_hang%ROWTYPE;
    v_tinh_thanh VARCHAR;
    v_phuong_xa VARCHAR;
    v_ten_kho_cha VARCHAR;
    v_don_hang JSONB;
    v_tong_don BIGINT := 0;
    v_don_tai_kho BIGINT := 0;
    v_don_cho_lay BIGINT := 0;
    v_don_cho_xu_ly BIGINT := 0;
    v_don_dang_giao BIGINT := 0;
    v_don_da_giao BIGINT := 0;
    v_don_that_bai_hoac_huy BIGINT := 0;
    v_doanh_thu NUMERIC := 0;
    v_tong_cod NUMERIC := 0;
    v_tong_nhan_vien BIGINT := 0;
    v_so_xe BIGINT := 0;
    v_so_chuyen_xe BIGINT := 0;
BEGIN
    IF NOT public.la_admin() THEN
        RAISE EXCEPTION 'Chỉ ADMIN mới được xem thống kê kho';
    END IF;

    SELECT * INTO v_kho
    FROM public.kho_hang
    WHERE id = p_kho_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy kho hàng #%', p_kho_id;
    END IF;

    SELECT kv.tinh_thanh, kv.phuong_xa
    INTO v_tinh_thanh, v_phuong_xa
    FROM public.khu_vuc kv
    WHERE kv.id = v_kho.khu_vuc_id;

    IF v_kho.kho_trung_tam_id IS NOT NULL THEN
        SELECT cha.ten_kho INTO v_ten_kho_cha
        FROM public.kho_hang cha
        WHERE cha.id = v_kho.kho_trung_tam_id;
    END IF;

    WITH related_order_ids AS (
        SELECT dh.id
        FROM public.don_hang dh
        WHERE dh.kho_gui_id = p_kho_id
           OR dh.kho_dich_id = p_kho_id
           OR dh.kho_hien_tai_id = p_kho_id
        UNION
        SELECT ct.don_hang_id AS id
        FROM public.chi_tiet_chuyen_xe ct
        JOIN public.chuyen_xe_chang c ON c.chuyen_xe_id = ct.chuyen_xe_id
        WHERE c.kho_di_id = p_kho_id
           OR c.kho_den_id = p_kho_id
    ),
    related_orders AS (
        SELECT
            dh.id,
            dh.ma_van_don,
            dh.trang_thai,
            dh.phi_van_chuyen,
            dh.cod,
            dh.kho_gui_id,
            dh.kho_dich_id,
            dh.kho_hien_tai_id,
            dh.nguoi_gui_ten,
            dh.nguoi_nhan_ten,
            dh.ngay_tao,
            kh.ho_ten AS khach_hang_ten,
            nv.ho_ten AS shipper_ten
        FROM public.don_hang dh
        JOIN related_order_ids ro ON ro.id = dh.id
        LEFT JOIN public.khach_hang kh ON kh.id = dh.khach_hang_id
        LEFT JOIN public.nhan_vien nv ON nv.id = dh.nhan_vien_hien_tai_id
    )
    SELECT
        COUNT(*) FILTER (WHERE trang_thai <> 'DA_HUY'),
        COUNT(*) FILTER (WHERE kho_hien_tai_id = p_kho_id AND trang_thai <> 'DA_HUY'),
        COUNT(*) FILTER (WHERE trang_thai IN ('CHO_XAC_NHAN', 'CHO_LAY_HANG')),
        COUNT(*) FILTER (WHERE trang_thai IN ('DA_LAY_HANG', 'DA_XEP_HANG', 'DEN_KHO_TRUNG_CHUYEN', 'DEN_KHO_DICH')),
        COUNT(*) FILTER (WHERE trang_thai IN ('DA_LAY_HANG', 'DA_XEP_HANG', 'DANG_VAN_CHUYEN', 'DEN_KHO_TRUNG_CHUYEN', 'DEN_KHO_DICH', 'GIAO_CHO_SHIPPER', 'DANG_GIAO_HANG')),
        COUNT(*) FILTER (WHERE trang_thai IN ('DA_GIAO_HANG', 'HOAN_THANH')),
        COUNT(*) FILTER (WHERE trang_thai IN ('GIAO_HANG_THAT_BAI', 'HOAN_HANG', 'DA_HUY')),
        COALESCE(SUM(phi_van_chuyen) FILTER (WHERE trang_thai IN ('DA_GIAO_HANG', 'HOAN_THANH')), 0),
        COALESCE(SUM(cod) FILTER (WHERE trang_thai <> 'DA_HUY'), 0),
        COALESCE(
            jsonb_agg(
                jsonb_build_object(
                    'id', id,
                    'ma_van_don', ma_van_don,
                    'trang_thai', trang_thai,
                    'phi_van_chuyen', phi_van_chuyen,
                    'cod', cod,
                    'kho_gui_id', kho_gui_id,
                    'kho_dich_id', kho_dich_id,
                    'kho_hien_tai_id', kho_hien_tai_id,
                    'khach_hang_ten', COALESCE(khach_hang_ten, nguoi_gui_ten),
                    'nguoi_nhan_ten', nguoi_nhan_ten,
                    'shipper_ten', shipper_ten,
                    'ngay_tao', ngay_tao
                )
                ORDER BY ngay_tao DESC
            ),
            '[]'::JSONB
        )
    INTO
        v_tong_don,
        v_don_tai_kho,
        v_don_cho_lay,
        v_don_cho_xu_ly,
        v_don_dang_giao,
        v_don_da_giao,
        v_don_that_bai_hoac_huy,
        v_doanh_thu,
        v_tong_cod,
        v_don_hang
    FROM related_orders;

    SELECT COUNT(*) INTO v_tong_nhan_vien
    FROM public.nhan_vien nv
    WHERE nv.kho_hang_id = p_kho_id;

    SELECT COUNT(*) INTO v_so_xe
    FROM public.xe x
    JOIN public.nhan_vien nv ON nv.id = x.tai_xe_id
    WHERE nv.kho_hang_id = p_kho_id;

    SELECT COUNT(DISTINCT c.chuyen_xe_id) INTO v_so_chuyen_xe
    FROM public.chuyen_xe_chang c
    WHERE c.kho_di_id = p_kho_id OR c.kho_den_id = p_kho_id;

    RETURN jsonb_build_object(
        'kho_id', v_kho.id,
        'ma_kho', v_kho.ma_kho,
        'ten_kho', v_kho.ten_kho,
        'dia_chi', v_kho.dia_chi,
        'cap_kho', v_kho.cap_kho,
        'tinh_thanh', v_tinh_thanh,
        'phuong_xa', v_phuong_xa,
        'ten_kho_trung_tam', v_ten_kho_cha,
        'tong_don_hang', v_tong_don,
        'don_tai_kho', v_don_tai_kho,
        'don_cho_lay', v_don_cho_lay,
        'don_cho_xu_ly', v_don_cho_xu_ly,
        'don_dang_giao', v_don_dang_giao,
        'don_da_giao', v_don_da_giao,
        'don_that_bai_hoac_huy', v_don_that_bai_hoac_huy,
        'tong_doanh_thu_van_chuyen', v_doanh_thu,
        'tong_cod', v_tong_cod,
        'tong_nhan_vien', v_tong_nhan_vien,
        'so_xe', v_so_xe,
        'so_chuyen_xe', v_so_chuyen_xe,
        'don_hang', v_don_hang
    );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_thong_ke_kho(BIGINT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_thong_ke_kho(BIGINT) TO authenticated;

NOTIFY pgrst, 'reload schema';
