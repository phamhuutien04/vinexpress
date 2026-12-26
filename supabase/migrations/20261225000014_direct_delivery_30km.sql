-- Preserve existing orders under their original policy. Only newly inserted
-- orders use the 30 km limit; do not retroactively recalculate wallet charges.
BEGIN;
ALTER TABLE public.don_hang
  ADD COLUMN gioi_han_giao_gan_km numeric NOT NULL DEFAULT 50;
ALTER TABLE public.don_hang ALTER COLUMN gioi_han_giao_gan_km SET DEFAULT 30;

DO $migration$
DECLARE
  v_function record;
  v_definition text;
  v_new text;
  v_constraint text;
  v_create_updated boolean := false;
BEGIN
  -- Keep each deployed function's authentication, wallet and warehouse logic.
  FOR v_function IN
    SELECT p.oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace
    WHERE n.nspname='public' AND p.prokind='f'
      AND p.proname IN ('tao_don_hang_khach_hang','ap_dung_phi_mac_dinh_xe_tai')
  LOOP
    v_definition := pg_get_functiondef(v_function.oid);
    v_new := regexp_replace(v_definition,
      '((p_|NEW[.])khoang_cach_km[[:space:]]*(<=|>)[[:space:]]*)50\M',
      '\1 30', 'gi');
    IF v_new <> v_definition THEN
      EXECUTE v_new;
      IF v_new ILIKE '%FUNCTION public.tao_don_hang_khach_hang%' THEN
        v_create_updated := true;
      END IF;
    END IF;
  END LOOP;
  IF NOT v_create_updated THEN
    RAISE EXCEPTION 'Không tìm thấy ngưỡng tạo đơn cần đổi; chưa áp dụng migration';
  END IF;

  SELECT pg_get_constraintdef(c.oid) INTO v_constraint FROM pg_constraint c
  WHERE c.conrelid='public.don_hang'::regclass AND c.conname='chk_don_hang_kho';
  IF v_constraint IS NULL THEN
    RAISE EXCEPTION 'Thiếu ràng buộc chk_don_hang_kho; cần kiểm tra schema trước khi đổi ngưỡng';
  END IF;
  v_new := replace(v_constraint, '(50)::numeric', 'gioi_han_giao_gan_km');
  v_new := regexp_replace(v_new,
    '(khoang_cach_km[[:space:]]*(<=|>)[[:space:]]*)50\M',
    '\1 gioi_han_giao_gan_km', 'g');
  IF v_new = v_constraint THEN
    RAISE EXCEPTION 'Không nhận diện được ngưỡng trong chk_don_hang_kho; chưa đổi dữ liệu';
  END IF;
  ALTER TABLE public.don_hang DROP CONSTRAINT chk_don_hang_kho;
  EXECUTE 'ALTER TABLE public.don_hang ADD CONSTRAINT chk_don_hang_kho ' || v_new;
END;
$migration$;
NOTIFY pgrst, 'reload schema';
COMMIT;
