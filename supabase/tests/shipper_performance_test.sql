-- Disposable local PostgreSQL database only, never production.
\set ON_ERROR_STOP on
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
CREATE TABLE public.nhan_vien(id bigint PRIMARY KEY,auth_user_id uuid,ho_ten text,so_dien_thoai text,vai_tro text,trang_thai text DEFAULT 'HOAT_DONG',trang_thai_duyet text DEFAULT 'DA_DUYET');
INSERT INTO public.nhan_vien(id,auth_user_id,ho_ten,vai_tro) VALUES
 (1,'00000000-0000-0000-0000-000000000001','Admin','ADMIN'),
 (2,'00000000-0000-0000-0000-000000000002','Shipper A','SHIPPER'),
 (3,'00000000-0000-0000-0000-000000000003','Shipper B','SHIPPER'),
 (4,'00000000-0000-0000-0000-000000000004','Shipper chưa có đơn','SHIPPER'),
 (5,'00000000-0000-0000-0000-000000000005','Nhân viên giao kho','NHAN_VIEN_GIAO_HANG'),
 (6,'00000000-0000-0000-0000-000000000006','Quản lý kho','QUAN_LY_KHO');
UPDATE public.nhan_vien SET so_dien_thoai='0900000002' WHERE id=2;
CREATE TABLE public.don_hang(id bigint PRIMARY KEY,ma_van_don text,phuong_tien text,trang_thai text,nhan_vien_hien_tai_id bigint,ngay_cap_nhat timestamptz);
INSERT INTO public.don_hang VALUES
 (1,'VEX1','XE_MAY','DA_GIAO_HANG',3,'2026-01-10'),
 (2,'VEX2','XE_MAY','HOAN_HANG',NULL,'2026-01-11'),
 (3,'VEX3','XE_MAY','GIAO_HANG_THAT_BAI',2,'2025-12-10'),
 (4,'VEX4','XE_MAY','DA_LAY_HANG',2,'2026-01-10'),
 (5,'VEX5','XE_TAI','DA_GIAO_HANG',2,'2026-01-10'),
 (6,'VEX6','XE_MAY','HOAN_HANG',NULL,'2026-01-15'),
 (7,'VEX7','XE_MAY','DA_GIAO_HANG',3,'2025-12-20'),
 (8,'VEX8','XE_MAY','GIAO_HANG_THAT_BAI',3,'2026-01-10'),
 (9,'VEX9','XE_MAY','DA_GIAO_HANG',5,'2026-01-10'),
 (10,'VEX10','XE_MAY','DA_GIAO',2,'2026-02-01');
CREATE TABLE public.nhat_ky_don_hang(id bigint PRIMARY KEY,nhan_vien_id bigint,don_hang_id bigint,trang_thai_moi text,thoi_gian timestamptz);
INSERT INTO public.nhat_ky_don_hang VALUES
 (1,2,1,'DA_GIAO_HANG','2026-01-10'),(2,2,1,'DA_GIAO_HANG','2026-01-10 01:00Z'),
 (3,2,2,'GIAO_HANG_THAT_BAI','2026-01-10'),(4,2,2,'HOAN_HANG','2026-01-11'),
 (5,2,5,'DA_GIAO_HANG','2026-01-10'),
 (6,2,6,'DA_GIAO_HANG','2026-01-10'),(7,3,6,'HOAN_HANG','2026-01-15'),
 (8,3,7,'DA_GIAO_HANG','2025-12-20'),(9,3,8,'GIAO_HANG_THAT_BAI','2026-01-10'),
 (10,5,9,'DA_GIAO_HANG','2026-01-10'),(11,2,10,'DA_GIAO','2026-02-01');
\ir ../migrations/20261225000031_admin_short_haul_shipper_performance.sql
\ir ../migrations/20261225000031_admin_short_haul_shipper_performance.sql
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $$ DECLARE r jsonb; s jsonb; a jsonb; BEGIN
 r:=public.admin_hieu_suat_shipper_chang_ngan('2026-01-01','2026-02-01');s:=r->'summary';
 ASSERT (s->>'so_shipper')::int=3;
 ASSERT (s->>'da_giao')::int=1,'Duplicate delivery and later returned order never count as successful';
 ASSERT (s->>'da_hoan')::int=2,'Returns remain attributed after assignment cleared';
 ASSERT (s->>'dang_hoan')::int=2,'Current returns independent of period';
 ASSERT (s->>'dang_xu_ly')::int=1;
 SELECT e INTO a FROM jsonb_array_elements(r->'items') e WHERE (e->>'nhan_vien_id')::int=2;
 ASSERT (a->>'da_giao')::int=1 AND (a->>'da_hoan')::int=1;
 ASSERT a->>'so_dien_thoai'='0900000002','Return employee phone, not an internal ID';
 SELECT e INTO a FROM jsonb_array_elements(r->'items') e WHERE (e->>'nhan_vien_id')::int=4;
 ASSERT (a->>'da_giao')::int=0 AND (a->>'da_hoan')::int=0,'Zero-work shipper included';
 r:=public.admin_hieu_suat_shipper_chang_ngan('2026-01-01','2026-02-01',p_nhan_vien_id=>2,p_loai=>'DA_HOAN');
 ASSERT jsonb_array_length(r->'items')=1 AND r->'items'->0->>'ma_van_don'='VEX2';
 r:=public.admin_hieu_suat_shipper_chang_ngan('2026-01-01','2026-02-01',p_tu_khoa=>'Shipper A');
 ASSERT (r->'summary'->>'da_giao')::int=1,'Search must not change latest actor attribution';
 r:=public.admin_hieu_suat_shipper_chang_ngan();
 ASSERT (r->'summary'->>'da_giao')::int=3,'All-time includes old history and boundary-date event';
 r:=public.admin_hieu_suat_shipper_chang_ngan('2026-01-01','2026-02-01',p_nhan_vien_id=>3,p_loai=>'DA_GIAO');
 ASSERT jsonb_array_length(r->'items')=0,'Reassigned current employee is not historical delivery actor';
END $$;
RESET ROLE;
INSERT INTO public.nhan_vien(id,ho_ten,vai_tro) SELECT g,'Shipper thêm '||g,'SHIPPER' FROM generate_series(10,64)g;
INSERT INTO public.don_hang SELECT g,'VEX'||g,'XE_MAY','DA_GIAO_HANG',2,'2026-01-20' FROM generate_series(100,155)g;
INSERT INTO public.nhat_ky_don_hang SELECT g,2,g,'DA_GIAO_HANG','2026-01-20' FROM generate_series(100,155)g;
SET ROLE authenticated;
DO $$ DECLARE a jsonb;b jsonb;rejected boolean:=false;BEGIN
 a:=public.admin_hieu_suat_shipper_chang_ngan('2026-01-01','2026-02-01');
 b:=public.admin_hieu_suat_shipper_chang_ngan('2026-01-01','2026-02-01',p_offset=>50);
 ASSERT jsonb_array_length(a->'items')=50 AND (a->>'has_more')::boolean;
 ASSERT jsonb_array_length(b->'items')=8 AND NOT (b->>'has_more')::boolean;
 ASSERT NOT EXISTS(SELECT FROM jsonb_array_elements(a->'items') x,jsonb_array_elements(b->'items') y WHERE x->>'nhan_vien_id'=y->>'nhan_vien_id');
 a:=public.admin_hieu_suat_shipper_chang_ngan('2026-01-01','2026-02-01',p_nhan_vien_id=>2,p_loai=>'DA_GIAO');
 b:=public.admin_hieu_suat_shipper_chang_ngan('2026-01-01','2026-02-01',p_nhan_vien_id=>2,p_loai=>'DA_GIAO',p_offset=>50);
 ASSERT jsonb_array_length(a->'items')=50 AND jsonb_array_length(b->'items')=7;
 ASSERT (a->'summary'->>'da_giao')::int=57,'Summary counts all matching rows, not just the first page';
 BEGIN PERFORM public.admin_hieu_suat_shipper_chang_ngan('2026-02-01','2026-01-01');EXCEPTION WHEN raise_exception THEN rejected:=true;END;ASSERT rejected;rejected:=false;
 BEGIN PERFORM public.admin_hieu_suat_shipper_chang_ngan(p_loai=>'INVALID');EXCEPTION WHEN raise_exception THEN rejected:=true;END;ASSERT rejected;
END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $$ DECLARE rejected boolean:=false;BEGIN
 BEGIN PERFORM public.admin_hieu_suat_shipper_chang_ngan();EXCEPTION WHEN raise_exception THEN rejected:=true;END;ASSERT rejected;
END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000006',false);
DO $$ DECLARE rejected boolean:=false;BEGIN
 BEGIN PERFORM public.admin_hieu_suat_shipper_chang_ngan();EXCEPTION WHEN raise_exception THEN rejected:=true;END;ASSERT rejected;
END $$;
RESET ROLE;
DO $$BEGIN ASSERT NOT has_function_privilege('anon','public.admin_hieu_suat_shipper_chang_ngan(timestamptz,timestamptz,text,bigint,text,integer)','EXECUTE');
 ASSERT (SELECT count(*) FROM public.nhat_ky_don_hang)=67,'Read-only stats do not rewrite historical logs';END $$;
SELECT 'shipper performance: correct actors, delivered vs returns, no duplicate, date filters, current work, paging and admin scope: PASS' AS result;
