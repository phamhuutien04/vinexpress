-- Read-only: inspect the two orders in the screenshot before any correction.
SELECT dh.id, dh.ma_van_don, dh.trang_thai, dh.phuong_tien,
       dh.can_nang, dh.phi_van_chuyen AS phi_luu_tren_don,
       dh.phuong_thuc_thanh_toan, dh.trang_thai_thanh_toan,
       COALESCE(sum(gd.so_tien) FILTER (WHERE gd.loai = 'THANH_TOAN_DON_HANG'), 0) AS giao_dich_thanh_toan,
       COALESCE(sum(gd.so_tien) FILTER (WHERE gd.loai = 'HOAN_THANH_TOAN_DON_HANG'), 0) AS giao_dich_hoan_phi
FROM public.don_hang dh
LEFT JOIN public.giao_dich_vi gd ON gd.don_hang_id = dh.id
WHERE dh.ma_van_don IN ('VEX5467708A2E54', 'VEXA60973AFEBB1')
GROUP BY dh.id, dh.ma_van_don, dh.trang_thai, dh.phuong_tien,
         dh.can_nang, dh.phi_van_chuyen, dh.phuong_thuc_thanh_toan, dh.trang_thai_thanh_toan;

-- Include voucher refunds/other adjustments too, rather than guessing a debt
-- from the shipping fee alone. This query does not change either balance.
SELECT dh.ma_van_don, gd.*
FROM public.giao_dich_vi gd
JOIN public.don_hang dh ON dh.id = gd.don_hang_id
WHERE dh.ma_van_don IN ('VEX5467708A2E54', 'VEXA60973AFEBB1');
