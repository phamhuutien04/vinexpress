-- Disposable local PostgreSQL database only, never production.
\set ON_ERROR_STOP on
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$ SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$;
CREATE TABLE public.nhan_vien(id bigint PRIMARY KEY,auth_user_id uuid,ho_ten text,vai_tro text,trang_thai text DEFAULT 'HOAT_DONG',trang_thai_duyet text DEFAULT 'DA_DUYET');
INSERT INTO public.nhan_vien(id,auth_user_id,ho_ten,vai_tro) VALUES
 (1,'00000000-0000-0000-0000-000000000001','Admin','ADMIN'),
 (2,'00000000-0000-0000-0000-000000000002','Shipper A','SHIPPER'),
 (3,'00000000-0000-0000-0000-000000000003','Shipper B','SHIPPER'),
 (4,'00000000-0000-0000-0000-000000000004','QL kho','QUAN_LY_KHO');
CREATE TABLE public.don_hang(id bigint PRIMARY KEY,ma_van_don text,nhan_vien_hien_tai_id bigint,phuong_tien text,trang_thai text);
INSERT INTO public.don_hang VALUES(1,'VEX111',2,'XE_MAY','DA_LAY_HANG'),(2,'VEX222',3,'XE_MAY','DA_LAY_HANG'),(3,'VEX333',2,'XE_TAI','DA_LAY_HANG'),(4,'VEX444',2,'XE_MAY','DA_GIAO');
\ir ../migrations/20261225000030_shipper_movement_history.sql
\ir ../migrations/20261225000030_shipper_movement_history.sql
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
SELECT public.ghi_nhan_di_chuyen_shipper(1,10,106,5,'GPS_THIET_BI');
SELECT public.ghi_nhan_di_chuyen_shipper(1,10.1,106.1,5,'GPS_THIET_BI');
SELECT public.ghi_nhan_di_chuyen_shipper(1,10.2,106.2,NULL,'GIA_LAP');
SELECT public.ghi_nhan_di_chuyen_shipper(1,10.3,106.3,5,'GPS_MOCK');
DO $$ DECLARE rejected boolean; id bigint; BEGIN
 FOREACH id IN ARRAY ARRAY[2,3,4] LOOP
  rejected:=false;
  BEGIN PERFORM public.ghi_nhan_di_chuyen_shipper(id,10,106,5,'GPS_THIET_BI'); EXCEPTION WHEN raise_exception THEN rejected:=true; END;
  ASSERT rejected,'Cannot record another shipper/truck/completed order';
 END LOOP;
 rejected:=false;
 BEGIN PERFORM public.ghi_nhan_di_chuyen_shipper(1,'NaN',106,5,'GPS_THIET_BI'); EXCEPTION WHEN raise_exception THEN rejected:=true; END;
 ASSERT rejected,'NaN rejected';rejected:=false;
 BEGIN PERFORM public.admin_tra_cuu_hanh_trinh_shipper(now()-interval '1 day',now()); EXCEPTION WHEN raise_exception THEN rejected:=true; END;
 ASSERT rejected,'Shipper cannot read admin history';rejected:=false;
 BEGIN PERFORM public.admin_diem_hanh_trinh_shipper(2,1,now()-interval '1 day',now()); EXCEPTION WHEN raise_exception THEN rejected:=true; END;
 ASSERT rejected,'Shipper cannot read point API';
END $$;
RESET ROLE;
DO $$ BEGIN ASSERT (SELECT count(*) FROM public.lich_su_di_chuyen_shipper)=3,'Throttling and source separation'; END $$;
-- Add enough distinct historical samples and journeys to exercise pagination.
INSERT INTO public.lich_su_di_chuyen_shipper(nhan_vien_id,don_hang_id,vi_do,kinh_do,nguon,trang_thai_don,thoi_gian)
 SELECT 2,1,10,106,'GPS_THIET_BI','DA_LAY_HANG','2026-01-01 01:00Z'::timestamptz+g*interval '10 seconds' FROM generate_series(1,505) g;
INSERT INTO public.don_hang SELECT g,'VEX'||g,2,'XE_MAY','DA_LAY_HANG' FROM generate_series(10,45) g;
INSERT INTO public.lich_su_di_chuyen_shipper(nhan_vien_id,don_hang_id,vi_do,kinh_do,nguon,trang_thai_don,thoi_gian)
 SELECT 2,g,10,106,'GPS_THIET_BI','DA_LAY_HANG','2026-01-02 01:00Z' FROM generate_series(10,45) g;
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $$ DECLARE r jsonb;p jsonb;cursor_id bigint;rejected boolean:=false; BEGIN
 r:=public.admin_tra_cuu_hanh_trinh_shipper('2026-01-01','2026-01-02','VEX111');
 ASSERT jsonb_array_length(r->'items')=1;
 ASSERT (r->'items'->0->>'so_diem_gps')::int=505;
 ASSERT (r->'items'->0->>'so_diem_gia_lap')::int=0;
 p:=public.admin_diem_hanh_trinh_shipper(2,1,'2026-01-01','2026-01-02');
 ASSERT jsonb_array_length(p->'items')=500 AND (p->>'has_more')::boolean;
 cursor_id:=(p->'items'->499->>'id')::bigint;
 p:=public.admin_diem_hanh_trinh_shipper(2,1,'2026-01-01','2026-01-02',cursor_id);
 ASSERT jsonb_array_length(p->'items')=5 AND NOT (p->>'has_more')::boolean;
 ASSERT (p->'items'->0->>'id')::bigint>cursor_id;
 ASSERT jsonb_array_length(public.admin_diem_hanh_trinh_shipper(3,1,'2026-01-01','2026-01-02')->'items')=0;
 r:=public.admin_tra_cuu_hanh_trinh_shipper('2026-01-02','2026-01-03','Shipper A');
 ASSERT jsonb_array_length(r->'items')=30 AND (r->>'has_more')::boolean;
 p:=public.admin_tra_cuu_hanh_trinh_shipper('2026-01-02','2026-01-03','Shipper A',30);
 ASSERT jsonb_array_length(p->'items')=6;
 ASSERT NOT EXISTS(SELECT FROM jsonb_array_elements(r->'items') a,jsonb_array_elements(p->'items') b WHERE a->>'don_hang_id'=b->>'don_hang_id');
 BEGIN PERFORM public.admin_tra_cuu_hanh_trinh_shipper('2026-01-01','2026-03-01');EXCEPTION WHEN raise_exception THEN rejected:=true;END;
 ASSERT rejected,'Date limit enforced';
END $$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000004',false);
DO $$ DECLARE rejected boolean:=false;BEGIN
 BEGIN PERFORM public.admin_tra_cuu_hanh_trinh_shipper(now()-interval '1 day',now());EXCEPTION WHEN raise_exception THEN rejected:=true;END;
 ASSERT rejected,'Manager cannot read GPS history';
END $$;
RESET ROLE;
DO $$ BEGIN
 ASSERT NOT has_table_privilege('authenticated','public.lich_su_di_chuyen_shipper','SELECT');
 ASSERT NOT has_table_privilege('authenticated','public.lich_su_di_chuyen_shipper','INSERT');
 ASSERT NOT has_table_privilege('authenticated','public.lich_su_di_chuyen_shipper','DELETE');
 ASSERT NOT has_function_privilege('anon','public.admin_diem_hanh_trinh_shipper(bigint,bigint,timestamptz,timestamptz,bigint)','EXECUTE');
 ASSERT NOT has_function_privilege('anon','public.ghi_nhan_di_chuyen_shipper(bigint,double precision,double precision,double precision,text)','EXECUTE');
END $$;
SELECT 'movement history: recording, sources, scope, immutable history, pagination and date validation: PASS' AS result;
