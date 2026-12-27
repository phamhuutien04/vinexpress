-- Disposable local database only. Run after the migration-25 audit tests.
DO $$ BEGIN IF current_database()<>'violation_audit_test' THEN RAISE EXCEPTION 'Wrong test database'; END IF; END $$;
CREATE TABLE public.danh_gia(id bigint PRIMARY KEY,nhan_vien_id bigint REFERENCES public.nhan_vien(id),
  don_hang_id bigint REFERENCES public.don_hang(id),diem_danh_gia integer,binh_luan text);
CREATE SEQUENCE public.vi_pham_test_sequence START 100;
ALTER TABLE public.vi_pham ALTER COLUMN id SET DEFAULT nextval('public.vi_pham_test_sequence');
INSERT INTO public.nhan_vien(id,auth_user_id,ho_ten,vai_tro)
VALUES(4,'00000000-0000-0000-0000-000000000004','Five Star Test','SHIPPER');
INSERT INTO public.don_hang SELECT i,'TEST-STAR-'||i FROM generate_series(10,20) i;
