-- Original historical overload from database_full_setup.sql, for regression tests only.
CREATE OR REPLACE FUNCTION public.tao_don_hang_khach_hang(
    p_nguoi_gui_ten TEXT, p_nguoi_gui_dia_chi TEXT, p_nguoi_gui_sdt TEXT,
    p_nguoi_nhan_ten TEXT, p_nguoi_nhan_dia_chi TEXT, p_nguoi_nhan_sdt TEXT,
    p_can_nang NUMERIC, p_gia_tri_hang NUMERIC, p_phi_van_chuyen NUMERIC,
    p_cod NUMERIC, p_khoang_cach_km NUMERIC, p_ghi_chu TEXT DEFAULT NULL
) RETURNS TABLE (id BIGINT, ma_van_don VARCHAR, ma_qr UUID, trang_thai VARCHAR,
    khoang_cach_km NUMERIC, phuong_tien VARCHAR, ngay_tao TIMESTAMPTZ)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    v_khach_hang_id BIGINT; v_kho_gui_id BIGINT; v_kho_dich_id BIGINT;
    v_kho_trung_tam_gui_id BIGINT; v_kho_trung_tam_dich_id BIGINT;
    v_phuong_tien VARCHAR(30);
BEGIN
    IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Bạn chưa đăng nhập'; END IF;
    SELECT id INTO v_khach_hang_id FROM public.khach_hang
    WHERE auth_user_id = auth.uid() AND trang_thai = 'HOAT_DONG';
    IF v_khach_hang_id IS NULL THEN RAISE EXCEPTION 'Không tìm thấy tài khoản khách hàng đang hoạt động'; END IF;
    IF p_can_nang <= 0 OR p_khoang_cach_km IS NULL OR p_khoang_cach_km < 0 THEN
        RAISE EXCEPTION 'Thông tin khối lượng hoặc khoảng cách không hợp lệ';
    END IF;
    IF p_khoang_cach_km <= 50 THEN
        v_phuong_tien := 'XE_MAY';
    ELSE
        v_phuong_tien := 'XE_TAI';
        v_kho_gui_id := public.tim_kho_theo_dia_chi(p_nguoi_gui_dia_chi);
        v_kho_dich_id := public.tim_kho_theo_dia_chi(p_nguoi_nhan_dia_chi, v_kho_gui_id);
        v_kho_trung_tam_gui_id := public.tim_kho_trung_tam(v_kho_gui_id);
        v_kho_trung_tam_dich_id := public.tim_kho_trung_tam(v_kho_dich_id);
        IF v_kho_trung_tam_gui_id IS NULL OR v_kho_trung_tam_dich_id IS NULL THEN
            RAISE EXCEPTION 'Kho địa phương chưa được gán kho trung tâm';
        END IF;
    END IF;
    RETURN QUERY INSERT INTO public.don_hang (
        ma_van_don, khach_hang_id, nguoi_gui_ten, nguoi_gui_dia_chi, nguoi_gui_sdt,
        nguoi_nhan_ten, nguoi_nhan_dia_chi, nguoi_nhan_sdt, can_nang, gia_tri_hang,
        phi_van_chuyen, cod, kho_gui_id, kho_dich_id, kho_trung_tam_gui_id,
        kho_trung_tam_dich_id, khoang_cach_km, phuong_tien, trang_thai, ghi_chu
    ) VALUES (
        'VEX' || UPPER(SUBSTRING(REPLACE(gen_random_uuid()::TEXT, '-', '') FROM 1 FOR 12)),
        v_khach_hang_id, BTRIM(p_nguoi_gui_ten), BTRIM(p_nguoi_gui_dia_chi), BTRIM(p_nguoi_gui_sdt),
        BTRIM(p_nguoi_nhan_ten), BTRIM(p_nguoi_nhan_dia_chi), BTRIM(p_nguoi_nhan_sdt),
        p_can_nang, GREATEST(p_gia_tri_hang, 0), GREATEST(p_phi_van_chuyen, 0), GREATEST(p_cod, 0),
        v_kho_gui_id, v_kho_dich_id, v_kho_trung_tam_gui_id, v_kho_trung_tam_dich_id,
        ROUND(p_khoang_cach_km, 2), v_phuong_tien, 'CHO_LAY_HANG', NULLIF(BTRIM(p_ghi_chu), '')
    ) RETURNING don_hang.id, don_hang.ma_van_don, don_hang.ma_qr, don_hang.trang_thai,
        don_hang.khoang_cach_km, don_hang.phuong_tien, don_hang.ngay_tao;
END;
$$;
