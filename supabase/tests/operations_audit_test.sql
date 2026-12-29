-- Disposable local PostgreSQL database only. Do not run on production.
\set ON_ERROR_STOP on
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$
 SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
CREATE TABLE public.nhan_vien(id bigint PRIMARY KEY, auth_user_id uuid, ho_ten text,
  vai_tro text, trang_thai text DEFAULT 'HOAT_DONG', trang_thai_duyet text DEFAULT 'DA_DUYET');
INSERT INTO public.nhan_vien(id,auth_user_id,ho_ten,vai_tro) VALUES
 (1,'00000000-0000-0000-0000-000000000001','Admin','ADMIN'),
 (2,'00000000-0000-0000-0000-000000000002','Quản lý','QUAN_LY_KHO'),
 (3,'00000000-0000-0000-0000-000000000003','Người đóng seal','NHAN_VIEN_KHO'),
 (4,'00000000-0000-0000-0000-000000000004','Người mở seal','NHAN_VIEN_KHO');
CREATE FUNCTION public.quan_ly_kho_duoc_quan_ly(p_kho_id bigint) RETURNS boolean LANGUAGE sql AS $$
 SELECT auth.uid() = '00000000-0000-0000-0000-000000000002'::uuid AND p_kho_id IN (1,2)
$$;
CREATE TABLE public.kho_hang(id bigint PRIMARY KEY, ten_kho text);
INSERT INTO public.kho_hang VALUES (1,'Kho Sài Gòn'),(2,'Kho An Phú'),(3,'Kho Đà Nẵng');
CREATE TABLE public.xe(id bigint PRIMARY KEY, bien_so_xe text);
INSERT INTO public.xe VALUES (1,'29OLD'),(2,'29NEW');
CREATE TABLE public.chuyen_xe(id bigint PRIMARY KEY, ma_chuyen text UNIQUE, xe_id bigint);
INSERT INTO public.chuyen_xe VALUES (10,'CXOLD1',1),(20,'CXNEW2',2);
CREATE TABLE public.chuyen_xe_chang(id bigint PRIMARY KEY, chuyen_xe_id bigint, thu_tu_chuyen integer);
INSERT INTO public.chuyen_xe_chang VALUES (10,10,1),(20,20,2);
CREATE TABLE public.don_hang(id bigint PRIMARY KEY, ma_van_don text);
INSERT INTO public.don_hang VALUES (1,'VEX111'),(2,'VEX222');
CREATE TABLE public.nhat_ky_don_hang(id bigint PRIMARY KEY, nhan_vien_id bigint,
  don_hang_id bigint, kho_id bigint, hanh_dong text, thoi_gian timestamptz, ghi_chu text);
INSERT INTO public.nhat_ky_don_hang VALUES
 (1,3,1,1,'Nhân viên kho đã quét xếp kiện lên xe','2026-12-29 08:00Z','Chuyến CXOLD1'),
 (2,4,1,3,'Nhân viên kho đã quét dỡ kiện từ xe','2026-12-29 10:00Z','Không gán chuyến mới nhất'),
 (3,NULL,2,1,'Nhân viên kho đã quét nhập kiện','2026-12-29 11:00Z',NULL),
 (4,3,1,1,'Khách hàng tạo đơn','2026-12-29 11:15Z',NULL),
 (5,3,2,1,'Nhân viên kho đã nhận kiện hoàn','2026-12-29 12:00Z',NULL);
CREATE TABLE public.quet_nhap_kho_chang(id bigint PRIMARY KEY, chuyen_xe_chang_id bigint,
  don_hang_id bigint, kho_hang_id bigint, nhan_vien_id bigint, quet_luc timestamptz);
INSERT INTO public.quet_nhap_kho_chang VALUES
 (1,10,1,3,4,'2026-12-29 10:00:01Z'),(2,10,2,1,3,'2026-12-29 09:00Z');
CREATE TABLE public.niem_phong_xe(id bigint PRIMARY KEY, chuyen_xe_id bigint, ma_niem_phong text,
  kho_niem_phong_id bigint, nguoi_niem_phong_id bigint, thoi_gian_niem_phong timestamptz,
  kho_mo_niem_phong_id bigint, nguoi_mo_id bigint, thoi_gian_mo timestamptz);
INSERT INTO public.niem_phong_xe VALUES
 (100,10,'SEAL-ABC',1,3,'2026-12-29 08:30Z',3,4,'2026-12-29 09:50Z'),
 (101,20,'SEAL-DEF',3,4,'2026-12-29 11:30Z',NULL,NULL,NULL);
\ir ../migrations/20261225000029_operations_audit_lookup.sql
\ir ../migrations/20261225000029_operations_audit_lookup.sql

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000001',false);
DO $test$
DECLARE r jsonb; p1 jsonb; p2 jsonb;
BEGIN
 r := public.tra_cuu_thao_tac_kho();
 ASSERT jsonb_array_length(r->'items') = 8, 'Admin sees all 8 distinct operations';
 ASSERT (r->>'has_more')::boolean = false;
 ASSERT (SELECT count(*) FROM jsonb_array_elements(r->'items') e WHERE e->>'event_id'='nk-2') = 0;
 ASSERT (SELECT count(*) FROM jsonb_array_elements(r->'items') e WHERE e->>'event_id'='qn-1') = 1;
 ASSERT EXISTS (SELECT FROM jsonb_array_elements(r->'items') e
   WHERE e->>'event_id'='nk-1' AND e->>'ma_chuyen'='CXOLD1' AND e->>'bien_so_xe'='29OLD');
 ASSERT EXISTS (SELECT FROM jsonb_array_elements(r->'items') e
   WHERE e->>'event_id'='nk-3' AND e->>'ten_nhan_vien' IS NULL);
 r := public.tra_cuu_thao_tac_kho(p_loai=>'NIEM_PHONG',p_tu_khoa=>'SEAL-ABC');
 ASSERT jsonb_array_length(r->'items') = 1;
 ASSERT r->'items'->0->>'ten_nhan_vien' = 'Người đóng seal';
 r := public.tra_cuu_thao_tac_kho(p_loai=>'MO_NIEM_PHONG');
 ASSERT jsonb_array_length(r->'items') = 1;
 ASSERT r->'items'->0->>'ten_nhan_vien' = 'Người mở seal';
 r := public.tra_cuu_thao_tac_kho(p_tu=>'2026-12-29 10:00Z',p_den=>'2026-12-29 11:00Z');
 ASSERT jsonb_array_length(r->'items') = 1, 'End date is exclusive';
 r := public.tra_cuu_thao_tac_kho(p_tu_khoa=>'29OLD');
 ASSERT jsonb_array_length(r->'items') = 5, 'Search exact historical trip association';
 p1 := public.tra_cuu_thao_tac_kho(p_limit=>2);
 p2 := public.tra_cuu_thao_tac_kho(p_limit=>2,p_offset=>2);
 ASSERT (p1->>'has_more')::boolean;
 ASSERT NOT EXISTS (SELECT FROM jsonb_array_elements(p1->'items') a,
   jsonb_array_elements(p2->'items') b WHERE a->>'event_id'=b->>'event_id');
END;
$test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000002',false);
DO $test$ DECLARE r jsonb; denied boolean := false; BEGIN
 r := public.tra_cuu_thao_tac_kho(p_kho_id=>1);
 ASSERT jsonb_array_length(r->'items') = 5, 'Manager only sees events performed at selected warehouse';
 ASSERT NOT EXISTS (SELECT FROM jsonb_array_elements(r->'items') e WHERE (e->>'kho_id')::bigint<>1);
 BEGIN PERFORM public.tra_cuu_thao_tac_kho(p_kho_id=>3); EXCEPTION WHEN raise_exception THEN denied := true; END;
 ASSERT denied, 'Cannot request another warehouse'; denied := false;
 BEGIN PERFORM public.tra_cuu_thao_tac_kho(); EXCEPTION WHEN raise_exception THEN denied := true; END;
 ASSERT denied, 'Manager cannot request global scope';
 ASSERT jsonb_array_length(public.tra_cuu_thao_tac_kho(p_kho_id=>2)->'items') = 0;
END $test$;
SELECT set_config('request.jwt.claim.sub','00000000-0000-0000-0000-000000000003',false);
DO $$ DECLARE denied boolean := false; BEGIN
 BEGIN PERFORM public.tra_cuu_thao_tac_kho(p_kho_id=>1); EXCEPTION WHEN raise_exception THEN denied := true; END;
 ASSERT denied, 'Warehouse staff cannot use management audit endpoint';
END $$;
RESET ROLE;
DO $$ BEGIN
 ASSERT NOT has_function_privilege('anon','public.tra_cuu_thao_tac_kho(bigint,timestamptz,timestamptz,text,text,integer,integer)','EXECUTE');
 ASSERT (SELECT count(*) FROM public.nhat_ky_don_hang) = 5;
 ASSERT (SELECT count(*) FROM public.niem_phong_xe) = 2;
END $$;
SELECT 'audit: scope, actors, old-trip attribution, duplicate removal, filters, paging: PASS' AS result;
