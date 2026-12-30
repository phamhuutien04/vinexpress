-- Scoped, read-only pickup/delivery performance. Does not rewrite order history.
BEGIN;
CREATE INDEX IF NOT EXISTS idx_staff_performance_warehouse_time
 ON public.nhat_ky_don_hang(kho_id,thoi_gian,nhan_vien_id,don_hang_id);
CREATE OR REPLACE FUNCTION public.quan_ly_kho_hieu_suat_giao_nhan(
 p_kho_id bigint,p_tu timestamptz,p_den timestamptz,p_vai_tro text DEFAULT NULL,
 p_tu_khoa text DEFAULT '',p_nhan_vien_id bigint DEFAULT NULL,p_loai text DEFAULT NULL,p_offset integer DEFAULT 0
) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=public AS $$
DECLARE v_result jsonb;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.nhan_vien WHERE auth_user_id=auth.uid() AND vai_tro='QUAN_LY_KHO'
   AND trang_thai='HOAT_DONG' AND trang_thai_duyet='DA_DUYET') THEN RAISE EXCEPTION 'Chỉ quản lý kho được xem thống kê này'; END IF;
 IF p_kho_id IS NULL OR NOT coalesce(public.quan_ly_kho_duoc_quan_ly(p_kho_id),false) THEN RAISE EXCEPTION 'Kho không thuộc phạm vi quản lý'; END IF;
 IF p_tu IS NULL OR p_den IS NULL OR p_den<=p_tu OR p_den-p_tu>interval '366 days' THEN RAISE EXCEPTION 'Khoảng thời gian không hợp lệ'; END IF;
 IF p_vai_tro IS NOT NULL AND p_vai_tro NOT IN ('NHAN_VIEN_LAY_HANG','NHAN_VIEN_GIAO_HANG') THEN RAISE EXCEPTION 'Vai trò không hợp lệ'; END IF;
 IF p_loai IS NOT NULL AND p_loai NOT IN ('DA_LAY','DA_GIAO','THAT_BAI','DA_HOAN') THEN RAISE EXCEPTION 'Nhóm kết quả không hợp lệ'; END IF;
 WITH ordinary_events AS (
  SELECT j.nhan_vien_id,j.don_hang_id,d.ma_van_don,j.thoi_gian,j.id AS tie_id,
   CASE WHEN n.vai_tro='NHAN_VIEN_LAY_HANG' THEN 'DA_LAY'
     WHEN j.trang_thai_moi IN ('DA_GIAO_HANG','DA_GIAO','GIAO_HANG_THANH_CONG') THEN 'DA_GIAO' ELSE 'THAT_BAI' END AS loai
  FROM public.nhat_ky_don_hang j JOIN public.nhan_vien n ON n.id=j.nhan_vien_id JOIN public.don_hang d ON d.id=j.don_hang_id
  WHERE j.kho_id=p_kho_id AND j.thoi_gian>=p_tu AND j.thoi_gian<p_den AND (
   (n.vai_tro='NHAN_VIEN_LAY_HANG' AND j.trang_thai_moi='DA_LAY_HANG') OR
   (n.vai_tro='NHAN_VIEN_GIAO_HANG' AND j.trang_thai_moi IN ('DA_GIAO_HANG','DA_GIAO','GIAO_HANG_THANH_CONG')) OR
   (n.vai_tro='NHAN_VIEN_GIAO_HANG' AND j.trang_thai_moi IN ('GIAO_HANG_THAT_BAI','GIAO_THAT_BAI')
    AND j.hanh_dong IN ('Nhân viên giao hàng báo không liên lạc được','Nhân viên giao hàng báo giao thất bại'))
  )
 ), return_events AS (
  -- Completed return belongs to the employee who actually returned it,
  -- never to the original delivery employee or merely to someone who scanned it.
  SELECT g.nhan_vien_id,g.don_hang_id,d.ma_van_don,g.tra_luc AS thoi_gian,0::bigint AS tie_id,'DA_HOAN'::text AS loai
  FROM public.giao_hoan_nguoi_gui g JOIN public.nhan_vien n ON n.id=g.nhan_vien_id AND n.vai_tro='NHAN_VIEN_GIAO_HANG'
   JOIN public.don_hang d ON d.id=g.don_hang_id
   JOIN LATERAL (
    SELECT j.kho_id FROM public.nhat_ky_don_hang j WHERE j.don_hang_id=g.don_hang_id AND j.nhan_vien_id=g.nhan_vien_id
      AND j.hanh_dong IN ('Đã trả kiện cho người gửi','Nhân viên đã nhận kiện để trả người gửi') AND j.kho_id IS NOT NULL
    ORDER BY (j.hanh_dong='Đã trả kiện cho người gửi') DESC,j.thoi_gian DESC,j.id DESC LIMIT 1
   ) origin ON origin.kho_id=p_kho_id
  WHERE g.tra_luc>=p_tu AND g.tra_luc<p_den
 ), all_events AS (SELECT * FROM ordinary_events UNION ALL SELECT * FROM return_events),
 events AS (
  SELECT DISTINCT ON (nhan_vien_id,don_hang_id,loai) nhan_vien_id,don_hang_id,ma_van_don,loai,thoi_gian
  FROM all_events ORDER BY nhan_vien_id,don_hang_id,loai,thoi_gian DESC,tie_id DESC
 ), employees AS (
  SELECT n.id,n.ho_ten,n.so_dien_thoai,n.vai_tro,n.trang_thai,(n.kho_hang_id IS DISTINCT FROM p_kho_id) AS da_chuyen_kho
  FROM public.nhan_vien n WHERE n.vai_tro IN ('NHAN_VIEN_LAY_HANG','NHAN_VIEN_GIAO_HANG')
   AND (n.kho_hang_id=p_kho_id OR EXISTS(SELECT 1 FROM events e WHERE e.nhan_vien_id=n.id))
   AND (p_vai_tro IS NULL OR n.vai_tro=p_vai_tro) AND (p_nhan_vien_id IS NULL OR n.id=p_nhan_vien_id)
   AND (coalesce(trim(p_tu_khoa),'')='' OR strpos(lower(n.ho_ten||' '||coalesce(n.so_dien_thoai,'')),lower(left(trim(p_tu_khoa),120)))>0)
 ), stats AS (
  SELECT n.id AS nhan_vien_id,n.ho_ten,n.so_dien_thoai,n.vai_tro,n.trang_thai,n.da_chuyen_kho,
   count(e.don_hang_id) FILTER(WHERE e.loai='DA_LAY') AS da_lay,
   count(e.don_hang_id) FILTER(WHERE e.loai='DA_GIAO') AS da_giao,
   count(e.don_hang_id) FILTER(WHERE e.loai='THAT_BAI') AS giao_that_bai,
   count(e.don_hang_id) FILTER(WHERE e.loai='DA_HOAN') AS da_hoan
  FROM employees n LEFT JOIN events e ON e.nhan_vien_id=n.id
  GROUP BY n.id,n.ho_ten,n.so_dien_thoai,n.vai_tro,n.trang_thai,n.da_chuyen_kho
 ), rows AS (
  SELECT s.nhan_vien_id AS key_id,to_jsonb(s) AS item,(s.da_lay+s.da_giao+s.da_hoan) AS score,NULL::timestamptz AS sort_time
  FROM stats s WHERE p_nhan_vien_id IS NULL
  UNION ALL
  SELECT e.don_hang_id,to_jsonb(e),0,e.thoi_gian FROM events e JOIN employees n ON n.id=e.nhan_vien_id
   WHERE p_nhan_vien_id IS NOT NULL AND (p_loai IS NULL OR p_loai=e.loai)
 ), page AS (
  SELECT *,row_number() OVER(ORDER BY score DESC,sort_time DESC NULLS LAST,key_id,item->>'loai') AS rn
   FROM rows ORDER BY score DESC,sort_time DESC NULLS LAST,key_id,item->>'loai' LIMIT 51 OFFSET greatest(0,coalesce(p_offset,0))
 ), numbered AS (SELECT item,row_number() OVER(ORDER BY rn) AS page_row FROM page)
 SELECT jsonb_build_object('summary',(SELECT jsonb_build_object('so_nhan_vien',count(*),'da_lay',coalesce(sum(da_lay),0),
   'da_giao',coalesce(sum(da_giao),0),'giao_that_bai',coalesce(sum(giao_that_bai),0),'da_hoan',coalesce(sum(da_hoan),0)) FROM stats),
   'items',coalesce(jsonb_agg(item ORDER BY page_row) FILTER(WHERE page_row<=50),'[]'::jsonb),'has_more',count(*)>50)
 INTO v_result FROM numbered;
 RETURN v_result;
END; $$;
REVOKE ALL ON FUNCTION public.quan_ly_kho_hieu_suat_giao_nhan(bigint,timestamptz,timestamptz,text,text,bigint,text,integer) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.quan_ly_kho_hieu_suat_giao_nhan(bigint,timestamptz,timestamptz,text,text,bigint,text,integer) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
