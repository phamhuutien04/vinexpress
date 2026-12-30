-- Read-only diagnostics for the reported order. Run in Supabase SQL Editor.
SELECT now() AS gio_may_chu, current_database() AS database_hien_tai;
SELECT d.id,d.ma_van_don,d.trang_thai,d.phuong_tien,
 d.nhan_vien_hien_tai_id,n.ho_ten,n.vai_tro,n.trang_thai AS trang_thai_shipper,n.trang_thai_duyet
FROM public.don_hang d LEFT JOIN public.nhan_vien n ON n.id=d.nhan_vien_hien_tai_id
WHERE d.ma_van_don='VEX463B497454FB';
SELECT n.ho_ten,h.nguon,count(*) AS so_diem,min(h.thoi_gian) AS diem_dau,max(h.thoi_gian) AS diem_cuoi
FROM public.lich_su_di_chuyen_shipper h JOIN public.don_hang d ON d.id=h.don_hang_id
JOIN public.nhan_vien n ON n.id=h.nhan_vien_id WHERE d.ma_van_don='VEX463B497454FB'
GROUP BY n.ho_ten,h.nguon;
SELECT p.proname,pg_get_function_identity_arguments(p.oid) AS tham_so
FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace WHERE ns.nspname='public'
AND p.proname IN ('ghi_nhan_di_chuyen_shipper','cap_nhat_vi_tri_shipper');
