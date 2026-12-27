-- No negative balance and no banked five-star credit. Apply after migration 25.
BEGIN;
CREATE OR REPLACE FUNCTION public.tinh_diem_vi_pham_hien_tai(p_nhan_vien_id bigint)
RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path=public AS $$
  WITH ledger AS (
    SELECT so_diem, sum(so_diem) OVER(ORDER BY ngay_tao,id ROWS UNBOUNDED PRECEDING) AS running
    FROM public.vi_pham WHERE nhan_vien_id=p_nhan_vien_id AND NOT da_go
  )
  SELECT (coalesce(sum(so_diem),0)-least(0,coalesce(min(running),0)))::integer FROM ledger
$$;
REVOKE ALL ON FUNCTION public.tinh_diem_vi_pham_hien_tai(bigint) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.dong_bo_diem_vi_pham()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_nv_id bigint; v_tong integer;
BEGIN
  v_nv_id := CASE WHEN TG_OP='DELETE' THEN OLD.nhan_vien_id ELSE NEW.nhan_vien_id END;
  PERFORM 1 FROM public.nhan_vien WHERE id=v_nv_id FOR NO KEY UPDATE;
  v_tong := public.tinh_diem_vi_pham_hien_tai(v_nv_id);
  UPDATE public.nhan_vien SET diem_vi_pham=v_tong,
    trang_thai=CASE WHEN v_tong>=10 AND vai_tro='SHIPPER' AND trang_thai='HOAT_DONG'
      THEN 'TAM_KHOA' ELSE trang_thai END,
    san_sang_nhan_don=CASE WHEN v_tong>=10 AND vai_tro='SHIPPER' THEN false ELSE san_sang_nhan_don END,
    ngay_cap_nhat=now() WHERE id=v_nv_id;
  RETURN coalesce(NEW,OLD);
END;
$$;
REVOKE ALL ON FUNCTION public.dong_bo_diem_vi_pham() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.ghi_nhan_tru_diem_5_sao()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_diem_hien_tai INTEGER;
  v_ma_van_don TEXT;
  v_ly_do TEXT;
BEGIN
  IF NEW.nhan_vien_id IS NULL THEN
    RETURN NEW;
  END IF;

  -- Serialize ratings and point adjustments for the same short-haul shipper.
  SELECT COALESCE(nv.diem_vi_pham,0) INTO v_diem_hien_tai
  FROM public.nhan_vien nv
  WHERE nv.id=NEW.nhan_vien_id AND nv.vai_tro='SHIPPER'
  FOR NO KEY UPDATE;
  IF NOT FOUND THEN RETURN NEW; END IF;

  -- Đánh giá 1 sao -> tự động cộng +1 điểm vi phạm
  IF NEW.diem_danh_gia = 1 THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.vi_pham vp
      WHERE vp.nhan_vien_id = NEW.nhan_vien_id
        AND vp.don_hang_id = NEW.don_hang_id
        AND vp.loai_vi_pham = 'DANH_GIA_1_SAO'
    ) THEN
      SELECT dh.ma_van_don INTO v_ma_van_don
      FROM public.don_hang dh
      WHERE dh.id = NEW.don_hang_id;

      v_ly_do := 'Nhận đánh giá 1 sao đơn ' || COALESCE(v_ma_van_don, '#' || NEW.don_hang_id::TEXT);
      IF COALESCE(TRIM(NEW.binh_luan), '') <> '' THEN
        v_ly_do := v_ly_do || ' (' || TRIM(NEW.binh_luan) || ')';
      END IF;

      INSERT INTO public.vi_pham (
        nhan_vien_id, don_hang_id, loai_vi_pham, so_diem, ly_do
      ) VALUES (
        NEW.nhan_vien_id,
        NEW.don_hang_id,
        'DANH_GIA_1_SAO',
        1,
        v_ly_do
      );
    END IF;
    RETURN NEW;
  END IF;

  -- Đánh giá 5 sao -> giảm -1 điểm vi phạm (nếu đang có > 0 điểm)
  IF NEW.diem_danh_gia = 5 THEN
    -- Editing an old five-star review must not redeem it against a later penalty.
    IF TG_OP='UPDATE' THEN
      IF OLD.diem_danh_gia=5 AND OLD.nhan_vien_id IS NOT DISTINCT FROM NEW.nhan_vien_id
        AND OLD.don_hang_id IS NOT DISTINCT FROM NEW.don_hang_id THEN
        RETURN NEW;
      END IF;
    END IF;

    IF COALESCE(v_diem_hien_tai, 0) <= 0 THEN
      RETURN NEW;
    END IF;

    IF NOT EXISTS (
      SELECT 1 FROM public.vi_pham vp
      WHERE vp.nhan_vien_id = NEW.nhan_vien_id
        AND vp.don_hang_id = NEW.don_hang_id
        AND vp.loai_vi_pham = 'THUONG_5_SAO'
    ) THEN
      SELECT dh.ma_van_don INTO v_ma_van_don
      FROM public.don_hang dh
      WHERE dh.id = NEW.don_hang_id;

      INSERT INTO public.vi_pham (
        nhan_vien_id, don_hang_id, loai_vi_pham, so_diem, ly_do
      ) VALUES (
        NEW.nhan_vien_id,
        NEW.don_hang_id,
        'THUONG_5_SAO',
        -1,
        'Nhận đánh giá 5 sao đơn ' || COALESCE(v_ma_van_don, '#' || NEW.don_hang_id::TEXT) || ' (giảm 1 điểm vi phạm)'
      );
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_tru_diem_vi_pham_5_sao ON public.danh_gia;
CREATE TRIGGER trg_tru_diem_vi_pham_5_sao
  AFTER INSERT OR UPDATE OF diem_danh_gia ON public.danh_gia
  FOR EACH ROW
  EXECUTE FUNCTION public.ghi_nhan_tru_diem_5_sao();

REVOKE ALL ON FUNCTION public.ghi_nhan_tru_diem_5_sao() FROM PUBLIC, anon, authenticated;
-- A non-key lock still serializes scores but does not conflict with the
-- foreign-key checks performed by concurrent rating/violation inserts.
DO $lock_patch$
DECLARE v_sql text;
BEGIN
  SELECT pg_get_functiondef('public.admin_go_diem_vi_pham(bigint,text)'::regprocedure) INTO v_sql;
  IF position('WHERE id=v_nv_id FOR UPDATE;' IN v_sql)>0 THEN
    EXECUTE replace(v_sql,'WHERE id=v_nv_id FOR UPDATE;','WHERE id=v_nv_id FOR NO KEY UPDATE;');
  ELSIF position('WHERE id=v_nv_id FOR NO KEY UPDATE;' IN v_sql)=0 THEN
    RAISE EXCEPTION 'Cần áp dụng migration 25 đúng phiên bản trước khi cập nhật quy tắc 5 sao';
  END IF;
END;
$lock_patch$;
-- Recompute affected stored totals without deleting or rewriting history.
DO $reconcile$
DECLARE v_nv record; v_tong integer;
BEGIN
  FOR v_nv IN SELECT n.id FROM public.nhan_vien n WHERE EXISTS(
    SELECT 1 FROM public.vi_pham v WHERE v.nhan_vien_id=n.id)
    ORDER BY n.id FOR NO KEY UPDATE OF n
  LOOP
    v_tong := public.tinh_diem_vi_pham_hien_tai(v_nv.id);
    UPDATE public.nhan_vien SET diem_vi_pham=v_tong,
      trang_thai=CASE WHEN v_tong>=10 AND vai_tro='SHIPPER' AND trang_thai='HOAT_DONG'
        THEN 'TAM_KHOA' ELSE trang_thai END,
      san_sang_nhan_don=CASE WHEN v_tong>=10 AND vai_tro='SHIPPER' THEN false ELSE san_sang_nhan_don END,
      ngay_cap_nhat=now()
    WHERE id=v_nv.id AND diem_vi_pham IS DISTINCT FROM v_tong;
  END LOOP;
END;
$reconcile$;
NOTIFY pgrst,'reload schema';
COMMIT;
