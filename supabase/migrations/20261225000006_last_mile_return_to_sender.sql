CREATE TABLE public.giao_hoan_nguoi_gui (
  don_hang_id bigint PRIMARY KEY REFERENCES public.don_hang(id),
  nhan_vien_id bigint NOT NULL REFERENCES public.nhan_vien(id),
  nhan_luc timestamptz NOT NULL DEFAULT now(),
  tra_luc timestamptz
);
ALTER TABLE public.giao_hoan_nguoi_gui ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.giao_hoan_nguoi_gui FROM PUBLIC, anon, authenticated;

CREATE FUNCTION public.chan_xep_xe_kien_dang_tra_nguoi_gui()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  PERFORM 1 FROM public.don_hang WHERE id=NEW.don_hang_id FOR UPDATE;
  IF EXISTS (SELECT 1 FROM public.giao_hoan_nguoi_gui WHERE don_hang_id=NEW.don_hang_id) THEN
    RAISE EXCEPTION 'Kiện đã được nhận để trả người gửi, không thể xếp lên xe';
  END IF;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.chan_xep_xe_kien_dang_tra_nguoi_gui() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER chan_xep_xe_kien_dang_tra_nguoi_gui
BEFORE INSERT OR UPDATE OF trang_thai ON public.chi_tiet_chuyen_xe
FOR EACH ROW WHEN (NEW.trang_thai = 'DA_XEP_HANG')
EXECUTE FUNCTION public.chan_xep_xe_kien_dang_tra_nguoi_gui();

CREATE FUNCTION public.nhan_vien_giao_hoan_nguoi_gui(
  p_ma text, p_minh_chung text DEFAULT NULL,
  p_vi_do double precision DEFAULT NULL, p_kinh_do double precision DEFAULT NULL
) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  n public.nhan_vien%ROWTYPE;
  d public.don_hang%ROWTYPE;
  g public.giao_hoan_nguoi_gui%ROWTYPE;
  v_met double precision;
BEGIN
  SELECT * INTO n FROM public.nhan_vien WHERE auth_user_id=auth.uid()
    AND vai_tro='NHAN_VIEN_GIAO_HANG' AND trang_thai_duyet='DA_DUYET' AND trang_thai='HOAT_DONG';
  IF n.kho_hang_id IS NULL THEN RAISE EXCEPTION 'Nhân viên chưa được gán kho'; END IF;
  SELECT * INTO d FROM public.don_hang
    WHERE ma_qr::text=btrim(p_ma) OR upper(ma_van_don)=upper(btrim(p_ma)) FOR UPDATE;
  IF NOT FOUND OR d.trang_thai NOT IN ('GIAO_HANG_THAT_BAI','HOAN_HANG') THEN RETURN NULL; END IF;
  IF n.kho_hang_id IS DISTINCT FROM d.kho_hien_tai_id
    OR (n.kho_hang_id IS DISTINCT FROM d.kho_gui_id
      AND n.kho_hang_id IS DISTINCT FROM d.kho_trung_tam_gui_id)
    OR n.khu_vuc_id IS NULL OR n.khu_vuc_id IS DISTINCT FROM d.khu_vuc_lay_hang_id THEN
    RAISE EXCEPTION 'Kiện hoàn chưa ở kho hoặc khu vực người gửi mà bạn phụ trách';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.nhat_ky_don_hang j WHERE j.don_hang_id=d.id
    AND j.kho_id=n.kho_hang_id
    AND j.hanh_dong IN ('Nhân viên kho đã dỡ kiện hoàn','Nhân viên kho đã nhận kiện giao thất bại'))
    OR EXISTS (SELECT 1 FROM public.chi_tiet_chuyen_xe t WHERE t.don_hang_id=d.id
      AND t.trang_thai IN ('DA_XEP_HANG','DANG_VAN_CHUYEN')) THEN
    RAISE EXCEPTION 'Kho chưa nhận hoặc chưa dỡ kiện hoàn khỏi xe';
  END IF;
  SELECT * INTO g FROM public.giao_hoan_nguoi_gui WHERE don_hang_id=d.id;
  IF g.tra_luc IS NOT NULL OR d.trang_thai='HOAN_HANG' THEN
    RAISE EXCEPTION 'Kiện đã trả cho người gửi';
  END IF;
  IF g.nhan_vien_id IS NOT NULL AND g.nhan_vien_id<>n.id THEN
    RAISE EXCEPTION 'Kiện hoàn đã được nhân viên khác nhận';
  END IF;
  IF d.nguoi_gui_vi_do IS NULL OR d.nguoi_gui_kinh_do IS NULL THEN
    RAISE EXCEPTION 'Đơn chưa có tọa độ người gửi';
  END IF;
  IF p_minh_chung IS NULL THEN
    IF g.nhan_vien_id IS NULL THEN
      INSERT INTO public.giao_hoan_nguoi_gui(don_hang_id,nhan_vien_id) VALUES(d.id,n.id);
      INSERT INTO public.nhat_ky_don_hang(nhan_vien_id,don_hang_id,khach_hang_id,hanh_dong,trang_thai_cu,trang_thai_moi,kho_id)
      VALUES(n.id,d.id,d.khach_hang_id,'Nhân viên đã nhận kiện để trả người gửi',d.trang_thai,d.trang_thai,n.kho_hang_id);
    END IF;
  ELSE
    IF g.nhan_vien_id IS NULL OR btrim(p_minh_chung) NOT LIKE 'https://%'
      OR p_vi_do IS NULL OR p_vi_do NOT BETWEEN -90 AND 90
      OR p_kinh_do IS NULL OR p_kinh_do NOT BETWEEN -180 AND 180 THEN
      RAISE EXCEPTION 'Cần nhận kiện và cung cấp ảnh, vị trí trả hàng hợp lệ';
    END IF;
    v_met := 6371000 * 2 * asin(least(1, sqrt(
      power(sin(radians(d.nguoi_gui_vi_do-p_vi_do)/2),2)
      + cos(radians(p_vi_do))*cos(radians(d.nguoi_gui_vi_do))
      * power(sin(radians(d.nguoi_gui_kinh_do-p_kinh_do)/2),2))));
    IF v_met>500 THEN RAISE EXCEPTION 'Bạn cần đến trong phạm vi 500 m của người gửi'; END IF;
    UPDATE public.giao_hoan_nguoi_gui SET tra_luc=now() WHERE don_hang_id=d.id;
    UPDATE public.don_hang SET trang_thai='HOAN_HANG',nhan_vien_hien_tai_id=n.id,
      ngay_cap_nhat=now() WHERE id=d.id;
    INSERT INTO public.nhat_ky_don_hang(nhan_vien_id,don_hang_id,khach_hang_id,hanh_dong,
      trang_thai_cu,trang_thai_moi,kho_id,minh_chung,vi_do,kinh_do)
    VALUES(n.id,d.id,d.khach_hang_id,'Đã trả kiện cho người gửi',d.trang_thai,'HOAN_HANG',
      n.kho_hang_id,btrim(p_minh_chung),p_vi_do,p_kinh_do);
  END IF;
  RETURN jsonb_build_object('id',d.id,'ma_van_don',d.ma_van_don,'dia_chi',d.nguoi_gui_dia_chi,
    'vi_do',d.nguoi_gui_vi_do,'kinh_do',d.nguoi_gui_kinh_do);
END;
$$;
REVOKE ALL ON FUNCTION public.nhan_vien_giao_hoan_nguoi_gui(text,text,double precision,double precision) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.nhan_vien_giao_hoan_nguoi_gui(text,text,double precision,double precision) TO authenticated;
NOTIFY pgrst,'reload schema';
