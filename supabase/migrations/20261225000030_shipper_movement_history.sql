-- New samples only: vi_tri_nhan_vien contains no historical route to backfill.
BEGIN;
CREATE TABLE IF NOT EXISTS public.lich_su_di_chuyen_shipper (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  nhan_vien_id bigint NOT NULL REFERENCES public.nhan_vien(id),
  don_hang_id bigint NOT NULL REFERENCES public.don_hang(id),
  vi_do double precision NOT NULL CHECK (vi_do BETWEEN -90 AND 90),
  kinh_do double precision NOT NULL CHECK (kinh_do BETWEEN -180 AND 180),
  do_chinh_xac_met double precision CHECK (do_chinh_xac_met >= 0 AND do_chinh_xac_met < 'Infinity'::float8),
  nguon text NOT NULL CHECK (nguon IN ('GPS_THIET_BI','GIA_LAP','GPS_MOCK')),
  trang_thai_don text NOT NULL,
  thoi_gian timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX IF NOT EXISTS idx_shipper_history_order ON public.lich_su_di_chuyen_shipper(nhan_vien_id,don_hang_id,id);
CREATE INDEX IF NOT EXISTS idx_shipper_history_time ON public.lich_su_di_chuyen_shipper(thoi_gian);
ALTER TABLE public.lich_su_di_chuyen_shipper ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.lich_su_di_chuyen_shipper FROM PUBLIC,anon,authenticated;

CREATE OR REPLACE FUNCTION public.ghi_nhan_di_chuyen_shipper(
 p_don_hang_id bigint,p_vi_do double precision,p_kinh_do double precision,
 p_do_chinh_xac_met double precision DEFAULT NULL,p_nguon text DEFAULT 'GPS_THIET_BI'
) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_nv bigint; v_state text; v_last public.lich_su_di_chuyen_shipper%ROWTYPE;
BEGIN
 SELECT id INTO v_nv FROM public.nhan_vien WHERE auth_user_id=auth.uid()
   AND vai_tro='SHIPPER' AND trang_thai='HOAT_DONG' AND trang_thai_duyet='DA_DUYET';
 IF v_nv IS NULL THEN RAISE EXCEPTION 'Chỉ shipper đã duyệt được ghi hành trình'; END IF;
 IF p_vi_do IS NULL OR NOT (p_vi_do BETWEEN -90 AND 90) OR p_kinh_do IS NULL OR NOT (p_kinh_do BETWEEN -180 AND 180)
   OR p_nguon IS NULL OR p_nguon NOT IN ('GPS_THIET_BI','GIA_LAP','GPS_MOCK')
   OR (p_do_chinh_xac_met IS NOT NULL AND NOT (p_do_chinh_xac_met>=0 AND p_do_chinh_xac_met<'Infinity'::float8))
 THEN RAISE EXCEPTION 'Điểm di chuyển không hợp lệ'; END IF;
 -- Lock assignment while recording; do not accept samples for another employee/order.
 SELECT trang_thai INTO v_state FROM public.don_hang WHERE id=p_don_hang_id
   AND nhan_vien_hien_tai_id=v_nv AND phuong_tien='XE_MAY'
   AND trang_thai IN ('CHO_LAY_HANG','DA_LAY_HANG','GIAO_CHO_SHIPPER','DANG_GIAO_HANG','GIAO_HANG_THAT_BAI') FOR SHARE;
 IF v_state IS NULL THEN RAISE EXCEPTION 'Đơn không còn thuộc hành trình của bạn'; END IF;
 PERFORM pg_advisory_xact_lock(v_nv);
 SELECT * INTO v_last FROM public.lich_su_di_chuyen_shipper WHERE nhan_vien_id=v_nv AND don_hang_id=p_don_hang_id ORDER BY id DESC LIMIT 1;
 IF v_last.id IS NOT NULL AND v_last.nguon=p_nguon AND v_last.trang_thai_don=v_state
   AND v_last.thoi_gian>clock_timestamp()-interval '5 seconds' THEN RETURN; END IF;
 INSERT INTO public.lich_su_di_chuyen_shipper(nhan_vien_id,don_hang_id,vi_do,kinh_do,do_chinh_xac_met,nguon,trang_thai_don)
 VALUES(v_nv,p_don_hang_id,p_vi_do,p_kinh_do,p_do_chinh_xac_met,p_nguon,v_state);
END; $$;

CREATE OR REPLACE FUNCTION public.admin_tra_cuu_hanh_trinh_shipper(
 p_tu timestamptz,p_den timestamptz,p_tu_khoa text DEFAULT '',p_offset integer DEFAULT 0
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE v_result jsonb;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.nhan_vien WHERE auth_user_id=auth.uid() AND vai_tro='ADMIN'
   AND trang_thai='HOAT_DONG' AND trang_thai_duyet='DA_DUYET') THEN RAISE EXCEPTION 'Chỉ admin được xem hành trình'; END IF;
 IF p_tu IS NULL OR p_den IS NULL OR p_den<=p_tu OR p_den-p_tu>interval '31 days' THEN RAISE EXCEPTION 'Chọn khoảng thời gian tối đa 31 ngày'; END IF;
 WITH journeys AS (
 SELECT h.nhan_vien_id,h.don_hang_id,n.ho_ten,d.ma_van_don,
   min(h.thoi_gian) AS bat_dau,max(h.thoi_gian) AS ket_thuc,count(*) AS so_diem,
   count(*) FILTER(WHERE h.nguon='GPS_THIET_BI') AS so_diem_gps,
   count(*) FILTER(WHERE h.nguon<>'GPS_THIET_BI') AS so_diem_gia_lap
 FROM public.lich_su_di_chuyen_shipper h JOIN public.nhan_vien n ON n.id=h.nhan_vien_id JOIN public.don_hang d ON d.id=h.don_hang_id
 WHERE h.thoi_gian>=p_tu AND h.thoi_gian<p_den
   AND (coalesce(trim(p_tu_khoa),'')='' OR strpos(lower(n.ho_ten||' '||d.ma_van_don),lower(left(trim(p_tu_khoa),120)))>0)
 GROUP BY h.nhan_vien_id,h.don_hang_id,n.ho_ten,d.ma_van_don
 ORDER BY max(h.thoi_gian) DESC,h.nhan_vien_id,h.don_hang_id
 LIMIT 31 OFFSET greatest(0,coalesce(p_offset,0))
 ), numbered AS (SELECT *,row_number() OVER(ORDER BY ket_thuc DESC,nhan_vien_id,don_hang_id) AS rn FROM journeys)
 SELECT jsonb_build_object('items',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY rn) FILTER(WHERE rn<=30),'[]'::jsonb),'has_more',count(*)>30)
 INTO v_result FROM numbered;
 RETURN v_result;
END; $$;

CREATE OR REPLACE FUNCTION public.admin_diem_hanh_trinh_shipper(
 p_nhan_vien_id bigint,p_don_hang_id bigint,p_tu timestamptz,p_den timestamptz,p_sau_id bigint DEFAULT 0
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE v_result jsonb;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.nhan_vien WHERE auth_user_id=auth.uid() AND vai_tro='ADMIN'
   AND trang_thai='HOAT_DONG' AND trang_thai_duyet='DA_DUYET') THEN RAISE EXCEPTION 'Chỉ admin được xem hành trình'; END IF;
 IF p_tu IS NULL OR p_den IS NULL OR p_den<=p_tu OR p_den-p_tu>interval '31 days' THEN RAISE EXCEPTION 'Chọn khoảng thời gian tối đa 31 ngày'; END IF;
 WITH points AS (
 SELECT id,vi_do,kinh_do,do_chinh_xac_met,nguon,trang_thai_don,thoi_gian
 FROM public.lich_su_di_chuyen_shipper WHERE nhan_vien_id=p_nhan_vien_id AND don_hang_id=p_don_hang_id
   AND thoi_gian>=p_tu AND thoi_gian<p_den AND id>coalesce(p_sau_id,0) ORDER BY id LIMIT 501
 ), numbered AS (SELECT *,row_number() OVER(ORDER BY id) AS rn FROM points)
 SELECT jsonb_build_object('items',coalesce(jsonb_agg(to_jsonb(numbered)-'rn' ORDER BY id) FILTER(WHERE rn<=500),'[]'::jsonb),'has_more',count(*)>500)
 INTO v_result FROM numbered;
 RETURN v_result;
END; $$;
REVOKE ALL ON FUNCTION public.ghi_nhan_di_chuyen_shipper(bigint,double precision,double precision,double precision,text) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.admin_tra_cuu_hanh_trinh_shipper(timestamptz,timestamptz,text,integer) FROM PUBLIC,anon;
REVOKE ALL ON FUNCTION public.admin_diem_hanh_trinh_shipper(bigint,bigint,timestamptz,timestamptz,bigint) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.ghi_nhan_di_chuyen_shipper(bigint,double precision,double precision,double precision,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_tra_cuu_hanh_trinh_shipper(timestamptz,timestamptz,text,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_diem_hanh_trinh_shipper(bigint,bigint,timestamptz,timestamptz,bigint) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
