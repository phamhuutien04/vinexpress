-- ONLY extend the disposable local fixtures; never run this setup on production.
CREATE FUNCTION public.nhan_vien_kho_nhap_kien(p_ma text)
RETURNS varchar LANGUAGE sql AS $$ SELECT 'NORMAL_UNCHANGED'::varchar $$;
INSERT INTO public.nhan_vien VALUES
  (99,'00000000-0000-0000-0000-000000000099','NHAN_VIEN_GIAO_HANG','DA_DUYET','HOAT_DONG',2);
INSERT INTO public.chuyen_xe VALUES
  (90,'TEST-GENERAL-RETURN','DA_DEN',now()),(92,'TEST-NOT-ARRIVED','DANG_DI',now());
INSERT INTO public.chuyen_xe_chang VALUES
  (901,90,2,1,1,'DA_DEN'),(921,92,2,1,1,'DANG_DI');
INSERT INTO public.don_hang(id,ma_van_don,kho_hien_tai_id,kho_dich_id,
  kho_trung_tam_dich_id,kho_gui_id,kho_trung_tam_gui_id,nhan_vien_giao_hang_id,trang_thai)
VALUES
  (30,'TEST-FIRST-HANDOFF',2,2,1,3,3,99,'GIAO_HANG_THAT_BAI'),
  (31,'TEST-ARRIVING-RETURN',2,2,1,3,3,99,'GIAO_HANG_THAT_BAI'),
  (32,'TEST-NORMAL-RECEIVE',2,2,1,3,3,99,'DA_LAY_HANG'),
  (33,'TEST-RETURN-NOT-ARRIVED',2,2,1,3,3,99,'GIAO_HANG_THAT_BAI');
INSERT INTO public.chi_tiet_chuyen_xe(chuyen_xe_id,don_hang_id,chuyen_xe_chang_id,
  trang_thai,da_quet_nhap_kho,la_kien_hoan)
VALUES(90,31,901,'DANG_VAN_CHUYEN',false,true),(92,33,921,'DANG_VAN_CHUYEN',false,true);
INSERT INTO public.nhat_ky_don_hang(nhan_vien_id,don_hang_id,hanh_dong,
  trang_thai_moi,minh_chung,kho_id,thoi_gian)
SELECT 99,d.id,'Nhân viên giao hàng báo không liên lạc được','GIAO_HANG_THAT_BAI',
  'https://example.test/evidence.jpg',2,now()-interval '2 minutes'
FROM public.don_hang d WHERE d.id IN (30,31,33);
INSERT INTO public.nhat_ky_don_hang(nhan_vien_id,don_hang_id,hanh_dong,
  trang_thai_moi,kho_id,thoi_gian)
SELECT 1,d.id,'Nhân viên kho đã nhận kiện giao thất bại','GIAO_HANG_THAT_BAI',
  2,now()-interval '1 minute'
FROM public.don_hang d WHERE d.id IN (31,33);
