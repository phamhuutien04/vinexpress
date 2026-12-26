-- ONLY for an empty, disposable local database. Not a production migration.
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS
$$ SELECT '00000000-0000-0000-0000-000000000001'::uuid $$;
CREATE TABLE public.nhan_vien(
  id bigint PRIMARY KEY, auth_user_id uuid, vai_tro text, trang_thai_duyet text,
  trang_thai text, kho_hang_id bigint);
CREATE TABLE public.khu_vuc(id bigint PRIMARY KEY,phuong_xa text,tinh_thanh text);
CREATE TABLE public.kho_hang(id bigint PRIMARY KEY,ten_kho text,cap_kho integer,
  khu_vuc_id bigint,kho_trung_tam_id bigint);
CREATE TABLE public.don_hang(id bigint PRIMARY KEY,ma_qr uuid,ma_van_don text,
  kho_hien_tai_id bigint,kho_dich_id bigint,kho_trung_tam_dich_id bigint,
  khach_hang_id bigint,trang_thai text,nguoi_gui_dia_chi text,nguoi_nhan_dia_chi text,
  nhan_vien_hien_tai_id bigint,ngay_cap_nhat timestamptz);
CREATE TABLE public.chuyen_xe(id bigint PRIMARY KEY,ma_chuyen text,trang_thai text,ngay_cap_nhat timestamptz);
CREATE TABLE public.chuyen_xe_chang(id bigint PRIMARY KEY,chuyen_xe_id bigint,
  kho_di_id bigint,kho_den_id bigint,thu_tu_chuyen integer,trang_thai text);
CREATE TABLE public.niem_phong_xe(id bigint,chuyen_xe_id bigint,trang_thai text);
CREATE TABLE public.chi_tiet_chuyen_xe(
  chuyen_xe_id bigint,don_hang_id bigint,chuyen_xe_chang_id bigint,
  trang_thai text,da_quet_nhap_kho boolean,ngay_xep_hang timestamptz DEFAULT now(),ngay_do_hang timestamptz,
  PRIMARY KEY(chuyen_xe_id,don_hang_id));
CREATE TABLE public.quet_nhap_kho_chang(
  chuyen_xe_chang_id bigint,don_hang_id bigint,kho_hang_id bigint,nhan_vien_id bigint,quet_luc timestamptz,
  PRIMARY KEY(chuyen_xe_chang_id,don_hang_id));
CREATE TABLE public.nhat_ky_don_hang(
  id bigint GENERATED ALWAYS AS IDENTITY,nhan_vien_id bigint,don_hang_id bigint,
  khach_hang_id bigint,hanh_dong text,trang_thai_cu text,trang_thai_moi text,kho_id bigint,ghi_chu text);
INSERT INTO public.nhan_vien VALUES
  (1,'00000000-0000-0000-0000-000000000001','NHAN_VIEN_KHO','DA_DUYET','HOAT_DONG',1);
INSERT INTO public.khu_vuc VALUES(1,'Hoàn Kiếm','Hà Nội');
INSERT INTO public.kho_hang VALUES
  (1,'Hoàn Kiếm',1,1,NULL),(2,'Từ Liêm',2,1,1),(3,'Đà Nẵng',1,1,NULL);
INSERT INTO public.chuyen_xe VALUES
  (10,'TEST-HK-TL','CHO_KHOI_HANH',now()),(20,'TEST-HK-TL-DN','CHO_KHOI_HANH',now());
INSERT INTO public.chuyen_xe_chang VALUES
  (101,10,1,2,1,'CHO_KHOI_HANH'),
  (201,20,1,2,1,'CHO_KHOI_HANH'),(202,20,2,3,2,'CHO_KHOI_HANH');
INSERT INTO public.don_hang(id,ma_van_don,kho_hien_tai_id,kho_dich_id,kho_trung_tam_dich_id,trang_thai)
VALUES
  (1,'TEST-OFF-ROUTE',1,1,1,'DEN_KHO_DICH'),
  (2,'TEST-CORRECT-ROUTE',1,2,1,'DEN_KHO_TRUNG_CHUYEN'),
  (3,'TEST-LATER-STOP',1,3,3,'DEN_KHO_TRUNG_CHUYEN'),
  (4,'TEST-AFTER-ARRIVAL',1,2,1,'DEN_KHO_TRUNG_CHUYEN');
