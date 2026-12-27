-- Extend off_route_loading_setup.sql in a disposable LOCAL database only.
ALTER TABLE public.don_hang ADD COLUMN kho_gui_id bigint,
  ADD COLUMN kho_trung_tam_gui_id bigint, ADD COLUMN nhan_vien_giao_hang_id bigint;
ALTER TABLE public.chi_tiet_chuyen_xe ADD COLUMN la_kien_hoan boolean NOT NULL DEFAULT false;
ALTER TABLE public.nhat_ky_don_hang ADD COLUMN minh_chung text,
  ADD COLUMN thoi_gian timestamptz NOT NULL DEFAULT now();
UPDATE public.nhan_vien SET kho_hang_id=2 WHERE id=1;
INSERT INTO public.kho_hang VALUES (4,'Kho không liên quan',1,1,NULL);
INSERT INTO public.chuyen_xe VALUES
  (30,'TEST-RETURN-LOCAL-HUB','CHO_KHOI_HANH',now()),
  (40,'TEST-RETURN-WRONG-HUB','CHO_KHOI_HANH',now()),
  (50,'TEST-RETURN-SENDER-HUB','CHO_KHOI_HANH',now());
INSERT INTO public.chuyen_xe_chang VALUES
  (301,30,2,1,1,'CHO_KHOI_HANH'),
  (401,40,2,4,1,'CHO_KHOI_HANH'),
  (501,50,2,3,1,'CHO_KHOI_HANH');
INSERT INTO public.don_hang(id,ma_van_don,kho_hien_tai_id,kho_dich_id,
  kho_trung_tam_dich_id,kho_gui_id,kho_trung_tam_gui_id,nhan_vien_giao_hang_id,trang_thai)
VALUES
  (10,'TEST-RETURN-LOCAL',2,2,1,3,3,99,'GIAO_HANG_THAT_BAI'),
  (11,'TEST-RETURN-WRONG',2,2,1,3,3,99,'GIAO_HANG_THAT_BAI'),
  (12,'TEST-RETURN-DIRECT',2,2,1,3,3,99,'GIAO_HANG_THAT_BAI');
INSERT INTO public.nhat_ky_don_hang(nhan_vien_id,don_hang_id,
  hanh_dong,trang_thai_moi,minh_chung,kho_id,thoi_gian)
SELECT 99,d.id,'Nhân viên giao hàng báo không liên lạc được',
  'GIAO_HANG_THAT_BAI','https://example.test/evidence.jpg',2,now()-interval '2 minutes'
FROM public.don_hang d WHERE d.id IN (10,11,12);
INSERT INTO public.nhat_ky_don_hang(nhan_vien_id,don_hang_id,
  hanh_dong,trang_thai_moi,kho_id,thoi_gian)
SELECT 1,d.id,'Nhân viên kho đã nhận kiện giao thất bại',
  'GIAO_HANG_THAT_BAI',2,now()-interval '1 minute'
FROM public.don_hang d WHERE d.id IN (10,11,12);
