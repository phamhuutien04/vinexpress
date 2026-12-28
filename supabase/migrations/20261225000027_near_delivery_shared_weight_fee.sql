-- New near-delivery orders share the truck's configured price per whole kg.
-- Patch the server calculation BEFORE wallet validation/debit, not an INSERT
-- trigger. Do not recalculate existing orders, payments or shipping settings.
BEGIN;

CREATE OR REPLACE FUNCTION public.phi_khoi_luong_dung_chung(p_can_nang numeric)
RETURNS numeric
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public
AS $function$
DECLARE
  v_phi_moi_kg numeric;
BEGIN
  IF p_can_nang IS NULL OR p_can_nang <= 0
     OR p_can_nang::text IN ('NaN', 'Infinity', '-Infinity') THEN
    RAISE EXCEPTION 'Khối lượng phải lớn hơn 0 và hợp lệ';
  END IF;
  SELECT COALESCE(ch.phi_moi_kg, 3000) INTO v_phi_moi_kg
  FROM public.phi_van_chuyen AS ch WHERE ch.id = 1;
  IF NOT FOUND OR v_phi_moi_kg < 0 THEN
    RAISE EXCEPTION 'Chưa cấu hình phí khối lượng hợp lệ';
  END IF;
  RETURN CASE WHEN p_can_nang < 1 THEN 0
    ELSE FLOOR(p_can_nang) * v_phi_moi_kg END;
END;
$function$;
REVOKE ALL ON FUNCTION public.phi_khoi_luong_dung_chung(numeric)
  FROM PUBLIC, anon, authenticated;

DO $migration$
DECLARE
  v_function record;
  v_definition text;
  v_new text;
  v_count integer := 0;
  v_pattern constant text := 'v_phi_van_chuyen[[:space:]]*:=[[:space:]]*ROUND\(p_khoang_cach_km[[:space:]]*\*[[:space:]]*v_phi_moi_km,[[:space:]]*0\)[[:space:]]*;';
BEGIN
  FOR v_function IN
    SELECT p.oid FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.prokind = 'f'
      AND p.proname = 'tao_don_hang_khach_hang'
      -- The app sends coordinates and a payment method (17 arguments).
      -- Older 12/16-argument overloads may coexist and have other formulas;
      -- leave them intact, rather than failing or rewriting unrelated code.
      AND p.oid = to_regprocedure('public.tao_don_hang_khach_hang(text,text,text,text,text,text,numeric,numeric,numeric,numeric,numeric,double precision,double precision,double precision,double precision,text,text)')
  LOOP
    v_definition := pg_get_functiondef(v_function.oid);
    IF position('public.phi_khoi_luong_dung_chung(p_can_nang)' IN v_definition) > 0 THEN
      v_count := v_count + 1;
      CONTINUE;
    END IF;
    IF regexp_count(v_definition, v_pattern, 1, 'i') <> 1 THEN
      RAISE EXCEPTION 'Không nhận diện được công thức phí tạo đơn (%); chưa thay đổi dữ liệu', v_function.oid::regprocedure;
    END IF;
    v_new := regexp_replace(v_definition, v_pattern,
      'v_phi_van_chuyen := ROUND(p_khoang_cach_km * v_phi_moi_km, 0) + public.phi_khoi_luong_dung_chung(p_can_nang);', 'i');
    EXECUTE v_new;
    v_count := v_count + 1;
  END LOOP;
  IF v_count = 0 THEN
    RAISE EXCEPTION 'Không tìm thấy hàm tạo đơn 17 tham số mà ứng dụng sử dụng; chưa áp dụng thay đổi';
  END IF;
END;
$migration$;

NOTIFY pgrst, 'reload schema';
COMMIT;
