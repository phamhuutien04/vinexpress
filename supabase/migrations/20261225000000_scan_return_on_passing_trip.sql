ALTER TABLE public.chi_tiet_chuyen_xe
  ADD COLUMN la_kien_hoan boolean NOT NULL DEFAULT false;

ALTER FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(bigint, text)
  RENAME TO quet_kien_tu_dong_chieu_giao;
REVOKE ALL ON FUNCTION public.quet_kien_tu_dong_chieu_giao(bigint, text) FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(p_chuyen_xe_id bigint, p_ma text)
RETURNS varchar LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  nv public.nhan_vien%ROWTYPE;
  d public.don_hang%ROWTYPE;
  x public.chuyen_xe%ROWTYPE;
  t public.chi_tiet_chuyen_xe%ROWTYPE;
  di public.chuyen_xe_chang%ROWTYPE;
  den public.chuyen_xe_chang%ROWTYPE;
  kq varchar;
BEGIN
  SELECT n.* INTO nv FROM public.nhan_vien n
    WHERE n.auth_user_id=auth.uid() AND n.vai_tro='NHAN_VIEN_KHO'
      AND n.trang_thai_duyet='DA_DUYET' AND n.trang_thai='HOAT_DONG';
  IF nv.kho_hang_id IS NULL THEN RAISE EXCEPTION 'Nhân viên chưa được gán kho'; END IF;
  SELECT * INTO x FROM public.chuyen_xe WHERE id=p_chuyen_xe_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy chuyến xe'; END IF;
  SELECT * INTO d FROM public.don_hang
    WHERE ma_qr::text=trim(p_ma) OR upper(ma_van_don)=upper(trim(p_ma)) FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy kiện hàng'; END IF;
  SELECT * INTO t FROM public.chi_tiet_chuyen_xe WHERE chuyen_xe_id=x.id AND don_hang_id=d.id;
  IF NOT coalesce(t.la_kien_hoan,false) AND d.trang_thai IS DISTINCT FROM 'GIAO_HANG_THAT_BAI' THEN
    RETURN public.quet_kien_tu_dong_chieu_giao(p_chuyen_xe_id,p_ma);
  END IF;
  IF EXISTS (SELECT 1 FROM public.niem_phong_xe WHERE chuyen_xe_id=x.id AND trang_thai='DA_NIEM_PHONG') THEN
    RAISE EXCEPTION 'Hãy mở niêm phong trước khi quét kiện hoàn';
  END IF;
  IF t.la_kien_hoan THEN
    SELECT * INTO den FROM public.chuyen_xe_chang WHERE id=t.chuyen_xe_chang_id
      AND chuyen_xe_id=x.id AND kho_den_id=nv.kho_hang_id AND trang_thai='DA_DEN';
    IF t.trang_thai IS DISTINCT FROM 'DA_XEP_HANG' OR NOT FOUND THEN
      RAISE EXCEPTION 'Kiện đã dỡ hoặc xe chưa đến đúng kho dỡ kiện hoàn';
    END IF;
    INSERT INTO public.quet_nhap_kho_chang(chuyen_xe_chang_id,don_hang_id,kho_hang_id,nhan_vien_id,quet_luc)
      VALUES(den.id,d.id,nv.kho_hang_id,nv.id,now());
    UPDATE public.chi_tiet_chuyen_xe SET trang_thai='DA_DO_HANG',da_quet_nhap_kho=true,ngay_do_hang=now()
      WHERE chuyen_xe_id=x.id AND don_hang_id=d.id;
    UPDATE public.don_hang SET kho_hien_tai_id=nv.kho_hang_id,nhan_vien_hien_tai_id=nv.id,
      trang_thai='GIAO_HANG_THAT_BAI',ngay_cap_nhat=now() WHERE id=d.id;
    kq := 'DA_NHAP_KHO';
  ELSE
    IF d.kho_hien_tai_id IS DISTINCT FROM nv.kho_hang_id OR NOT EXISTS (
      SELECT 1 FROM public.nhat_ky_don_hang j WHERE j.don_hang_id=d.id AND j.kho_id=nv.kho_hang_id
        AND j.hanh_dong IN ('Nhân viên kho đã nhận kiện giao thất bại','Nhân viên kho đã dỡ kiện hoàn')
        AND j.thoi_gian >= (SELECT max(f.thoi_gian) FROM public.nhat_ky_don_hang f
          WHERE f.don_hang_id=d.id AND f.trang_thai_moi='GIAO_HANG_THAT_BAI'
            AND f.nhan_vien_id=d.nhan_vien_giao_hang_id AND nullif(trim(f.minh_chung),'') IS NOT NULL)
    ) THEN RAISE EXCEPTION 'Kho phải xác nhận nhận kiện hoàn trước khi xếp xe'; END IF;
    IF d.kho_gui_id IS NULL OR d.kho_gui_id=nv.kho_hang_id THEN
      RAISE EXCEPTION 'Không có chặng hoàn tiếp theo về kho gửi';
    END IF;
    IF EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe WHERE don_hang_id=d.id AND trang_thai='DA_XEP_HANG') THEN
      RAISE EXCEPTION 'Kiện đang ở trên xe';
    END IF;
    SELECT c.* INTO di FROM public.chuyen_xe_chang c WHERE c.chuyen_xe_id=x.id
      AND c.kho_di_id=nv.kho_hang_id AND c.trang_thai='CHO_KHOI_HANH'
      AND NOT EXISTS (SELECT 1 FROM public.chuyen_xe_chang p WHERE p.chuyen_xe_id=x.id
        AND p.thu_tu_chuyen<c.thu_tu_chuyen AND p.trang_thai IS DISTINCT FROM 'DA_DEN')
      ORDER BY c.thu_tu_chuyen LIMIT 1;
    IF NOT FOUND OR x.trang_thai NOT IN ('CHO_KHOI_HANH','DANG_XEP_HANG','DA_DEN') THEN
      RAISE EXCEPTION 'Xe chưa sẵn sàng nhận hàng ở kho này';
    END IF;
    IF EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe h JOIN public.chuyen_xe_chang c
      ON c.id=h.chuyen_xe_chang_id WHERE h.chuyen_xe_id=x.id AND c.kho_den_id=nv.kho_hang_id
        AND c.thu_tu_chuyen<di.thu_tu_chuyen AND h.trang_thai='DA_XEP_HANG') THEN
      RAISE EXCEPTION 'Hãy dỡ đủ kiện đến kho trước khi xếp thêm';
    END IF;
    SELECT c.* INTO den FROM public.chuyen_xe_chang c WHERE c.chuyen_xe_id=x.id
      AND c.thu_tu_chuyen>=di.thu_tu_chuyen AND c.trang_thai='CHO_KHOI_HANH'
      AND c.kho_den_id<>nv.kho_hang_id AND c.kho_den_id IN (d.kho_gui_id,d.kho_trung_tam_gui_id)
      ORDER BY (c.kho_den_id=d.kho_gui_id) DESC,c.thu_tu_chuyen LIMIT 1;
    IF NOT FOUND THEN RAISE EXCEPTION 'Tuyến xe không qua kho gửi hoặc kho trung tâm phía gửi'; END IF;
    INSERT INTO public.chi_tiet_chuyen_xe(chuyen_xe_id,don_hang_id,chuyen_xe_chang_id,trang_thai,da_quet_nhap_kho,la_kien_hoan)
      VALUES(x.id,d.id,den.id,'DA_XEP_HANG',false,true)
      ON CONFLICT(chuyen_xe_id,don_hang_id) DO UPDATE SET chuyen_xe_chang_id=excluded.chuyen_xe_chang_id,
        trang_thai='DA_XEP_HANG',da_quet_nhap_kho=false,la_kien_hoan=true,ngay_xep_hang=now(),ngay_do_hang=null;
    UPDATE public.chuyen_xe SET trang_thai='DANG_XEP_HANG',ngay_cap_nhat=now() WHERE id=x.id;
    kq := 'DA_XEP_HANG';
  END IF;
  INSERT INTO public.nhat_ky_don_hang(nhan_vien_id,don_hang_id,khach_hang_id,hanh_dong,
    trang_thai_cu,trang_thai_moi,kho_id,ghi_chu)
    VALUES(nv.id,d.id,d.khach_hang_id,CASE WHEN kq='DA_XEP_HANG' THEN 'Nhân viên kho đã xếp kiện hoàn'
      ELSE 'Nhân viên kho đã dỡ kiện hoàn' END,d.trang_thai,'GIAO_HANG_THAT_BAI',nv.kho_hang_id,
      format('Chuyến %s · Kho dỡ kiện hoàn: %s',x.ma_chuyen,den.kho_den_id));
  RETURN kq;
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(bigint,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_kho_quet_kien_tu_dong(bigint,text) TO authenticated;
NOTIFY pgrst, 'reload schema';
