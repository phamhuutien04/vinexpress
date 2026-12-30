-- Read-only performance lookup. Never infer successful delivery from salary.
BEGIN;
CREATE INDEX IF NOT EXISTS idx_shipper_outcome_actor_time
 ON public.nhat_ky_don_hang(nhan_vien_id,thoi_gian,don_hang_id)
 WHERE trang_thai_moi IN ('DA_GIAO_HANG','DA_GIAO','GIAO_HANG_THANH_CONG','HOAN_HANG','DA_HOAN_HANG');

CREATE OR REPLACE FUNCTION public.admin_hieu_suat_shipper_chang_ngan(
 p_tu timestamptz DEFAULT NULL,p_den timestamptz DEFAULT NULL,p_tu_khoa text DEFAULT '',
 p_nhan_vien_id bigint DEFAULT NULL,p_loai text DEFAULT NULL,p_offset integer DEFAULT 0
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE v_result jsonb;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.nhan_vien WHERE auth_user_id=auth.uid() AND vai_tro='ADMIN'
   AND trang_thai='HOAT_DONG' AND trang_thai_duyet='DA_DUYET') THEN RAISE EXCEPTION 'Chỉ admin được xem hiệu suất shipper'; END IF;
 IF p_tu IS NOT NULL AND p_den IS NOT NULL AND (p_den<=p_tu OR p_den-p_tu>interval '366 days')
   THEN RAISE EXCEPTION 'Chọn khoảng ngày hợp lệ, tối đa 366 ngày hoặc chọn toàn bộ'; END IF;
 IF p_loai IS NOT NULL AND p_loai NOT IN ('DA_GIAO','DA_HOAN','DANG_HOAN','DANG_XU_LY') THEN RAISE EXCEPTION 'Loại kết quả không hợp lệ'; END IF;
 IF p_nhan_vien_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.nhan_vien WHERE id=p_nhan_vien_id AND vai_tro='SHIPPER')
   THEN RAISE EXCEPTION 'Không tìm thấy shipper chặng ngắn'; END IF;
 WITH employees AS (
  SELECT n.id,n.ho_ten,n.so_dien_thoai,n.trang_thai FROM public.nhan_vien n WHERE n.vai_tro='SHIPPER'
   AND (p_nhan_vien_id IS NULL OR n.id=p_nhan_vien_id)
   AND (coalesce(trim(p_tu_khoa),'')='' OR strpos(lower(n.ho_ten),lower(left(trim(p_tu_khoa),120)))>0)
 ), terminal_ranked AS (
  -- One latest terminal result per order in the requested period.
  -- The historical actor remains correct after assignment is cleared/replaced.
  SELECT DISTINCT ON (nk.don_hang_id)
   nk.nhan_vien_id,nk.don_hang_id,d.ma_van_don,
   CASE WHEN nk.trang_thai_moi IN ('HOAN_HANG','DA_HOAN_HANG') THEN 'DA_HOAN' ELSE 'DA_GIAO' END AS loai,
   nk.thoi_gian
  FROM public.nhat_ky_don_hang nk JOIN public.nhan_vien actor ON actor.id=nk.nhan_vien_id AND actor.vai_tro='SHIPPER'
   JOIN public.don_hang d ON d.id=nk.don_hang_id
  WHERE d.phuong_tien='XE_MAY'
   AND nk.trang_thai_moi IN ('DA_GIAO_HANG','DA_GIAO','GIAO_HANG_THANH_CONG','HOAN_HANG','DA_HOAN_HANG')
   AND (p_tu IS NULL OR nk.thoi_gian>=p_tu) AND (p_den IS NULL OR nk.thoi_gian<p_den)
  ORDER BY nk.don_hang_id,nk.thoi_gian DESC,nk.id DESC
 ), terminal AS (
  SELECT r.* FROM terminal_ranked r JOIN employees e ON e.id=r.nhan_vien_id
 ), current_work AS (
  SELECT d.nhan_vien_hien_tai_id AS nhan_vien_id,d.id AS don_hang_id,d.ma_van_don,
   CASE WHEN d.trang_thai IN ('GIAO_HANG_THAT_BAI','GIAO_THAT_BAI','DANG_HOAN_HANG') THEN 'DANG_HOAN' ELSE 'DANG_XU_LY' END AS loai,
   d.ngay_cap_nhat AS thoi_gian
  FROM public.don_hang d JOIN employees e ON e.id=d.nhan_vien_hien_tai_id
  WHERE d.phuong_tien='XE_MAY' AND d.trang_thai IN ('CHO_LAY_HANG','DA_LAY_HANG','GIAO_CHO_SHIPPER','DANG_GIAO_HANG','DANG_GIAO','GIAO_HANG_THAT_BAI','GIAO_THAT_BAI','DANG_HOAN_HANG')
   AND NOT EXISTS(SELECT 1 FROM terminal t WHERE t.nhan_vien_id=d.nhan_vien_hien_tai_id AND t.don_hang_id=d.id)
 ), classified AS (SELECT * FROM terminal UNION ALL SELECT * FROM current_work),
 stats AS (
  SELECT e.id AS nhan_vien_id,e.ho_ten,e.so_dien_thoai,e.trang_thai,
   count(c.don_hang_id) FILTER(WHERE c.loai='DA_GIAO') AS da_giao,
   count(c.don_hang_id) FILTER(WHERE c.loai='DA_HOAN') AS da_hoan,
   count(c.don_hang_id) FILTER(WHERE c.loai='DANG_HOAN') AS dang_hoan,
   count(c.don_hang_id) FILTER(WHERE c.loai='DANG_XU_LY') AS dang_xu_ly
  FROM employees e LEFT JOIN classified c ON c.nhan_vien_id=e.id GROUP BY e.id,e.ho_ten,e.so_dien_thoai,e.trang_thai
 ), view_rows AS (
  SELECT s.nhan_vien_id AS key_id,to_jsonb(s) AS item,s.da_giao AS score,NULL::timestamptz AS sort_time
   FROM stats s WHERE p_nhan_vien_id IS NULL
  UNION ALL
  SELECT c.don_hang_id,to_jsonb(c),0,c.thoi_gian FROM classified c WHERE p_nhan_vien_id IS NOT NULL AND (p_loai IS NULL OR c.loai=p_loai)
 ), page AS (SELECT *,row_number() OVER(ORDER BY score DESC,sort_time DESC NULLS LAST,key_id) AS rn FROM view_rows
    ORDER BY score DESC,sort_time DESC NULLS LAST,key_id LIMIT 51 OFFSET greatest(0,coalesce(p_offset,0))),
 numbered AS (SELECT item,row_number() OVER(ORDER BY rn) AS page_row FROM page)
 SELECT jsonb_build_object(
  'summary',(SELECT jsonb_build_object('so_shipper',count(*),'da_giao',coalesce(sum(da_giao),0),'da_hoan',coalesce(sum(da_hoan),0),
     'dang_hoan',coalesce(sum(dang_hoan),0),'dang_xu_ly',coalesce(sum(dang_xu_ly),0)) FROM stats),
  'items',coalesce(jsonb_agg(item ORDER BY page_row) FILTER(WHERE page_row<=50),'[]'::jsonb),
  'has_more',count(*)>50) INTO v_result FROM numbered;
 RETURN v_result;
END; $$;
REVOKE ALL ON FUNCTION public.admin_hieu_suat_shipper_chang_ngan(timestamptz,timestamptz,text,bigint,text,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.admin_hieu_suat_shipper_chang_ngan(timestamptz,timestamptz,text,bigint,text,integer) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
