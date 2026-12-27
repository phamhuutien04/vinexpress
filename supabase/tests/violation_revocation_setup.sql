-- Disposable local test database only, never production.
DO $$ BEGIN IF current_database()<>'violation_audit_test' THEN RAISE EXCEPTION 'Wrong test database'; END IF; END $$;
CREATE SCHEMA auth;
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
CREATE TABLE public.nhan_vien(
  id bigint PRIMARY KEY,auth_user_id uuid,ho_ten text,vai_tro text,trang_thai text DEFAULT 'HOAT_DONG',
  trang_thai_duyet text DEFAULT 'DA_DUYET',diem_vi_pham integer NOT NULL DEFAULT 0,
  san_sang_nhan_don boolean DEFAULT true,ngay_cap_nhat timestamptz
);
CREATE TABLE public.don_hang(id bigint PRIMARY KEY,ma_van_don text);
CREATE TABLE public.vi_pham(
  id bigint PRIMARY KEY,nhan_vien_id bigint REFERENCES nhan_vien(id),don_hang_id bigint REFERENCES don_hang(id),
  loai_vi_pham varchar(40),so_diem integer,ly_do text,nguoi_ghi_nhan_id bigint REFERENCES nhan_vien(id),
  ngay_tao timestamptz DEFAULT now()
);
CREATE FUNCTION public.la_admin() RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path=public AS $$
  SELECT EXISTS(SELECT 1 FROM nhan_vien WHERE auth_user_id=auth.uid() AND vai_tro='ADMIN' AND trang_thai='HOAT_DONG')
$$;
INSERT INTO public.nhan_vien(id,auth_user_id,ho_ten,vai_tro) VALUES
(1,'00000000-0000-0000-0000-000000000001','Test Admin','ADMIN'),
(2,'00000000-0000-0000-0000-000000000002','Test Shipper','SHIPPER'),
(3,'00000000-0000-0000-0000-000000000003','Other Shipper','SHIPPER');
INSERT INTO public.don_hang VALUES(1,'TEST-AUDIT-ORDER');
CREATE OR REPLACE FUNCTION public.admin_danh_sach_vi_pham(
  p_nhan_vien_id BIGINT DEFAULT NULL
)
RETURNS TABLE (
  id BIGINT,
  nhan_vien_id BIGINT,
  ten_nhan_vien TEXT,
  vai_tro TEXT,
  diem_hien_tai INTEGER,
  don_hang_id BIGINT,
  ma_van_don TEXT,
  loai_vi_pham TEXT,
  so_diem INTEGER,
  ly_do TEXT,
  nguoi_ghi_nhan TEXT,
  ngay_tao TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF NOT public.la_admin() THEN
    RAISE EXCEPTION 'Chỉ ADMIN mới có quyền xem điểm vi phạm';
  END IF;

  RETURN QUERY
  SELECT
    vp.id,
    vp.nhan_vien_id,
    nv.ho_ten::TEXT AS ten_nhan_vien,
    nv.vai_tro::TEXT AS vai_tro,
    COALESCE(nv.diem_vi_pham, 0)::INTEGER AS diem_hien_tai,
    vp.don_hang_id,
    dh.ma_van_don::TEXT AS ma_van_don,
    vp.loai_vi_pham::TEXT,
    vp.so_diem,
    vp.ly_do,
    COALESCE(ad.ho_ten::TEXT, 'Hệ thống tự động') AS nguoi_ghi_nhan,
    vp.ngay_tao
  FROM public.vi_pham vp
  JOIN public.nhan_vien nv ON nv.id = vp.nhan_vien_id
  LEFT JOIN public.don_hang dh ON dh.id = vp.don_hang_id
  LEFT JOIN public.nhan_vien ad ON ad.id = vp.nguoi_ghi_nhan_id
  WHERE (p_nhan_vien_id IS NULL OR vp.nhan_vien_id = p_nhan_vien_id)
  ORDER BY vp.ngay_tao DESC
  LIMIT 200;
END;
$$;
