-- Disposable local PostgreSQL database only, never production.
\set ON_ERROR_STOP on
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
CREATE TABLE public.nhan_vien(id bigint PRIMARY KEY,auth_user_id uuid,ho_ten text,so_dien_thoai text,vai_tro text,kho_hang_id bigint,trang_thai text DEFAULT 'HOAT_DONG',trang_thai_duyet text DEFAULT 'DA_DUYET');
INSERT INTO public.nhan_vien(id,auth_user_id,ho_ten,so_dien_thoai,vai_tro,kho_hang_id) VALUES
 (1,'00000000-0000-0000-0000-000000000001','Quản lý cấp 1','0901','QUAN_LY_KHO',1),
 (2,'00000000-0000-0000-0000-000000000002','NV lấy hàng','0902','NHAN_VIEN_LAY_HANG',1),
 (3,'00000000-0000-0000-0000-000000000003','NV giao hàng','0903','NHAN_VIEN_GIAO_HANG',1),
 (4,'00000000-0000-0000-0000-000000000004','NV giao hoàn kho cấp 2','0904','NHAN_VIEN_GIAO_HANG',2),
 (5,'00000000-0000-0000-0000-000000000005','Ngoài phạm vi','0905','NHAN_VIEN_LAY_HANG',3),
 (6,'00000000-0000-0000-0000-000000000006','Shipper','0906','SHIPPER',1),
 (7,'00000000-0000-0000-0000-000000000007','Admin','0907','ADMIN',NULL),
 (8,'00000000-0000-0000-0000-000000000008','Quản lý kho khác','0908','QUAN_LY_KHO',3),
 (9,'00000000-0000-0000-0000-000000000009','NV đã chuyển kho','0909','NHAN_VIEN_LAY_HANG',3),
 (10,NULL,'NV chưa có kết quả','0910','NHAN_VIEN_GIAO_HANG',1);
CREATE FUNCTION public.quan_ly_kho_duoc_quan_ly(p_kho_id bigint) RETURNS boolean LANGUAGE sql AS $$
 SELECT (auth.uid()='00000000-0000-0000-0000-000000000001'::uuid AND p_kho_id IN (1,2))
  OR (auth.uid()='00000000-0000-0000-0000-000000000008'::uuid AND p_kho_id=3)
$$;
CREATE TABLE public.don_hang(id bigint PRIMARY KEY,ma_van_don text);
INSERT INTO public.don_hang SELECT g,'VEX'||g FROM generate_series(1,8)g;
CREATE TABLE public.nhat_ky_don_hang(id bigint PRIMARY KEY,nhan_vien_id bigint,don_hang_id bigint,kho_id bigint,hanh_dong text,trang_thai_moi text,thoi_gian timestamptz);
INSERT INTO public.nhat_ky_don_hang VALUES
 (1,2,1,1,'Nhân viên lấy hàng đã nhận kiện và chụp minh chứng','DA_LAY_HANG','2026-01-01 01:00Z'),
 (2,2,1,1,'Nhân viên lấy hàng đã nhận kiện và chụp minh chứng','DA_LAY_HANG','2026-01-01 01:01Z'),
 (3,3,1,1,'Nhân viên giao hàng đã giao thành công','DA_GIAO_HANG','2026-01-01 02:00Z'),
 (4,3,2,1,'Nhân viên giao hàng báo không liên lạc được','GIAO_HANG_THAT_BAI','2026-01-01 02:00Z'),
 (5,4,2,2,'Nhân viên đã nhận kiện để trả người gửi','GIAO_HANG_THAT_BAI','2026-01-01 03:00Z'),
 (6,4,2,2,'Đã trả kiện cho người gửi','HOAN_HANG','2026-01-02 03:00Z'),
 (7,3,3,1,'Nhân viên giao hàng báo không liên lạc được','GIAO_HANG_THAT_BAI','2026-01-01 04:00Z'),
 (8,3,3,1,'Nhân viên đã nhận kiện để trả người gửi','GIAO_HANG_THAT_BAI','2026-01-01 05:00Z'),
 (9,5,8,3,'Nhân viên lấy hàng đã nhận kiện','DA_LAY_HANG','2026-01-01 01:00Z'),
 (10,9,8,1,'Nhân viên lấy hàng đã nhận kiện','DA_LAY_HANG','2026-01-01 02:00Z'),
 (11,6,7,1,'Shipper đã lấy hàng','DA_LAY_HANG','2026-01-01 03:00Z'),
 (12,3,4,1,'Nhân viên giao hàng đã giao thành công','DA_GIAO_HANG','2026-01-02 00:00Z'),
 (13,2,4,1,'Nhân viên lấy hàng đã nhận kiện','DA_LAY_HANG','2026-01-02 00:00Z'),
 (14,3,5,1,'Đã trả kiện cho người gửi','HOAN_HANG','2026-01-01 05:00Z'),
 (15,4,6,2,'Nhân viên đã nhận kiện để trả người gửi','GIAO_HANG_THAT_BAI','2026-01-01 06:00Z'),
 (16,2,7,NULL,'Nhân viên lấy hàng đã nhận kiện','DA_LAY_HANG','2026-01-01 05:00Z'),
 (17,3,7,1,'Nhân viên giao hàng đang giao','DANG_GIAO_HANG','2026-01-01 06:00Z');
CREATE TABLE public.giao_hoan_nguoi_gui(don_hang_id bigint PRIMARY KEY,nhan_vien_id bigint,tra_luc timestamptz);
INSERT INTO public.giao_hoan_nguoi_gui VALUES(2,4,'2026-01-02 03:00Z'),(3,3,NULL),(5,3,NULL),(6,4,'2026-01-01 07:00Z');
\ir ../migrations/20261225000032_warehouse_staff_performance.sql
\ir ../migrations/20261225000032_warehouse_staff_performance.sql
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $$DECLARE r jsonb;s jsonb;rejected boolean:=false;BEGIN
 r:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02');s:=r->'summary';
 ASSERT (s->>'so_nhan_vien')::int=4,'Current staff plus a historical actor who moved away';
 ASSERT (s->>'da_lay')::int=2,'Deduplicate pickup, ignore another warehouse/role and unknown warehouse';
 ASSERT (s->>'da_giao')::int=1 AND (s->>'giao_that_bai')::int=2 AND (s->>'da_hoan')::int=0;
 ASSERT EXISTS(SELECT FROM jsonb_array_elements(r->'items') e WHERE e->>'so_dien_thoai'='0909' AND (e->>'da_chuyen_kho')::boolean);
 r:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02',p_vai_tro=>'NHAN_VIEN_LAY_HANG');
 ASSERT (r->'summary'->>'so_nhan_vien')::int=2 AND (r->'summary'->>'da_giao')::int=0;
 r:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-03');
 ASSERT (r->'summary'->>'da_lay')::int=3 AND (r->'summary'->>'da_giao')::int=2,'Exclusive day end, larger week/month period';
 r:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02',p_nhan_vien_id=>3,p_loai=>'THAT_BAI');
 ASSERT jsonb_array_length(r->'items')=2,'Receipt of return does not create an extra failed delivery';
 r:=public.quan_ly_kho_hieu_suat_giao_nhan(2,'2026-01-01','2026-01-02');
 ASSERT (r->'summary'->>'da_hoan')::int=1 AND (r->'summary'->>'giao_that_bai')::int=0;
 r:=public.quan_ly_kho_hieu_suat_giao_nhan(2,'2026-01-02','2026-01-03',p_nhan_vien_id=>4,p_loai=>'DA_HOAN');
 ASSERT jsonb_array_length(r->'items')=1 AND r->'items'->0->>'ma_van_don'='VEX2','Return credited to actual return employee at warehouse 2';
 r:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-03',p_nhan_vien_id=>4);
 ASSERT jsonb_array_length(r->'items')=0,'Detail API cannot cross warehouse scope';
 r:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02',p_tu_khoa=>'0902');
 ASSERT (r->'summary'->>'so_nhan_vien')::int=1;
 BEGIN PERFORM public.quan_ly_kho_hieu_suat_giao_nhan(3,'2026-01-01','2026-01-02');EXCEPTION WHEN raise_exception THEN rejected:=true;END;ASSERT rejected;rejected:=false;
 BEGIN PERFORM public.quan_ly_kho_hieu_suat_giao_nhan(NULL,'2026-01-01','2026-01-02');EXCEPTION WHEN raise_exception THEN rejected:=true;END;ASSERT rejected;rejected:=false;
 BEGIN PERFORM public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-02','2026-01-01');EXCEPTION WHEN raise_exception THEN rejected:=true;END;ASSERT rejected;
END $$;
RESET ROLE;
INSERT INTO public.nhan_vien(id,ho_ten,vai_tro,kho_hang_id) SELECT g,'Nhân viên thêm '||g,'NHAN_VIEN_LAY_HANG',1 FROM generate_series(100,154)g;
INSERT INTO public.don_hang SELECT g,'VEX'||g FROM generate_series(1000,1055)g;
INSERT INTO public.nhat_ky_don_hang SELECT g,2,g,1,'Nhân viên lấy hàng đã nhận kiện','DA_LAY_HANG','2026-01-01 08:00Z' FROM generate_series(1000,1055)g;
SET ROLE authenticated;
DO $$DECLARE a jsonb;b jsonb;BEGIN
 a:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02');b:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02',p_offset=>50);
 ASSERT jsonb_array_length(a->'items')=50 AND (a->>'has_more')::boolean AND jsonb_array_length(b->'items')=9;
 a:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02',p_nhan_vien_id=>2,p_loai=>'DA_LAY');
 b:=public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02',p_nhan_vien_id=>2,p_loai=>'DA_LAY',p_offset=>50);
 ASSERT jsonb_array_length(a->'items')=50 AND jsonb_array_length(b->'items')=7 AND (a->'summary'->>'da_lay')::int=57;
END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $$DECLARE rejected boolean:=false;BEGIN BEGIN PERFORM public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02');EXCEPTION WHEN raise_exception THEN rejected:=true;END;ASSERT rejected;END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000008',false);
DO $$DECLARE rejected boolean:=false;BEGIN BEGIN PERFORM public.quan_ly_kho_hieu_suat_giao_nhan(1,'2026-01-01','2026-01-02');EXCEPTION WHEN raise_exception THEN rejected:=true;END;ASSERT rejected;END $$;
RESET ROLE;
DO $$BEGIN ASSERT NOT has_function_privilege('anon','public.quan_ly_kho_hieu_suat_giao_nhan(bigint,timestamptz,timestamptz,text,text,bigint,text,integer)','EXECUTE');
 ASSERT (SELECT count(*) FROM public.nhat_ky_don_hang)=73,'No historical data rewritten';END $$;
SELECT 'warehouse performance: scope, historical actor/warehouse, pickup/delivery/failure/return, role, date bounds and paging: PASS' AS result;
