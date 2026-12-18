-- VINEXPRESS - Cho phép gán Nhân viên lấy hàng & Nhân viên giao hàng vào cả Kho cấp 1 và Kho cấp 2
-- Chạy an toàn trong Supabase SQL Editor, không xóa dữ liệu hiện có.

CREATE OR REPLACE FUNCTION public.kiem_tra_dia_ban_nhan_vien_chang_cuoi()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = public
AS $$
DECLARE
  v_kho_cap SMALLINT;
  v_kho_tinh_thanh TEXT;
  v_nhan_vien_tinh_thanh TEXT;
BEGIN
  IF NEW.vai_tro NOT IN ('NHAN_VIEN_LAY_HANG', 'NHAN_VIEN_GIAO_HANG') THEN
    RETURN NEW;
  END IF;

  IF NEW.kho_hang_id IS NULL OR NEW.khu_vuc_id IS NULL THEN
    RAISE EXCEPTION 'Nhân viên lấy/giao hàng phải có kho phụ trách và phường/xã phụ trách';
  END IF;

  SELECT kh.cap_kho, kv.tinh_thanh
  INTO v_kho_cap, v_kho_tinh_thanh
  FROM public.kho_hang kh
  JOIN public.khu_vuc kv ON kv.id = kh.khu_vuc_id
  WHERE kh.id = NEW.kho_hang_id;

  IF v_kho_cap IS NULL OR v_kho_cap NOT IN (1, 2) THEN
    RAISE EXCEPTION 'Nhân viên lấy/giao hàng chỉ được gán vào kho cấp 1 hoặc kho cấp 2';
  END IF;

  SELECT kv.tinh_thanh
  INTO v_nhan_vien_tinh_thanh
  FROM public.khu_vuc kv
  WHERE kv.id = NEW.khu_vuc_id;

  IF public.bo_dau_lower(v_kho_tinh_thanh)
     IS DISTINCT FROM public.bo_dau_lower(v_nhan_vien_tinh_thanh) THEN
    RAISE EXCEPTION 'Phường/xã phụ trách phải cùng tỉnh/thành với kho phụ trách';
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_kiem_tra_dia_ban_nhan_vien_chang_cuoi
ON public.nhan_vien;

CREATE TRIGGER trg_kiem_tra_dia_ban_nhan_vien_chang_cuoi
BEFORE INSERT OR UPDATE OF vai_tro, kho_hang_id, khu_vuc_id
ON public.nhan_vien
FOR EACH ROW
EXECUTE FUNCTION public.kiem_tra_dia_ban_nhan_vien_chang_cuoi();

NOTIFY pgrst, 'reload schema';
