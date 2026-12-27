-- Revoke points without deleting the original violation or its evidence.
BEGIN;
ALTER TABLE public.vi_pham
  ADD COLUMN IF NOT EXISTS da_go boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS nguoi_go_id bigint REFERENCES public.nhan_vien(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS nguoi_go_ten text,
  ADD COLUMN IF NOT EXISTS ngay_go timestamptz,
  ADD COLUMN IF NOT EXISTS ly_do_go text;
DO $constraint$
BEGIN
IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.vi_pham'::regclass
  AND conname='vi_pham_revocation_audit_check') THEN
ALTER TABLE public.vi_pham ADD CONSTRAINT vi_pham_revocation_audit_check CHECK (
  (NOT da_go AND nguoi_go_id IS NULL AND nguoi_go_ten IS NULL AND ngay_go IS NULL AND ly_do_go IS NULL)
  OR (da_go AND so_diem > 0 AND ngay_go IS NOT NULL AND nguoi_go_ten IS NOT NULL AND ly_do_go IS NOT NULL
      AND length(btrim(nguoi_go_ten)) > 0 AND length(btrim(ly_do_go)) BETWEEN 1 AND 1000)
);
END IF;
END;
$constraint$;
REVOKE INSERT, UPDATE, DELETE ON public.vi_pham FROM anon, authenticated;

CREATE OR REPLACE FUNCTION public.dong_bo_diem_vi_pham()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_nv_id bigint; v_tong integer;
BEGIN
  v_nv_id := CASE WHEN TG_OP='DELETE' THEN OLD.nhan_vien_id ELSE NEW.nhan_vien_id END;
  -- Serialize changes for this employee before recomputing the stored total.
  PERFORM 1 FROM public.nhan_vien WHERE id=v_nv_id FOR NO KEY UPDATE;
  -- Do not downgrade the no-negative-credit rule if migration 26 is installed.
  IF to_regprocedure('public.tinh_diem_vi_pham_hien_tai(bigint)') IS NOT NULL THEN
    v_tong := public.tinh_diem_vi_pham_hien_tai(v_nv_id);
  ELSE
    SELECT greatest(0,coalesce(sum(so_diem),0))::integer INTO v_tong
    FROM public.vi_pham WHERE nhan_vien_id=v_nv_id AND NOT da_go;
  END IF;
  UPDATE public.nhan_vien SET diem_vi_pham=v_tong,
    trang_thai=CASE WHEN v_tong>=10 AND vai_tro='SHIPPER' AND trang_thai='HOAT_DONG'
      THEN 'TAM_KHOA' ELSE trang_thai END,
    san_sang_nhan_don=CASE WHEN v_tong>=10 AND vai_tro='SHIPPER' THEN false ELSE san_sang_nhan_don END,
    ngay_cap_nhat=now() WHERE id=v_nv_id;
  RETURN coalesce(NEW,OLD);
END;
$$;
DROP TRIGGER IF EXISTS trg_dong_bo_diem_vi_pham ON public.vi_pham;
CREATE TRIGGER trg_dong_bo_diem_vi_pham AFTER INSERT OR UPDATE OR DELETE ON public.vi_pham
FOR EACH ROW EXECUTE FUNCTION public.dong_bo_diem_vi_pham();
REVOKE ALL ON FUNCTION public.dong_bo_diem_vi_pham() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.admin_go_diem_vi_pham(p_vi_pham_id bigint,p_ly_do text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_admin public.nhan_vien%ROWTYPE; v_item public.vi_pham%ROWTYPE; v_nv_id bigint;
BEGIN
  IF NOT public.la_admin() THEN RAISE EXCEPTION 'Chỉ ADMIN mới có quyền gỡ điểm vi phạm'; END IF;
  SELECT * INTO v_admin FROM public.nhan_vien WHERE auth_user_id=auth.uid() AND vai_tro='ADMIN'
    AND trang_thai='HOAT_DONG' AND trang_thai_duyet='DA_DUYET';
  IF v_admin.id IS NULL THEN RAISE EXCEPTION 'Không xác định được quản trị viên đang hoạt động'; END IF;
  IF p_ly_do IS NULL OR length(btrim(p_ly_do)) NOT BETWEEN 1 AND 1000 THEN
    RAISE EXCEPTION 'Vui lòng nhập lý do gỡ điểm, tối đa 1000 ký tự';
  END IF;
  SELECT nhan_vien_id INTO v_nv_id FROM public.vi_pham WHERE id=p_vi_pham_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy bản ghi vi phạm'; END IF;
  -- Take locks in the same employee-first order as the points synchronization.
  PERFORM 1 FROM public.nhan_vien WHERE id=v_nv_id FOR NO KEY UPDATE;
  SELECT * INTO v_item FROM public.vi_pham WHERE id=p_vi_pham_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy bản ghi vi phạm'; END IF;
  IF v_item.da_go THEN RAISE EXCEPTION 'Điểm vi phạm này đã được gỡ trước đó'; END IF;
  IF v_item.so_diem<=0 THEN RAISE EXCEPTION 'Không thể gỡ bản ghi điểm thưởng'; END IF;
  UPDATE public.vi_pham SET da_go=true, nguoi_go_id=v_admin.id,
    nguoi_go_ten=coalesce(nullif(btrim(v_admin.ho_ten),''),'Quản trị viên'),
    ngay_go=now(), ly_do_go=btrim(p_ly_do) WHERE id=p_vi_pham_id;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_go_diem_vi_pham(bigint,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_go_diem_vi_pham(bigint,text) TO authenticated;

-- Older builds must not keep performing hard deletes or revoke without a reason.
CREATE OR REPLACE FUNCTION public.admin_xoa_vi_pham(p_vi_pham_id bigint)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
  IF NOT public.la_admin() THEN RAISE EXCEPTION 'Chỉ ADMIN mới có quyền gỡ điểm vi phạm'; END IF;
  RAISE EXCEPTION 'Vui lòng cập nhật ứng dụng và nhập lý do gỡ điểm. Lịch sử vi phạm không bị xóa.';
END;
$$;
REVOKE ALL ON FUNCTION public.admin_xoa_vi_pham(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_xoa_vi_pham(bigint) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_danh_sach_vi_pham_v2(p_nhan_vien_id bigint DEFAULT NULL)
RETURNS SETOF jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
  IF NOT public.la_admin() THEN RAISE EXCEPTION 'Chỉ ADMIN mới có quyền xem điểm vi phạm'; END IF;
  RETURN QUERY SELECT to_jsonb(vp) || jsonb_build_object(
    'ten_nhan_vien',nv.ho_ten,'vai_tro',nv.vai_tro,'diem_hien_tai',nv.diem_vi_pham,
    'ma_van_don',dh.ma_van_don,'nguoi_ghi_nhan',coalesce(ad.ho_ten,'Hệ thống tự động'),
    'nguoi_go',vp.nguoi_go_ten)
  FROM public.vi_pham vp JOIN public.nhan_vien nv ON nv.id=vp.nhan_vien_id
  LEFT JOIN public.don_hang dh ON dh.id=vp.don_hang_id
  LEFT JOIN public.nhan_vien ad ON ad.id=vp.nguoi_ghi_nhan_id
  WHERE p_nhan_vien_id IS NULL OR vp.nhan_vien_id=p_nhan_vien_id
  ORDER BY vp.ngay_tao DESC,vp.id DESC LIMIT 200;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_danh_sach_vi_pham_v2(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_danh_sach_vi_pham_v2(bigint) TO authenticated;

CREATE OR REPLACE FUNCTION public.lich_su_vi_pham_cua_toi()
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_nv record; v_items jsonb;
BEGIN
  SELECT id,diem_vi_pham,trang_thai INTO v_nv FROM public.nhan_vien WHERE auth_user_id=auth.uid() LIMIT 1;
  IF NOT FOUND THEN RAISE EXCEPTION 'Không tìm thấy tài khoản nhân viên'; END IF;
  SELECT coalesce(jsonb_agg(to_jsonb(t) ORDER BY t.ngay_tao DESC,t.id DESC),'[]'::jsonb) INTO v_items
  FROM (SELECT vp.id,vp.loai_vi_pham,vp.so_diem,vp.ly_do,vp.don_hang_id,dh.ma_van_don,vp.ngay_tao,
    vp.da_go,vp.ngay_go,vp.ly_do_go,vp.nguoi_go_ten AS nguoi_go
    FROM public.vi_pham vp LEFT JOIN public.don_hang dh ON dh.id=vp.don_hang_id
    WHERE vp.nhan_vien_id=v_nv.id ORDER BY vp.ngay_tao DESC,vp.id DESC LIMIT 100) t;
  RETURN jsonb_build_object('diem_vi_pham',v_nv.diem_vi_pham,'nguong_khoa',10,
    'trang_thai',v_nv.trang_thai,'danh_sach',v_items);
END;
$$;
REVOKE ALL ON FUNCTION public.lich_su_vi_pham_cua_toi() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.lich_su_vi_pham_cua_toi() TO authenticated;

-- Keep the old list's return type compatible; old builds only see active rows.
DO $patch$
DECLARE v_sql text; v_old text := 'WHERE (p_nhan_vien_id IS NULL OR vp.nhan_vien_id = p_nhan_vien_id)';
BEGIN
  SELECT pg_get_functiondef('public.admin_danh_sach_vi_pham(bigint)'::regprocedure) INTO v_sql;
  IF position(v_old IN v_sql)=0 THEN RAISE EXCEPTION 'Không tìm thấy điều kiện danh sách vi phạm cũ; dừng cập nhật để kiểm tra'; END IF;
  IF position(v_old || ' AND NOT vp.da_go' IN v_sql)=0 THEN
    EXECUTE replace(v_sql,v_old,v_old || ' AND NOT vp.da_go');
  END IF;
END;
$patch$;
NOTIFY pgrst,'reload schema';
COMMIT;
